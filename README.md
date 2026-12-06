# Social Hub — iOS

Native SwiftUI port of Social Hub, with a multi-platform composer designed to prepare one post for several selected social destinations from a single action.

## Project status
- Native SwiftUI app foundation and navigation.
- Dashboard, full-screen platform websites, account profiles, multi-post composer, activity, and settings screens.
- Composer supports reusable local drafts, up to four attached photos, destination selection, and a preview-only Mega Posting action.
- Mega Posting is intentionally preview-only. All other implemented app features operate locally without requiring a third-party service.
- iOS 15.0 is the minimum deployment target. Compatibility work uses iOS 15 APIs and guarded newer-OS enhancements.

## Supported iPhone range
The dashboard opens Instagram, X, Facebook, Discord, Reddit, Threads, LinkedIn, TikTok, and YouTube in a full-screen WKWebView with no visible address bar. Navigation controls and an Open in Safari fallback are provided. Website cookies use the persistent iOS website data store. Some providers, notably Google sign-in, may require Safari and can refuse embedded web views.\n\nThe goal is to support iPhone 6s and newer, including the latest iPhone models, provided the device is running a compatible iOS version. The iPhone 6s can run iOS 15; newer iPhones run the app on the iOS versions supported by those devices. This does not mean newer devices can or should run iOS 15.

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

Local profile details, draft text, selected destinations, attached photos, activity history, appearance, and privacy preferences are stored on-device. Real social-network authorization and publishing are intentionally outside the preview scope; Mega Posting remains a simulation.
