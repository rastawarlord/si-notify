# Start here

The full guide is in the README ([English](../README.md), [简体中文](../README.zh-CN.md)).

How to get back to using SI Notify and adding features. Commands run in the Terminal.

## 1. Check the server

It starts by itself when you sign in.

```bash
cd ~/Documents/si-notify-server && npm run service:status
```

## 2. Get its address

The address changes every time the server restarts.

```bash
grep -o "https://[a-z0-9-]*\.trycloudflare\.com" ~/Library/Logs/si-notify-server.log | tail -1
```

## 3. Connect the app

In SI Notify, keep **Secure (https)**, enter that address and your pairing code, and tap **Connect**.

Later, to follow address changes without typing them: **Settings > Follow address changes**. It posts the address, encrypted, to ntfy.sh.

## 4. Connect the web app on your iPhone

1. Delete the old Home Screen icon.
2. Open the address from step 2 in Safari.
3. Tap **Share**, then **Add to Home Screen**.
4. Open **SI Notify** from the new icon, enter your pairing code, and tap **Enable notifications**.

## 5. Send a test

```bash
~/Documents/si-notify-server/scripts/notify.sh "Hello" "SI Notify works"
```

## 6. Add features

- App: `~/Documents/SI Notify`, Xcode project `SINotify.xcodeproj`.
- Server: `~/Documents/si-notify-server`.
- Every test: `python3 scripts/test.py` in the app folder (about an hour on this Mac).
- New text in the app also needs Chinese: add it to `scripts/strings.py`.
- Changes are committed only after you try them and say so.

## If you forgot your pairing code

This makes new keys too, so repeat steps 3 and 4 afterwards.

```bash
rm ~/.config/secrets/si-notify.json
```

```bash
cd ~/Documents/si-notify-server && npm run setup
```

```bash
launchctl kickstart -k gui/$(id -u)/local.si-notify.server
```
