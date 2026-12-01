# Social Hub — iOS

Native SwiftUI port of Social Hub, with a multi-platform composer designed to publish one post to several connected social accounts from a single action.

## Project status
- Native SwiftUI app foundation and navigation.
- Dashboard, account connections, composer, activity, and settings views.
- Multi-post composer supports selecting multiple platforms and one **Post to selected** action.
- Publishing adapters are intentionally marked as integration work: no live social API credentials or backend endpoints are available in this repository yet. Demo mode never claims to have published a real post.

## Setup
Open `SocialHub.xcodeproj` in Xcode (project generation is planned using XcodeGen; see `project.yml`). Minimum target: iOS 16. SwiftUI.

## Publishing architecture
The composer creates a single post draft with selected destinations. A future backend/API adapter should fan that draft out to each destination, report per-platform success/failure, and support retrying failed destinations without duplicating successful posts. Credential storage should use Keychain; secrets must never be committed.

## Screens
Dashboard · Accounts · Create · Activity · Settings

This is an initial native implementation. Screenshots and Android source are not available in the repository yet, so visual parity and exact feature parity will be refined when those materials are available.
