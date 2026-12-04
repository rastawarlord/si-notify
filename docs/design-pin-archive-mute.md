# Design: pin, archive, mute and quiet hours

2026-12-04. Waiting for approval.

## Why

Keep important messages in sight and safe, put finished ones away without losing them, and stop notifications you don't want.

## Approaches

| Approach | Trade-off |
|----------|-----------|
| **A. The server holds pins, archive and mute settings** (chosen) | Every device agrees, nothing is lost on reinstall, and mute really stops the web app's notifications. Changes both the server and the app. |
| B. The phone holds them | App only, but lost on reinstall, and it can't stop a notification the server sends. |
| C. Pins and archive on the phone, mute on the server | Two places to keep in step, with B's losses. |

B and C can't meet the need: the server sends the notifications and drops old messages.

## Pin (your choice: protected)

- Pinned messages are listed first, under **Pinned**.
- **Clear all** leaves them. Deleting pinned messages you selected asks first.
- They don't count toward the 200-message inbox and are never pushed out. At most 50.
- Pin by swiping a message right, or **Select** then **Pin**.

## Archive (your choice: kept until you delete)

- A new **Archive** screen, next to Trash.
- Archive by swiping left, or **Select** then **Archive**, for one message or many.
- In Archive: **Select**, **Move to Messages**, **Delete** (goes to Trash for 30 days).
- Holds up to 5,000. When full it refuses more and says so; nothing is dropped.
- Archiving a pinned message unpins it. (My call.)
- Selecting in Messages offers **Mark read**, **Pin**, **Archive** and **Delete**, in two rows.

## Mute (your choice: arrive silently)

- Mute a sender from a message (press and hold) or in **Settings > Notifications**.
- Its messages send no notification, still appear in the list marked as silent, and still count as unread.
- A muted sender stays silent even when it reports an error. (My call.)

## Quiet hours (your choice: errors still notify)

- Off by default. Choose a start and end time in **Settings > Notifications**.
- During them only a message with the `error` status notifies. The rest arrive silently.
- The server applies them using the iPhone's time zone, sent when you save.

## Limits to know

- Mute and quiet hours act on notifications the server sends: today, the web app on your Home Screen. The native app has no push notifications yet.
- With an older server, the app hides these features.
- The web app gets no new buttons. Its clear button will leave pinned messages. (My call.)

## Testing

Server tests for every new request, including the full-inbox and full-archive cases. App unit tests for the rules, screen tests for pin, archive, mute and quiet hours, and new rows in `test-cases.md`.

## Search in Trash (suggested next, not in this round)

1. Put the same search box and sender filter in Trash, and in Archive.
2. While filtering, **Restore all** becomes **Restore shown**, and **Empty Trash** becomes **Delete shown forever**, with the same no-way-back warning showing the count.
3. Add unit and screen tests proving hidden messages are never restored or deleted.

## Last: performance

Compress the server's replies, save check history without rewriting the whole file, and pause the tunnel animation in Low Power Mode.
