# SI Notify (iPhone app)

[![Pipeline](https://github.com/rastawarlord/si-notify/actions/workflows/ci.yml/badge.svg)](https://github.com/rastawarlord/si-notify/actions/workflows/ci.yml) [![Security scan](https://github.com/rastawarlord/si-notify/actions/workflows/codeql.yml/badge.svg)](https://github.com/rastawarlord/si-notify/actions/workflows/codeql.yml)

[简体中文](README.zh-CN.md)

## About

SI Notify is a free iPhone app that tells you what your AI assistants, agents and scripts are doing while you are away from the keyboard. **SI** stands for **Super Intelligence**: Super Intelligence Notifications.

### Why it exists

Long jobs rarely finish while you are watching. A coding assistant may be refactoring on one computer, a test run grinding away on another, and an overnight script waiting for an answer on a third. Checking each one wastes time, and missing a failure wastes even more. SI Notify gathers those reports in one place, so you learn that something finished, broke or needs you, and can get on with your day in between.

### How it works

Your tools send a short message to a small server that runs on your own computer. The server keeps the messages and your iPhone reads them over a secure connection. There is no company account in the middle and nothing to subscribe to. Anything able to run a command or make a web request can report in, so the app is not tied to any single AI vendor. A command line sender and a connector for AI apps that accept MCP servers are included with the server.

### What you see

- **Home** shows how many messages are unread, a status bubble for each tool that reports in (green for working or done, yellow for waiting on you, red for an error), and whether your server, computer and secure tunnel are healthy. A calendar keeps the history of connection checks.
- **Messages** lets you mark messages read, pin the important ones, select several at once, archive, delete, search and filter. Deleted messages wait in Trash for 30 days, and Undo covers slips.
- **Settings** covers the server connection, text size, fonts, colors, contrast and motion, muted senders and quiet hours, test alerts, and how to send feedback.

### Safety first

Connections use `https` unless you deliberately choose otherwise, and an unsecured connection is always labelled. A pairing code that you choose protects your messages, and repeated wrong guesses are blocked for hours. The app has no ads, no tracking and no analytics.

### Languages

The app speaks English and Simplified Chinese, following your iPhone's language. Log times are shown in your own time zone.

### Where it stands

This is a young project. The app is not yet on the App Store and has been tested in the iOS Simulator rather than on a physical iPhone. Push notifications inside the native app need Apple's paid developer program, so for now notifications arrive through the server's Home Screen web app. The server has been tested on a Mac; Linux and Windows are supported but untried. Mute and quiet hours apply to the notifications the server sends.

### Join in

SI Notify is open source under the MIT licence. Bug reports, feature ideas, translation corrections and code are welcome from everyone, in English or Chinese. Open an issue on GitHub, or use **Settings > Feedback** inside the app. Please never include your pairing code or server address in a public report.

```
 your tools  ──notify──▶  SI Notify server (your computer)  ◀──https──  SI Notify app (iPhone)
 (any computer)           keeps messages, sends web push              reads, files and manages them
```

## What you need

| Part | Needs |
|---|---|
| Server | A Mac (tested). Linux and Windows are supported but not yet tried. Node 20 or newer, Python 3.8 or newer |
| Secure address | `cloudflared` (free) for a quick tunnel, or your own https address |
| App | iOS 17 or newer. To build it: a Mac with Xcode (built with Xcode 26.5) |

The app is not on the App Store. It has been tested in the iOS Simulator, **not yet on a physical
iPhone**.

## Set it up

### 1. Start the server (once)

```bash
cd ~/Documents/si-notify-server && npm install
```

```bash
npm run setup
```

`setup` asks you to choose a **pairing code** (at least 8 characters). Use a long one: anyone who has it
and your address can read your messages.

```bash
npm run service:install
```

The server now starts when you sign in, restarts if it stops, runs a secure tunnel and keeps the
computer awake. Without the service, run `npm start` and `cloudflared tunnel --url http://127.0.0.1:8787`
in two Terminal windows.

### 2. Find the server's address

```bash
grep -o "https://[a-z0-9-]*\.trycloudflare\.com" ~/Library/Logs/si-notify-server.log | tail -1
```

The address of a quick tunnel changes every time the tunnel restarts. See **Follow address changes** below.

### 3. Build and connect the app

1. Open `SINotify.xcodeproj` in Xcode.
2. Once: **Xcode > Settings > Components**, install the iOS platform.
3. Choose a simulator or your iPhone and press **Run**. On an iPhone, choose your Apple ID under
   **Signing & Capabilities** first.
4. In the app keep **Secure (https)**, enter the address and your pairing code, and tap **Connect**.

### 4. Get notifications on the iPhone

The app itself does not yet receive push notifications (that needs Apple's paid developer program). Until
then the server's web page delivers them:

1. Open the server address in Safari on the iPhone.
2. Tap **Share**, then **Add to Home Screen**.
3. Open **SI Notify** from the new icon, enter the pairing code, tap **Enable notifications** and allow them.

### 5. Send a test

```bash
~/Documents/si-notify-server/scripts/notify.sh "Hello" "SI Notify works"
```

To connect AI tools (Claude Code, apps that accept MCP servers, Gemini CLI, Codex, a custom GPT, any
script), see **Connect AI assistants and agents** in the server's README.

## How to use the app

Three tabs: **Home**, **Messages** and **Settings**. The app asks the server for news every 20 seconds
while it is open. Pull any list down to ask right away.

### Home

| What you see | What it means | What you can do |
|---|---|---|
| The big number | Unread messages | Tap the box to open Messages |
| **Connections** | One bubble for each tool that reports with a name: initials, a status dot and the status in words | Names a tool chose; nothing to set up |
| Green / yellow / red dot | OK or working / waiting for you / error | |
| A faded bubble, **Offline** | Not heard from for 30 minutes | Change the time in **Settings > Show offline after** |
| **Not secure** under a bubble | That tool reached the server without encryption | Point it at the https address |
| **Server status** | Whether the connection is secure and working | |
| **Computer** | The server's computer, and whether it is being kept awake | |
| **Tunnel** | Up, Starting or Down, with the time checked. The small pipe's dots follow the traffic; they stop with Reduce motion or Low Power Mode | |
| **Last checked** | When the app last reached the server | Tap the calendar for every check on any day in the last 30 |

### Messages

Pinned messages are listed first, then the rest, newest first. An orange dot means unread.

**Messages, Archive, Trash:** the switch under the title changes between the three. Changing it drops
any selection and search.

**One message**

| Do this | Result |
|---|---|
| Swipe right | **Acknowledge** (mark as read) or **Pin** (a long swipe acknowledges it) |
| Swipe left | **Delete** or **Archive** (a long swipe deletes) |
| The **…** button | Every action in words, including **Share**, **Copy** and **Mute** for its sender |
| Press and hold | Starts selecting, with that message selected (VoiceOver: the **Select** action) |
| Tap a link | It opens straight away, whatever kind it is. Links are not checked |

**Many messages:** press and hold one, or tap **Select**; tap any messages (they need not be next to each
other), then **Acknowledge**, **Archive**, **Pin** / **Unpin**, **Share**, **Copy** or **Delete**. The top
bar shows how many are selected, with **Select all** and **Cancel**. Unticking the last one also ends
selecting. **Share** and **Copy** hand on each message's title, text and time, with a blank line between
messages.

**The whole list:** **Acknowledge all**, and **Clear all**, which asks first and warns if anything is unread.

**Search and filter:** type words in **Search messages**. Titles, text and sender names are searched;
capitals and accents don't matter, and every word must be found. The filter button shows **Unread only**
or one **Sender**. While a search or filter is on, **Select all**, **Acknowledge shown** and **Clear shown**
touch only what you can see.

**Undo:** after deleting or archiving, **Undo** is offered at the bottom for 20 seconds.

### Pins

A pinned message stays at the top. **Clear all** leaves it, deleting it asks first, and new messages never
push it out. Up to 50 pins.

### Archive

Put finished messages away without losing them. They are kept until you delete them (up to 5,000; a full
archive refuses more rather than dropping any). In the Archive you can search and filter, **Restore**
them to Messages, or **Delete**, which moves them to Trash. The two buttons at the top act on everything, or,
while searching, only on what is shown.

### Trash

Deleted and cleared messages wait here for **30 days**; each shows the time left. **Restore** brings one
back. **Delete forever** and **Empty Trash** warn first: there is no way back. Search and filter work here
too, and then only the shown messages are restored or deleted.

The inbox holds 200 unpinned messages. If a restore doesn't fit, the rest stay where they were and the app
says so.

### Mute and quiet hours (Settings > Mute & quiet hours)

- **Muted senders:** their messages arrive and count as unread, but send no notification, even for errors.
- **Quiet hours:** between the two times, only errors notify. Times follow your iPhone's time zone. Tap
  **Save quiet hours**.

These act on notifications the server sends, which today means the Home Screen web app.

### Settings

| Item | What it does |
|---|---|
| **Display & Accessibility** | Text size, font, bold, dark (default) / light / system, accent color, high contrast, status symbols, color-blind colors, reduce motion, **Reset to defaults** |
| **Show offline after** | 15 minutes, 30 minutes, 1 hour or 4 hours |
| **Send test alert** | A local notification with an **Acknowledge** button. iOS asks for permission the first time |
| **Mute & quiet hours** | See above |
| **Feedback** | **Report a bug** or **Request a feature** on GitHub |
| **About** | What the app is, how to connect, the risks, permissions, your information |
| **Server** | https or http, **Change address** (keeps the pairing code), **Forget server and code** |
| **Address finder** | **Follow address changes**, **Search now**, **Replace address** |

### Language

The app follows your iPhone's language: Simplified Chinese or English. To choose for this app only, open
the iPhone's **Settings > SI Notify > Language** (iOS shows it when more than one language is set up).
Message titles, text and sender names appear exactly as the sender wrote them.

## Security and privacy

- The app follows no redirects, so the pairing code is never passed on to another address. If your own
  server redirects, enter the final address.
- The saved pairing code stays on this device; it does not move to another one through a backup.
- To report a vulnerability, see [SECURITY.md](SECURITY.md).
- The pairing code and server address are kept in the iPhone's Keychain.
- `http` works only after **Connect anyway**, and is labelled unsecured everywhere. Others on that network
  can read or change what you send. Never use it on public Wi-Fi.
- After 5 wrong pairing codes from one address, the server blocks it for 5 hours (`npm run unlock` lifts
  it). The app pauses its own checks after a refusal so it doesn't use up your tries.
- **Follow address changes** is off by default. When on, the server posts its address, encrypted, to
  ntfy.sh; the app only follows a server that proves it holds the key, and never drops from https to http.
- Permissions asked: notifications (when you tap **Send test alert**) and local network (only for a home
  network server). Nothing else.
- Feedback is public on GitHub. The buttons add only the app and iOS versions to the form.

## When something is wrong

| You see | Do this |
|---|---|
| Wrong pairing code | **Settings > Forget server and code**, then connect again |
| Too many wrong pairing codes | Wait, or run `npm run unlock` in the server folder |
| Secure connection failed (TLS error) | The address didn't answer with https. Check it, or choose **Unsecured** if the server only uses http |
| Nothing after a restart | The tunnel address changed. Get the new one (step 2), then **Change address** |
| No notifications | Use the Home Screen web app (step 4); check Muted senders and Quiet hours |
| Forgot the pairing code | See `docs/start-here.md` |

Server status: `npm run service:status`. Its log (`~/Library/Logs/si-notify-server.log`) uses your
computer's time zone.

## Asking for features and reporting bugs

**Everyone's feedback is welcome**, in English or Chinese. Use **Settings > Feedback** in the app, or the repository's **Issues** tab; all you need is a free GitHub account. See [CONTRIBUTING.md](CONTRIBUTING.md)
for what happens next and for how to change the code.

## For developers

### Build and test

```bash
python3 scripts/test.py
```

Runs the server tests, checks that every string has a Chinese translation, then runs the unit tests
(`Tests/Unit`) and screen tests (`Tests/UI`) on a separate simulator, **SI Notify Tests**, against
throwaway servers with made-up secrets. Don't click in that simulator while it runs. `--skip-server` skips
the server tests; other arguments go to `xcodebuild`. The full log is `build/test.log`. What each feature
should do is listed in [docs/test-cases.md](docs/test-cases.md).

A command-line build (signed to run locally; an unsigned build cannot save to the Keychain):

```bash
xcodebuild -project SINotify.xcodeproj -scheme SINotify -destination 'generic/platform=iOS Simulator' build
```

### Layout

| File | What is in it |
|---|---|
| `ContentView.swift` | Setup screen, tabs, security and permission notices |
| `HomeView.swift` | Home and the tunnel drawing |
| `MessagesView.swift`, `MessageFilter.swift` | The message list, search and filter |
| `ShelfView.swift` | Trash and Archive |
| `Screens.swift` | Shared pieces: centered title, button rows, selection, message layout |
| `SettingsView.swift`, `Accessibility.swift` | Settings, About, display choices |
| `NotificationSettingsView.swift` | Mute and quiet hours |
| `AppModel.swift` | The app's state and every action |
| `APIClient.swift` | Requests to the server and what comes back |
| `Keychain.swift`, `Finder.swift` | Stored settings; following address changes |
| `CheckHistory.swift`, `ConnectionBubble.swift`, `Links.swift`, `Alerts.swift`, `Feedback.swift` | What their names say |
| `Language.swift`, `Localizable.xcstrings`, `InfoPlist.xcstrings` | English and Chinese |

Sources are in `Sources/SINotify/`.

- The Xcode project is generated. After adding a file, add it to the lists at the top of
  `scripts/gen_pbxproj.py` and run `python3 scripts/gen_pbxproj.py "$PWD"`.
- **Adding or changing text:** write it in English in the code, add the Chinese to `scripts/strings.py`,
  run `python3 scripts/strings.py`, then `python3 scripts/strings.py --audit`.
- App icon: `scripts/make_icon.swift`.
- The GitHub pipeline is described below.

### The pipeline

```
 lint and checks ──▶ unit tests ──┬──▶ screen tests ──┬──▶ release (version tags only)
                                  └──▶ release build ─┘
```

| Stage | What it does |
|---|---|
| Lint and checks | actionlint and ShellCheck on the workflows, Ruff on Python, triage tests, the Xcode project matches its generator, Chinese catalogs match their source, no secrets or signing team |
| Unit tests | Every string has a Chinese translation; unit tests with a coverage summary; Swift style report (never fails the run) |
| Screen tests | The app on a simulator against the real server code from its repository. About an hour; skipped for pull requests |
| Release build | A simulator build, zipped, with a SHA-256 checksum, kept as a download on the run |
| Release | For a tag such as `v0.2.0`: a GitHub Release with the build and checksum |

**Security scan** (`codeql.yml`) runs CodeQL on the Swift, Python and workflow files, and Gitleaks over the
whole history for secrets, on each push and pull request and every Monday. **Dependabot** proposes newer action versions weekly. All of it is free for a
public repository.

To publish a release:

```bash
git tag v0.2.0 && git push origin v0.2.0
```

The release holds a build for the iOS Simulator only. There is no App Store or TestFlight stage: both need
Apple's paid developer program.

## Limits and what comes next

- No native push yet (needs the paid Apple Developer Program), no silent clearing across devices, no Watch app.
- The Chinese wording has not been reviewed by a native speaker.
- Not tested: a physical iPhone, the test alert's **Acknowledge** button, start-up after a computer restart.
- Before App Store review, `Info.plist` allows `http` (`NSAllowsArbitraryLoads`), which Apple asks you to
  justify.

History of changes: [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE): free to use, change and share.
