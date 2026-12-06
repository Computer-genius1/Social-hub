# Social Hub — iOS

A native SwiftUI iOS companion for Social Hub, designed around a clean dashboard for accessing social platforms and managing post drafts.

## Project status

- Native SwiftUI app with Home, Accounts, Create, Activity, and Settings tabs.
- Dashboard opens Instagram, X, Facebook, Discord, Reddit, Threads, LinkedIn, TikTok, and YouTube.
- Each destination opens in a full-screen embedded WebKit browser with native navigation controls and an Open in Safari fallback. Hub tiles use a clean, app-style design without website prompt labels.
- Accounts stores editable local profile details; it does not claim to authenticate with the social networks.
- Create supports reusable local drafts, destination selection, and up to four attached photos.
- Activity displays local preview history and supports deleting entries.
- Appearance and Incognito preferences are stored locally.
- Mega Posting is the one preview-only feature; it simulates a publishing flow and does not send posts.
- Minimum deployment target: **iOS 16.0**.

## Supported iPhones

The project targets iOS 16.0 and later. Compatible devices start with iPhone 8, iPhone 8 Plus, and iPhone X, as well as newer supported iPhone models. iPhone 6s and iPhone 7 are not supported because they cannot run iOS 16. Compatibility should be verified on physical devices as well as simulators.

## Build the app

The private repository includes a GitHub Actions workflow named **Build unsigned iOS IPA**. It generates the Xcode project with XcodeGen, builds for physical iPhones, and uploads an unsigned IPA artifact. The artifact must be signed before it can be installed on a device.

See [the iOS IPA build guide](docs/IOS-IPA-BUILD.md) for the exact download and signing notes.

To build locally:
1. Install [Xcode](https://developer.apple.com/xcode/) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).
2. From the repository root, run `xcodegen generate`.
3. Open `SocialHub.xcodeproj` in Xcode.
4. Select an iPhone simulator or a properly provisioned device and build/run.

## Multi-post publishing roadmap

The intended workflow is to compose once, select multiple destinations, and publish with one action. Actual publishing is not implemented in this iOS preview. A production implementation needs platform-approved API access, authorization flows, secure token handling, per-destination results, and retry/idempotency handling. Website access does not provide those publishing capabilities.

## Privacy and local data

Local profile details, draft content, selected destinations, attached photos, activity history, appearance, and privacy preferences are stored on-device. Social Hub does not claim to collect platform passwords or to publish through the current preview.
