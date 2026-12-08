package com.example.smart_navigation

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Matrix
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.ImageProcessingOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.objectdetector.ObjectDetector
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import kotlin.math.abs

data class ProcessedFrameResult(
    val avgLuma: Double,
    val edgeScore: Double,
    val inferenceMs: Int,
    val frameWidth: Int,
    val frameHeight: Int,
    val detections: MutableList<MutableMap<String, Any>>,
    val jpegBytes: ByteArray?,
) {
    fun toMethodChannelMap(extra: Map<String, Any?> = emptyMap()): MutableMap<String, Any?> {
        val map = mutableMapOf<String, Any?>(
            "avgLuma" to avgLuma,
            "edgeScore" to edgeScore,
            "inferenceMs" to inferenceMs,
            "frameWidth" to frameWidth,
            "frameHeight" to frameHeight,
            "detections" to detections,
        )
        if (jpegBytes != null) {
            map["jpegBytes"] = jpegBytes
        }
        map.putAll(extra)
        return map
    }
}

class MediaPipeObjectDetectorHelper(private val context: Context) {
    private val detectorLock = Any()
    private var objectDetector: ObjectDetector? = null
    private var isInitialized = false
    @Volatile
    private var isDestroyed = false

    fun ensureInitialized() {
        synchronized(detectorLock) {
            if (isDestroyed) {
                throw IllegalStateException("Detector helper has been destroyed")
            }
            if (isInitialized && objectDetector != null) return
            val baseOptions = BaseOptions.builder()
                .setModelAssetPath("efficientdet_lite2.tflite")
                .build()
            val options = ObjectDetector.ObjectDetectorOptions.builder()
                .setBaseOptions(baseOptions)
                .setRunningMode(RunningMode.IMAGE)
                .setMaxResults(8)
                .setScoreThreshold(0.48f)
                .build()
            objectDetector = ObjectDetector.createFromOptions(context, options)
            isInitialized = true
        }
    }

