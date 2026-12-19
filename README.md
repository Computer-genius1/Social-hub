# Social Hub — iOS

Native SwiftUI version of the Social Hub Android app: all your social networks in one app, plus **Mega Post** to post the same thing to all of them in one go.

## Features
- **Hub grid**: YouTube, TikTok, Instagram, Twitter / X, Facebook, Discord and Reddit tiles by default, each showing **CONNECTED** once you're signed in. Tap a tile to use that network inside Social Hub. Sign-ins are kept on the device, so you stay logged in.
- **Opening hubs**: by default a tile opens the platform's website inside Social Hub. Turn on **Settings → Hubs → Open in installed apps** to open the platform's own iPhone app when it's installed (Social Hub falls back to the website when it isn't).
- **Tile menu** (the ⌄ button or a long press): open in Social Hub, open the platform's app, open in Safari, move earlier or later, sign out, remove.
- **Add Hub**: Threads, LinkedIn, Bluesky, Pinterest, Twitch, Tumblr, Snapchat, or any website.
- **Mega Post**: type once and pick your hubs. Social Hub then opens each hub's composer in turn. X, Threads, LinkedIn, Bluesky and Reddit open with your text filled in. On Facebook, Instagram, TikTok, Discord, YouTube and custom hubs, tap the post box and Social Hub types your post in (it's also on the clipboard). You tap each site's own Post button, so nothing is posted without you.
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
Each platform's official posting API needs its own developer app, review process and server-side tokens, and some (Instagram, TikTok) don't allow text-only posts at all. So Mega Post uses the sites you're already signed in to instead: it opens each site's compose page (`x.com/intent/post`, `threads.com/intent/post`, `bsky.app/intent/compose`, LinkedIn's share composer, `reddit.com/submit`), fills in your text where the site supports it, and for other sites types the text into the post box you tap (only text areas and rich-text editors, never search or login fields).
