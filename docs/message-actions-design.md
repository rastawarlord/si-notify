# SI Notify: message selection and actions (web and native)

Status: approved by the owner on 2026-12-04; the web page and the native app follow this one design.
Where it lives: web page in `si-notify-server` (public/index.html, server.js), native app in this repository.

Choices made for the app: "Acknowledge" and "Cancel" are the labels; press and hold starts selecting, and a
**…** button on each message holds the other actions; the Messages / Archive / Trash switch sits inside the
Messages tab, above the app's Home, Messages and Settings tabs. The app shows the whole message in the
list, so there is no separate screen to open.

## Intent

The message list is where task notifications pile up. The owner needs to organize them on the phone: pick one or many, then acknowledge, archive, delete, pin, share, or copy. The product will be given away free, so the web page and the native app must look and behave the same.

## Goals

- Select one or many messages by tapping a row, tapping its checkbox, using "Select all", or long-pressing a row.
- Act on the selection: Acknowledge, Archive, Pin, Share, Copy, Delete.
- Deleted messages go to Trash, recoverable for 30 days. Trash also offers permanent delete, which cannot be undone.
- Share opens the iOS share sheet (Messages, AirDrop, Mail, Notes, and others). Copy puts the text on the clipboard.
- The same layout, labels, colors, and behavior in the web page and the native app.

## Non-goals (this version)

- No new notification types, no new server features beyond the bulk operations below.
- No sending files; text only.
- No changes to how notifications are sent.

## Anti-goals

- A selection that silently acts on messages the user did not see (for example, a hidden filter still applying).
- Permanent delete with no confirmation.
- Web and native drifting apart in labels or behavior.

## Screens and behavior

### Message list (Messages view)
- Each row: checkbox on the left, title, sender or source, time, and a pin mark when pinned.
- Tap a row: opens the message when not selecting; toggles selection when selecting.
- Long-press a row (about 0.5 s): starts selecting and selects that row.
- Tap a row's checkbox: toggles that row only.
- Top bar while selecting: "N selected", "Select all" (selects every visible row), "Cancel" (clears selection and leaves select mode).
- Select mode is left when the selection is cleared or Cancel is tapped.

### Action bar (shown while selecting, at the bottom)
- **Acknowledge:** marks the selected messages as read.
- **Clear:** moves the selected acknowledged messages to Archive. They leave the Messages list, and stay in Archive until restored or deleted. Clear is only offered for acknowledged messages; unacknowledged ones are skipped with a note "N not acknowledged yet, not cleared." This is manual in this version.
- **Pin / Unpin:** toggles pin. If the selection is mixed, pin the unpinned ones first.
- **Archive:** moves the selection to Archive.
- **Share:** opens the share sheet with the selected messages' text. If the share sheet is unavailable, falls back to Copy.
- **Copy:** copies the selected messages' text to the clipboard. Shows "Copied N messages" briefly.
- **Delete:** moves the selection to Trash. Shows "Moved N to Trash" with an Undo button for a few seconds.

### Archive view
- Shows archived messages. Actions: Restore, Delete (moves to Trash).

### Trash view
- Shows trashed messages with the days left before automatic deletion (30 days from when they were moved).
- Actions: Restore, Delete forever. Delete forever asks for confirmation: "Delete N messages forever? This cannot be undone." with Cancel and Delete forever.
- Items older than 30 days are removed automatically by the server.

### Tabs
- Three tabs at the top: Messages, Archive, Trash. Selection is cleared when switching tabs.

## Rules

- Acknowledge, archive, pin, trash, and delete all work on a list of message IDs in one request.
- Delete forever is only available from Trash.
- Copy and Share use the same text format: title, then body, then time, one message after another, separated by a blank line.
- Labels are written once in a shared text table and used by both the web page and the native app.

## Server

- Existing routes are reused where they exist: acknowledge (`/api/messages/ack`), pin (`/api/messages/pin`), archive (`/api/messages/archive`), archive list and restore (`/api/archive`, `/api/archive/restore`), trash list, restore, and delete (`/api/trash`, `/api/trash/restore`, `/api/trash/delete`).
- Each route must accept a list of IDs. If one does not, it gets that change.
- A trashed message keeps a `deletedAt` time. A background check removes trashed messages older than 30 days, and records how many it removed.

## Accessibility and layout

- Tap targets are at least 44 by 44 points.
- Long-press is also available with VoiceOver through the "Select" action.
- Text sizes and contrast follow the existing app.

## Feature requests (later versions)

- **Automatic clear:** when a message is acknowledged, it moves to Archive by itself. Off by default; a setting turns it on. Requested by the owner on 2026-12-04; not part of this version.

Note: the request checklist lives in the SI Notify repo. This request is recorded here for now, and should be copied there by the other session when it is next in that repo.

## What is left to the builder

- Exact colors and spacing, matching the existing app's design.
- Exact wording of toasts, provided they follow the labels above.
- The order of the work between web and native, which is agreed with the other session.
