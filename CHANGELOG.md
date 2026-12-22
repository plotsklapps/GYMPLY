# Changelog

All notable changes to this project will be documented in this file.

## [0.1.8+111] - 2026-12-22
- **Foldable Device Support (iPhone Duo, Samsung Galaxy Z Fold 8 & Pixel Fold):**
  - **Passport Cover-Screen Right Sidebar:** Closed wide-format foldables (iPhone Duo, Samsung Galaxy Z Fold 8) automatically relocate the bottom bar into a persistent vertical right-hand action rail (`GYMPLY.` rotated vertically + `Menu → Stop → Add` at bottom right, clearing corner camera cutouts) with a nested left-pane navigator so every screen, modal bottom sheet, and dialog stays beside the sidebar (while `OnboardingScreen` remains full-width).
  - **Edge-to-Edge Unfolded Tablet Layout:** Enabled dynamic resizing and landscape orientations in `ios/Runner/Info.plist` (`UIRequiresFullScreen = false`) and live Android orientation switching via `DisplayService` so unfolded foldables (`width >= 600dp`) open straight into the split-pane tablet layout without letterboxing, with centered modal bottom sheets across continuous OLED displays.
  - **Compact Cover-Screen Overflow Fixes:** Made `ExerciseScreen` (`SupersetCardDeck`), `StepperControls`, `StrengthSetCard`, `TimedExercisePanel` (Cardio & Stretch), `TimedSetTile`, `StatisticsScreen` heatmap, and compact `AppBar` timers responsive down to Display-Zoomed passport widths with zero `RenderFlex` overflows.
- **Physics-Based Animations (`motor`) & Maximum Haptics:**
  - **Animated Set Insertion:** Added `AnimatedSetList` powered by `motor`'s snappy spring physics so newly logged Strength, Cardio, and Stretch sets slide smoothly in from the top while pushing previous sets downward (never replaying on screen open or superset switching).
  - **Replaced `flutter_animate` with `motor`:** Migrated all summary modal staggered entrances (`WeeklySummaryModal`, `MonthlySummaryModal`, `YearlySummaryModal`) to `MotionEntrance` and removed `flutter_animate` / `flutter_shaders`.
  - **Unified Heavy Haptics (`HapticService`):** Standardized every FAB, stepper, timer, card flip, calculator key, and `ADD SET` trigger to maximum crisp platform haptic strength (`LONG_PRESS` on Android, `UIImpactFeedbackStyle.heavy` on iOS).
- **Bug Fixes, Performance & Refactoring:**
  - **Nostr Profile Names Regression Fix:** Added fast profile indexer fallbacks (`purplepag.es`, `user.kindpag.es`, `indexer.coracle.social`) for `kind 0` metadata lookups and profile/relay-list publishing so user display names resolve reliably across relays, and fixed a feed-subscription async race on live fold/unfold transitions.
  - **Quarterly Heatmap Alignment Fix:** Aligned 5-week and 6-week months cleanly along the top edge (`CrossAxisAlignment.start`) and rendered `Oct '26` as a single `Text.rich` span so the year suffix sits on the exact same baseline across all fonts.
  - **Debounced Live Auto-Save:** Debounced `WorkoutService`'s local Hive auto-save by `350ms` (with safe cancellation on `finishWorkout` and `deleteWorkout`) so rapid weight/rep taps coalesce into a single local write and `sWorkoutHistory` update.
  - **DRY UI Consolidation & Tests:** Extracted `DisplayService`, `HomeActionBar`, `StepperControls`, `TimedExercisePanel`, and `TimedSetTile` (removing 4 duplicate exercise widget files) and expanded the automated test suite to 47 passing tests (`dart analyze` clean).

## [0.1.6+109] - 2026-12-17
- **Nostr Following & Prioritized Feed (NIP-02 `kind 3`):**
  - **Lossless Follow / Unfollow:** Added safe fetch-and-merge NIP-02 contact list updates in `NostrService` that preserve all existing contacts, relay hints, petnames, non-`p` tags, and `content` (with automatic optimistic rollback if relay broadcasting fails). Blocking a user also silently unfollows them when signed in with `nsec`.
  - **Follow Controls Everywhere:** Added **Follow User / Unfollow User** to the post overflow menu (`WorkoutNote`) and `UserDetailModal` (automatically hidden in read-only `npub` mode), plus a compact **`Following (X)`** entry in `ProfileScreen` opening `FollowingModal` with lazy `ListView.builder` rendering, on-demand metadata loading, search filtering, and one-tap unfollow.
  - **Priority Feed Ordering:** Added dual feed subscriptions (followed users + own workouts alongside the global GYMPLY. feed) prioritizing followed users' workouts from the last 7 days (and freshly posted own workouts within 24 hours) at the top, while blending older posts chronologically with the rest of the community.
- **In-App Nostr Activity Banner & Sheet (Zero OS Popups):**
  - **Silent Background Checks:** Automatically checks relays on app open/resume (only for signed-in Nostr users) with a first-run baseline so historical events never flood the user, and `knownFollowerPubkeys` tracking to prevent false "new follower" spam when existing followers update their `kind 3` list.
  - **Minimalist Activity UX:** Displays a subtle unread dot badge on the Feed tab (`HomeScreen`), a compact dismissible Activity banner at the top of `FeedScreen`, and `ActivityModal` grouping likes per workout alongside new followers, comments on your GYMPLY. workouts, and replies to your comments even on other users' GYMPLY. workouts. Activity stays unread until you explicitly close `ActivityModal` or tap dismiss, allowing you to reply to multiple threads in one go.
- **Threaded Comment Replies & Nostr Bug Fixes:**
  - Grouped NIP-10 replies directly underneath their parent comment in `CommentModal` with clear `↳ Replying to @Name` labels, selected-comment highlighting, and automatic reply pre-selection when opened from `ActivityModal`.
  - Fixed the inverted heart icon on liked comments in `CommentModal`, fixed `NostrService.sendLike()` to tag the target post/comment author pubkey per NIP-25, and replaced 3 unresponsive default relays (`relay.nostr.band`, `relay.nostr.wine`, `relay.plebstr.com`) with `wss://relay.snort.social` for faster feed loading.
- **Consolidated Save, Cloud Sync & Feed Toasts:**
  - Eliminated duplicate toasts when saving workouts and posting to the GYMPLY. feed: local users see 1 save toast (+1 when posting to Nostr), and Supporters with active Cloud Sync see 1 combined *"Workout saved & synced"* toast (+1 when posting to Nostr).
- **Wrapped Reel Photo Fix, Code Quality & Testing:**
  - Fixed real user workout photos not displaying in `WrappedReelView` and exported MP4 Wrapped videos by resolving relative filenames inside `<appDocumentsDir>/workout_images/` (with stale iOS sandbox basename fallback and Web `Image.network` support).
  - Extracted reusable `NostrAvatar` widget and `NostrFeedHelper` domain class, deduplicated secure-storage set helpers in `NostrService`, and expanded the automated test suite to 41 passing tests (`dart analyze` clean).

## [0.1.5+108] - 2026-12-14
- **GYMPLY. Wrapped Shareable Video Reels (Weekly, Monthly & Yearly):**
  - Added a **`CREATE WRAPPED`** button to `WeeklySummaryModal`, `MonthlySummaryModal`, and `YearlySummaryModal` that opens a full-screen `9:16` animated Wrapped preview styled with your active GYMPLY theme and font.
  - **24-Second Storyboard (2s Intro + 4 Slides + 2s Outro):** Black GYMPLY SVG shimmer intro & outro, Consistency slide with a paced falling workout photo stack (up to 12 weekly/monthly or 18 evenly sampled yearly photos), Total Volume & Peak Session + Cardio/Stretch slide, Muscle Focus slide with shaded front/back `BodyAtlas` + Top 3 muscle bars & skipped/least-trained callout, and Favorites slide with Top 3 exercises, Top 3 favorite gear, and PR highlights.
  - **Zero-Footprint Native Hardware MP4 Export (`720×1280 @ 30 fps`, ~2–3 MB):** Built custom on-device H.264 encoders using `AVAssetWriter` on iOS and `MediaCodec` + `MediaMuxer` on Android (+0 MB added to store bundles, 100% offline, silent for Instagram/X audio overlays) with live export progress, cancel support, and a `9:16` PNG fallback on Web PWA.