    fun processYuvPlanes(
        yBuf: ByteBuffer,
        uBuf: ByteBuffer,
        vBuf: ByteBuffer,
        width: Int,
        height: Int,
        yRowStride: Int,
        uvRowStride: Int,
        uvPixelStride: Int,
        rotationDegrees: Int,
        includeJpeg: Boolean,
    ): ProcessedFrameResult {
        val startNs = System.nanoTime()
        ensureInitialized()

        val yLimit = yBuf.limit()
        val uLimit = uBuf.limit()
        val vLimit = vBuf.limit()

        // Preserve >=480px detail for EfficientDet-Lite2 (448x448) while downsampling >760p frames.
        val maxDim = maxOf(width, height)
        val step = if (maxDim > 1280) 3 else if (maxDim > 760) 2 else 1
        val outW = (width / step).coerceAtLeast(1)
        val outH = (height / step).coerceAtLeast(1)

        val pixels = IntArray(outW * outH)
        var lumaSum = 0L
        var edgeSum = 0L
        var edgeCount = 0

        for (py in 0 until outH) {
            val sy = py * step
            val yRowOffset = sy * yRowStride
            val uvRowOffset = (sy shr 1) * uvRowStride
            var prevY = 0
            for (px in 0 until outW) {
                val sx = px * step
                val yIdx = yRowOffset + sx
                val yVal = if (yIdx in 0 until yLimit) (yBuf.get(yIdx).toInt() and 0xFF) else 0
                lumaSum += yVal
                if (px > 0) {
                    edgeSum += abs(yVal - prevY)
                    edgeCount++
                }
                prevY = yVal

                val uvColOffset = (sx shr 1) * uvPixelStride
                val uvIdx = uvRowOffset + uvColOffset
                val uVal = if (uvIdx in 0 until uLimit) (uBuf.get(uvIdx).toInt() and 0xFF) - 128 else 0
                val vVal = if (uvIdx in 0 until vLimit) (vBuf.get(uvIdx).toInt() and 0xFF) - 128 else 0

                // Full-range BT.601 YUV -> RGB preserves shadow detail (<16 luma) from CameraX/Camera2.
                val r = clampByte(yVal + ((359 * vVal + 128) shr 8))
                val g = clampByte(yVal - ((88 * uVal + 183 * vVal + 128) shr 8))
                val b = clampByte(yVal + ((454 * uVal + 128) shr 8))
                pixels[py * outW + px] = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
            }
        }

        val totalPixels = (outW * outH).coerceAtLeast(1)
        val avgLuma = lumaSum.toDouble() / totalPixels.toDouble()
        val edgeScore = if (edgeCount > 0) edgeSum.toDouble() / edgeCount.toDouble() else 0.0

        val normRot = ((((rotationDegrees % 360) + 360) % 360 + 45) / 90 * 90) % 360
        val rawBitmap = Bitmap.createBitmap(pixels, outW, outH, Bitmap.Config.ARGB_8888)
        val detList = mutableListOf<MutableMap<String, Any>>()
        var jpegBytes: ByteArray? = null

        try {
            val detResult = synchronized(detectorLock) {
                val detector = objectDetector
                if (!isDestroyed && detector != null && avgLuma >= 18.0) {
                    val mpImage = BitmapImageBuilder(rawBitmap).build()
                    val imageOptions = ImageProcessingOptions.builder()
                        .setRotationDegrees(normRot)
                        .build()
                    detector.detect(mpImage, imageOptions)
                } else {
                    null
                }
            }
            if (detResult != null) {
                val bw = rawBitmap.width.toFloat().coerceAtLeast(1f)
                val bh = rawBitmap.height.toFloat().coerceAtLeast(1f)

                for (detection in detResult.detections()) {
                    val category = detection.categories().firstOrNull() ?: continue
                    val box = detection.boundingBox()
                    val sx1 = (box.left / bw).coerceIn(0f, 1f)
                    val sy1 = (box.top / bh).coerceIn(0f, 1f)
                    val sx2 = (box.right / bw).coerceIn(0f, 1f)
                    val sy2 = (box.bottom / bh).coerceIn(0f, 1f)

                    // MediaPipe returns bounding boxes in unrotated input space; map to upright display space.
                    val (normLeft, normTop, normRight, normBottom) = when (normRot) {
                        90 -> floatArrayOf(1f - sy2, sx1, 1f - sy1, sx2)
                        180 -> floatArrayOf(1f - sx2, 1f - sy2, 1f - sx1, 1f - sy1)
                        270 -> floatArrayOf(sy1, 1f - sx2, sy2, 1f - sx1)
                        else -> floatArrayOf(sx1, sy1, sx2, sy2)
                    }.let { coords ->
                        listOf(
                            coords[0].coerceIn(0f, 1f).toDouble(),
                            coords[1].coerceIn(0f, 1f).toDouble(),
                            coords[2].coerceIn(0f, 1f).toDouble(),
                            coords[3].coerceIn(0f, 1f).toDouble(),
                        )
                    }
                    if (normRight <= normLeft || normBottom <= normTop) continue

                    detList.add(
                        mutableMapOf(
                            "label" to category.categoryName(),
                            "score" to category.score().toDouble(),
                            "left" to normLeft,
                            "top" to normTop,
                            "right" to normRight,
                            "bottom" to normBottom,
                        ),
                    )
                }
            }

            if (includeJpeg) {
                val uprightBitmap = if (normRot != 0) {
                    val matrix = Matrix().apply { postRotate(normRot.toFloat()) }
                    Bitmap.createBitmap(
                        rawBitmap,
                        0,
                        0,
                        rawBitmap.width,
                        rawBitmap.height,
                        matrix,
                        true,
                    )
                } else {
                    rawBitmap
                }
                try {
                    val baos = ByteArrayOutputStream()
                    uprightBitmap.compress(Bitmap.CompressFormat.JPEG, 78, baos)
                    jpegBytes = baos.toByteArray()
                } finally {
                    if (uprightBitmap !== rawBitmap) {
                        uprightBitmap.recycle()
                    }
                }
            }
        } finally {
            rawBitmap.recycle()
        }

        val frameW = if (normRot == 90 || normRot == 270) outH else outW
        val frameH = if (normRot == 90 || normRot == 270) outW else outH

        val inferenceMs = ((System.nanoTime() - startNs) / 1_000_000L).toInt()
        return ProcessedFrameResult(
            avgLuma = avgLuma,
            edgeScore = edgeScore,
            inferenceMs = inferenceMs,
            frameWidth = frameW,
            frameHeight = frameH,
            detections = detList,
            jpegBytes = jpegBytes,
        )
    }

    fun close() {
        synchronized(detectorLock) {
            try {
                objectDetector?.close()
            } catch (_: Exception) {
            }
            objectDetector = null
            isInitialized = false
        }
    }

    fun destroy() {
        isDestroyed = true
        close()
    }

    private fun clampByte(value: Int): Int {
        return if (value < 0) 0 else if (value > 255) 255 else value
    }
}
