# Notes for App Review (paste into "App Review Information → Notes")

Social Hub is a social-media companion with three features of its own, beyond opening
websites:

1. Mega Post — write one post (text, up to 4 photos or a video) and send it to several
   networks at once. Bluesky, Mastodon and Discord (channel webhook) post directly
   through their public APIs. For other networks the app opens each network's own
   compose page with the text filled in and the media attached, and the person taps
   that site's Post button.
2. Digital wellbeing — daily time limit, hourly break reminders, Bedtime Lock, and a
   parental passcode that protects these settings.
3. Passcode Lock — Face ID / Touch ID / device passcode to open the app, with a
   privacy cover in the app switcher.

No account is needed to try it. To see Mega Post without signing in anywhere:
open Mega Post (bottom-right tile on the home screen), type some text, keep the
default destinations and tap Post; each site then opens its own page.

To try instant posting without any account, use Discord: create a webhook in any test
server (Server Settings → Integrations → Webhooks → Copy Webhook URL) and paste it in
Settings → One-tap posting → Discord.

The tiles use neutral icons; the app doesn't use other companies' logos. Social
Hub isn't affiliated with any network. Sign-in happens on each network's own website
(or, for Mastodon, through ASWebAuthenticationSession). Sign-ins and tokens stay on the
device (Keychain). The app has no server and collects no data.