- **Multi-Year Quarterly Heatmap Timeline (`StatisticsScreen`):**
  - Replaced the single-year 4-quarter heatmap with a continuous multi-year quarterly timeline spanning back to the quarter of your very first recorded workout (even 15+ years back) and stopping cleanly at the next upcoming quarter (e.g. Q1 `'27` in December 2026).
  - Added compact `'YY` year badges on the first month of each quarter without adding vertical height, and anchored the visible quarter when older workout history arrives via Cloud Sync or backup restore.
- **Code Quality, Store Compliance & Testing:**
  - Added `NSPhotoLibraryAddUsageDescription` to `ios/Runner/Info.plist` so saving shared Wrapped videos and workout cards to iOS Photos works cleanly without privacy-description crashes.
  - Consolidated `CREATE WRAPPED` launcher buttons, share-file calls, and session exercise cloning (`supersetId` UUID remapping across `WorkoutService` and `RoutineService`), cached decimal formatters across video frame renders, upgraded dependencies in `pubspec.lock`, and expanded automated tests (32/32 passing in both Store and GitHub APK modes).

## [0.1.4+107] - 2026-12-08
- **3D Exercise Flip Card & Offline Muscle Anatomy:**
  - Wrapped exercise illustrations in `ExerciseDetailModal` and `ExerciseScreen` in a reusable 3D-flippable card with a bottom-right flip button stacked cleanly over the image.
  - Flipping reveals body part, equipment, exercise type, primary **Target** muscle, and **0–3 Synergist** muscles backed by 38 transparent `.webp` anatomical figures, Latin anatomical labels, and a 100% offline O(1) mapping covering all 4,074 bundled exercises.
- **Supersets in `ExerciseScreen` & `WorkoutScreen`:**
  - **Overlapping Card Deck (`ExerciseScreen`):** Standalone exercises display a subtle, translucent `1/8` peeking placeholder card (`+`) to optionally add a superset partner via `SearchModal` without leaving `ExerciseScreen`. Paired supersets (2 exercises) animate smoothly as an overlapping `3/4` active ↔ `1/4` peeking deck while Strength, Cardio, and Stretch controls switch live beneath the active card.
  - **Linked Superset Cards (`WorkoutScreen`):** Paired exercises render inside one unified `Card` with Exercise 1 on top, Exercise 2 below, a link icon between the titles and overflow menu, consistent right-aligned menu/drag handles across all cards, whole-superset Move reordering, and a reusable confirmation modal when deleting a superset or logged exercise.
- **Backwards Compatibility & Edge-Case Fixes:**
  - Stored persistent superset links via backwards-compatible `@HiveField(12) supersetId` on `WorkoutExercise`.
  - Remapped `supersetId` to fresh UUIDs when copying/merging workouts or starting routines, kept `IntervalTimer` completions tied to the right Cardio/Stretch partner across all platforms without hijacking active card focus, cleared selection on active workout deletion, and fixed a narrow-screen PR row overflow in `StrengthSetCard`.

## [0.1.3+106] - 2026-12-07
- **Subtle Background Sync Indicator:**
  - Replaced brief flashing sync toasts during workouts with a smooth 1-second circular spinner inside the stop button (while keeping the button tappable).
- **Theme-Aware Transparent SVG Logo:**
  - Switched all in-app GYMPLY logos (share cards, onboarding, and fallback avatars) from PNG to a transparent SVG (`gymplyIcon.svg`) that dynamically adapts to your active theme's accent color in both Light and Dark Mode.
- **Bug Fixes & Stability:**
  - Fixed duplicate lifecycle/wakelock listeners that could accumulate after restoring manual or cloud backups.
  - Fixed a duplicate error toast on failed local `.zip` backup creation and made store billing initialization lazy so Web PWA and GitHub APK builds never eagerly trigger store connections.
- **Code Quality & Testing:**
  - Cleaned up core services and modals with concise documentation comments and added an offline automated `flutter test` suite covering workout flows, Supporter perks, backups, and platform build modes.

## [0.1.2+105] - 2026-12-02
- **Cloud Sync Improvements (Supporter Perk):**
  - **Full Data Sync:** All local data (workouts, routines, body metrics, themes, fonts, and settings) now syncs automatically across devices via Google Drive or iCloud Drive.
  - **Live Status & Offline Handling:** Added sync progress toasts, offline pending alerts with automatic upload when back online, active-timer protection during background pulls, and improved iOS/iPadOS iCloud refresh reliability.
  - **Next-Day Workout Rollover:** Returning to the app on a new day now automatically starts a fresh workout screen while keeping yesterday's session safely in your history.
- **Subscriptions & Sign-In Experience:**
  - **Zero Unsolicited Popups:** Replaced automatic Google Sign-In prompts on Android with strictly silent checks and added silent StoreKit 2 entitlement verification on iOS.
  - **Smoother Purchase Flow:** Added clear feedback toasts when restoring purchases and automatically close the Supporter modal once a subscription activates.
- **GitHub APK & Web PWA Support:**
  - Enabled **GitHub Sponsors** (`https://github.com/sponsors/plotsklapps`) on the standalone GitHub APK and Web PWA, including a one-tap honor-system unlock for all 50+ themes and 50+ fonts in the GitHub APK.
- **Stability & Bug Fixes:**
  - Fixed an Android release crash when granting notification permissions during onboarding.
  - Fixed a local database (`Hive`) error that could occur after restoring a manual `.zip` backup and ensured manual restores preserve the device's active store entitlement.

## [0.1.1+102] - 2026-12-01
- **iOS / iPadOS App Store Submission Polish & Compliance:**
  - **App Store Update Compliance (Guideline 2.5.2):** Guarded `UpdateService.checkForUpdates()` on iOS so external GitHub/APK links are never triggered on iOS/iPadOS, and updated `AboutModal` to display a clean static *"App Version • Updates via App Store"* row on iOS while keeping Android update checks unchanged.
  - **Official Legal Links (`gymply.org`):** Updated Privacy Policy (`https://gymply.org/privacy`) and Terms of Service (`https://gymply.org/terms`) links across `DonationModal`, `AboutModal`, and `APP_STORE_LISTING.md`.
  - **Active Supporter Subscription Management:** Added a *"GYMPLY. Supporter • Active • Manage or cancel subscription"* entry in `MenuModal` for active Supporters, opening Apple ID Subscriptions on iOS/iPadOS and Google Play Subscriptions on Android.
  - **Cloud Sync Copy Refinement:** Updated `CloudSyncModal` wording from *"encrypted backup archive"* to *"private backup archive"* for full technical transparency.
- **Startup Performance & Tablet Layout Refinements:**
  - **Faster Non-Blocking Startup (`main.dart`):** Delegated iOS/iPadOS orientation locking natively to `Info.plist` (preventing pre-first-frame orientation conflicts on iPad), switched Android tablet detection to `view.display.size`, and started `DonationService` and `CloudSyncService` asynchronously via `unawaited(...)` so network-bound store/cloud checks never delay the first frame.
  - **Balanced Tablet Timers (`HomeScreen`):** Split the landscape left timer column into two equal `Expanded` halves separated by a centered `Divider`, keeping `TotalTimerWidget` and `RestTimerWidget` centered both horizontally and vertically.
- **Bundle Size Optimization & Codebase Cleanup:**
  - Removed the unused duplicate `lib/screens/feed_screen.dart` and cleaned up unused Apple header assets.
  - Archived ~14 MB of unreferenced marketing banners, extra icons, and unused numbered muscle chart assets out of `assets/` into gitignored `unused_assets/` to slim down release IPA/APK/PWA bundles.
  - Upgraded project dependencies via `flutter pub upgrade` and bumped project version to `0.1.1+102` in `pubspec.yaml`.

