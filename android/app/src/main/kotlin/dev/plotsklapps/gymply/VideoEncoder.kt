package dev.plotsklapps.gymply

import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Handler
import android.os.Looper
import java.io.File
import java.util.concurrent.Executors

/**
 * Hardware-accelerated H.264 MP4 encoder backed by Android's [MediaCodec] and
 * [MediaMuxer]. Converts streamed RGBA frames into the codec's native flexible
 * YUV420 planes using [MediaCodec.getInputImage] so both planar (I420) and
 * semi-planar (NV12/NV21) OEM encoders work reliably with exact 30 fps timing.
 */
class VideoEncoder(
  private val outputPath: String,
  private val width: Int,
  private val height: Int,
  private val fps: Int,
  private val bitrate: Int,
) {
  private val executor = Executors.newSingleThreadExecutor()
  private val mainHandler = Handler(Looper.getMainLooper())
  private val bufferInfo = MediaCodec.BufferInfo()

  private var codec: MediaCodec? = null
  private var muxer: MediaMuxer? = null
  private var trackIndex = -1
  private var muxerStarted = false
  private var frameIndex = 0L

  @Volatile
  private var isCancelled = false

  fun start() {
    val outFile = File(outputPath)
    if (outFile.exists()) {
      outFile.delete()
    }

    val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
      setInteger(
        MediaFormat.KEY_COLOR_FORMAT,
        MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible,
      )
      setInteger(MediaFormat.KEY_BIT_RATE, bitrate)
      setInteger(MediaFormat.KEY_FRAME_RATE, fps)
      setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
    }

    val encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
    encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
    encoder.start()

    codec = encoder
    muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
  }

  fun appendRGBAFrame(rgba: ByteArray, callback: (Throwable?) -> Unit) {
    executor.execute {
      if (isCancelled) {
        mainHandler.post { callback(null) }
        return@execute
      }
      try {
        val encoder = codec ?: throw IllegalStateException("VideoEncoder not started")
        val expectedBytes = width * height * 4
        if (rgba.size < expectedBytes) {
          throw IllegalArgumentException("RGBA buffer size mismatch")
        }

        // Wait for an available input buffer.
        var inputIndex = -1
        var attempts = 0
        while (inputIndex < 0 && !isCancelled && attempts < 200) {
          inputIndex = encoder.dequeueInputBuffer(10_000L)
          if (inputIndex < 0) {
            drainEncoder(endOfStream = false)
            attempts++
          }
        }
        if (isCancelled) {
          mainHandler.post { callback(null) }
          return@execute
        }
        if (inputIndex < 0) {
          throw IllegalStateException("Timed out waiting for MediaCodec input buffer")
        }

        val inputImage = encoder.getInputImage(inputIndex)
          ?: throw IllegalStateException("MediaCodec did not provide a flexible YUV input image")
        fillYuvImageFromRgba(inputImage, rgba, width, height)
        inputImage.close()

        val ptsUs = frameIndex * 1_000_000L / fps
        val bufferSize = encoder.getInputBuffer(inputIndex)?.capacity() ?: (width * height * 3 / 2)
        encoder.queueInputBuffer(inputIndex, 0, bufferSize, ptsUs, 0)
        frameIndex++

        drainEncoder(endOfStream = false)
        mainHandler.post { callback(null) }
      } catch (t: Throwable) {
        mainHandler.post { callback(t) }
      }
    }
  }

  fun finish(callback: (String?, Throwable?) -> Unit) {
    executor.execute {
      if (isCancelled) {
        releaseResources(deleteFile = true)
        mainHandler.post { callback(null, null) }
        return@execute
      }
      try {
        val encoder = codec ?: throw IllegalStateException("VideoEncoder not started")
        var inputIndex = -1
        var attempts = 0
        while (inputIndex < 0 && attempts < 200) {
          inputIndex = encoder.dequeueInputBuffer(10_000L)
          if (inputIndex < 0) {
            drainEncoder(endOfStream = false)
            attempts++
          }
        }
        if (inputIndex >= 0) {
          val ptsUs = frameIndex * 1_000_000L / fps
          encoder.queueInputBuffer(
            inputIndex,
            0,
            0,
            ptsUs,
            MediaCodec.BUFFER_FLAG_END_OF_STREAM,
          )
        }

        drainEncoder(endOfStream = true)
        releaseResources(deleteFile = false)
        mainHandler.post { callback(outputPath, null) }
      } catch (t: Throwable) {
        releaseResources(deleteFile = true)
        mainHandler.post { callback(null, t) }
      }
    }
  }

  fun cancel() {
    isCancelled = true
    executor.execute {
      releaseResources(deleteFile = true)
    }
  }

  private fun drainEncoder(endOfStream: Boolean) {
    val encoder = codec ?: return
    val mediaMuxer = muxer ?: return
    val timeoutUs = if (endOfStream) 10_000L else 0L

    while (true) {
      val outputIndex = encoder.dequeueOutputBuffer(bufferInfo, timeoutUs)
      when {
        outputIndex == MediaCodec.INFO_TRY_AGAIN_LATER -> {
          if (!endOfStream) break
        }
        outputIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
          if (!muxerStarted) {
            trackIndex = mediaMuxer.addTrack(encoder.outputFormat)
            mediaMuxer.start()
            muxerStarted = true
          }
        }
        outputIndex >= 0 -> {
          val encodedData = encoder.getOutputBuffer(outputIndex)
          if (encodedData != null) {
            if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
              bufferInfo.size = 0
            }
            if (bufferInfo.size > 0 && muxerStarted) {
              encodedData.position(bufferInfo.offset)
              encodedData.limit(bufferInfo.offset + bufferInfo.size)
              mediaMuxer.writeSampleData(trackIndex, encodedData, bufferInfo)
            }
          }
          encoder.releaseOutputBuffer(outputIndex, false)
          if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
            break
          }
        }
      }
    }
  }

  private fun releaseResources(deleteFile: Boolean) {
    try {
      codec?.stop()
    } catch (_: Throwable) {
    }
    try {
      codec?.release()
    } catch (_: Throwable) {
    }
    codec = null

    try {
      if (muxerStarted) {
        muxer?.stop()
      }
    } catch (_: Throwable) {
    }
    try {
      muxer?.release()
    } catch (_: Throwable) {
    }
    muxer = null
    muxerStarted = false
    trackIndex = -1

    if (deleteFile) {
      File(outputPath).delete()
    }
    executor.shutdown()
  }

  /**
   * Converts BT.601 RGBA pixels into the codec's flexible YUV_420_888 planes
   * respecting each plane's exact rowStride and pixelStride.
   */
  private fun fillYuvImageFromRgba(
    image: Image,
    rgba: ByteArray,
    width: Int,
    height: Int,
  ) {
    val yPlane = image.planes[0]
    val uPlane = image.planes[1]
    val vPlane = image.planes[2]

    val yBuf = yPlane.buffer
    val uBuf = uPlane.buffer
    val vBuf = vPlane.buffer

    val yRowStride = yPlane.rowStride
    val yPixelStride = yPlane.pixelStride
    val uRowStride = uPlane.rowStride
    val uPixelStride = uPlane.pixelStride
    val vRowStride = vPlane.rowStride
    val vPixelStride = vPlane.pixelStride

    for (y in 0 until height) {
      val rgbaRowOffset = y * width * 4
      val yRowOffset = y * yRowStride
      val uvRow = y shr 1
      val uRowOffset = uvRow * uRowStride
      val vRowOffset = uvRow * vRowStride

      for (x in 0 until width) {
        val rgbaIdx = rgbaRowOffset + (x shl 2)
        val r = rgba[rgbaIdx].toInt() and 0xFF
        val g = rgba[rgbaIdx + 1].toInt() and 0xFF
        val b = rgba[rgbaIdx + 2].toInt() and 0xFF

        val yVal = ((66 * r + 129 * g + 25 * b + 128) shr 8) + 16
        yBuf.put(yRowOffset + x * yPixelStride, yVal.coerceIn(0, 255).toByte())

        if ((y and 1) == 0 && (x and 1) == 0) {
          val uvCol = x shr 1
          val uVal = ((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128
          val vVal = ((112 * r - 94 * g - 18 * b + 128) shr 8) + 128
          uBuf.put(uRowOffset + uvCol * uPixelStride, uVal.coerceIn(0, 255).toByte())
          vBuf.put(vRowOffset + uvCol * vPixelStride, vVal.coerceIn(0, 255).toByte())
        }
      }
    }
  }
}
