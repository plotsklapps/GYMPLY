import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_body_atlas/flutter_body_atlas.dart' as atlas;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:gymply/models/wrapped_model.dart';
import 'package:gymply/services/atlas_service.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Deterministic `9:16` (`360×640` logical -> `720×1280` at `pixelRatio: 2.0`)
/// renderer for GYMPLY Wrapped videos.
///
/// Driven purely by [progress] (`0.0 .. 1.0`) so live preview playback and
/// frame-by-frame native MP4 export produce pixel-identical, stutter-free
/// 30 fps output.
class WrappedReelView extends StatelessWidget {
  /// Creates a [WrappedReelView] rendered at the exact normalized [progress].
  const WrappedReelView({
    required this.stats,
    required this.progress,
    super.key,
  });

  /// Logical canvas width (exported at 2x = 720px).
  static const double logicalWidth = 360;

  /// Logical canvas height (exported at 2x = 1280px).
  static const double logicalHeight = 640;

  static final NumberFormat _decimalFmt = NumberFormat.decimalPattern();

  static int _rankAlpha(int rank) => rank == 0 ? 255 : (rank == 1 ? 185 : 125);

  /// Aggregated statistics for the weekly, monthly, or yearly summary.
  final WrappedStats stats;

  /// Normalized timeline progress in `[0.0, 1.0]`.
  final double progress;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double p = progress.clamp(0.0, 1.0);
    final List<double> b = stats.segmentBoundaries;

    final Widget activeSlide;
    if (p < b[1]) {
      activeSlide = _buildBrandSplash(
        theme: theme,
        localT: ((p - b[0]) / (b[1] - b[0])).clamp(0.0, 1.0),
        subtitle: stats.periodTitle,
        isOutro: false,
      );
    } else if (p < b[2]) {
      activeSlide = _buildConsistencySlide(
        theme: theme,
        localT: ((p - b[1]) / (b[2] - b[1])).clamp(0.0, 1.0),
      );
    } else if (p < b[3]) {
      activeSlide = _buildVolumeSlide(
        theme: theme,
        localT: ((p - b[2]) / (b[3] - b[2])).clamp(0.0, 1.0),
      );
    } else if (p < b[4]) {
      activeSlide = _buildMuscleSlide(
        theme: theme,
        localT: ((p - b[3]) / (b[4] - b[3])).clamp(0.0, 1.0),
      );
    } else if (p < b[5]) {
      activeSlide = _buildFavoritesSlide(
        theme: theme,
        localT: ((p - b[4]) / (b[5] - b[4])).clamp(0.0, 1.0),
      );
    } else {
      activeSlide = _buildBrandSplash(
        theme: theme,
        localT: ((p - b[5]) / (b[6] - b[5])).clamp(0.0, 1.0),
        subtitle: 'Lift. Log. Load.',
        isOutro: true,
      );
    }

