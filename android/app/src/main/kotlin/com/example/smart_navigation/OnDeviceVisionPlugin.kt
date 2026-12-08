package com.example.smart_navigation

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class OnDeviceVisionPlugin(
    context: Context,
    private val detectorHelper: MediaPipeObjectDetectorHelper = MediaPipeObjectDetectorHelper(context),
) : MethodChannel.MethodCallHandler {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    fun cleanup() {
        if (!executor.isShutdown) {
            try {
                executor.execute {
                    detectorHelper.close()
                }
            } catch (_: Exception) {
            }
            executor.shutdown()
            try {
                if (!executor.awaitTermination(300, TimeUnit.MILLISECONDS)) {
                    executor.shutdownNow()
                }
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        } else {
            detectorHelper.close()
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (executor.isShutdown) {
            result.error("PLUGIN_DISPOSED", "Vision plugin executor is shut down", null)
            return
        }
        when (call.method) {
            "initialize" -> {
                executor.execute {
                    try {
                        detectorHelper.ensureInitialized()
                        mainHandler.post { result.success(true) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("INIT_FAILED", e.message ?: "MediaPipe init failed", null)
                        }
                    }
                }
            }

            "detectFromYuvFrame" -> {
                val args = call.arguments as? Map<*, *>
                if (args == null) {
                    result.error("INVALID_ARGS", "Missing frame arguments", null)
                    return
                }
                executor.execute {
                    try {
                        val response = processYuvFrame(args)
                        mainHandler.post { result.success(response) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("DETECT_FAILED", e.message ?: "Detection error", null)
                        }
                    }
                }
            }

            "dispose" -> {
                executor.execute {
                    detectorHelper.close()
                    mainHandler.post { result.success(true) }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun processYuvFrame(args: Map<*, *>): Map<String, Any?> {
        val yBytes = args["yBytes"] as ByteArray
        val uBytes = args["uBytes"] as ByteArray
        val vBytes = args["vBytes"] as ByteArray
        val width = (args["width"] as Number).toInt()
        val height = (args["height"] as Number).toInt()
        val yRowStride = (args["yRowStride"] as Number).toInt()
        val uvRowStride = (args["uvRowStride"] as Number).toInt()
        val uvPixelStride = (args["uvPixelStride"] as Number).toInt()
        val rotationDegrees = (args["rotationDegrees"] as? Number)?.toInt() ?: 0
        val includeJpeg = (args["includeJpeg"] as? Boolean) ?: false

        val processed = detectorHelper.processYuvPlanes(
            yBuf = ByteBuffer.wrap(yBytes),
            uBuf = ByteBuffer.wrap(uBytes),
            vBuf = ByteBuffer.wrap(vBytes),
            width = width,
            height = height,
            yRowStride = yRowStride,
            uvRowStride = uvRowStride,
            uvPixelStride = uvPixelStride,
            rotationDegrees = rotationDegrees,
            includeJpeg = includeJpeg,
        )
        return processed.toMethodChannelMap()
    }
}
