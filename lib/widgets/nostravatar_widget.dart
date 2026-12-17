import 'package:flutter_svg/flutter_svg.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:material_ui/material_ui.dart';

/// Reusable circular avatar for Nostr profiles across feed cards, comments,
/// user details, following lists, and activity items.
///
/// Renders [avatarUrl] when it is a valid HTTP(S) URL and falls back to the
/// themed GYMPLY. icon monogram otherwise.
class NostrAvatar extends StatelessWidget {
  /// Creates a [NostrAvatar] with an optional [avatarUrl] and [radius].
  const NostrAvatar({
    required this.avatarUrl,
    this.radius = 20,
    super.key,
  });

  /// Optional remote profile picture URL from NIP-01 `kind 0` metadata.
  final String? avatarUrl;

  /// Circle radius in logical pixels (defaults to Material's 20dp avatar).
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool hasImage = isValidHttpUrl(avatarUrl);
    final double iconSize = radius * 2;

    return CircleAvatar(
      radius: radius,
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      backgroundImage: hasImage ? NetworkImage(avatarUrl!) : null,
      child: hasImage
          ? null
          : SvgPicture.asset(
              'assets/icons/gymplyIcon.svg',
              width: iconSize,
              height: iconSize,
              colorFilter: ColorFilter.mode(
                theme.colorScheme.secondary,
                BlendMode.srcIn,
              ),
            ),
    );
  }
}