## [0.1.0+100] - 2026-11-29
- **Responsive Tablet & Wide-Screen Landscape Layout:**
  - **Split-Pane Dashboard (`HomeScreen`):** Added a `LayoutBuilder`-powered adaptive layout (`>= 600px` breakpoint) for mini/full tablets and desktop Web PWA windows, displaying `TotalTimerWidget` (top) and `RestTimerWidget` (bottom) in a 1/3 left column (capped at `360px`), separated by a full-height `VerticalDivider` from the `TabBar`, `TabBarView`, and `BottomAppBar` on the right 2/3. Phone portrait layout (`< 600px`) remains completely unchanged.
  - **Platform Orientation Rules:** Updated `main.dart` to lock phones (`shortestSide < 600`) to portrait and native tablets (`shortestSide >= 600`) to landscape (`landscapeLeft`/`landscapeRight`), added `UISupportedInterfaceOrientations~ipad` (landscape) to `ios/Runner/Info.plist`, and removed the portrait-only override from `AndroidManifest.xml` and `pubspec.yaml`.
  - **Constrained Modals & Wide-Screen Ergonomics:** Added `ModalService.maxModalWidth` (`600px`) across `ModalService`, `SearchModal`, `StartWorkoutModal`, `addImageModal`, and `PwaService`, and centered `OnboardingScreen` and `ProfileScreen` within scrollable `ConstrainedBox` layouts for clean landscape viewing.
- **Nostr Feed Moderation (App Store Guideline 1.2):**
  - **Local Blocking & NIP-56 Reporting (`NostrService`):** Added persistent local user blocking (`sBlockedPubkeys`) and reported event hiding (`sHiddenEventIds`) via `FlutterSecureStorage`, immediately filtering blocked/reported posts and comments across feed subscriptions, comment counts, and active comment threads, alongside best-effort NIP-56 (`kind: 1984`) report broadcasting when signed in with `nsec`.
  - **Moderation UI:** Created `ReportContentModal` (with NIP-56 reason options and an *"Also block user"* switch) and added **Report** & **Block User** controls to `WorkoutNote`, `CommentModal`, and `UserDetailModal`, plus a **BLOCKED USERS** list with one-tap **Unblock** actions in `ProfileScreen`.
- **Refreshed App Icon, Splash & Store Assets:**
  - Updated `assets/icons/gymplyIcon.png` and regenerated launcher icons and native splash assets across Android, iOS, macOS, Web, and Windows, including the iOS Live Activity `GymplyIcon.png` asset.
  - Removed 21 unused orphan `AppIcon-*.png` files from `ios/Runner/Assets.xcassets/AppIcon.appiconset/` (keeping all 21 active alpha-free RGB icons) and restored `GymplyLiveActivityExtension` asset catalog settings in `project.pbxproj`.
  - Added Google Play & Apple App Store copy-ready listings (`PLAY_STORE_LISTING.md`, `APP_STORE_LISTING.md`) and App Store Connect header artwork (`store_assets/apple/`).
  - Bumped project version to `0.1.0+100` in `pubspec.yaml`.

## [0.0.9+98] - 2026-11-28
- **Cross-Device Automatic Cloud Backup Sync (Supporter Perk):**
  - **Native Cloud Storage:** Added `CloudSyncService` supporting **iCloud Drive** (`CloudDocuments`, `iCloud.dev.plotsklapps.gymply`) on iOS/iPadOS via a native Swift `ICloudDriveManager` (`NSFileCoordinator`) and **Google Drive** (hidden `drive.appdata` folder) on Android via `google_sign_in` (`^7.2.0`) and `http` (`^1.6.0`).
  - **Safe Snapshots & Restore:** Added `createCloudSnapshotBytes()` and `applyCloudRestoreBytes()` to `BackupService` for non-destructive live backups, empty-device overwrite protection, 10-second debounced auto-uploads, and automatic lifecycle pull/push syncing while preserving local onboarding and supporter state.
  - **Cloud Sync UI & Onboarding:** Added `CloudSyncModal`, official Apple iCloud & Google sign-in buttons (`CloudSyncButton`), `MenuModal` integration, and a transparent Onboarding Slide 5 featuring a prominent *"Skip — Continue Free & Offline"* option (Android & iOS only).
- **iOS Live Activities & Dynamic Island Refinements:**
  - Replaced system symbol icons with the custom `GymplyIcon` asset across Lock Screen and Dynamic Island views in `GymplyLiveActivityWidget.swift`.
  - Added current exercise name display (`exerciseName`), static interval/auto-interval schema display (`segmentDetail`), count-up Stopwatch support (`segmentStartTime`), and ActivityKit update deduplication across `GymplyTimerAttributes.swift`, `AppDelegate.swift`, `LiveActivityService`, and `NotificationService`.
  - Refined Dynamic Island and Lock Screen visual hierarchy with `.monospacedDigit()` typography, clustered branding alignment, clean padding, and `staleDate` handling for expired timers.
  - Improved timer accuracy by passing `totalStartTime` and computing start/end timestamps prior to updating running state signals across timer services.
- **iOS Background Timers, Auto-Interval Alerts & Native Audio Ducking:**
  - Added pre-scheduled alternating local notification batches (up to 64 alerts) for Auto-Interval sequences (`NotificationService.scheduleAutoIntervalAlerts`) and 2-alert scheduling for single intervals on iOS.
  - Implemented iOS background periodic tick suspension, overdue-tick safety nets, exact multi-round set catch-up upon app resume, and Hive-persisted OS-kill recovery (`ios_interval_state`) across `IntervalTimer` and `RestTimer`.
  - Replaced iOS timer bell playback with a native Swift `AVAudioPlayer` (`NativeTimerBellPlayer`) using `.mixWithOthers` and `.duckOthers` with explicit `AVAudioSession` deactivation (`.notifyOthersOnDeactivation`) so background music apps (such as Spotify) seamlessly return to full volume.
- **App Store Subscriptions, PWA Support & Documentation:**
  - Updated `DonationService` and `DonationModal` for iOS App Store Guideline 3.1.2 compliance: skipped automatic `restorePurchases()` at launch to prevent unsolicited Apple ID prompts, handled canceled/errored StoreKit transactions without revoking active supporter status, and added auto-renewal disclosures with **Privacy Policy** and **Terms of Service** links.
  - Added a dedicated Web PWA view (`kIsWeb`) in `DonationModal` keeping the web app 100% free and independent from native app store subscriptions.
  - Created `TERMS_OF_SERVICE.md`, updated `PRIVACY_POLICY.md` (covering iOS permissions, in-app subscriptions, Google Drive `drive.appdata` Limited Use, and iCloud Drive), and refreshed `README.md` with multi-platform details, Supporter perks, and the 4,000+ exercise library.
  - Cleaned up notification permission text in `permission_modal.dart` and backup sync subtitle copy in `menu_modal.dart`.
- **iOS & Android Build Configuration & Dependencies:**
  - Removed legacy CocoaPods files in favor of Swift Package Manager in `Runner.xcodeproj`, synced `GymplyLiveActivityExtension` marketing/build versions with `Generated.xcconfig`, set its deployment target to iOS 17.0, configured iCloud entitlements (`Runner.entitlements`), and added `ITSAppUsesNonExemptEncryption = false` alongside full-screen/status-bar settings in `ios/Runner/Info.plist`.
  - Upgraded Android Gradle Plugin (AGP) to `9.3.1` and Gradle wrapper to `9.5.0`.
  - Upgraded dependencies including `hive_ce` (`2.24.0`), `hive_ce_flutter` (`2.6.0`), `flutter_svg`, `file_picker`, `android_file_picker`, `flutter_local_notifications`, `image_picker_ios`, `jni`, `jni_flutter`, and `shared_preferences_foundation`, and added `google_sign_in` (`^7.2.0`) and `http` (`^1.6.0`).
  - Bumped project version to `0.0.9+98` in `pubspec.yaml`.

