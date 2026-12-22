import 'package:flutter_svg/flutter_svg.dart';
import 'package:gymply/modals/donation_modal.dart';
import 'package:gymply/modals/permission_modal.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/cloudsync_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

/// First-run onboarding flow introducing GYMPLY's privacy-first design,
/// workout tracking, timers, and optional Cloud Sync setup.
class OnboardingScreen extends StatefulWidget {
  /// Creates the [OnboardingScreen].
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() {
    return _OnboardingScreenState();
  }
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPageIndex = 0;

  bool get _hasCloudSyncSlide => cloudSyncService.isPlatformSupported;
  int get _pageCount => _hasCloudSyncSlide ? 5 : 4;
  int get _lastPageIndex => _pageCount - 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _onSkipOrDone() async {
    // Show notification permission dialog before closing onboarding.
    await ModalService.showModal(
      context: context,
      child: const PermissionModal(),
    );

    // Flag onboarding as completed.
    await settingsService.completeOnboarding();

    // If onboarding started from anywhere else, pop that first.
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  Future<void> _onConnectCloudSyncPressed() async {
    if (!donationService.hasVerifiedSupporter) {
      await ModalService.showModal(
        context: context,
        child: const DonationModal(),
      );
      if (!mounted || !donationService.hasVerifiedSupporter) return;
    }

    await cloudSyncService.enableAndConnect();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colorScheme = theme.colorScheme;
    final TextTheme textTheme = theme.textTheme;

    return Scaffold(
      body: SafeArea(
        // Keep onboarding full-width even on passport foldables with a right
        // camera/sidebar safe area.
        left: false,
        right: false,
        child: Column(
          children: <Widget>[
            // Sliding pages.
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (int index) {
                  setState(() {
                    _currentPageIndex = index;
                  });
                },
                children: <Widget>[
                  // SLIDE 1: Welcome.
                  OnboardingSlide(
                    iconWidget: SvgPicture.asset(
                      'assets/icons/gymplyIcon.svg',
                      height: 128,
                      width: 128,
                      colorFilter: ColorFilter.mode(
                        colorScheme.secondary,
                        BlendMode.srcIn,
                      ),
                    ),
                    title: 'GYMPLY.',
                    subtitle:
                        'The Simple, Private, Local Workout Tracker.\n\n'
                        'GYMPLY will NEVER share ANYTHING outside YOUR DEVICE.',
                  ),
                  // SLIDE 2: Core Values.
                  OnboardingSlide(
                    iconWidget: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          IconUtils.shield,
                          size: 64,
                          color: colorScheme.secondary,
                        ),
                        const SizedBox(width: 16),
                        Icon(
                          IconUtils.publicKey,
                          size: 64,
                          color: colorScheme.secondary,
                        ),
                        const SizedBox(width: 16),
                        Icon(
                          IconUtils.vault,
                          size: 64,
                          color: colorScheme.secondary,
                        ),
                      ],
                    ),
                    title: 'YOUR DATA. YOUR RULES.',
                    subtitle:
                        '100% offline and 100% free\n\n'
                        '0% tracking and 0% ads.',
                  ),
                  // SLIDE 3: Features.
                  OnboardingSlide(
                    iconWidget: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          IconUtils.dumbbell,
                          size: 64,
                          color: colorScheme.secondary,
                        ),
                        const SizedBox(width: 16),
                        Icon(
                          IconUtils.stopwatch,
                          size: 64,
                          color: colorScheme.secondary,
                        ),
                        const SizedBox(width: 16),
                        Icon(
                          IconUtils.trendUp,
                          size: 64,
                          color: colorScheme.secondary,
                        ),
                      ],
                    ),
                    title: 'LIFT. LOG. LOAD.',
                    subtitle:
                        'Log your sets, track PRs, and use timers.\n\n'
                        'Visualize your progress over time.',
                  ),
                  // SLIDE 4: Nostr.
                  OnboardingSlide(
                    iconWidget: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          IconUtils.fingerprint,
                          size: 64,
                          color: colorScheme.secondary,
                        ),
                        const SizedBox(width: 16),
                        Icon(
                          IconUtils.incognito,
                          size: 64,
                          color: colorScheme.secondary,
                        ),
                        const SizedBox(width: 16),
                        Icon(
                          IconUtils.secretKey,
                          size: 64,
                          color: colorScheme.secondary,
                        ),
                      ],
                    ),
                    title: 'OWN YOUR IDENTITY',
                    subtitle:
                        'GYMPLY supports the Nostr protocol to share '
                        'your workouts with other GYMPLY users '
                        'securely.\n\n'
                        'This is entirely optional.',
                  ),
                  // SLIDE 5: Optional Cloud Sync (Android / iOS only).
                  if (_hasCloudSyncSlide)
                    _CloudSyncOnboardingSlide(
                      onConnectPressed: _onConnectCloudSyncPressed,
                      onSkipPressed: _onSkipOrDone,
                    ),
                ],
              ),
            ),

            // Bottom Navigation + Indicator.
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  // Skip Button
                  TextButton(
                    onPressed: _onSkipOrDone,
                    child: Text(
                      'SKIP',
                      style: textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),

                  // Page Indicator.
                  Row(
                    children: List<Widget>.generate(_pageCount, (int index) {
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        height: 8,
                        width: _currentPageIndex == index ? 24 : 8,
                        decoration: BoxDecoration(
                          color: _currentPageIndex == index
                              ? colorScheme.secondary
                              : colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),

                  // Next/Done Button.
                  TextButton(
                    onPressed: () async {
                      if (_currentPageIndex == _lastPageIndex) {
                        await _onSkipOrDone();
                      } else {
                        await _pageController.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      }
                    },
                    child: Text(
                      _currentPageIndex == _lastPageIndex ? 'FINISH' : 'NEXT',
                      style: textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.secondary,
                        fontWeight: FontWeight.bold,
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
}

class OnboardingSlide extends StatelessWidget {
  const OnboardingSlide({
    required this.iconWidget,
    required this.title,
    required this.subtitle,
    super.key,
    this.actions,
  });

  final Widget iconWidget;
  final String title;
  final String subtitle;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextTheme textTheme = theme.textTheme;
    final Size screenSize = MediaQuery.sizeOf(context);
    final bool isLandscape = screenSize.width > screenSize.height;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!isLandscape) SizedBox(height: screenSize.height * 0.08),
              SizedBox(height: 128, child: Center(child: iconWidget)),
              SizedBox(height: isLandscape ? 24 : 48),
              Text(
                title,
                style: textTheme.displayMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(
                subtitle,
                style: textTheme.bodyLarge?.copyWith(),
                textAlign: TextAlign.center,
              ),
              ...?actions,
            ],
          ),
        ),
      ),
    );
  }
}

