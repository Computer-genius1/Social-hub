# Building an installable Social Hub IPA

The regular iOS Build Check creates an unsigned simulator app. It is not an installable iPhone IPA.

The **Build signed iOS IPA** workflow creates an ad-hoc signed IPA for physical iPhones. It requires an Apple Developer signing certificate and an ad-hoc provisioning profile that includes the target iPhone's registered UDID.

## Required GitHub Actions secrets

Add these repository Actions secrets under Settings → Secrets and variables → Actions:

- `IOS_CERTIFICATE_BASE64`: base64-encoded Apple Distribution .p12 certificate.
- `IOS_CERTIFICATE_PASSWORD`: password used to export the .p12.
- `IOS_PROVISIONING_PROFILE_BASE64`: base64-encoded ad-hoc .mobileprovision profile.
- `IOS_TEAM_ID`: Apple Developer Team ID.

Do not commit certificates, provisioning profiles, passwords, or private keys to the repository, and do not paste them into chat.

## Provisioning requirements

1. Register the iPhone's UDID in the Apple Developer account.
2. Create an ad-hoc provisioning profile for bundle ID `com.computergenius.socialhub` using the Apple Distribution certificate and include that iPhone.
3. Export the certificate as a password-protected .p12.
4. Base64-encode the .p12 and .mobileprovision files and save the values as the Actions secrets above.
5. Run **Actions → Build signed iOS IPA → Run workflow** on the `ios/ios-15-minimum-support` branch.
6. Download the `SocialHub-iOS-IPA` artifact from the completed run. Install using an appropriate ad-hoc distribution method.

An ad-hoc IPA is only installable on devices included in its provisioning profile. The profile expires and must be renewed when necessary.

## Embedded platform websites\n\nThe dashboard opens the official HTTPS websites for Instagram, X, Facebook, Discord, Reddit, Threads, LinkedIn, TikTok, and YouTube in a full-screen WKWebView. The browser hides the address bar, provides back/forward/reload controls, uses the persistent system website data store, and offers an Open in Safari fallback. Social Hub does not collect or proxy website passwords. Some providers may block authentication in embedded browsers or require Safari; this is controlled by the provider and cannot be bypassed by the app.\n\n## Publishing status

The current iOS composer is still a local demo. Real cross-platform posting needs the actual Social Hub publishing backend/API contract, OAuth authorization flows, platform app registrations and permissions, and server-side token handling. The IPA workflow does not enable publishing by itself.
