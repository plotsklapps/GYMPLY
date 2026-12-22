import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/models/wrapped_model.dart';
import 'package:gymply/services/image_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:gymply/services/videoencoder_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/wrappedreel_view.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Full-screen preview & native MP4 exporter for GYMPLY Wrapped stories
/// (Weekly, Monthly, and Yearly summaries).
class WrappedModal extends StatefulWidget {
  /// Creates a [WrappedModal] for the given [stats].
  const WrappedModal({required this.stats, super.key});

  /// Aggregated period stats to animate and export.
  final WrappedStats stats;

  /// Opens [WrappedModal] as a full-screen dialog route inside the active
  /// navigator (preserving the persistent right sidebar on passport foldables).
  static Future<void> show(BuildContext context, WrappedStats stats) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (BuildContext context) => WrappedModal(stats: stats),
      ),
    );
  }

  /// Full-width `CREATE WRAPPED` button shared by Weekly, Monthly, and Yearly
  /// summary modals so button styling and stats construction stay DRY.
  static Widget launchButton({
    required BuildContext context,
    required WrappedPeriod period,
    required String periodTitle,
    required String periodSubtitle,
    required List<Workout> workouts,
    required String weightUnit,
  }) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () async {
          final String? imageBaseDir = await imageService
              .getImageDirectoryPath();
          if (!context.mounted) return;
          final WrappedStats stats = WrappedStats.fromWorkouts(
            period: period,
            periodTitle: periodTitle,
            periodSubtitle: periodSubtitle,
            workouts: workouts,
            weightUnit: weightUnit,
            imageBaseDir: imageBaseDir,
          );
          await show(context, stats);
        },
        icon: const Icon(IconUtils.video),
        label: const Text('CREATE WRAPPED'),
      ),
    );
  }

  /// Key attached to the primary share/export button for widget tests.
  static const Key shareVideoButtonKey = ValueKey<String>(
    'wrappedShareVideoButton',
  );

  @override
  State<WrappedModal> createState() => _WrappedModalState();
}

