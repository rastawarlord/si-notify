# Changelog (iPhone app)

## 2026-12-04

- Messages: a **Messages / Archive / Trash** switch replaces the two toolbar buttons. Press and hold a message to start selecting; the **…** button holds the actions that press-and-hold used to show. New **Share** and **Copy**. The top bar shows the count with **Select all** and **Cancel**. "Mark read" is now **Acknowledge**, and Archive's "Move to Messages" is now **Restore**, to match the web page. Delete forever says how many and that it cannot be undone. Message text is no longer selectable by itself; use **Copy**.
- Documents: a plan for two-way messages (not built) and a list of useful skills; the last GitHub checkout step moved to v7.
- Tests: the address screen test scrolls to the row it checks; the test simulator no longer runs photo analysis; `SI_TEST_DEVICE` runs a second test run on its own simulator and folder.
- Security: no redirect is followed (it could carry the pairing code elsewhere); the saved code stays on this device; `SECURITY.md` added; new pairing codes need 8 characters.
- A full GitHub pipeline: lint, unit tests, screen tests, release build, releases from version tags, CodeQL security scan, Dependabot. Fixed a check that could not fail: a committed signing team went unnoticed.
- Simplified Chinese throughout the app, including the permission question. Chinese guide: `README.zh-CN.md`.
- Pin messages (kept at the top, safe from Clear all and the inbox limit), archive them, mute senders and set quiet hours.
- Select one or many messages to mark read, pin, archive or delete. Swipe and press-and-hold for single messages.
- Search and filter in Trash and Archive too; while filtering, only the shown messages are restored or deleted.
- Lighter on the device: check history appends one line per check, and the tunnel animation stops in Low Power Mode.
- **Settings > Feedback** opens a bug report or feature request on GitHub; GitHub Actions labels and answers it.
- Detailed README.
- Search and filter in Messages: search the title, text and sender, show unread only or one sender. While filtering, **Select all**, **Mark shown read** and **Clear shown** leave hidden messages alone. Clearing part of the list needs a server with a Trash.
- `docs/test-cases.md` lists what each feature should do and what checks it.

## 2026-12-03

- Select one or more messages, in any order, in Messages (**Mark read**, **Delete**) and in Trash (**Restore**, **Delete forever**). Deleting unread ones asks first. Very long lists are sent to the server in parts.
- A calendar button on **Last checked** lists the checks of any day in the last 30.
- A small pipe image on Home's Tunnel line: green up, orange interrupted, red down, with moving dots that follow the traffic.
- Trash: deleted and cleared messages are kept 30 days. **Undo** after deleting, **Restore**, **Restore all**, **Delete forever** and **Empty Trash**. Deleting forever warns first. With an older server that has no trash, the app says deletion is permanent.
- Swipe a message left to delete it, right to mark it read.
- The same centered title on every screen. **Mark all read** (was Acknowledge all) and **Clear all** sit under the Messages title.
- Shorter button names: **Connect** on setup, **Follow address changes**, **Search now**, **Replace address**.
- **Clear all** asks first, warns if any message is unread, and moves only the messages it asked about.
- Home shows the server's computer, whether it is being kept awake, and the tunnel's state and last check.
- Settings > **Address finder**, off by default: the app follows the server to a new address, and can ask a quick tunnel for a new one.
- About explains how to start the server with the computer.
- An address that can't be used in **Change address** now shows an alert. The message used to appear below the bottom of the screen.
- Tests: unit and UI tests for the app, and `python3 scripts/test.py` to run everything on a separate simulator.
- Scrolling Home no longer runs the title under the clock and Dynamic Island.
- A rejected pairing code pauses automatic checks. A blocked address shows when it can try again and how to lift the block sooner.
- Settings > Server > **Change address** edits the address and keeps the pairing code.
- A failed secure connection now says it is a TLS error and what to do.
- About explains how AI tools connect.
- Tapping the unread box on Home opens Messages.
- Removed Approved sites. Every link in a message can be tapped and opens straight away: web, email, phone and other protocols.
- A **Secure (https) / Unsecured (http)** choice on setup and in Settings. Switching in Settings keeps the address and pairing code.
- Links in messages can be tapped only for `https` addresses on sites added in Settings > **Approved sites**, and show the full address before opening. IP addresses, look-alike (non-ASCII) names, embedded user names and other ports stay off.
- The **SI Notify** title on the setup screen is centered.
- Permissions are explained on the setup screen and in About before anything is requested. Only notifications and local network are used; the unused badge permission was removed. A button opens notification settings if they are off.
- About explains how to set up a secure or an unsecured connection, with the risk.
- Secure by default: an address typed without a scheme is `https`. `http` is used only when typed.
- Secure and unsecure connections are labelled on setup, Home and Settings. Senders and messages that arrived without encryption are marked.
- Settings > **About**: what the app does, version, status colors, and what happens to your information.
- The Home screen shows a one-line version of the unsecure warning. Setup, the confirmation and Settings keep the full text.
- Messages with no body no longer leave an empty line.
- The **SI Notify** title is centered on Home.
- The app accepts any `http://` or `https://` server address. `http` is not encrypted. An address typed without a scheme gets `http` on the home network and `https` elsewhere.
- Settings shows the full server address, including scheme and port.
- An `http` server shows a warning that the connection can't be trusted (setup, Home, Settings), and Save asks for **Connect anyway**.
- The Home screen title is now **SI Notify**.
- Removed demo mode. The app now works only with a real server.
- Phase 1 app: pairing screen, Keychain storage, message list, acknowledge, local test alert.
- On screen the name is **SI Notify**. Folders and code keep the full name.
- Demo mode with sample messages and connections (removed later the same day).
- Fixed: test alerts never appeared because notification permission was not requested.
- Readable message dates and a new app icon.
- Tabs: Home, Messages, Settings. Dark mode by default, with a black launch screen.
- Connection bubbles on Home: initials, status dot (green, yellow, red), sender name, faded Offline state, adjustable offline time.
- Settings > Display & Accessibility: text size, font style, bold, appearance, accent color, high contrast, status symbols, color-blind colors, reduce motion, reset.

Verified in the iOS 26.5 simulator only. Not yet run on a physical iPhone.