class _CloudSyncOnboardingSlide extends SignalWidget {
  const _CloudSyncOnboardingSlide({
    required this.onConnectPressed,
    required this.onSkipPressed,
  });

  final Future<void> Function() onConnectPressed;
  final Future<void> Function() onSkipPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colorScheme = theme.colorScheme;
    final TextTheme textTheme = theme.textTheme;
    final bool isSyncing = cloudSyncService.sIsSyncing.value;
    final bool isConnected = cloudSyncService.sIsConnected.value;
    final bool isEnabled = cloudSyncService.sIsEnabled.value;
    final bool isSupporter =
        donationService.sIsSupporter.value &&
        donationService.sIsEntitlementVerified.value;
    final String provider = cloudSyncService.providerName;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              isEnabled && isConnected
                  ? IconUtils.cloudDone
                  : IconUtils.cloudSync,
              size: 80,
              color: colorScheme.secondary,
            ),
            const SizedBox(height: 28),
            Text(
              'OPTIONAL CLOUD SYNC',
              style: textTheme.displaySmall ?? textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              'No sign-in is required to use GYMPLY.\n'
              'All workout features and manual .zip backups are 100% free '
              'and work completely offline.',
              style: textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withAlpha(110),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.outlineVariant.withAlpha(80),
                ),
              ),
              child: Column(
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        IconUtils.sparkles,
                        size: 18,
                        color: colorScheme.secondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'PAID SUPPORTER PERK',
                        style: textTheme.labelLarge?.copyWith(
                          color: colorScheme.secondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Active Supporters (monthly or yearly) unlock automatic '
                    '$provider backup sync across devices, plus 50+ Themes '
                    'and 50+ Fonts. Your data stays strictly in your own '
                    '$provider account.',
                    style: textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (isEnabled && isConnected)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(IconUtils.check, color: colorScheme.secondary),
                  const SizedBox(width: 8),
                  Text(
                    '$provider Sync Enabled',
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.secondary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              )
            else ...<Widget>[
              CloudSyncConnectButton(
                isLoading: isSyncing,
                onPressed: onConnectPressed,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: isSyncing ? null : onSkipPressed,
                  child: Text(
                    'Skip — Continue Free & Offline',
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isSupporter
                    ? 'You are a Supporter — tap above to sync now, or skip.'
                    : 'Not a Supporter yet? Tapping $provider opens Supporter '
                          'options (or Restore Purchases).',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}
