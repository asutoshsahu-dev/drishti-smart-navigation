package com.example.smart_navigation

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.display.DisplayManager
import android.media.Image
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.view.Display
import android.view.Surface
import androidx.core.content.ContextCompat
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Coordinates2d
import com.google.ar.core.Session
import com.google.ar.core.exceptions.DeadlineExceededException
import com.google.ar.core.exceptions.NotTrackingException
import com.google.ar.core.exceptions.NotYetAvailableException
import com.google.ar.core.exceptions.ResourceExhaustedException
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

private data class CopiedArFrame(
    val yBytes: ByteArray,
    val uBytes: ByteArray,
    val vBytes: ByteArray,
    val camW: Int,
    val camH: Int,
    val yRowStride: Int,
    val uvRowStride: Int,
    val uvPixelStride: Int,
    val rotationDegrees: Int,
    val includeJpeg: Boolean,
    val depthBytes: ByteArray?,
    val depthW: Int,
    val depthH: Int,
    val depthRowStride: Int,
    val depthPixelStride: Int,
    val captureTimeMs: Long,
)

class ArCoreDepthPlugin(
    private val context: Context,
    private val textureRegistry: TextureRegistry,
    private val detectorHelper: MediaPipeObjectDetectorHelper = MediaPipeObjectDetectorHelper(context),
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val inferenceExecutor = Executors.newSingleThreadExecutor()
    private val supportExecutor = Executors.newSingleThreadExecutor()
    private var eventSink: EventChannel.EventSink? = null

    private val sessionLock = Any()
    @Volatile
    private var stopCompletionLatch: CountDownLatch? = null
    private var glThread: HandlerThread? = null
    private var glHandler: Handler? = null

    private var eglDisplay: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var eglConfig: EGLConfig? = null
    private var eglContext: EGLContext = EGL14.EGL_NO_CONTEXT
    private var eglSurface: EGLSurface = EGL14.EGL_NO_SURFACE
    private var oesTextureId: Int = 0
    private var shaderProgram: Int = 0
    private var posAttrib: Int = -1
    private var texAttrib: Int = -1
    private var texUniform: Int = -1

    private var textureEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var arSession: Session? = null
    @Volatile
    private var isRunning = false
    @Volatile
    private var isStarting = false
    @Volatile
    private var isPausedByUser = false
    @Volatile
    private var isPausedByHost = false

    private var cameraTexWidth = 640
    private var cameraTexHeight = 480
    private var previewWidth = 720
    private var previewHeight = 960
    private var rearSensorOrientation = 90
    private var lastDisplayRotation = -1

    private val lastInferenceDispatchMs = AtomicLong(0L)
    private val lastJpegMs = AtomicLong(0L)
    private val pendingJpeg = AtomicBoolean(false)
    private val isInferring = AtomicBoolean(false)

    private var recentFloorMedianMeters: Double? = null
    private var recentFloorUpdatedAtMs: Long = 0L

    private val quadCoords: FloatBuffer = ByteBuffer.allocateDirect(QUAD_COORDS_ARRAY.size * 4)
        .order(ByteOrder.nativeOrder())
        .asFloatBuffer()
        .apply {
            put(QUAD_COORDS_ARRAY)
            position(0)
        }

    private val quadTexCoordsTransformed: FloatBuffer = ByteBuffer.allocateDirect(QUAD_TEX_COORDS_ARRAY.size * 4)
        .order(ByteOrder.nativeOrder())
        .asFloatBuffer()
        .apply {
            put(QUAD_TEX_COORDS_ARRAY)
            position(0)
        }

    private val frameRunnable = object : Runnable {
        override fun run() {
            if (!isRunning || isPausedByUser || isPausedByHost) return
            renderAndCaptureFrame()
            if (isRunning && !isPausedByUser && !isPausedByHost) {
                glHandler?.postDelayed(this, FRAME_INTERVAL_MS)
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkSupport" -> {
                if (supportExecutor.isShutdown) {
                    result.success(
                        mapOf(
                            "arCoreSupported" to false,
                            "depthSupported" to false,
                            "availability" to "DISPOSED",
                        ),
                    )
                    return
                }
                supportExecutor.execute {
                    val info = queryArCoreSupport()
                    mainHandler.post { result.success(info) }
                }
            }

            "startSession" -> {
                startSessionInternal(result)
            }

            "pauseSession" -> {
                isPausedByUser = true
                val posted = glHandler?.post {
                    try {
                        arSession?.pause()
                    } catch (_: Exception) {
                    }
                    mainHandler.post { result.success(true) }
                } ?: false
                if (!posted) {
                    result.success(true)
                }
            }

            "resumeSession" -> {
                isPausedByUser = false
                val posted = glHandler?.post {
                    if (!isPausedByHost && isRunning) {
                        try {
                            arSession?.resume()
                            glHandler?.removeCallbacks(frameRunnable)
                            glHandler?.post(frameRunnable)
                            mainHandler.post { result.success(true) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("ARCORE_RESUME_FAILED", e.message ?: "Resume failed", null)
                            }
                        }
                    } else {
                        mainHandler.post { result.success(false) }
                    }
                } ?: false
                if (!posted) {
                    result.success(false)
                }
            }

            "requestJpeg" -> {
                pendingJpeg.set(true)
                result.success(true)
            }

            "stopSession" -> {
                stopSessionInternal {
                    mainHandler.post { result.success(true) }
                }
            }

            else -> result.notImplemented()
        }
    }

    fun onHostPause() {
        isPausedByHost = true
        glHandler?.removeCallbacks(frameRunnable)
        glHandler?.post {
            try {
                arSession?.pause()
            } catch (_: Exception) {
            }
        }
    }

    fun onHostResume() {
        isPausedByHost = false
        if (!isRunning || isPausedByUser) return
        glHandler?.post {
            try {
                arSession?.resume()
                glHandler?.removeCallbacks(frameRunnable)
                glHandler?.post(frameRunnable)
            } catch (_: Exception) {
            }
        }
    }

    fun dispose() {
        val latch = CountDownLatch(1)
        stopSessionInternal {
            latch.countDown()
        }
        try {
            latch.await(450, TimeUnit.MILLISECONDS)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
        inferenceExecutor.shutdown()
        supportExecutor.shutdown()
        try {
            inferenceExecutor.awaitTermination(200, TimeUnit.MILLISECONDS)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
    }

    private fun queryArCoreSupport(): Map<String, Any> {
        return try {
            var availability = ArCoreApk.getInstance().checkAvailability(context)
            var attempts = 0
            while (availability.isTransient && attempts < 6) {
                Thread.sleep(150)
                availability = ArCoreApk.getInstance().checkAvailability(context)
                attempts++
            }
            val arSupported = availability == ArCoreApk.Availability.SUPPORTED_INSTALLED
            if (!arSupported) {
                return mapOf(
                    "arCoreSupported" to false,
                    "depthSupported" to false,
                    "hasCameraPermission" to true,
                    "availability" to availability.name,
                )
            }

            val hasCameraPermission = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.CAMERA,
            ) == PackageManager.PERMISSION_GRANTED
            if (!hasCameraPermission) {
                return mapOf(
                    "arCoreSupported" to true,
                    "depthSupported" to false,
                    "hasCameraPermission" to false,
                    "availability" to availability.name,
                )
            }

            var depthSupported = false
            var tempSession: Session? = null
            try {
                tempSession = Session(context)
                depthSupported = tempSession.isDepthModeSupported(Config.DepthMode.AUTOMATIC)
            } catch (_: Exception) {
                depthSupported = false
            } finally {
                try {
                    tempSession?.close()
                } catch (_: Exception) {
                }
            }

            mapOf(
                "arCoreSupported" to true,
                "depthSupported" to depthSupported,
                "hasCameraPermission" to true,
                "availability" to availability.name,
            )
        } catch (e: Exception) {
            mapOf(
                "arCoreSupported" to false,
                "depthSupported" to false,
                "availability" to "ERROR: ${e.message}",
            )
        }
    }

    private fun startSessionInternal(result: MethodChannel.Result) {
        synchronized(sessionLock) {
            if (isRunning && textureEntry != null) {
                result.success(
                    mapOf(
                        "textureId" to textureEntry!!.id(),
                        "previewWidth" to previewWidth,
                        "previewHeight" to previewHeight,
                        "depthSupported" to true,
                    ),
                )
                return
            }
            if (isStarting) {
                result.error("ARCORE_BUSY", "ARCore session startup already in progress", null)
                return
            }
            isStarting = true
        }

        val pendingStop = stopCompletionLatch
        if (pendingStop != null && !supportExecutor.isShutdown) {
            supportExecutor.execute {
                try {
                    pendingStop.await(600, TimeUnit.MILLISECONDS)
                } catch (_: InterruptedException) {
                    Thread.currentThread().interrupt()
                }
                mainHandler.post { launchSessionOnGlThread(result) }
            }
            return
        }
        launchSessionOnGlThread(result)
    }

    private fun launchSessionOnGlThread(result: MethodChannel.Result) {
        rearSensorOrientation = queryRearSensorOrientation()
        lastDisplayRotation = -1
        val entry = textureRegistry.createSurfaceTexture()
        textureEntry = entry

        val thread = HandlerThread("ArCoreDepthThread").apply { start() }
        glThread = thread
        val handler = Handler(thread.looper)
        glHandler = handler

        handler.post {
            try {
                detectorHelper.ensureInitialized()

                val availability = ArCoreApk.getInstance().checkAvailability(context)
                if (availability != ArCoreApk.Availability.SUPPORTED_INSTALLED) {
                    throw IllegalStateException("ARCore unavailable: ${availability.name}")
                }

                val session = Session(context)
                if (!session.isDepthModeSupported(Config.DepthMode.AUTOMATIC)) {
                    session.close()
                    throw UnsupportedOperationException("ARCore Depth API is not supported on this device")
                }

                val config = Config(session).apply {
                    depthMode = Config.DepthMode.AUTOMATIC
                    focusMode = Config.FocusMode.AUTO
                    updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
                }
                session.configure(config)
                arSession = session

                val texSize = session.cameraConfig.textureSize
                cameraTexWidth = texSize.width.coerceAtLeast(640)
                cameraTexHeight = texSize.height.coerceAtLeast(480)
                val displayRot = currentDisplayRotation()
                lastDisplayRotation = displayRot
                val rotDeg = computeRotationDegrees(rearSensorOrientation, displayRot)
                if (rotDeg == 90 || rotDeg == 270) {
                    previewWidth = cameraTexHeight
                    previewHeight = cameraTexWidth
                } else {
                    previewWidth = cameraTexWidth
                    previewHeight = cameraTexHeight
                }

                entry.surfaceTexture().setDefaultBufferSize(previewWidth, previewHeight)
                initEglAndShader(entry)
                session.setCameraTextureName(oesTextureId)
                session.setDisplayGeometry(displayRot, previewWidth, previewHeight)
                session.resume()

                isRunning = true
                isStarting = false
                isPausedByUser = false
                isPausedByHost = false
                isInferring.set(false)
                lastInferenceDispatchMs.set(0L)
                lastJpegMs.set(0L)
                recentFloorMedianMeters = null
                recentFloorUpdatedAtMs = 0L

                handler.post(frameRunnable)

                mainHandler.post {
                    result.success(
                        mapOf(
                            "textureId" to entry.id(),
                            "previewWidth" to previewWidth,
                            "previewHeight" to previewHeight,
                            "depthSupported" to true,
                        ),
                    )
                }
            } catch (e: Exception) {
                cleanupGlAndSession()
                mainHandler.post {
                    result.error("ARCORE_START_FAILED", e.message ?: "ARCore start failed", null)
                }
            }
        }
    }

    private fun stopSessionInternal(onComplete: () -> Unit) {
        val handler: Handler?
        val latch = CountDownLatch(1)
        synchronized(sessionLock) {
            handler = glHandler
            isRunning = false
            stopCompletionLatch = latch
        }
        if (handler == null) {
            cleanupGlAndSession()
            stopCompletionLatch = null
            latch.countDown()
            onComplete()
            return
        }
        handler.removeCallbacks(frameRunnable)
        val posted = handler.post {
            cleanupGlAndSession()
            if (stopCompletionLatch === latch) {
                stopCompletionLatch = null
            }
            latch.countDown()
            onComplete()
        }
        if (!posted) {
            cleanupGlAndSession()
            if (stopCompletionLatch === latch) {
                stopCompletionLatch = null
            }
            latch.countDown()
            onComplete()
        }
    }

    private fun cleanupGlAndSession() {
        isRunning = false
        isStarting = false
        isPausedByUser = false
        isPausedByHost = false
        recentFloorMedianMeters = null
        recentFloorUpdatedAtMs = 0L
        try {
            arSession?.pause()
        } catch (_: Exception) {
        }
        try {
            arSession?.close()
        } catch (_: Exception) {
        }
        arSession = null

        if (eglDisplay !== EGL14.EGL_NO_DISPLAY) {
            try {
                EGL14.eglMakeCurrent(
                    eglDisplay,
                    EGL14.EGL_NO_SURFACE,
                    EGL14.EGL_NO_SURFACE,
                    EGL14.EGL_NO_CONTEXT,
                )
                if (shaderProgram != 0) {
                    GLES20.glDeleteProgram(shaderProgram)
                    shaderProgram = 0
                }
                if (oesTextureId != 0) {
                    GLES20.glDeleteTextures(1, intArrayOf(oesTextureId), 0)
                    oesTextureId = 0
                }
                if (eglSurface !== EGL14.EGL_NO_SURFACE) {
                    EGL14.eglDestroySurface(eglDisplay, eglSurface)
                    eglSurface = EGL14.EGL_NO_SURFACE
                }
                if (eglContext !== EGL14.EGL_NO_CONTEXT) {
                    EGL14.eglDestroyContext(eglDisplay, eglContext)
                    eglContext = EGL14.EGL_NO_CONTEXT
                }
                EGL14.eglTerminate(eglDisplay)
            } catch (_: Exception) {
            }
            eglDisplay = EGL14.EGL_NO_DISPLAY
            eglConfig = null
        }

        val entryToRelease = textureEntry
        textureEntry = null
        mainHandler.post {
            try {
                entryToRelease?.release()
            } catch (_: Exception) {
            }
        }

        glHandler?.removeCallbacksAndMessages(null)
        glThread?.quitSafely()
        glThread = null
        glHandler = null
    }

    private fun initEglAndShader(entry: TextureRegistry.SurfaceTextureEntry) {
        eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        val version = IntArray(2)
        if (!EGL14.eglInitialize(eglDisplay, version, 0, version, 1)) {
            throw RuntimeException("eglInitialize failed")
        }

        val configAttribs = intArrayOf(
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
            EGL14.EGL_RED_SIZE, 8,
            EGL14.EGL_GREEN_SIZE, 8,
            EGL14.EGL_BLUE_SIZE, 8,
            EGL14.EGL_ALPHA_SIZE, 8,
            EGL14.EGL_NONE,
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        val numConfigs = IntArray(1)
        if (!EGL14.eglChooseConfig(eglDisplay, configAttribs, 0, configs, 0, 1, numConfigs, 0) || numConfigs[0] <= 0) {
            throw RuntimeException("eglChooseConfig failed")
        }
        val selectedConfig = configs[0]!!
        eglConfig = selectedConfig

        val contextAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE)
        eglContext = EGL14.eglCreateContext(eglDisplay, selectedConfig, EGL14.EGL_NO_CONTEXT, contextAttribs, 0)
        if (eglContext === EGL14.EGL_NO_CONTEXT) {
            throw RuntimeException("eglCreateContext failed")
        }

        val surfaceAttribs = intArrayOf(EGL14.EGL_NONE)
        eglSurface = EGL14.eglCreateWindowSurface(eglDisplay, selectedConfig, entry.surfaceTexture(), surfaceAttribs, 0)
        if (eglSurface === EGL14.EGL_NO_SURFACE) {
            throw RuntimeException("eglCreateWindowSurface failed")
        }

        if (!EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)) {
            throw RuntimeException("eglMakeCurrent failed")
        }

        val textures = IntArray(1)
        GLES20.glGenTextures(1, textures, 0)
        oesTextureId = textures[0]
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, oesTextureId)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)

        val vShader = compileShader(GLES20.GL_VERTEX_SHADER, VERTEX_SHADER)
        val fShader = compileShader(GLES20.GL_FRAGMENT_SHADER, FRAGMENT_SHADER)
        shaderProgram = GLES20.glCreateProgram().also { prog ->
            GLES20.glAttachShader(prog, vShader)
            GLES20.glAttachShader(prog, fShader)
            GLES20.glLinkProgram(prog)
        }
        GLES20.glDeleteShader(vShader)
        GLES20.glDeleteShader(fShader)

        posAttrib = GLES20.glGetAttribLocation(shaderProgram, "a_Position")
        texAttrib = GLES20.glGetAttribLocation(shaderProgram, "a_TexCoord")
        texUniform = GLES20.glGetUniformLocation(shaderProgram, "s_Texture")
    }

    private fun compileShader(type: Int, src: String): Int {
        val shader = GLES20.glCreateShader(type)
        GLES20.glShaderSource(shader, src)
        GLES20.glCompileShader(shader)
        return shader
    }

    private fun renderAndCaptureFrame() {
        val session = arSession ?: return
        if (!isRunning || isPausedByUser || isPausedByHost) return

        try {
            if (!EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)) return

            val displayRot = currentDisplayRotation()
            if (displayRot != lastDisplayRotation) {
                lastDisplayRotation = displayRot
                val rotDeg = computeRotationDegrees(rearSensorOrientation, displayRot)
                val targetW = if (rotDeg == 90 || rotDeg == 270) cameraTexHeight else cameraTexWidth
                val targetH = if (rotDeg == 90 || rotDeg == 270) cameraTexWidth else cameraTexHeight
                if (targetW != previewWidth || targetH != previewHeight) {
                    previewWidth = targetW
                    previewHeight = targetH
                    val entry = textureEntry
                    val cfg = eglConfig
                    if (entry != null && cfg != null && eglDisplay !== EGL14.EGL_NO_DISPLAY) {
                        EGL14.eglMakeCurrent(
                            eglDisplay,
                            EGL14.EGL_NO_SURFACE,
                            EGL14.EGL_NO_SURFACE,
                            EGL14.EGL_NO_CONTEXT,
                        )
                        if (eglSurface !== EGL14.EGL_NO_SURFACE) {
                            EGL14.eglDestroySurface(eglDisplay, eglSurface)
                            eglSurface = EGL14.EGL_NO_SURFACE
                        }
                        entry.surfaceTexture().setDefaultBufferSize(previewWidth, previewHeight)
                        eglSurface = EGL14.eglCreateWindowSurface(
                            eglDisplay,
                            cfg,
                            entry.surfaceTexture(),
                            intArrayOf(EGL14.EGL_NONE),
                            0,
                        )
                        if (eglSurface === EGL14.EGL_NO_SURFACE ||
                            !EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)
                        ) {
                            return
                        }
                    }
                }
                session.setDisplayGeometry(displayRot, previewWidth, previewHeight)
            }

            val frame = try {
                session.update()
            } catch (_: NotTrackingException) {
                return
            } catch (_: IllegalStateException) {
                return
            } catch (_: DeadlineExceededException) {
                return
            }

            quadCoords.position(0)
            quadTexCoordsTransformed.position(0)
            frame.transformCoordinates2d(
                Coordinates2d.OPENGL_NORMALIZED_DEVICE_COORDINATES,
                quadCoords,
                Coordinates2d.TEXTURE_NORMALIZED,
                quadTexCoordsTransformed,
            )

            GLES20.glViewport(0, 0, previewWidth, previewHeight)
            GLES20.glClearColor(0f, 0f, 0f, 1f)
            GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
            GLES20.glUseProgram(shaderProgram)

            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, oesTextureId)
            GLES20.glUniform1i(texUniform, 0)

            quadCoords.position(0)
            GLES20.glEnableVertexAttribArray(posAttrib)
            GLES20.glVertexAttribPointer(posAttrib, 2, GLES20.GL_FLOAT, false, 0, quadCoords)

            quadTexCoordsTransformed.position(0)
            GLES20.glEnableVertexAttribArray(texAttrib)
            GLES20.glVertexAttribPointer(texAttrib, 2, GLES20.GL_FLOAT, false, 0, quadTexCoordsTransformed)

            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)

            GLES20.glDisableVertexAttribArray(posAttrib)
            GLES20.glDisableVertexAttribArray(texAttrib)

            EGL14.eglSwapBuffers(eglDisplay, eglSurface)

            val nowMs = System.currentTimeMillis()
            val shouldSample = (nowMs - lastInferenceDispatchMs.get()) >= INFERENCE_INTERVAL_MS || pendingJpeg.get()
            if (!shouldSample || !isInferring.compareAndSet(false, true)) return
            lastInferenceDispatchMs.set(nowMs)

            val includeJpeg = pendingJpeg.getAndSet(false) ||
                (nowMs - lastJpegMs.get() >= GROQ_JPEG_INTERVAL_MS)
            if (includeJpeg) {
                lastJpegMs.set(nowMs)
            }

            var copiedFrame: CopiedArFrame? = null
            var cameraImage: Image? = null
            var depthImage: Image? = null
            try {
                cameraImage = acquireArImageOrNull { frame.acquireCameraImage() }
                if (cameraImage != null && cameraImage.planes.size >= 3) {
                    depthImage = acquireArImageOrNull { frame.acquireDepthImage16Bits() }

                    val planes = cameraImage.planes
                    val depthPlane = depthImage?.planes?.firstOrNull()
                    copiedFrame = CopiedArFrame(
                        yBytes = copyBuffer(planes[0].buffer),
                        uBytes = copyBuffer(planes[1].buffer),
                        vBytes = copyBuffer(planes[2].buffer),
                        camW = cameraImage.width,
                        camH = cameraImage.height,
                        yRowStride = planes[0].rowStride,
                        uvRowStride = planes[1].rowStride,
                        uvPixelStride = planes[1].pixelStride,
                        rotationDegrees = computeRotationDegrees(rearSensorOrientation, displayRot),
                        includeJpeg = includeJpeg,
                        depthBytes = depthPlane?.let { copyBuffer(it.buffer) },
                        depthW = depthImage?.width ?: 0,
                        depthH = depthImage?.height ?: 0,
                        depthRowStride = depthPlane?.rowStride ?: 0,
                        depthPixelStride = depthPlane?.pixelStride ?: 2,
                        captureTimeMs = nowMs,
                    )
                }
            } finally {
                // Close native ARCore Image buffers immediately before running MediaPipe CPU inference.
                try {
                    depthImage?.close()
                } catch (_: Exception) {
                }
                try {
                    cameraImage?.close()
                } catch (_: Exception) {
                }
            }

            if (copiedFrame == null) {
                isInferring.set(false)
                return
            }

            inferenceExecutor.execute {
                try {
                    if (isRunning && !isPausedByUser) {
                        processCopiedFrame(copiedFrame)
                    }
                } catch (_: Exception) {
                } finally {
                    isInferring.set(false)
                }
            }
        } catch (_: Exception) {
            isInferring.set(false)
        }
    }

    private inline fun acquireArImageOrNull(acquire: () -> Image): Image? {
        return try {
            acquire()
        } catch (_: NotYetAvailableException) {
            null
        } catch (_: NotTrackingException) {
            null
        } catch (_: IllegalStateException) {
            null
        } catch (_: ResourceExhaustedException) {
            null
        } catch (_: DeadlineExceededException) {
            null
        }
    }

    private fun copyBuffer(buf: ByteBuffer): ByteArray {
        val dup = buf.duplicate()
        dup.rewind()
        val arr = ByteArray(dup.remaining())
        dup.get(arr)
        return arr
    }

    private fun processCopiedFrame(copied: CopiedArFrame) {
        val processed = detectorHelper.processYuvPlanes(
            yBuf = ByteBuffer.wrap(copied.yBytes),
            uBuf = ByteBuffer.wrap(copied.uBytes),
            vBuf = ByteBuffer.wrap(copied.vBytes),
            width = copied.camW,
            height = copied.camH,
            yRowStride = copied.yRowStride,
            uvRowStride = copied.uvRowStride,
            uvPixelStride = copied.uvPixelStride,
            rotationDegrees = copied.rotationDegrees,
            includeJpeg = copied.includeJpeg,
        )

        var centerDepthMeters: Double? = null
        var dropOffDetected = false
        val depthBytes = copied.depthBytes?.takeIf { copied.depthW > 0 && copied.depthH > 0 }
        val depthActive = depthBytes != null

        if (depthBytes != null) {
            val depthBuf = ByteBuffer.wrap(depthBytes).order(ByteOrder.LITTLE_ENDIAN)
            for (det in processed.detections) {
                val left = (det["left"] as Number).toFloat()
                val top = (det["top"] as Number).toFloat()
                val right = (det["right"] as Number).toFloat()
                val bottom = (det["bottom"] as Number).toFloat()
                val w = right - left
                val h = bottom - top
                val boxMeters = sampleMedianDepthMeters(
                    depthBuf = depthBuf,
                    dW = copied.depthW,
                    dH = copied.depthH,
                    rowStride = copied.depthRowStride,
                    pixelStride = copied.depthPixelStride,
                    uMin = left + w * 0.25f,
                    uMax = right - w * 0.25f,
                    vMin = top + h * 0.25f,
                    vMax = bottom - h * 0.25f,
                    rotationDegrees = copied.rotationDegrees,
                    minSamples = 3,
                )
                if (boxMeters != null) {
                    det["depthMeters"] = boxMeters
                }
            }

            centerDepthMeters = sampleMedianDepthMeters(
                depthBuf = depthBuf,
                dW = copied.depthW,
                dH = copied.depthH,
                rowStride = copied.depthRowStride,
                pixelStride = copied.depthPixelStride,
                uMin = 0.35f,
                uMax = 0.65f,
                vMin = 0.35f,
                vMax = 0.65f,
                rotationDegrees = copied.rotationDegrees,
                minSamples = 4,
            )

            val lowerFloorMeters = sampleMedianDepthMeters(
                depthBuf = depthBuf,
                dW = copied.depthW,
                dH = copied.depthH,
                rowStride = copied.depthRowStride,
                pixelStride = copied.depthPixelStride,
                uMin = 0.35f,
                uMax = 0.65f,
                vMin = 0.72f,
                vMax = 0.88f,
                rotationDegrees = copied.rotationDegrees,
                minSamples = 4,
            )
            if (lowerFloorMeters != null) {
                val prevFloor = recentFloorMedianMeters
                if (prevFloor != null &&
                    (copied.captureTimeMs - recentFloorUpdatedAtMs) < 3000L &&
                    prevFloor in 0.6..2.2 &&
                    lowerFloorMeters > 2.8 &&
                    (lowerFloorMeters - prevFloor) > 1.25
                ) {
                    dropOffDetected = true
                }
                if (lowerFloorMeters in 0.6..2.3) {
                    recentFloorMedianMeters = if (prevFloor == null) {
                        lowerFloorMeters
                    } else {
                        prevFloor * 0.65 + lowerFloorMeters * 0.35
                    }
                    recentFloorUpdatedAtMs = copied.captureTimeMs
                }
            }
        }

        val payload = processed.toMethodChannelMap(
            extra = mapOf(
                "isDepthActive" to depthActive,
                "centerDepthMeters" to centerDepthMeters,
                "dropOffDetected" to dropOffDetected,
            ),
        )

        mainHandler.post {
            if (isRunning && !isPausedByUser && !isPausedByHost) {
                eventSink?.success(payload)
            }
        }
    }

    private fun sampleMedianDepthMeters(
        depthBuf: ByteBuffer,
        dW: Int,
        dH: Int,
        rowStride: Int,
        pixelStride: Int,
        uMin: Float,
        uMax: Float,
        vMin: Float,
        vMax: Float,
        rotationDegrees: Int,
        minSamples: Int,
    ): Double? {
        if (dW <= 0 || dH <= 0) return null
        val samplesMm = ArrayList<Int>(25)
        val grid = 5
        for (gy in 0 until grid) {
            val v = vMin + (vMax - vMin) * (gy / (grid - 1f))
            for (gx in 0 until grid) {
                val u = uMin + (uMax - uMin) * (gx / (grid - 1f))
                val sx: Float
                val sy: Float
                when (rotationDegrees) {
                    90 -> {
                        sx = v
                        sy = 1f - u
                    }
                    180 -> {
                        sx = 1f - u
                        sy = 1f - v
                    }
                    270 -> {
                        sx = 1f - v
                        sy = u
                    }
                    else -> {
                        sx = u
                        sy = v
                    }
                }
                val ix = (sx * (dW - 1)).toInt().coerceIn(0, dW - 1)
                val iy = (sy * (dH - 1)).toInt().coerceIn(0, dH - 1)
                val byteIdx = iy * rowStride + ix * pixelStride
                if (byteIdx + 1 >= depthBuf.limit()) continue
                val raw = depthBuf.getShort(byteIdx).toInt() and 0xFFFF
                // ARCore SDK 1.31+ DEPTH16 stores unsigned full 16-bit depth in millimeters (0..65535mm).
                val mm = raw
                if (mm in 150..15000) {
                    samplesMm.add(mm)
                }
            }
        }
        if (samplesMm.size < minSamples) return null
        samplesMm.sort()
        return samplesMm[samplesMm.size / 2] / 1000.0
    }

    private fun queryRearSensorOrientation(): Int {
        return try {
            val cm = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            for (id in cm.cameraIdList) {
                val chars = cm.getCameraCharacteristics(id)
                val facing = chars.get(CameraCharacteristics.LENS_FACING)
                if (facing == CameraCharacteristics.LENS_FACING_BACK) {
                    return chars.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90
                }
            }
            90
        } catch (_: Exception) {
            90
        }
    }

    private fun currentDisplayRotation(): Int {
        return try {
            val dm = context.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
            dm.getDisplay(Display.DEFAULT_DISPLAY)?.rotation ?: Surface.ROTATION_0
        } catch (_: Exception) {
            Surface.ROTATION_0
        }
    }

    private fun computeRotationDegrees(sensorOrientation: Int, displayRotation: Int): Int {
        val displayDeg = when (displayRotation) {
            Surface.ROTATION_90 -> 90
            Surface.ROTATION_180 -> 180
            Surface.ROTATION_270 -> 270
            else -> 0
        }
        return (sensorOrientation - displayDeg + 360) % 360
    }

    companion object {
        private const val FRAME_INTERVAL_MS = 33L
        private const val INFERENCE_INTERVAL_MS = 120L
        private const val GROQ_JPEG_INTERVAL_MS = 24000L

        private val QUAD_COORDS_ARRAY = floatArrayOf(
            -1f, -1f,
            1f, -1f,
            -1f, 1f,
            1f, 1f,
        )

        private val QUAD_TEX_COORDS_ARRAY = floatArrayOf(
            0f, 1f,
            1f, 1f,
            0f, 0f,
            1f, 0f,
        )

        private const val VERTEX_SHADER = """
            attribute vec4 a_Position;
            attribute vec2 a_TexCoord;
            varying vec2 v_TexCoord;
            void main() {
                gl_Position = a_Position;
                v_TexCoord = a_TexCoord;
            }
        """

        private const val FRAGMENT_SHADER = """
            #extension GL_OES_EGL_image_external : require
            precision mediump float;
            varying vec2 v_TexCoord;
            uniform samplerExternalOES s_Texture;
            void main() {
                gl_FragColor = texture2D(s_Texture, v_TexCoord);
            }
        """
    }
}
