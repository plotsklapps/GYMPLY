package dev.plotsklapps.gymply

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
  private var activeVideoEncoder: VideoEncoder? = null

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "dev.plotsklapps.gymply/video_encoder",
    ).setMethodCallHandler { call, result ->
      when (call.method) {
        "start" -> {
          val width = call.argument<Int>("width")
          val height = call.argument<Int>("height")
          val fps = call.argument<Int>("fps")
          val bitrate = call.argument<Int>("bitrate")
          val outputPath = call.argument<String>("outputPath")
          if (width == null || height == null || fps == null || bitrate == null || outputPath == null) {
            result.error("INVALID_ARGS", "Missing encoder arguments", null)
            return@setMethodCallHandler
          }
          activeVideoEncoder?.cancel()
          try {
            val encoder = VideoEncoder(outputPath, width, height, fps, bitrate)
            encoder.start()
            activeVideoEncoder = encoder
            result.success(true)
          } catch (t: Throwable) {
            result.error("ENCODER_START_ERROR", t.message ?: "Failed to start encoder", null)
          }
        }

        "appendFrame" -> {
          val encoder = activeVideoEncoder
          val rgba = call.argument<ByteArray>("rgba")
          if (encoder == null || rgba == null) {
            result.error("INVALID_STATE", "Encoder not started or missing RGBA frame", null)
            return@setMethodCallHandler
          }
          encoder.appendRGBAFrame(rgba) { error ->
            if (error != null) {
              result.error("ENCODER_FRAME_ERROR", error.message ?: "Failed to append frame", null)
            } else {
              result.success(true)
            }
          }
        }

        "finish" -> {
          val encoder = activeVideoEncoder
          if (encoder == null) {
            result.error("INVALID_STATE", "No active encoder", null)
            return@setMethodCallHandler
          }
          activeVideoEncoder = null
          encoder.finish { path, error ->
            if (error != null) {
              result.error("ENCODER_FINISH_ERROR", error.message ?: "Failed to finalize video", null)
            } else {
              result.success(path)
            }
          }
        }

        "cancel" -> {
          activeVideoEncoder?.cancel()
          activeVideoEncoder = null
          result.success(true)
        }

        else -> result.notImplemented()
      }
    }
  }

  override fun onDestroy() {
    activeVideoEncoder?.cancel()
    activeVideoEncoder = null
    super.onDestroy()
  }
}
