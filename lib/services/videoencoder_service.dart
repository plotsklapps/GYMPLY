import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Thin Dart bridge to GYMPLY's native hardware H.264 MP4 encoders:
///
/// - iOS: `AVAssetWriter` (`ios/Runner/AppDelegate.swift`)
/// - Android: `MediaCodec` + `MediaMuxer` (`VideoEncoder.kt`)
///
/// Zero third-party video binaries are bundled, keeping APK/IPA sizes minimal
/// while exporting crisp 720×1280 @ 30 fps MP4 clips directly on-device.
class VideoEncoderService {
  static const MethodChannel _channel = MethodChannel(
    'dev.plotsklapps.gymply/video_encoder',
  );

  /// Returns `true` when the native hardware MP4 encoder is available on the
  /// current platform (iOS or Android).
  bool get isNativeSupported =>
      !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  /// Initializes a new native MP4 encoding session writing to [outputPath].
  Future<void> start({
    required int width,
    required int height,
    required int fps,
    required int bitrate,
    required String outputPath,
  }) async {
    await _channel.invokeMethod<bool>('start', <String, Object>{
      'width': width,
      'height': height,
      'fps': fps,
      'bitrate': bitrate,
      'outputPath': outputPath,
    });
  }

  /// Appends a single uncompressed RGBA frame buffer (`width * height * 4`
  /// bytes) to the active encoding session.
  Future<void> appendFrame(Uint8List rgba) async {
    await _channel.invokeMethod<bool>('appendFrame', <String, Object>{
      'rgba': rgba,
    });
  }

  /// Finalizes and flushes the MP4 file, returning its absolute file path.
  Future<String?> finish() {
    return _channel.invokeMethod<String>('finish');
  }

  /// Aborts any in-progress encoding session and deletes partial output.
  Future<void> cancel() async {
    await _channel.invokeMethod<bool>('cancel');
  }
}

/// Global singleton instance of [VideoEncoderService].
final VideoEncoderService videoEncoderService = VideoEncoderService();
