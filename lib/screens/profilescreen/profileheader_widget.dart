import 'package:flutter_svg/flutter_svg.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ndk/ndk.dart';

class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key, this.metadata});

  final Metadata? metadata;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? bannerUrl = metadata?.banner;
    final String? pictureUrl = metadata?.picture;

    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: <Widget>[
        // Banner defaults to theme.colorScheme.secondary if no banner is set.
        Container(
          height: 80,
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.colorScheme.secondary,
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(12),
              bottomRight: Radius.circular(12),
            ),
            image: isValidHttpUrl(bannerUrl)
                ? DecorationImage(
                    image: NetworkImage(bannerUrl!),
                    fit: BoxFit.cover,
                  )
                : null,
          ),
        ),

        // Avatar defaults to gymplyIcon if no avatar is set.
        Positioned(
          bottom: -40,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: theme.colorScheme.surface, width: 4),
            ),
            child: CircleAvatar(
              radius: 40,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              backgroundImage: isValidHttpUrl(pictureUrl)
                  ? NetworkImage(pictureUrl!)
                  : null,
              child: isValidHttpUrl(pictureUrl)
                  ? null
                  : SvgPicture.asset(
                      'assets/icons/gymplyIcon.svg',
                      width: 80,
                      height: 80,
                      colorFilter: ColorFilter.mode(
                        theme.colorScheme.secondary,
                        BlendMode.srcIn,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
