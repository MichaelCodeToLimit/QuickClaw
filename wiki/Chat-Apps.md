# Connecting a chat app

Pick **Add a chat app** in Simple mode (or choose apps in Advanced mode). QuickClaw prints the exact steps for your app **before** anything is created, so you can get your token ready while the models are tested. OpenClaw then asks for the token itself.

> These steps were written from each app's public setup pages and OpenClaw's own prompts. They have not been tested against real accounts yet (see [What Is Verified](What-Is-Verified.md)).

QuickClaw asks for each token itself and hands it to OpenClaw, so you never see OpenClaw's own long setup screens for these five apps.

## Telegram (about 1 minute)
1. Open Telegram, search for **@BotFather** (blue tick), press Start.
2. Send `/newbot`.
3. Type a display name, then a username that ends in `bot`.
4. Copy the token BotFather sends (looks like `123456789:ABCdef...`).
5. Paste it when QuickClaw asks.
6. Open your bot in Telegram, press Start and say hi.

## Discord (about 5 minutes)
1. <https://discord.com/developers/applications> → **New Application**.
2. **Bot** tab → **Reset Token** → copy it.
3. Turn on **Message Content Intent**, Save.
4. **OAuth2 → URL Generator**: tick `bot`, then View Channels, Send Messages, Read Message History.
5. Open the generated link, choose your server, **Authorize**.
6. Paste the token when QuickClaw asks.

## Slack (about 10 minutes)
1. <https://api.slack.com/apps> → **Create New App → From scratch**.
2. **Socket Mode** on; create an app-level token with `connections:write` (starts `xapp-`).
3. **OAuth & Permissions → Bot Token Scopes**: `chat:write`, `app_mentions:read`, `im:history`, `im:read`, `im:write`, `channels:history`.
4. **Install to Workspace**; copy the Bot User OAuth Token (starts `xoxb-`).
5. **Event Subscriptions** on; subscribe to `app_mention` and `message.im`.
6. **App Home**: allow messages from the Messages tab.
7. Paste both tokens when QuickClaw asks.

## WhatsApp (QR code)
No token. QuickClaw installs the WhatsApp add-on for OpenClaw (from npm, as OpenClaw itself offers), creates the agent, starts the Gateway and runs `openclaw channels login --channel whatsapp`, which shows a **QR code in the window**.
1. Phone: **Android** three dots → Linked devices → Link a device. **iPhone** Settings → Linked devices → Link a device.
2. Scan the QR code on screen and wait for "linked".
3. If the QR code looks broken, make the window bigger and run the command again.

## Signal (about 10 minutes)
OpenClaw uses `signal-cli`.
1. Install `signal-cli` and Java (<https://github.com/AsamK/signal-cli>). A spare number is best.
2. Run `signal-cli link -n QuickClaw`; it prints a link or QR code.
3. Phone: Signal → Settings → Linked devices → **+** → scan.
4. Enter the linked phone number when QuickClaw asks.

Other apps (iMessage, Matrix, Teams, Google Chat, LINE, IRC, Mattermost) are available in Advanced mode; for those, OpenClaw's own screens ask for what each needs. Docs: <https://docs.openclaw.ai>.