## [0.0.9+96] - 2026-11-19
- **iOS Compatibility & App Store Readiness:**
  - **Restore Purchases & IAP:** Added purchase restoration via `DonationService.restorePurchases()` and a dedicated *"RESTORE PURCHASES"* button in `DonationModal` to comply with App Store Guideline 3.1.1. Added handling for pending purchase transactions and platform-specific messaging for store availability.
  - **iOS Notifications:** Added `requestIOSPermissions` to `NotificationService` to prompt for alert, sound, and badge permissions on iOS when configuring background timers.
  - **Platform Pop Handling:** Updated `PopScope.canPop` (`canPop: kIsWeb || !Platform.isAndroid`) in `home_screen.dart` so iOS and Web use standard non-blocking navigation while Android preserves the `QuitGymplyModal` exit confirmation and `SystemNavigator.pop()` functionality.
  - **iOS External Links:** Added `LSApplicationQueriesSchemes` for `https`, `http`, and `mailto` to `ios/Runner/Info.plist` to support `canLaunchUrl()` on iOS 9+.
- **Web Platform & PWA Integration:**
  - Added full Web platform support with `kIsWeb` guards across audio, backup, donation, notification, update, and timer services.
  - Introduced `PwaService` and an installation menu action in `MenuModal` to guide users through PWA installation.
  - Created `AppScrollBehavior` in `scroll_service.dart` to support drag scrolling with mouse, trackpad, and stylus devices across web and desktop platforms.
  - Added Firebase Hosting configuration (`firebase.json`, `.firebaserc`) for web deployment.
- **Summary Metrics & UI Refinements:**
  - Rounded peak volume figures across `WeeklySummaryModal`, `MonthlySummaryModal`, and `YearlySummaryModal`.
  - Extracted active muscle group text formatting logic in `routine_modal.dart`.
  - Cleaned up typos, standardized comment formats, and fixed repository URL casing in `about_modal.dart`.
- **Dependency & Build Upgrades:**
  - Upgraded key dependencies in `pubspec.lock`, including `archive` (4.7.0), `cupertino_ui` (1.1.6), `file_picker` (13.3.3), `flutter_local_notifications` (23.0.2), `hive_ce` (2.23.3), and `material_ui` (1.11.0).
  - Incremented project version to `0.0.9+96` and synced `version.json`.

## [0.0.9+95] - 2026-11-03
- **Dependency & Build Upgrades:**
  - Upgraded direct dependencies in `pubspec.yaml`: `open_filex` to `^5.0.0` and `ndk` to `^0.11.0-dev.2`.
  - Updated key dependencies in `pubspec.lock`, including `material_ui` (1.9.0), `cupertino_ui` (1.1.5), `file_picker` (13.3.2), `flutter_local_notifications` (23.0.0-dev.5), `toastification` (3.2.2), `wakelock_plus` (1.8.2), `crypto` (3.0.8), `equatable` (3.0.0), `build` (5.0.0), `build_runner` (2.17.1), `archive` (4.6.0), and `sembast` (3.10.0).
  - Updated platform-specific plugins including `permission_handler_android`, `permission_handler_apple`, `image_picker_ios`, `in_app_purchase_storekit`, and `shared_preferences_android`.
- **Code Style & Maintenance:**
  - Standardized string quotes in `SaveWorkoutModal`.
  - Converted floating-point color literals to integer representations across theme configs in `flexscheme.dart`.
  - Marked `_selectedYear` as `final` in `StatisticsScreen`.
  - Incremented project version to `0.0.9+95` and synced `version.json`.

## [0.0.9+94] - 2026-10-06
- **Multi-Avatar Muscle Group Selection for Routines:**
  - Added `@HiveField(5)` `muscleGroups` property to `Routine` model supporting selection of up to 3 muscle group avatars per template.
  - **`EditRoutineModal`:** Converted the edit dialog into a clean `ModalService` bottom sheet modal allowing users to edit routine titles, descriptions, and select up to 3 muscle group avatars.
  - **Avatar Badges on Routine Cards:** Routine cards in `RoutineModal` now display up to 3 muscle group avatar badges side-by-side alongside truncated 2-line title wrapping (`TextOverflow.ellipsis`).
- **Centralized "GYMPLY WRAPPED" Section:**
  - Replaced the single monthly summary button in `MonthStatModal` with a dedicated **`GYMPLY WRAPPED`** section offering 3 buttons: **`WEEKLY`**, **`MONTHLY`**, and **`YEARLY`**.
  - Dynamically calculates week bounds for 1-tap launch of `WeeklySummaryModal`, `MonthlySummaryModal`, or `YearlySummaryModal` for any selected month.
- **Statistics Screen Refinement:**
  - Removed the horizontal year selector bar from `StatisticsScreen` for a cleaner, swipeable 12-month calendar view.
- **Light Mode Theme Color Fix:**
  - Fixed Light Mode theme color switching by binding `scheme: activeScheme` in `FlexThemeData.light`, restoring full theme color customization (Orange, Purple, Pink) across Light and Dark Mode.

## [0.0.9+93] - 2026-10-05
- **GYMPLY Philosophy Streamlining & Planning Removal:**
  - **Removed Future Date Planning:** Completely removed future workout scheduling, `SelectPlannedDateModal`, and `SavePlannedWorkoutModal` to keep GYMPLY strictly focused on live workouts and routines without friction.
  - **Reverted Copying:** Updated `CopyWorkoutModal` to copy historical workouts directly to Today.
  - **Streamlined Workout Entry (`StartWorkoutModal`):** Simplified the entry modal to 2 clear options: 🏋️ **Freestyle** and 📋 **Routines**.
  - **Single `Stop` FAB Behavior:** Restored the `Stop` FAB (`saveFAB`) on `HomeScreen` to **ALWAYS open `SaveWorkoutModal`**.
- **Single Birthplace for Routines & Dynamic Evolution:**
  - **Born from Completed Workouts:** Removed manual blank-slate routine building from `RoutineModal`. Routines are created exclusively when finishing a live workout in `SaveWorkoutModal` via the *"Save as Routine"* switch.
  - **Dynamic In-Place Routine Updates:** When a workout is started from a Routine, `SaveWorkoutModal` automatically detects the template and presents an **"Update Routine Template"** switch with a sub-toggle **"Include Today's New Weights & Reps"**.
  - **Smart Template Preservation:** Toggling the sub-switch ON updates the routine in Hive with today's new weights and exercises; toggling OFF preserves the original saved routine weights and reps.
  - **Dynamic Subtitle UI Copy:** Updated switch labels and subtitles to explicitly state whether a template is being updated or retained.
- **Service Audit & Open Source Code Standards:**
  - Audited all service files in `lib/services/` (`WorkoutService`, `RoutineService`, `HiveService`, `NotificationService`, `LiveActivityService`) for DRYness, single responsibility, and effective Dart coding style.
  - Standardized all comments across models and services to strictly use `//` single-line comments in English.

## [0.0.9+92] - 2026-09-29
- **Routines & Templates System:**
  - Added full support for reusable workout routines and templates with Hive CE persistence (`routineBox`, `@HiveType(typeId: 13)`).
  - **`RoutineModal`:** Dedicated template manager to view, launch, create, edit, or delete saved routines.
  - **In-Place Routine Editing:** Tapping *"EDIT ROUTINE"* loads all exercises onto `WorkoutScreen` for instant modification (adding/deleting exercises, updating sets/reps/weights/cues).
  - **Dedicated `SaveRoutineModal`:** Pressing `Stop` FAB during routine editing opens `SaveRoutineModal` with pre-filled title/description fields and exercise summary, saving to Hive and resetting `WorkoutScreen` clean.
  - **Save Completed Workouts as Routines:** Added a *"Save as Routine"* switch with *"Keep Sets, Reps & Weight Values"* sub-toggle in `SaveWorkoutModal`.
- **Smart 3-Choice Workout Entry (`StartWorkoutModal`):**
  - Tapping the `+` FAB from an empty state opens `StartWorkoutModal` offering 3 clear approaches:
    - 🏋️ **Freestyle:** Starts `TotalTimer` automatically and opens `SearchModal` directly.
    - 📋 **Routines:** Opens `RoutineModal` to pick or create a template.
    - 📅 **Plan Ahead:** Opens `SelectPlannedDateModal` to schedule future dates.
  - Once a workout session or timer is active, tapping `+` opens `SearchModal` directly to add exercises on the fly.
