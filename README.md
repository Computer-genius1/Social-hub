# Social Hub — iOS

Native SwiftUI version of the Social Hub Android app: all your social networks in one app, plus **Mega Post** to post the same thing to all of them in one go.

## Features
- **Matches the Android app**: same app icon, Aurora launch splash, welcome screen, tile colours and logos (TikTok in colour), "● SIGNED IN / ○ NOT SIGNED IN" labels, purple close button, Mega Post rows and checkboxes, Settings order, and the "TIME FOR BED" screen. The design comes from the Android Social Hub app (Socialhub2).
- **iPhone and iPad** in one app. On iPad the hub grid fits more tiles across, every orientation and Split View work, and hubs load the full websites (like Safari on iPad).
- **Hub grid**: YouTube, TikTok, Instagram, Twitter / X, Facebook, Discord and Reddit tiles by default, each showing **CONNECTED** once you're signed in. Tap a tile to use that network inside Social Hub. Sign-ins are kept on the device, so you stay logged in.
- **Opening hubs**: by default a tile opens the platform's website inside Social Hub. Turn on **Settings → Hubs → Open in installed apps** to open the platform's own iPhone app when it's installed (Social Hub falls back to the website when it isn't).
- **Full-screen hubs**: a hub fills the whole screen. The only control is a floating **✕** in the bottom-right corner: tap it to close, hold it for Back, Forward, Reload, Home, Open in Safari, Copy link and Sign out, or drag it to any corner (it remembers where you put it).
- **Official logos** on every tile. Drag a tile onto another to reorder.
- **Tile menu** (the ⌄ button or a long press): open in Social Hub, open the platform's app, open in Safari, move earlier or later, sign out, remove.
- **Add Hub**: Threads, LinkedIn, Bluesky, Pinterest, Twitch, Tumblr, Snapchat, or any website.
- **Mega Post**: write once (text, up to 4 photos or 1 video, or media with no text), pick your hubs, tap **Post**.
  - Every post with text ends with a "This post was made with Social Hub" line, added after your text. Media-only posts get no text.
  - **One-tap (instant)**: Bluesky (app password), Mastodon (sign in), Discord (channel webhook), X, YouTube, TikTok (videos) and Instagram (videos, as Reels) post straight from Social Hub in the background. Set them up in **Settings → One-tap posting**. X, YouTube, TikTok and Instagram need your own free developer app (the in-app setup screens walk through it; see below).
  - **Every other hub** opens one after another with everything loaded: the text is filled in (by link on X, Threads, LinkedIn, Bluesky and Reddit, or typed in when you tap the post box elsewhere), and photos or videos are attached to the site's upload box automatically. YouTube and TikTok open their video uploaders. You tap the site's own Post button.
- **Settings**, like the Android app:
  - Digital Wellbeing: daily app time limit (0 means no limit), with today's usage.
  - Wellness: hourly stretch break reminders.
  - Parental Controls: 4-digit parental passcode (stored hashed in the Keychain) and Bedtime Lock with start and end times. Once a passcode is set, these settings, and skipping a time limit or bedtime, need it.
  - Security & Privacy: Passcode Lock (Face ID, Touch ID or the iPhone passcode) and "Sign out of all hubs".

