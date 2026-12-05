# Social Hub — iOS

Native SwiftUI port of Social Hub, with a multi-platform composer designed to prepare one post for several selected social destinations from a single action.

## Project status
- Native SwiftUI app foundation and navigation.
- Dashboard, accounts, multi-post composer, activity, and settings screens.
- Composer supports selecting multiple destinations and a single **Post to selected** action.
- Publishing is demo-only until the Social Hub backend/platform connectors are configured. It never falsely reports that a real post was sent.
- iOS 15.0 is the minimum deployment target. Compatibility work uses iOS 15 APIs and guarded newer-OS enhancements.

## Supported iPhone range
The goal is to support iPhone 6s and newer, including the latest iPhone models, provided the device is running a compatible iOS version. The iPhone 6s can run iOS 15; newer iPhones run the app on the iOS versions supported by those devices. This does not mean newer devices can or should run iOS 15.

See [iOS 15 compatibility notes](docs/IOS15-COMPATIBILITY.md) for API and testing requirements.

## Generate and open the Xcode project
1. Install [Xcode](https://developer.apple.com/xcode/) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).
2. From the repository root, run `xcodegen generate`.
3. Open the generated `SocialHub.xcodeproj` in Xcode.
4. Select an iPhone simulator or device and build/run.

Minimum target: **iOS 15.0** (configured in `project.yml`).

## Multi-post publishing design
- Create one draft, select several destination platforms, tap the publish action once.
- A backend adapter fans out the draft to each destination and returns per-platform statuses.
- Store credentials securely (Keychain or server-side token storage); never commit secrets.
- Use an idempotency key and destination-specific retry logic so retrying failures does not duplicate successful posts.

## Screens
Dashboard · Accounts · Create · Activity · Settings

This is the initial native implementation. Android screenshots/source and API details are not present in this repository yet, so exact parity and live integrations are future work.