- **Smart 3-Way `Stop` FAB (`saveFAB`) Decision Tree:**
  - `Stop` FAB on `HomeScreen` always routes to the correct modal: `SaveRoutineModal` for templates, `SavePlannedWorkoutModal` for future plans, and `SaveWorkoutModal` for live completed workouts.
  - Fixed calendar highlight logic so routine templates and future plans never leave erroneous badges on the calendar.
- **iOS Live Activity & Dynamic Island Extension:**
  - Added native iOS Widget Extension (`GymplyLiveActivity`) with WidgetKit and SwiftUI for iOS 16.1+ Live Activities and Dynamic Island support.
  - Displays GPU-rendered live total workout time and active rest/interval countdowns on the Lock Screen, Notification Center, and Dynamic Island (compact leading/trailing, minimal, and expanded views).
  - Configured cross-platform status bar icon brightness (`statusBarBrightness: Brightness.dark` and `statusBarIconBrightness: Brightness.light`).

## [0.0.9+91] - 2026-09-29
- **Exercise Notes Bug Fix:**
  - Fixed exercise replacement lookup bug by matching unique exercise IDs (`ex.id`) to ensure instant UI re-rendering and note badge display upon saving.
  - Guaranteed global single source of truth note propagation when copying workouts or adding exercises from search.
- **Copying & Scheduling Refinements:**
  - Directly opens `WorkoutScreen` when tapping *"EDIT SCHEDULED WORKOUT"* for instant editing of pre-filled exercises.
  - Preserves active planning session state so tapping `+` FAB allows adding multiple exercises sequentially without re-prompting for target dates.
- **Gradle & Build Resolution:**
  - Resolved `AndroidLocationsException` build conflict and confirmed debug APK build output.

## [0.0.9+90] - 2026-09-29
- **Planned & Scheduled Workouts Feature:**
  - Added full support for planning workouts for future dates (including pre-filled sets, reps, weights, and warming-up notes).
  - **Hive CE Persistence:** Added `plannedWorkoutBox` and `@HiveField(7) isPlanned` to the `Workout` model for persistent local scheduling.
  - **Automatic Day Matching:** Opening GYMPLY on a scheduled date automatically pre-loads that day's exercises directly onto `WorkoutScreen`.
  - **Dynamic FAB Routing:** Tapping the `+` FAB when `TotalTimer` is inactive opens `SelectPlannedDateModal`; tapping `Stop` opens `SavePlannedWorkoutModal` and clears the planning buffer upon save.
  - **Seamless Planning Session UX:** Tapping `+` while preparing a workout opens exercise search directly without re-prompting for a date.
- **Copy Past Workouts to Future Dates:**
  - **Target Date Selector:** Enhanced `CopyWorkoutModal` with a target date picker to copy historical workouts into Today or any future date.
  - **Recent Workout Cards:** Added an *"OR COPY A RECENT WORKOUT"* section in `SelectPlannedDateModal` showing the last 6 workouts as Cards for 1-tap scheduling.
  - **Direct Editing:** Tapping a scheduled workout opens it directly on `WorkoutScreen` with exercises loaded for instant editing.
- **Custom Monday-Start Planning Calendar:**
  - Built a 7-column monthly calendar grid in `SelectPlannedDateModal` strictly starting on Monday (`M, T, W, T, F, S, S`) with month navigation controls.
  - Added visual circle badges around dates with scheduled workouts and a clear legend key.
- **Global Single Source of Truth for Exercise Notes:**
  - Mapped exercise notes globally by exercise ID in `Settings` (`@HiveField(20)`).
  - Automatically populates the latest note when adding an exercise via search or copying past workouts.
  - Automatically seeds global notes from historical workouts for 100% backward compatibility with existing databases.
- **Responsive Modal Layouts & Scrollability:**
  - Wrapped modal contents in `Flexible` and `SingleChildScrollView` across `SavePlannedWorkoutModal`, `SelectPlannedDateModal`, and `CopyWorkoutModal` to eliminate overflow errors on small screens while maintaining compact sizing on large displays.
- **Android Gradle Plugin & Build Upgrades:**
  - Upgraded Android Gradle Plugin (AGP) to `9.1.0`, Gradle wrapper to `9.3.1`, and Kotlin plugin to `2.3.20`.
  - Updated Android build configuration for full Java 21 / 25 compatibility.

## [0.0.8+89] - 2026-09-29
- **Weekly, Monthly & Yearly "Wrapped" Summaries:**
  - Added cinematic, "Spotify Wrapped" style summary modals (`WeeklySummaryModal`, `MonthlySummaryModal`, and `YearlySummaryModal`) powered by `flutter_animate` staggered entrance animations and `flutter_body_atlas` front & back muscle heatmaps.
  - **Weekly Wrapped Auto-Trigger:** Automatically greets users on app launch at the start of a new week (Monday to Sunday) if the previous week contained workouts. Persisted via Hive so it only triggers once per week.
  - **Monthly Wrapped:** Added a full-width *"MONTHLY SUMMARY"* button at the bottom of `MonthStatModal` providing in-depth monthly statistics including peak volume/sets/reps days, top 3 exercises, top 3 equipment, muscle focus badges, and achieved PRs.
  - **Yearly Wrapped:** Tapping the active year in `StatisticsScreen` opens an entire year review featuring annual workout counts, total duration, busiest month, top 5 exercises, top 5 equipment, and annual PR achievements.
- **Multi-Year Navigation & Filter:**
  - Added a compact, horizontal year-selection slider above the 12-month calendar in `StatisticsScreen`, right-aligned so the current year stays prominent while allowing seamless swiping to past workout years.
  - Updated `MonthStatModal` year selector to strictly display years containing recorded workouts.
- **Theme & Color Consistency:**
  - Standardized all summary modals to strictly use theme-driven `theme.colorScheme.secondary` and `onSecondary` for highlights, cards, and focus badges.

## [0.0.8+87] - 2026-09-25
- **Exercise Notes Feature:**
  - Added exercise-level notes support across `StrengthExercise`, `CardioExercise`, and `StretchExercise` models, persisted locally via Hive.
  - Added `ExerciseNoteModal` (`lib/modals/exercisenote_modal.dart`) with unlimited multi-line text input for recording exercise cues, seat settings, or tips.
  - Added a dedicated Note button with a dynamic badge indicator (visible whenever a note is present) to all exercise screens.
- **iOS Support & Background Audio Engine:**
  - Configured iOS `UIBackgroundModes` (`audio`, `fetch`, `processing`) and `AVAudioSessionCategory.playback` in `AudioService` for reliable timer bell playback when the app is minimized or screen is locked.
  - Integrated native iOS scheduled local notifications with custom `timerbell.wav` audio for background alerts.
  - Synchronized foreground/background audio playback to eliminate sound stuttering and truncation.
- **Save Workout UX Improvements:**
  - Refactored the title field in `SaveWorkoutModal` to show the autogenerated day/time title (e.g. *"Friday Evening Workout"*) as `hintText` that disappears on tap/focus.
  - Automatically saves the autogenerated title if the title field is left empty.
  - Enabled sentence capitalization (`TextCapitalization.sentences`) for title and notes text fields.
- **UI Layout & Compact Controls:**
  - Compacted action buttons and choice chips across `StrengthExerciseScreen`, `CardioExerciseScreen`, and `StretchExerciseScreen`.
  - Wrapped control rows in `FittedBox` to prevent UI overflow on narrow mobile screens.
- **Dependency & Build Updates:**
  - Upgraded dependencies including `ndk` and Android build configurations.

## [0.0.8+86] - 2026-09-19
- **Expanded Exercise & Asset Library:**
  - Added over **800+ exercises and images** to the app, offering an extensive selection for strength, cardio, and stretching workouts.
- **Material UI & Framework Migration:**
  - Refactored project-wide imports from `package:flutter/material.dart` to the new `material_ui` package for Flutter 3.47+ compatibility.
  - Upgraded `flex_color_scheme` to `^9.0.0`.
- **Dependency & Build Upgrades:**
  - Upgraded `file_picker` to `^13.0.0` and updated lockfile dependencies.