## Build
1. Install [Xcode](https://developer.apple.com/xcode/) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
2. From the repository root, run `xcodegen generate`.
3. Open `SocialHub.xcodeproj`, choose your team under Signing & Capabilities, pick an iPhone or simulator, and run.

Minimum target: iOS 16 (iPhone and iPad).

## Test on your iPhone (IPA from GitHub Actions)
To save macOS build minutes, **iOS IPA** (`.github/workflows/ios-ipa.yml`) runs only when you start it: Actions tab → **iOS IPA** → **Run workflow**. Open the finished run and download the artifact under **Artifacts** (GitHub delivers it as a .zip; unzip it to get the .ipa).

- **SocialHub-unsigned.ipa** is always built. iPhones only run signed apps, so install it with a sideloading tool that signs it with your Apple ID, such as [Sideloadly](https://sideloadly.io) (Mac/Windows) or [AltStore](https://altstore.io). With a free Apple ID the app works for 7 days before it needs re-signing. Some tools change the bundle ID while signing; if they do, use the changed ID in the YouTube and Instagram developer setups.
- **SocialHub-signed.ipa** is built too when you add these repository secrets (Settings → Secrets and variables → Actions): `BUILD_CERTIFICATE_BASE64` (your .p12 certificate, base64), `P12_PASSWORD`, `BUILD_PROVISION_PROFILE_BASE64` (a .mobileprovision for `com.computergenius.socialhub` that includes your iPhone's UDID, base64) and optionally `EXPORT_METHOD` (`development`, `ad-hoc` or `app-store`). It needs a paid Apple Developer account. CI (`.github/workflows/ios-build.yml`) builds and tests the app on an iPhone simulator on every push to `main` (not for README-only changes; a newer push cancels an older build). The iPad tests run only when you start **iOS Build Check** by hand with **Also run the iPad tests** ticked.

## How Mega Post works
**Instant posting** uses each network's open API from the phone: the AT Protocol for Bluesky (including Bluesky's video service), the Mastodon API (OAuth sign-in, media upload, then the post), and Discord channel webhooks. Credentials are stored in the iOS Keychain.

**X** uses the X API v2 (OAuth 2.0 with PKCE, chunked media upload, then `POST /2/tweets`). Create an app at developer.x.com with Read and write permission, type Native App, callback `socialhub://x-auth`, and paste its OAuth 2.0 Client ID into Social Hub. Posting must be included in your X developer plan or credits.

**YouTube** uses the YouTube Data API v3 resumable upload. In Google Cloud, enable the YouTube Data API v3, set the audience to External with yourself as a test user, create an iOS OAuth client for bundle ID `com.computergenius.socialhub`, and paste its Client ID. Until Google verifies the project, uploads are private (change them in YouTube Studio), Testing-mode sign-ins last 7 days, and the default quota allows about 6 uploads a day.

**TikTok** uses the Content Posting API (Direct Post) with file upload. Create an app on TikTok for Developers with Login Kit and Content Posting API (Direct Post on), scopes `user.info.basic` and `video.publish`, an https redirect URI (Social Hub catches it in its sign-in sheet, so the page never has to exist), and your account as a sandbox target user. Paste the client key and secret. Until TikTok audits the app, posts must go to a private account with "Only me" visibility. The client secret is stored in the Keychain, which is fine for personal use; an App Store release should exchange tokens on a server.

**Instagram** uses the Instagram Graph API through Facebook Login: a Reel container with `upload_type=resumable`, the video uploaded to `rupload.facebook.com`, then `media_publish`. It needs a Business or Creator Instagram account linked to a Facebook Page, and a Meta Business app with the Instagram product and the iOS platform (bundle ID `com.computergenius.socialhub`). Development mode works for accounts with a role on the app. Photo posts still open the site, because the API only accepts photos from a public URL.

**Why the others aren't instant**: Facebook (personal profiles) and Threads only allow posting from developer apps they have reviewed and approved, and TikTok and Instagram photo posts need the photos on a public web server. Until Social Hub has those approvals and a server, Mega Post uses the sites you're already signed in to instead: it opens each site's compose page (`x.com/intent/post`, `threads.com/intent/post`, `bsky.app/intent/compose`, LinkedIn's share composer, `reddit.com/submit`), fills in your text where the site supports it, and for other sites types the text into the post box you tap (only text areas and rich-text editors, never search or login fields). Photos and videos are converted to JPEG/MP4, passed into the page, and set on the site's `<input type=file>` exactly as if you had picked them.

## Security and privacy
- Mega Post only types text into, and attaches photos and videos to, pages on the hub's own websites. A page on any other site gets nothing.
- Links that would open another app ask first. Site pop-ups (alerts, confirmations) show as normal iOS alerts.
- One-tap tokens and the parental passcode hash are kept in the Keychain on this device only, and are cleared on the first launch after a fresh install.
- The parental passcode allows five wrong tries, then waits (30 seconds, doubling up to 15 minutes). Turning the clock back doesn't reset the daily time limit.
- With Passcode Lock on, the app switcher shows a lock screen instead of your feeds.
- Copied text and links stay on this iPhone (no Universal Clipboard) and clear themselves after 30 minutes.
- Custom hubs and Bluesky servers must use https.

## Tests
CI builds the app, launches it in a simulator to catch launch crashes, and runs UI tests (`SocialHubUITests`) that open each main screen and open and close a hub with the floating ✕. Run them locally with `xcodebuild test -scheme SocialHub -destination 'platform=iOS Simulator,name=iPhone 16'`.

## Trademarks
Platform logos come from [Simple Icons](https://simpleicons.org) (CC0). The logos and names are trademarks of their owners; Social Hub isn't affiliated with or endorsed by them.

## Publishing to the App Store
**With Xcode on a Mac:** `brew install xcodegen`, clone the repository, run `xcodegen generate`, open `SocialHub.xcodeproj`, sign in under Xcode → Settings → Accounts, pick **Any iOS Device**, then **Product → Archive** → **Distribute App** → **App Store Connect** → **Upload**. Archive uses the `AppStore` configuration, which builds the App Store version automatically; the team (3P76TZ5MC4) is already set.

See `AppStore/` for the listing text, notes for App Review and the privacy policy page. The **App Store** workflow (`.github/workflows/app-store.yml`, started by hand) builds the App Store version, signs it with an App Store Connect API key and uploads it to TestFlight, and can take the store screenshots. The App Store version (compilation condition `APP_STORE`, see `SocialHub/StoreBuild.swift`) uses neutral tile icons and app icon instead of the platforms' logos, and offers one-tap posting only for Bluesky, Mastodon and Discord, because App Review rejects other companies' logos and setup steps that need a developer account. Sideloaded builds are unchanged.

