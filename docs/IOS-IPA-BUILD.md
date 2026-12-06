# Building Social Hub for iPhone

## Current automated build

The repository currently provides the **Build unsigned iOS IPA** GitHub Actions workflow. It builds the SwiftUI app for physical iPhones with code signing disabled and uploads an artifact named `SocialHub-Unsigned-iOS-IPA`.

1. Open the private repository on GitHub.
2. Select **Actions → Build unsigned iOS IPA**.
3. Choose **Run workflow** and select the existing iOS development branch, or let a push to that branch trigger the workflow.
4. Wait for the run to complete successfully.
5. Open the run's **Artifacts** section and download `SocialHub-Unsigned-iOS-IPA`.
6. Extract the downloaded ZIP to obtain `SocialHub-unsigned.ipa`.

The workflow uses Xcode 27.2 / iOS 27.2 SDK and generates the Xcode project from `project.yml` using XcodeGen. The app's minimum deployment target is iOS 16.0.

## Signing and installation

The generated IPA is **unsigned**. It is not ready to install directly on an iPhone. To install it, it must first be signed with a valid Apple signing identity and provisioning profile, or processed using a compatible sideloading workflow. An ad-hoc signed build must include the target device in its provisioning profile. Do not commit certificates, provisioning profiles, passwords, or private keys to this repository.

The current repository workflow does not create a signed IPA and does not require signing secrets.

## Included app functionality

The native SwiftUI app includes:
- Home dashboard with Instagram, X, Facebook, Discord, Reddit, Threads, LinkedIn, TikTok, and YouTube destinations.
- Full-screen embedded WebKit browser presented as a full-screen app view, with native back/forward/reload controls, persistent website data store, and an Open in Safari fallback.
- Hub tiles show only the platform identity and icon, without the small “Open Website” caption.
- Local account/profile details.
- Post composer with destination selection, up to four photos, and reusable local drafts.
- Local activity history, Incognito Mode, appearance settings, help, and privacy information.

Some social providers may block authentication in embedded browsers or require Safari. That behavior is controlled by each provider; the app cannot bypass those restrictions.

## Publishing status

Mega Posting is currently a local preview/simulation only. It does not publish content to social networks. Real cross-platform publishing requires each platform's permitted API access and authorization, plus a secure publishing implementation. Opening a platform's website in the browser is separate from API-based account linking or publishing.
