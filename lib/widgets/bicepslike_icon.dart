import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Custom GYMPLY. flexed-biceps reaction icon used in place of a heart for
/// Nostr workout & comment likes.
///
/// Renders the crisp vector outline when [isLiked] is `false` and the solid
/// themed [ColorScheme.secondary] silhouette when [isLiked] is `true`.
class BicepsLikeIcon extends StatelessWidget {
  /// Creates a [BicepsLikeIcon].
  const BicepsLikeIcon({
    required this.isLiked,
    this.size = 24,
    this.color,
    super.key,
  });

  /// Whether the current user has liked the target workout or comment.
  final bool isLiked;

  /// Square icon size in logical pixels (defaults to Material's 24dp).
  final double size;

  /// Optional explicit tint override; defaults to `colorScheme.secondary`
  /// when [isLiked] is `true`, or the ambient [IconTheme] color otherwise.
  final Color? color;

  static const String _outlinedAsset = 'assets/icons/biceps_outlined.svg';
  static const String _filledAsset = 'assets/icons/biceps_filled.svg';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color effectiveColor =
        color ??
        (isLiked
            ? theme.colorScheme.secondary
            : IconTheme.of(context).color ?? theme.colorScheme.onSurface);

    return SvgPicture.asset(
      isLiked ? _filledAsset : _outlinedAsset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(effectiveColor, BlendMode.srcIn),
    );
  }
}
