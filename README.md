# Social Hub — iOS

Native SwiftUI version of the Social Hub Android app: all your social networks in one app, plus **Mega Post** to post the same thing to all of them in one go.

## Features
- **Hub grid**: YouTube, TikTok, Instagram, Twitter / X, Facebook, Discord and Reddit tiles by default, each showing **CONNECTED** once you're signed in. Tap a tile to use that network inside Social Hub. Sign-ins are kept on the device, so you stay logged in.
- **Opening hubs**: by default a tile opens the platform's website inside Social Hub. Turn on **Settings → Hubs → Open in installed apps** to open the platform's own iPhone app when it's installed (Social Hub falls back to the website when it isn't).
- **Tile menu** (the ⌄ button or a long press): open in Social Hub, open the platform's app, open in Safari, move earlier or later, sign out, remove.
- **Add Hub**: Threads, LinkedIn, Bluesky, Pinterest, Twitch, Tumblr, Snapchat, or any website.
- **Mega Post**: write once (text, up to 4 photos or 1 video, or media with no text), pick your hubs, tap **Post**.
  - **One-tap (instant)**: Bluesky (app password), Mastodon (sign in) and Discord (channel webhook) post straight from Social Hub in the background. Set them up in **Settings → One-tap posting**.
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

Minimum target: iOS 16. CI (`.github/workflows/ios-build.yml`) builds the app for the simulator on every push to `main`.

## How Mega Post works
**Instant posting** uses each network's open API from the phone: the AT Protocol for Bluesky (including Bluesky's video service), the Mastodon API (OAuth sign-in, media upload, then the post), and Discord channel webhooks. Credentials are stored in the iOS Keychain.

**Why the others aren't instant**: Facebook, Instagram, Threads, TikTok and YouTube only allow posting from developer apps they have reviewed and approved (Instagram, for example, also requires a business account and media hosted on a public server), and X charges developers for posting through its API. Until Social Hub has those approvals and a server, Mega Post uses the sites you're already signed in to instead: it opens each site's compose page (`x.com/intent/post`, `threads.com/intent/post`, `bsky.app/intent/compose`, LinkedIn's share composer, `reddit.com/submit`), fills in your text where the site supports it, and for other sites types the text into the post box you tap (only text areas and rich-text editors, never search or login fields). Photos and videos are converted to JPEG/MP4, passed into the page, and set on the site's `<input type=file>` exactly as if you had picked them.