class _WrappedModalState extends State<WrappedModal>
    with SingleTickerProviderStateMixin {
  static const int _exportWidth = 720;
  static const int _exportHeight = 1280;
  static const int _exportFps = 30;
  // 1.2 Mbps H.264 keeps a 24s mobile 720x1280 clip crisp at ~2–3 MB.
  static const int _exportBitrate = 1200000;

  final GlobalKey _boundaryKey = GlobalKey();
  final Logger _logger = Logger();

  late final AnimationController _controller;

  bool _isExporting = false;
  bool _cancelRequested = false;
  bool _isPaused = false;
  double _exportProgress = 0;
  double? _manualProgress;
  String? _cachedMp4Path;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: (widget.stats.durationSeconds * 1000).round(),
      ),
    );
    unawaited(_precacheAndPlay());
  }

  Future<void> _precacheAndPlay() async {
    if (!kIsWeb && widget.stats.photoPaths.isNotEmpty) {
      for (final String path in widget.stats.photoPaths) {
        if (!mounted) return;
        try {
          await precacheImage(FileImage(File(path)), context);
        } on Object catch (_) {
          // Ignore individual unreadable images so the reel still plays.
        }
      }
    }
    if (mounted && !_isExporting && !_isPaused) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _cancelRequested = true;
    if (_isExporting) {
      unawaited(videoEncoderService.cancel());
    }
    _controller.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    if (_isExporting) return;
    setState(() {
      _isPaused = !_isPaused;
    });
    if (_isPaused) {
      _controller.stop();
    } else {
      _controller.repeat();
    }
  }

  void _restartPreview() {
    if (_isExporting) return;
    setState(() {
      _isPaused = false;
    });
    _controller
      ..value = 0
      ..repeat();
  }

  Future<void> _shareFile(XFile file) {
    return SharePlus.instance.share(
      ShareParams(
        files: <XFile>[file],
        text: '${widget.stats.periodTitle} • GYMPLY.',
      ),
    );
  }

  Future<void> _shareWrapped() async {
    if (_isExporting) return;

    // On Web PWA (where AVAssetWriter/MediaCodec do not exist), share a crisp
    // 9:16 PNG snapshot of the current highlight frame instead.
    if (!videoEncoderService.isNativeSupported) {
      await _shareStaticCardFallback();
      return;
    }

    // Reuse already-encoded MP4 if the user taps Share a second time.
    if (_cachedMp4Path != null && File(_cachedMp4Path!).existsSync()) {
      await _shareFile(XFile(_cachedMp4Path!));
      return;
    }

    final RenderRepaintBoundary? boundary =
        _boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return;

    _controller.stop();
    setState(() {
      _isExporting = true;
      _cancelRequested = false;
      _exportProgress = 0;
      _manualProgress = 0;
    });

    try {
      final Directory tempDir = await getTemporaryDirectory();
      final String sanitizedTitle = widget.stats.periodTitle
          .toLowerCase()
          .replaceAll(RegExp('[^a-z0-9]+'), '_');
      final String outputPath =
          '${tempDir.path}/gymply_${sanitizedTitle}_'
          '${DateTime.now().millisecondsSinceEpoch}.mp4';

      final int totalFrames =
          (widget.stats.durationSeconds * _exportFps).round();

      await videoEncoderService.start(
        width: _exportWidth,
        height: _exportHeight,
        fps: _exportFps,
        bitrate: _exportBitrate,
        outputPath: outputPath,
      );

      for (int frame = 0; frame < totalFrames; frame++) {
        if (!mounted || _cancelRequested) {
          await videoEncoderService.cancel();
          return;
        }

        final double normalized =
            totalFrames > 1 ? frame / (totalFrames - 1) : 0.0;
        setState(() {
          _manualProgress = normalized;
          _exportProgress = (frame + 1) / totalFrames;
        });

        // Wait for Flutter to finish painting this exact timeline frame.
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || _cancelRequested) {
          await videoEncoderService.cancel();
          return;
        }

        final ui.Image image = await boundary.toImage(pixelRatio: 2);
        final ByteData? byteData = await image.toByteData();
        image.dispose();

        if (byteData == null) {
          throw StateError('Failed to extract RGBA pixels from frame $frame');
        }
        await videoEncoderService.appendFrame(byteData.buffer.asUint8List());
      }

      final String? finishedPath = await videoEncoderService.finish();
      if (!mounted || _cancelRequested) return;

      if (finishedPath == null || !File(finishedPath).existsSync()) {
        throw StateError('Video encoder did not produce an MP4 file');
      }

      _cachedMp4Path = finishedPath;
      _logger.i(
        'WrappedModal: Exported MP4 (${File(finishedPath).lengthSync()} bytes)',
      );

      await _shareFile(XFile(finishedPath));
    } on Object catch (e, stackTrace) {
      _logger.e(
        'WrappedModal: Failed to export Wrapped MP4',
        error: e,
        stackTrace: stackTrace,
      );
      await videoEncoderService.cancel();
      ToastService.showError(
        title: 'Export Failed',
        subtitle: 'Could not create Wrapped video. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
          _cancelRequested = false;
          _manualProgress = null;
        });
        if (!_isPaused) {
          _controller.repeat();
        }
      }
    }
  }

  Future<void> _shareStaticCardFallback() async {
    final RenderRepaintBoundary? boundary =
        _boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return;

    try {
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      image.dispose();
      if (byteData == null) return;

      final Uint8List pngBytes = byteData.buffer.asUint8List();
      await _shareFile(
        XFile.fromData(
          pngBytes,
          mimeType: 'image/png',
          name: 'gymply_wrapped.png',
        ),
      );
    } on Object catch (e, stackTrace) {
      _logger.e(
        'WrappedModal: Failed to share fallback card',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Share Failed',
        subtitle: 'Could not share your Wrapped card.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color accent = theme.colorScheme.secondary;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // Stories-style segmented progress bar + close button (never
            // captured inside the exported MP4).
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (BuildContext context, Widget? child) {
                        final double current =
                            _manualProgress ?? _controller.value;
                        return _buildStoryProgressBars(
                          progress: current,
                          accent: accent,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () {
                      if (_isExporting) {
                        setState(() {
                          _cancelRequested = true;
                        });
                      } else {
                        Navigator.pop(context);
                      }
                    },
                    icon: const Icon(IconUtils.close, color: Colors.white),
                  ),
                ],
              ),
            ),

            // Centered 9:16 Wrapped preview canvas.
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: GestureDetector(
                    onTap: _togglePlayPause,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: FittedBox(
                        child: RepaintBoundary(
                          key: _boundaryKey,
                          child: AnimatedBuilder(
                            animation: _controller,
                            builder: (BuildContext context, Widget? child) {
                              return WrappedReelView(
                                stats: widget.stats,
                                progress: _manualProgress ?? _controller.value,
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Bottom action bar: Export progress or Share Video button.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: _isExporting
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(
                              'Creating MP4 • '
                              '${(_exportProgress * 100).round()}%',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _cancelRequested = true;
                                });
                              },
                              child: const Text('CANCEL'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: _exportProgress,
                          color: accent,
                          backgroundColor: Colors.white24,
                        ),
                      ],
                    )
                  : Row(
                      children: <Widget>[
                        IconButton.filledTonal(
                          tooltip: 'Replay',
                          onPressed: _restartPreview,
                          icon: const Icon(IconUtils.replay),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            key: WrappedModal.shareVideoButtonKey,
                            onPressed: _shareWrapped,
                            icon: const Icon(IconUtils.share),
                            label: Text(
                              videoEncoderService.isNativeSupported
                                  ? 'SHARE VIDEO (MP4)'
                                  : 'SHARE WRAPPED CARD',
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Renders 6 subtle story progress bars synced to the exact Intro, 4 slide,
  /// and Outro segment boundaries of [WrappedStats.segmentBoundaries].
  Widget _buildStoryProgressBars({
    required double progress,
    required Color accent,
  }) {
    final List<double> bounds = widget.stats.segmentBoundaries;
    final int segments = bounds.length - 1;
    return Row(
      children: List<Widget>.generate(segments, (int index) {
        final double segStart = bounds[index];
        final double segEnd = bounds[index + 1];
        final double fill = ((progress - segStart) / (segEnd - segStart))
            .clamp(0.0, 1.0);
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: index < segments - 1 ? 4 : 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: fill,
                minHeight: 3,
                color: accent,
                backgroundColor: Colors.white24,
              ),
            ),
          ),
        );
      }),
    );
  }
}
