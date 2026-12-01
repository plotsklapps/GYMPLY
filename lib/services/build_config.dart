// Compile-time flag for standalone GitHub Releases APK builds.
//
// Build command for GitHub Releases APK:
//   flutter build apk --release --dart-define=GITHUB_RELEASE=true
//
// Store builds (Google Play AAB, Apple App Store IPA) and Web builds leave
// this false by default so GitHub Sponsors links are completely tree-shaken
// out of store binaries.
const bool kIsGithubRelease = bool.fromEnvironment('GITHUB_RELEASE');

// Single source of truth for the GitHub Sponsors URL (used ONLY in Web PWA
// and GITHUB_RELEASE APK builds — never compiled into Google Play / App Store
// builds).
// Fill in 'https://github.com/sponsors/plotsklapps' once approval is live.
const String kGithubSponsorsUrl = '';
