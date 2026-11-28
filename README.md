# GYMPLY. - The Simple, Private, Local Workout Tracker

[![Status](https://img.shields.io/badge/Status-Open%20Source-blue.svg)](https://github.com/plotsklapps/GYMPLY)
[![License](https://img.shields.io/badge/License-GPL%20v3-blue.svg)](LICENSE.md)
![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20iOS%20%7C%20iPadOS%20%7C%20Web-green)

**GYMPLY. Website:** https://gymply.org

**GYMPLY.** is a straightforward, ad‑free, privacy-first workout tracking application built with Flutter by an independent hobby developer with no profit motive.
Your workout data belongs to you — GYMPLY. **collects no personal data**, requires **no account**, and **runs 100% offline**.
Simplicity and privacy are at the core of everything we do.

**GYMPLY.** also optionally supports the **Nostr protocol** for decentralized workout sharing, as well as optional personal cloud backup sync (**Google Drive** on Android / **Apple iCloud** on iOS & iPadOS) for Supporters.

---

## ✨ Key Features (100% Free & Offline)

### 1. Ultimate Privacy & Offline Use
- **100% Local Storage:** All workout logs, body metrics, photos, and settings stay on your device.
- **No Account Required:** Open the app and start training immediately.
- **Zero Tracking & Zero Ads:** No analytics, no ad SDKs, and no GYMPLY cloud servers - ever.
- **Free Manual Backups:** Export and restore your full workout history and images anytime as a local `.zip` file.

### 2. Comprehensive Exercise Database
- **4000+ Exercises:** Covering **Strength**, **Cardio**, and **Stretch** training.
- **Visual Guidance:** Illustrative images for exercises to help maintain proper form.
- **Unlimited Routines:** Create and organize as many routines as you want — no artificial limits.

### 3. Tracking, Timers & Insights
- **Workout Diary:** Log sets, reps, weights, durations, notes, and workout photos with ease.
- **Built-in Timers:** Total workout timer, rest timer, stopwatch, and (auto-)interval timer with audio ducking, Android foreground notifications, and iOS Live Activities & Dynamic Island support.
- **Visual Statistics:** Personal Records (PRs), weekly/monthly/yearly summaries, body metrics & somatotype, and an interactive muscle group body atlas.

### 4. Optional Nostr Integration
- **Workouts Feed:** An optional decentralized feed for GYMPLY. users, powered by Nostr.
- **Nostr Profile:** Customize your profile and share workouts on your own terms.
- **Secure Key Storage:** Your Nostr keys (`npub`/`nsec`) stay securely stored on your device.

### 5. Customization
- **Light & Dark Mode:** Clean Material design built for gym visibility.
- **Free Aesthetics:** Includes **3 primary accent colors** and **3 fonts** out of the box.

---

## 💛 Optional Supporter Perks

All core workout features, timers, statistics, routines, and manual `.zip` backups are **100% free forever**.

If you want to help cover ongoing costs (such as licensing new exercise visuals, Apple Developer Program fees, and app maintenance), you can optionally become a **GYMPLY Supporter** (monthly or yearly via Google Play or the Apple App Store). Supporters unlock:

- **50+ Themes & 50+ Fonts** for full visual customization.
- **Automatic Cloud Backup Sync** directly to your own personal **Google Drive** (`appDataFolder` on Android) or **Apple iCloud** (private container on iOS/iPadOS) — never on a GYMPLY server.

---

## 🛠️ Technology Stack

- **Framework:** Flutter / Dart
- **Local Storage:** Hive Community Edition
- **State Management:** Signals
- **iOS Native Integrations:** ActivityKit (Live Activities & Dynamic Island), AVFoundation, iCloud Drive (`FileManager` + `NSFileCoordinator`)
- **Android Native Integrations:** Foreground Service, Google Drive `appDataFolder`
- **Optional Decentralized Social:** Nostr (`ndk`)

---

## 🚀 Getting Started

- **Android:** Available on Google Play *(or download the APK from GitHub Releases)*.
- **iOS & iPadOS:** Available via TestFlight / Apple App Store.
- **Web (PWA):** Accessible via your browser: https://wwww.gymply.app

No accounts, no setup — instant start.

---

## 🤝 Contributing

Contributions are welcome!
As an open‑source project focused on simplicity and privacy, contributions that enhance functionality without compromising the local‑first philosophy are highly appreciated.
Please read our **[Contribution Guidelines](CONTRIBUTING.md)** for details on how to submit pull requests.

---

## 📄 License, Policies & Assets Scope

- **Source Code License:** Released under the **GNU General Public License v3.0 (GPLv3)** — see **[LICENSE.md](LICENSE.md)**.
- **Privacy Policy:** See **[PRIVACY_POLICY.md](PRIVACY_POLICY.md)**.
- **Terms of Service:** See **[TERMS_OF_SERVICE.md](TERMS_OF_SERVICE.md)**.

### Important Note on Assets
The source code and underlying logic of **GYMPLY.** are released under GPLv3.
However, the contents of the `/assets/` folder — including all high‑quality exercise images — are **excluded** from the open‑source license. These assets are proprietary and represent a significant investment.

If you fork or copy this repository, you **must** create or acquire your own exercise assets to replace the excluded folder for the application to function fully.

---

## 📞 Contact

For support, questions, or feature requests:

- **Developer:** plotsklapps
- **Email:** plotsklapps@gmail.com
- **X (Twitter):** https://x.com/@plotsklapps
- **Website:** https://plotsklapps.dev
- **GYMPLY. Website:** https://gymply.org
