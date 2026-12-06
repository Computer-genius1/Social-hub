# iOS 15 compatibility and device support

## Target

- Minimum deployment target: **iOS 15.0**.
- Oldest intended iPhone: **iPhone 6s** (A9, 2 GB RAM).
- Newest intended iPhone: **iPhone 18 Pro Max**, plus future iPhone models where the installed iOS version is supported.
- The deployment target is an OS minimum, not a promise that a newer iPhone can be downgraded to iOS 15. Newer models run Social Hub on the iOS versions they support.

## Compatibility rules

1. Prefer APIs available in iOS 15 when an equivalent exists.
2. For APIs introduced after iOS 15, use `if #available(iOS 16.0, *)` and provide a working iOS 15 fallback.
3. Do not use `NavigationStack` as the only navigation implementation; use `NavigationView` for the iOS 15 baseline.
4. Use `PHPickerViewController` through `UIViewControllerRepresentable` for multi-image selection on iOS 15. Do not depend on SwiftUI `PhotosPicker`, which requires iOS 16.
5. Avoid unguarded iOS 16-only SwiftUI modifiers such as `scrollContentBackground`.
6. Keep layouts adaptive for 4.7-inch screens and safe areas. Avoid assuming Dynamic Island, Face ID, a particular screen size, or a particular camera layout.
7. Keep memory use modest: load image assets on demand, resize previews, and avoid retaining unnecessary full-resolution images.
8. Use feature detection and graceful fallbacks rather than checking device model names.

## Device validation

Before calling iOS 15 support complete, build and test on:
- iPhone 6s / iOS 15.8.x (or the latest iOS 15 release available to the test device).
- A small-screen device at 4.7 inches.
- At least one current iPhone simulator running the newest supported iOS SDK.
- A current Pro Max-sized simulator, including safe-area and Dynamic Island layout checks.

Test navigation, draft persistence, photo selection, keyboard behavior, scrolling, dark mode, and accessibility text sizes.

## Current implementation notes

- The XcodeGen deployment target is set to iOS 15.0 in `project.yml`.
- Navigation containers use the iOS 15-compatible `NavigationView`.
- Photo selection uses the iOS 14+ Photos picker controller, which is available on iOS 15.
- The UI remains a preview: account authorization and live multi-platform publishing are not implemented. Do not describe demo actions as real publishing.

## Completion criteria

The deployment setting alone does not prove compatibility. iOS 15 support is complete only after the full source has been audited for newer API usage, an iOS 15 build succeeds, and core flows are exercised on an iOS 15 device or simulator.