## [0.0.8+84] - 2026-09-10
- **Google Play Photos & Videos Policy Compliance:**
  - Explicitly stripped `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, and `READ_EXTERNAL_STORAGE` permissions from `AndroidManifest.xml` via `tools:node="remove"`.
  - Seamlessly transitioned media selection to Android's native, permissionless System Photo Picker on Android 13+ (API 33+).

## [0.0.8+82] - 2026-09-10
- **800+ Exercises added:**
  - Exercises folder expanded with more than **800** new exercises!
- **Auto-Start Rest Timer & App Settings:**
  - Added new **Auto-start Rest Timer** toggle setting in `AppSettingsModal` (`lib/modals/appsettings_modal.dart`), stored persistently in Hive (`SettingsModel`).
  - Automatically starts the rest timer when adding sets in Strength exercises, as well as Stopwatch mode in Cardio and Stretch exercises.
  - Renamed `ThemeSettingsModal` to `AppSettingsModal` and updated `MenuModal` entry to "App Settings" with a dedicated settings icon.
- **Data Backup & Export (BackupService):**
  - Added `BackupService` enabling ZIP-based user data export and import for easy backups and device migrations.
- **App Exit Confirmation (QuitGymplyModal):**
  - Added `QuitGymplyModal` and exit confirmation dialog on `HomeScreen` to prevent accidental app closes.
- **Reactive System & Lifecycle Management:**
  - Added reactive `effect` and lifecycle observer in `SettingsService` to handle screen wakelock (`WakelockPlus`) and re-apply preferences upon app resume.
  - Configured transparent system UI overlay styles for status and navigation bars across edge-to-edge displays.
- **Build, Framework & Tooling Upgrades:**
  - Upgraded Gradle wrapper, Android Gradle Plugin (AGP), and Kotlin build configurations.
  - Upgraded dependencies including `flutter_secure_storage` (v11.0.0), `very_good_analysis` (v11.0.0), `file_picker`, `flutter_foreground_task`, `permission_handler`, `ndk`, `logger`, and `archive`.

## [0.0.8+81] - 2026-08-04
- **Icon System Refactoring (Material Icons):**
  - Removed `font_awesome_flutter` package dependency and migrated all icons across the app to standard Flutter Material Icons centralized in `IconUtils` (`lib/theme/icons.dart`).
- **Expanded Font Library:**
  - Added 30 new curated, high-legibility Google fonts (expanding the total to 50 supporter fonts), all bundled locally for 100% offline availability and registered in `pubspec.yaml`.
- **Nostr Feed & Profile Image Fallbacks:**
  - Implemented strict HTTP URL validation (`isValidHttpUrl`) for Nostr profile metadata (avatars and banners) so empty or invalid image URIs gracefully default to the local GYMPLY icon asset without console errors.
- **Supporter UI & Navigation:**
  - Automatically hidden the "Support GYMPLY." promotional ListTile in both the Settings Menu (`MenuModal`) and Theme Settings (`ThemeSettingsModal`) for active supporters.

## [0.0.8+80] - 2026-07-30
- **Local Font Performance & Optimization:**
  - Removed `google_fonts` runtime package dependency to boost app loading speed, eliminate network dependency, and ensure full offline readiness.
  - Downloaded and bundled top 20 Google Fonts directly inside `assets/fonts/` and registered them in `pubspec.yaml`.
  - Updated theme and UI components to use native `fontFamily` strings.
  - Refined default free fonts to **Teko** (new default), **Kanit**, and **Bebas Neue**.
- **Rest Timer Enhancements:**
  - Updated rest timer picker to increment seconds in 5-second steps (`00, 05, 10, 15, ..., 55`) for faster selection while preserving exact second-by-second countdown functionality.
- **UI & Layout Refinements:**
  - **BottomAppBar & FABs:** Integrated floating action buttons (`menuFAB`, `saveFAB`, `newFAB`) directly inside `BottomAppBar` row layout for consistent height, alignment, and spacing.
  - **Body Metrics Modal:** Wrapped body metrics wheel value text in `FittedBox` to automatically scale down font size when displaying 100+ kg/lbs values.
  - **Share to Socials Modal:** Refined share card styling, reduced border radius to 4px, updated title typography with ellipsis handling, and updated button styling to use secondary theme colors.
  - **Exercise Grid & Workout Screen:** Changed favorite icon to solid star, adjusted exercise title style to `titleMedium`, and updated reorder handle icon.
  - **FlexColorScheme Tweaks:** Set `fixedColorStyle` to `seeded`, `splashType` to `inkSparkle`, adjusted visual density, and updated interaction component colors.

## [0.0.7+79] - 2026-07-25
- **Icon System Migration:**
  - Replaced `lucide_icons_flutter` dependency with `font_awesome_flutter`.
  - Introduced `IconUtils` in `lib/theme/icons.dart` to centralize and standardize icon usage across all modals, screens, and widgets.
- **Nostr Reaction Refactoring:**
  - Refactored Nostr reaction system: renamed `sendBicepsReaction` to `sendLike` and updated content payload from `💪` to `+` (NIP-25 standard).
  - Updated reaction UI components across workout notes and comments to use heart icons.
- **Settings & Defaults:**
  - Updated default `isMetric` setting to `true`.
- **Dependencies & Framework:**
  - Upgraded Flutter SDK to 3.44.7.
  - Upgraded dependencies including `connectivity_plus`, `share_plus`, and `wakelock_plus`.
  - Incremented project version to `0.0.7+79`.

## [0.0.7+78] - 2026-07-16
- **Dependencies:**
  - Upgraded several `pubspec.yaml` dependencies.
- **Offline Mode:**
  - Streamlined offline mode (faster).

## [0.0.7+77] - 2026-06-29
- **Exercise Library & Fixes:**
  - **StrongMan Support:** Added a dedicated StrongMan equipment image and updated the `Equipment` enum to enable StrongMan exercise logging.
  - **Issue #1 Resolved:** Fixed an issue that prevented adding StrongMan exercises. Thank you @Zhdun12 for the report (https://github.com/plotsklapps/GYMPLY/issues/1).

## [0.0.7+76] - 2026-06-28
- **Weight Unit Improvements:**
  - **KGS to LBS Toggle:** Implemented a project-wide toggle in Theme Settings for seamless switching between Kilograms and Pounds.
  - **Data Migration:** Added robust database migration with 1-decimal rounding to ensure data integrity during unit conversion.
  - **Precision Weight Picker:** Updated Body Metrics weight picker to support 0.1 increments for more precise tracking.
- **UI & UX Refinements:**
  - Made BMI and Body Fat formulas unit-agnostic across all documentation and modals.
  - Improved consistency of weight unit labels in statistics, history, and social sharing previews.

## [0.0.7+75] - 2026-06-18
- **Settings & Preferences:**
  - Removed one-time-purchases. GYMPLY supporters can now support monthly or yearly.
  - Fixed UI issues in supporters modal bottom sheets.
- **Dependencies:**
  - Upgraded several `pubspec.yaml` dependencies.
  - Incremented project version to `0.0.7+75` and updated `version.json`.

## [0.0.7+74] - 2026-06-06
- **Settings & Preferences:**
  - Fixed an issue where non-supporter accounts did not retain their chosen color scheme and fonts on app restart.
  - Implemented a new settings model and service to improve user preference persistence.
- **Dependencies:**
  - Upgraded several `pubspec.yaml` dependencies.
  - Incremented project version to `0.0.7+74` and updated `version.json`.

## [0.0.7+72] - 2026-06-01
- **Signals Migration:**
  - Migrated codebase to `signals` 7.1.0, replacing deprecated `.watch(context)` calls with implicit signal tracking via `SignalWidget`, `SignalStatefulWidget`, and `SignalBuilder`.
  - Updated theme and UI components for optimized, idiomatic reactivity.
- **Maintenance & Deprecation Fixes:**
  - Replaced deprecated `onReorder` in `workout_screen.dart` with `onReorderItem` to ensure compatibility with recent Flutter versions.
  - Refactored `BackupService` to use `PlatformFile.readAsBytes()` for file reading, replacing the deprecated `withData` parameter in `FilePicker`.
  - Incremented project version to `0.0.7+72`.

## [0.0.7+71] - 2026-05-17
- **Supporter Settings Persistence:**
  - Refactored `Settings` model getters to strictly prioritize new String-based `flexSchemeName` and `googleFontFamily` fields for supporter accounts, ensuring selections persist across app restarts.
  - Improved fallback logic for non-supporter legacy integer fields to be more robust and defensive.
- **Code Quality & Maintenance:**
  - Standardized `Settings` model `copyWith` method and cleaned up linter warnings to maintain project-wide coding style consistency.
  - Successfully regenerated Hive adapters following model adjustments.
  - Upgraded dependencies including `hive_ce`, `hive_ce_flutter`, and `hive_ce_generator` for improved data persistence reliability.
  - Removed obsolete packages (motor & stupid_simple_sheet).
  - Incremented project version to `0.0.7+71`.

## [0.0.7+70] - 2026-05-17
- **Supporter Perks Redesign (Themes & Fonts):**
  - Removed dynamic app icon switching logic (including `activity-alias` entries in `AndroidManifest.xml` and native `MethodChannel` code in `MainActivity.kt`) in favor of advanced theming options.
  - Introduced `SupporterThemeModal` and `SupporterFontModal` to provide an expanded grid of `FlexScheme` themes and a highly curated list of 100+ `GoogleFonts` typography choices for supporters.
  - Updated `ThemeSettingsModal` with a new "Become a GYMPLY supporter" call-to-action for free users, and a "Thank you" message for active supporters.
  - Enabled `showDragHandle` on new bottom sheets for improved UX and refined UI details like font sizing.
- **Architecture & Data Migration:**
  - Integrated the `google_fonts` package to dynamically load fonts and removed hardcoded local font assets from `pubspec.yaml`.
  - Refactored core theme management to directly utilize the library's `FlexScheme` enum, entirely removing the custom wrapper.
  - Upgraded the `SettingsModel` and `SettingsService` with robust Hive migration logic to securely transition legacy integer-based themes/fonts to flexible string-based `flexSchemeName` and `googleFontFamily` persistence without data loss.
- **Maintenance:**
  - Cleaned up obsolete signals and configuration files (`flutter-icons-*.yaml`) related to the removed app icon functionality.
  - Incremented project version to `0.0.7+70`.

## [0.0.6+69] - 2026-05-17
- **Activity & Icon Management:**
  - Refactored dynamic app icon switching in `MainActivity.kt` to toggle the base `MainActivity` directly instead of using a `MainActivityDefault` alias, utilizing the `DONT_KILL_APP` flag for smoother transitions.
  - Removed `MainActivityDefault` activity-alias from `AndroidManifest.xml` and updated standard icon aliases to reference the base launcher mipmap.
  - Updated `settings_service.dart` to include a platform check for Android and to `await` the `SystemNavigator.pop()` call to ensure correct app closure.
  - Updated `themesettings_modal.dart` to reference `MainActivity` instead of the removed alias.
- **Dependency & Asset Updates:**
  - Added configuration files (`flutter-icons-orange.yaml`, `flutter-icons-pink.yaml`, `flutter-icons-purple.yaml`) for launcher icon generation.
  - Updated launcher icon assets for orange, pink, and purple variants across all density buckets.
  - Upgraded dependencies including `device_info_plus`, `file_picker`, `package_info_plus`, `share_plus`, `json_annotation`, `lucide_icons_flutter`, `ndk`, and `wakelock_plus`.
- **Maintenance:**
  - Incremented project version to `0.0.6+69` and synced `version.json`.

## [0.0.6+67] - 2026-05-11
- **Activity & Icon Management:**
  - Introduced `MainActivityDefault` activity-alias to handle default app icon launcher intents.
  - Updated `MainActivity.kt` to refine alias-switching logic and ensure system stability.
  - Updated `themesettings_modal.dart` to reference the new activity alias.
- **Dependency & Asset Updates:**
  - Upgraded dependencies including `flutter_secure_storage` (v10.1.0), `sembast`, and `vector_graphics_compiler`.
  - Updated `ic_launcher_foreground.png` assets across all density buckets.
- **Maintenance:**
  - Incremented project version to `0.0.6+67`.

## [0.0.6+63] - 2026-05-06
- **Timer Accuracy & Precision:**
    - Upgraded `StopwatchTimer` to a 100Hz (10ms) update frequency to provide high-precision timing.
    - Simplified `IntervalTimer` to a 10Hz (100ms) frequency and updated display formatting to show tenths of a second, ensuring a stable and resource-efficient user interface.
- **Copy Workout Enhancements:**
    - Refactored `CopyWorkoutModal` and `WorkoutService` to introduce a "Keep Current Total Time" option, allowing users to preserve their active workout's existing duration when copying exercises from history.
    - Standardized terminology across the UI, consistently using "Total Time" instead of "Training Time".
- **Maintenance & Dependencies:**
    - Fixed a bug where app icons were not correctly applied in specific scenarios.
    - Incremented project version to `0.0.6+63`.

## [0.0.6+61] - 2026-05-04
- **Native Android Integration:**
    - Configured application entry point by adding the `applicationName` 
      manifest placeholder and setting up `MAIN` action intent filters.
    - Improved platform channel reliability in `SettingsService` by using 
      explicit type arguments for icon change requests.
    - Updated `AndroidManifest.xml` to explicitly remove storage and media 
      permissions (`READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, 
      `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, and `READ_MEDIA_AUDIO`) using 
      `tools:node="remove"` to ensure compliance with Google Play privacy 
      policies and prevent unwanted inclusion by third-party plugins.
- **Features & Assets:**
    - Added custom app icons for supporters.
- **Maintenance & Dependencies:**
    - Integrated `crypto` package for enhanced data security.
    - Incremented project version to `0.0.6+62`.

## [0.0.5+58] - 2026-05-02
- **UI/UX Refactor:**
    - Standardized exercise screens (`Strength`, `Stretch`, `Cardio`) by removing `Stack` overlays from exercise images.
    - Centralized action buttons (History, Statistics, Mode chips) into a unified row below the image for a cleaner, more consistent layout.
- **Conversion Tools:**
    - Implemented `ConvertCalculator` to support real-time weight conversions between kilograms (KG) and pounds (LBS).
    - Integrated the calculator as a modal tool within the `StrengthExerciseScreen`.
    - Added a custom numeric keypad with quick "Clear" and "Delete" functionality.
- **Maintenance:**
    - Incremented project version to `0.0.5+58`.

## [0.0.5+57] - 2026-05-01
- **Donations & Monetization:**
    - Implemented `DonationService` and `DonationModal` to support in-app purchases and voluntary user donations.
    - Integrated Google Play Billing with necessary manifest permissions and Android-specific configuration.
    - Refined donation UI with substring-based product ID matching (`contains`) to ensure compatibility with Google Play's dynamic subscription IDs.
- **Maintenance & Dependency Updates:**
    - Standardized code formatting and improved line breaking across various UI modals and core services.
    - Updated several project dependencies, including `image_picker`, `build_runner`, `hooks`, and `lucide_icons_flutter`.
    - Incremented project version to `0.0.5+57`.

## [0.0.5] - 2026-04-21
- **Muscle Activation & Statistics:**
    - Integrated `flutter_body_atlas` to provide visual muscle activation heatmaps on the `StatisticsScreen`, displaying intensity-based mappings for worked muscles.
    - Implemented `AtlasService` and `AtlasMapper` to translate internal muscle groups into heatmap data.
    - Enhanced `ProgressChart` with dynamic timescale filtering (30 Days, 6 Months, 1 Year, All Time) and support for both bar and line chart visualizations.
- **UI/UX & Modals:**
    - Implemented `ModalService` to centralize and standardize various UI modals for settings and workout management.
    - Introduced `AttributionsModal` to provide proper credit for anatomy assets, theme engines, and state management libraries.
    - Refined `ExerciseHistoryModal` to prevent duplicate workout entries and improved header layout for better text overflow handling.
- **Code Quality & Maintenance:**
    - Refactored `ProgressChart` into a `StatefulWidget` for better state management and improved internal code readability.
    - Enhanced robustness of release signing logic in `build.gradle.kts` with safe-casting for better cross-platform compatibility (Fedora migration).
    - Removed redundant `Logger` dependencies and standardized variable naming across the project.
    - Updated project version to 0.0.5+55 and updated dependencies including 
      `lucide_icons_flutter`, `hooks`, and `build_runner`.

## [0.0.5] - 2026-04-19
- **Muscle Activation Heatmaps:**
    - Integrated `flutter_body_atlas` to provide visual muscle activation heatmaps on the `StatisticsScreen`, displaying worked muscles on front and back views.
    - Implemented `AtlasService` and `AtlasMapper` for efficient mapping of internal muscle groups to atlas-specific IDs.
- **Enhanced Progress Visualization:**
    - Refactored `ProgressChart` into a `StatefulWidget` to support dynamic timescale switching (30 Days, 6 Months, 1 Year, All Time).
    - Added bar and line chart visualization support with interactive Y-axis dynamic scaling.
- **User Experience & Attributions:**
    - Introduced `AttributionsModal` and added it to the `AboutModal` to provide proper credit for anatomical assets, theme engines, and state management libraries.
    - Standardized UI components and cleaned up internal code structure, including removing redundant `Builder` patterns and refining logging practices.
    - Improved robustness of workout filtering logic to prevent duplicate data rendering.
- **Internal Refactoring:**
    - Cleaned up `progresschart_widget.dart` and `exercisehistory_modal.dart` with more descriptive variable names and improved structural clarity.
    - Updated project version to 0.0.5+53.

## [0.0.5] - 2026-04-14
- **UI/UX & Navigation:** 
    - Refactored exercise search functionality from a standalone screen to a modal-based implementation (`SearchModal`) to simplify `HomeScreen` navigation.
    - Updated `home_screen.dart` to launch `SearchModal` directly via FAB, removing the dedicated search tab.
    - Refined navigation and icons across `MenuModal`, `AboutModal`, and `Nostr Onboarding`, standardizing on `circleChevronRight`.
    - Added `AboutModal` to centralize app info, update checks, changelogs, and license links, streamlining the main settings menu.
- **Service & Modal Logic:** 
    - Enhanced `ModalService` to improve system inset handling (keyboard/navigation bar) with dynamic padding and optional `SingleChildScrollView` support.
    - Improved `addimage_modal.dart` and `exercisedetail_modal.dart` with `useSafeArea` and refined bottom padding for better responsiveness.
    - Standardized modal interaction patterns, including automatic modal closing upon exercise selection.
- **Architecture & Build:** 
    - Migrated `WorkoutScreen` reordering to the standard `onReorder` callback for Flutter Stable compatibility.
    - Added `android.builtInKotlin` and `android.newDsl` to `gradle.properties` for Flutter's built-in Kotlin migration.
    - Bumped min Flutter SDK to `3.41.0` and updated internal dependencies (`analyzer`, `meta`, `vm_service`, `motor`, `stupid_simple_sheet`).
- **Cleanup & Polish:** 
    - Updated UI components (`ProfileHeader`, `BodyMetricsModal`, `ThemeSettingsModal`) for improved spacing and aesthetics.
    - Standardized choice chip styling by removing redundant text styles.
    - Enhanced visual elements, including exercise name gradients for better contrast and adding new icons to `MenuModal`.
    - Corrected various typos and refined title labeling across modals.

## [0.0.5] - 2026-04-13
- **Cleanup & Maintenance:** Removed `flutter_animate` and `flutter_shaders` to streamline dependencies. Updated project version to 0.0.5+51 and refined exercise result card styling.

## [0.0.5] - 2026-04-09
- **Notification Service:** Implemented a new foreground notification service for more reliable background timers, including integrated state management for live workout tracking.
- **Code Quality:** Applied widespread linting fixes, cleaned up imports, and improved documentation and comment clarity across timer and notification services.

## [0.0.5] - 2026-04-08
- **Background Reliability:** Replaced legacy activity tracking permissions with battery optimization requests to improve timer stability. Added support for foreground data synchronization.
- **Documentation:** Added a comprehensive `PRIVACY_POLICY.md` and polished `README.md`, `CONTRIBUTING.md`, and `LICENSE.md` for better clarity and professional presentation.

## [0.0.4] - 2026-04-06
- **Architecture Refactor:** Migrated timer/notification logic from exact alarms to a robust Foreground Service architecture.
- **Data & Permissions:** Integrated `FlutterSecureStorage` for permission management and added granular notification controls within app settings.
- **Efficiency:** Reduced notification update frequency for high-precision timers to optimize performance.

## [0.0.4] - 2026-04-05
- **Background Timers:** Enhanced notification system to trigger only when the app is in the background. Improved audio playback reliability by standardizing on `.wav` format.
- **Exercise Features:** Added Cardio Exercise and Rest Timer services, along with duration picker modals for improved workout tracking.

## [0.0.4] - 2026-04-04
- **Exercise Tracking:** Added support for tracking repetitions in Cardio exercises.
- **UI & UX:** Introduced a toggleable grid/list view for exercise search results.
- **Service Decoupling:** Refactored architecture to separate data persistence (`HiveService`), user settings (`SettingsService`), and body metrics from the core `WorkoutService`.

## [0.0.4] - 2026-04-03
- **Timer Enhancements:** Introduced `StopwatchTimerModal` for manual duration entry and improved timer responsiveness.
- **Nostr Integration:** Implemented lazy initialization for Nostr services to improve app startup and performance.

## [0.0.4] - 2026-04-02
- **Workout Management:** Implemented the workout summary modal with copy and delete functionality.

## [0.0.4] - 2026-03-31
- **UI Overhaul:** Redesigned `SearchScreen` using `SliverAppBar` and introduced a new `BodyMetricsModal` for tracking health data like BMI and body fat using the Gallagher formula.
- **Offline Reliability:** Added `ConnectivityService` to ensure the app handles offline states gracefully.

## [0.0.4] - 2026-03-29
- **Feed Interaction:** Enhanced `CommentModal` with loading states to improve feedback during comment submission and prevent duplicate posts.

## [0.0.4] - 2026-03-28
- **Nostr Integration:** Launched a new comment system for the workout feed, including post/reply capabilities and expanded user profiles.

## [0.0.4] - 2026-03-25
- **Body Tracking:** Introduced comprehensive body metrics tracking (BMI, body fat) with historical visualization charts.
- **Onboarding:** Added a polished onboarding flow to introduce app features and privacy commitments.

## [0.0.4] - 2026-03-24
- **Architecture:** Refactored core services into singletons and modularized signals into standalone files for better maintainability.
- **Security:** Enhanced Nostr private key security by storing them in secure storage instead of raw memory.

## [0.0.4] - 2026-03-23
- **Performance Tracking:** Implemented a Personal Record (PR) system that detects and celebrates new strength achievements, including 1RM estimates.
- **Calorie Tracking:** Added MET-based calorie estimation for stretching and cardio exercises.

## [0.0.3] - 2026-03-20
- **Branding:** Standardized app icons and splash screens across all platforms (Android, iOS, Web, Windows).
- **Core Features:** Initial implementation of exercise screens (Strength, Cardio, Stretch) and statistics tracking.

## [0.0.2] - 2026-03-18
- **Social Feed:** Introduced a feed feature where users can post workout notes, react to other posts, and manage their own activity logs.

## [0.0.2] - 2026-03-17
- **Nostr Integration:** Initial implementation of Nostr-based decentralized identity and social profiles.

## [0.0.2] - 2026-03-13
- **Media Support:** Added `ImageService` to support capturing and attaching workout photos to log entries.
- **Backup System:** Replaced cloud-sync with a robust local ZIP backup and restoration system using system-native share sheets.

## [0.0.2] - 2026-03-12
- **UI/UX:** Polished the UI with `flex_color_scheme` for dynamic themes, improved modal navigation, and finalized splash screens.

## [0.0.1] - 2026-03-05
- **Project Pivot:** Complete rewrite from PWA to native APK to resolve audio/timer issues on Android.
- **Core Functionality:** Established basic timer services and workout logging capabilities.
