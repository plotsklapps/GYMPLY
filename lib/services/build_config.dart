/// Compile-time flag enabling standalone GitHub Releases APK behavior.
///
/// Build command for GitHub Releases APK:
/// `flutter build apk --release --dart-define=GITHUB_RELEASE=true`
///
/// Store builds (Google Play AAB, Apple App Store IPA) and Web builds leave
/// this `false` by default so GitHub Sponsors links and honor-system perk
/// unlocks are completely tree-shaken out of store binaries.
const bool kIsGithubRelease = bool.fromEnvironment('GITHUB_RELEASE');

/// Single source of truth for the GitHub Sponsors URL.
///
/// Used ONLY in Web PWA (`kIsWeb`) and standalone GitHub APK
/// (`kIsGithubRelease`) builds — never compiled into Google Play or Apple App
/// Store binaries.
const String kGithubSponsorsUrl = 'https://github.com/sponsors/plotsklapps';