    return SizedBox(
      width: logicalWidth,
      height: logicalHeight,
      child: ClipRect(child: activeSlide),
    );
  }

  /// Helper computing a smooth `[0.0, 1.0]` interval curve inside a slide.
  double _segment(
    double t,
    double start,
    double end, {
    Curve curve = Curves.easeOutCubic,
  }) {
    if (t <= start) return 0;
    if (t >= end) return 1;
    return curve.transform((t - start) / (end - start));
  }

  /// Smooth, snappy fade envelope (~0.3s in & out on a ~5.5s slide) leaving
  /// generous crisp reading time in the middle.
  double _slideOpacity(double localT) {
    final double fadeIn = _segment(localT, 0, 0.05, curve: Curves.easeOut);
    final double fadeOut = 1 - _segment(localT, 0.94, 1, curve: Curves.easeIn);
    return (fadeIn * fadeOut).clamp(0.0, 1.0);
  }

  /// Pure black 2.0s Intro / Outro splash featuring the theme-tinted GYMPLY
  /// SVG logo with a sweeping diagonal shimmer.
  Widget _buildBrandSplash({
    required ThemeData theme,
    required double localT,
    required String subtitle,
    required bool isOutro,
  }) {
    final Color accent = theme.colorScheme.secondary;
    final double fadeIn = _segment(localT, 0, 0.28, curve: Curves.easeOut);
    final double fadeOut = 1 - _segment(localT, 0.78, 1, curve: Curves.easeIn);
    final double opacity = (fadeIn * fadeOut).clamp(0.0, 1.0);
    final double scale = 0.90 + (0.10 * _segment(localT, 0, 0.55));
    // Diagonal shimmer sweep from -1.2 to +2.2 across the logo.
    final double shimmerPos = -1.2 + (3.4 * _segment(localT, 0.15, 0.85));

    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Opacity(
          opacity: opacity,
          child: Transform.scale(
            scale: scale,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ShaderMask(
                  blendMode: BlendMode.srcATop,
                  shaderCallback: (Rect bounds) {
                    return LinearGradient(
                      begin: Alignment(shimmerPos - 0.6, -1),
                      end: Alignment(shimmerPos + 0.6, 1),
                      colors: <Color>[
                        Colors.white.withAlpha(0),
                        Colors.white.withAlpha(190),
                        Colors.white.withAlpha(0),
                      ],
                      stops: const <double>[0, 0.5, 1],
                    ).createShader(bounds);
                  },
                  child: SvgPicture.asset(
                    'assets/icons/gymplyIcon.svg',
                    width: 112,
                    height: 112,
                    colorFilter: ColorFilter.mode(accent, BlendMode.srcIn),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'GYMPLY.',
                  style: theme.textTheme.displaySmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle.toUpperCase(),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
                if (isOutro) ...<Widget>[
                  const SizedBox(height: 14),
                  Text(
                    'gymply.org',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white54,
                      letterSpacing: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Shared themed canvas shell for content slides 1–4.
  Widget _buildSlideShell({
    required ThemeData theme,
    required double localT,
    required Widget child,
  }) {
    final Color surface = theme.colorScheme.surface;
    final Color accent = theme.colorScheme.secondary;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color.alphaBlend(accent.withAlpha(28), surface),
            surface,
            Color.alphaBlend(accent.withAlpha(16), Colors.black),
          ],
        ),
      ),
      child: Opacity(
        opacity: _slideOpacity(localT),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 34, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Top period pill + tiny GYMPLY brand mark.
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withAlpha(32),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: accent.withAlpha(120)),
                    ),
                    child: Text(
                      stats.periodTitle,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  SvgPicture.asset(
                    'assets/icons/gymplyIcon.svg',
                    width: 24,
                    height: 24,
                    colorFilter: ColorFilter.mode(accent, BlendMode.srcIn),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }

  /// Slide 1: Consistency ("You showed up."), falling workout photo stack,
  /// Time/Sets/Reps tiles, and busiest-period callout.
  Widget _buildConsistencySlide({
    required ThemeData theme,
    required double localT,
  }) {
    final Color accent = theme.colorScheme.secondary;
    final double countT = _segment(localT, 0.03, 0.24);
    final int animatedDays = (stats.uniqueDaysTrained * countT).round();
    final double tilesT = _segment(localT, 0.14, 0.34);
    final double highlightT = _segment(localT, 0.28, 0.46);
    final bool hasPhotos = stats.photoPaths.isNotEmpty;
    final String dayWord = stats.uniqueDaysTrained == 1 ? 'DAY' : 'DAYS';
    final String sessionWord = stats.totalWorkouts == 1
        ? 'SESSION'
        : 'SESSIONS';

    return _buildSlideShell(
      theme: theme,
      localT: localT,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'You showed up.',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                Text(
                  '$animatedDays',
                  style: theme.textTheme.displayLarge?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.bold,
                    height: 0.95,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$dayWord TRAINED',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: hasPhotos
                ? _buildFallingPhotoStack(theme: theme, localT: localT)
                : Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 20,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHigh.withAlpha(
                          210,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: accent.withAlpha(80)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(IconUtils.dumbbell, size: 42, color: accent),
                          const SizedBox(height: 8),
                          Text(
                            '${stats.totalWorkouts} $sessionWord LOGGED',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            stats.periodSubtitle,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          Opacity(
            opacity: tilesT,
            child: Transform.translate(
              offset: Offset(0, 14 * (1 - tilesT)),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _buildStatCard(
                      theme: theme,
                      label: 'TIME',
                      value: stats.totalDurationSecs.formatHHMM(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatCard(
                      theme: theme,
                      label: 'SETS',
                      value: _decimalFmt.format(stats.totalSets),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatCard(
                      theme: theme,
                      label: 'REPS',
                      value: _decimalFmt.format(stats.totalReps),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (stats.busiestHighlight.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Opacity(
              opacity: highlightT,
              child: Text(
                stats.busiestHighlight,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Renders workout photos falling onto one another in sequence, paced
  /// automatically by the photo count (gentle for weekly, faster for monthly
  /// and yearly montages).
  Widget _buildFallingPhotoStack({
    required ThemeData theme,
    required double localT,
  }) {
    final List<String> photos = stats.photoPaths;
    final int count = photos.length;
    final Color accent = theme.colorScheme.secondary;
    const List<double> tiltAngles = <double>[
      -0.08,
      0.06,
      -0.05,
      0.07,
      -0.04,
      0.05,
      -0.07,
      0.03,
    ];

    // Spread photo drops cleanly across 0.06..0.76 of the ~6s slide so each
    // photo lands clearly and settles with comfortable viewing time afterward.
    final double step = count > 1 ? 0.64 / (count - 1) : 0;
    final double dropDuration = count <= 4 ? 0.14 : (count <= 10 ? 0.10 : 0.07);

    return Center(
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: List<Widget>.generate(count, (int i) {
          final double start = 0.08 + (i * step);
          final double dropT = _segment(localT, start, start + dropDuration);
          if (dropT <= 0) return const SizedBox.shrink();

          final double targetAngle = tiltAngles[i % tiltAngles.length];
          final double dxOffset = ((i % 3) - 1) * 7.0;
          final double dyOffset = ((i % 2) == 0 ? -3.0 : 3.0);

          return Opacity(
            opacity: (dropT * 1.4).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(dxOffset, dyOffset - (68 * (1 - dropT))),
              child: Transform.rotate(
                angle: targetAngle * dropT,
                child: Transform.scale(
                  scale: 1.18 - (0.18 * dropT),
                  child: Container(
                    width: 196,
                    height: 196,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: accent.withAlpha(180),
                        width: 2,
                      ),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withAlpha(120),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: kIsWeb
                        ? Image.network(
                            photos[i],
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          )
                        : Image.file(
                            File(photos[i]),
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder:
                                (
                                  BuildContext context,
                                  Object error,
                                  StackTrace? stackTrace,
                                ) {
                                  return ColoredBox(
                                    color:
                                        theme.colorScheme.surfaceContainerHigh,
                                    child: Icon(IconUtils.image, color: accent),
                                  );
                                },
                          ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  /// Slide 2: Total volume lifted, biggest session callout, and cardio/stretch
  /// breakdown.
  Widget _buildVolumeSlide({required ThemeData theme, required double localT}) {
    final Color accent = theme.colorScheme.secondary;
    final double numT = _segment(localT, 0.04, 0.30);
    final double peakT = _segment(localT, 0.20, 0.40);
    final double extraT = _segment(localT, 0.35, 0.52);

    final bool hasVolume = stats.totalVolume > 0;
    final int animatedVol = (stats.totalVolume * numT).round();
    final String formattedVol = _decimalFmt.format(animatedVol);
    final bool hasCardio =
        stats.totalCardioTime > Duration.zero || stats.totalCardioKm > 0;
    final bool hasStretch = stats.totalStretchTime > Duration.zero;

    return _buildSlideShell(
      theme: theme,
      localT: localT,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(
            hasVolume ? 'Total weight moved.' : 'Time in motion.',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          if (hasVolume) ...<Widget>[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '$formattedVol ${stats.weightUnit}',
                style: theme.textTheme.displayLarge?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.bold,
                  fontSize: 64,
                  height: 0.95,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Across ${_decimalFmt.format(stats.totalSets)} '
              'sets and ${_decimalFmt.format(stats.totalReps)} reps.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ] else ...<Widget>[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                stats.totalDurationSecs.formatHHMM(),
                style: theme.textTheme.displayLarge?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.bold,
                  fontSize: 64,
                  height: 0.95,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${stats.totalWorkouts} sessions of focused conditioning & '
              'mobility.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 28),
          Opacity(
            opacity: peakT,
            child: Transform.translate(
              offset: Offset(0, 18 * (1 - peakT)),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHigh.withAlpha(220),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accent.withAlpha(110)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(IconUtils.fire, size: 18, color: accent),
                        const SizedBox(width: 6),
                        Text(
                          'BIGGEST SESSION',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      stats.peakSessionTitle,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (stats.peakSessionDetail.isNotEmpty)
                      Text(
                        stats.peakSessionDetail,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (hasCardio || hasStretch) ...<Widget>[
            const SizedBox(height: 16),
            Opacity(
              opacity: extraT,
              child: Row(
                children: <Widget>[
                  if (hasCardio)
                    Expanded(
                      child: _buildStatCard(
                        theme: theme,
                        label: 'CARDIO',
                        value: stats.totalCardioKm > 0
                            ? '${stats.totalCardioKm.toStringAsFixed(1)} km'
                            : stats.totalCardioTime.format(),
                      ),
                    ),
                  if (hasCardio && hasStretch) const SizedBox(width: 8),
                  if (hasStretch)
                    Expanded(
                      child: _buildStatCard(
                        theme: theme,
                        label: 'STRETCHING',
                        value: stats.totalStretchTime.format(),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Slide 3: Muscle Focus — headline ("You loved training X... and barely
  /// touched Y"), full front+back BodyAtlas shaded by training intensity, and
  /// ranked Top 3 muscle bars (#1, #2, #3).
  Widget _buildMuscleSlide({required ThemeData theme, required double localT}) {
    final Color accent = theme.colorScheme.secondary;
    final double atlasT = _segment(localT, 0.05, 0.26);
    final double barsT = _segment(localT, 0.18, 0.48);
    final Map<atlas.MuscleInfo, Color> atlasColors = atlasService
        .getAtlasColors(stats.allWorkedMuscles, theme.colorScheme);

    final String topName = stats.topMuscleName ?? 'Full Body';
    final String? leastName = stats.leastMuscleName;
    final String leastLine = leastName == null
        ? 'Balanced across every muscle group.'
        : stats.leastWasSkipped
        ? '...and you forgot about $leastName.'
        : '...and barely touched $leastName.';

    return _buildSlideShell(
      theme: theme,
      localT: localT,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          RichText(
            text: TextSpan(
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              children: <InlineSpan>[
                const TextSpan(text: 'You loved training '),
                TextSpan(
                  text: topName,
                  style: TextStyle(color: accent),
                ),
                const TextSpan(text: '.'),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            leastLine,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          // Front & Back BodyAtlas shaded across multiple intensity tints.
          Expanded(
            child: Opacity(
              opacity: atlasT,
              child: Transform.scale(
                scale: 0.94 + (0.06 * atlasT),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: atlas.BodyAtlasView<atlas.MuscleInfo>(
                        view: atlas.AtlasAsset.musclesFront,
                        resolver: const atlas.MuscleResolver(),
                        colorMapping: atlasColors,
                      ),
                    ),
                    Expanded(
                      child: atlas.BodyAtlasView<atlas.MuscleInfo>(
                        view: atlas.AtlasAsset.musclesBack,
                        resolver: const atlas.MuscleResolver(),
                        colorMapping: atlasColors,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (stats.top3Muscles.isNotEmpty) ...<Widget>[
            Text(
              'TOP MUSCLE GROUPS',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            ...List<Widget>.generate(stats.top3Muscles.length, (int i) {
              final WrappedMuscleRank rank = stats.top3Muscles[i];
              // Distinct intensity shades for #1, #2, #3.
              final int barAlpha = _rankAlpha(i);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 22,
                      child: Text(
                        '#${i + 1}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: accent.withAlpha(barAlpha),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 82,
                      child: Text(
                        rank.muscle.name.capitalizeFirst(),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: i == 0
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          height: 10,
                          color: theme.colorScheme.surfaceContainerHighest,
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: (rank.share * barsT).clamp(0.0, 1.0),
                            child: Container(color: accent.withAlpha(barAlpha)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  /// Slide 4: Top 3 exercises, favorite equipment, and new PRs highlight.
  Widget _buildFavoritesSlide({
    required ThemeData theme,
    required double localT,
  }) {
    final Color accent = theme.colorScheme.secondary;
    final double prT = _segment(localT, 0.28, 0.50);

    return _buildSlideShell(
      theme: theme,
      localT: localT,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(
            'Your go-to exercises.',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          ...List<Widget>.generate(stats.topExercises.length, (int i) {
            final WrappedExerciseRank ex = stats.topExercises[i];
            final double rowT = _segment(
              localT,
              0.08 + i * 0.10,
              0.36 + i * 0.10,
            );
            return Opacity(
              opacity: rowT,
              child: Transform.translate(
                offset: Offset(24 * (1 - rowT), 0),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHigh.withAlpha(
                      220,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: i == 0
                        ? Border.all(color: accent.withAlpha(150))
                        : null,
                  ),
                  child: Row(
                    children: <Widget>[
                      Text(
                        '#${i + 1}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          ex.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${ex.sets} sets',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          if (stats.top3Equipment.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Opacity(
              opacity: _segment(localT, 0.24, 0.45),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'FAVORITE GEAR',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: List<Widget>.generate(
                      stats.top3Equipment.length,
                      (int i) {
                        final String label = stats.top3Equipment[i].name
                            .capitalizeFirst();
                        final int alpha = _rankAlpha(i);
                        return Expanded(
                          child: Container(
                            margin: EdgeInsets.only(
                              right: i < stats.top3Equipment.length - 1 ? 6 : 0,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHigh
                                  .withAlpha(220),
                              borderRadius: BorderRadius.circular(10),
                              border: i == 0
                                  ? Border.all(color: accent.withAlpha(140))
                                  : null,
                            ),
                            child: Column(
                              children: <Widget>[
                                Text(
                                  '#${i + 1}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: accent.withAlpha(alpha),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  label,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: i == 0
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          Opacity(
            opacity: prT,
            child: Transform.scale(
              scale: 0.92 + (0.08 * prT),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: <Widget>[
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(
                            IconUtils.medal,
                            size: 24,
                            color: theme.colorScheme.onSecondary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            stats.prCount > 0
                                ? '${stats.prCount} NEW '
                                      '${stats.prCount == 1 ? 'PR' : 'PRs'}'
                                : '${stats.totalWorkouts} SESSIONS STRONG',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: theme.colorScheme.onSecondary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (stats.topPrHighlight != null &&
                        stats.prCount > 0) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        stats.topPrHighlight!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSecondary.withAlpha(220),
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required ThemeData theme,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh.withAlpha(210),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: <Widget>[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.secondary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}
