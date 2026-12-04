# Plan: two-way messages (replying to a sender)

Status: **plan only, nothing built.** Today a sender can notify the app; the app cannot answer.

## Goal

When a tool asks something ("Tests failed. Run again?"), the person answers from the iPhone and the tool receives the answer.

## Approaches

| | How | For | Against |
|---|---|---|---|
| A. Sender waits for a reply (recommended first) | The message offers 2 to 4 choices. The sender asks the server until one is picked or a time limit passes. | Works for any script; no incoming connection to the computer; small. | The sender has to stay running while it waits. |
| B. Free text replies | The same, with a text box. | Flexible. | Text typed on the phone may end up inside a tool that acts on it; much more risk. |
| C. Server runs a command on reply | The reply starts a script on the computer. | Nothing has to wait. | A stolen pairing code would become remote control of the computer. **Not recommended.** |

## Design for A

- `POST /api/notify` takes an optional `choices` list (2 to 4 labels, 40 characters each) and `expires` in seconds (at most one day).
- The reply is saved on the message. Only the pairing code can write it, once.
- `GET /api/reply?id=...` with the notify token returns `waiting`, `expired` or the chosen label.
- `si_notify.py ask "Run again?" --choice Yes --choice No` prints the answer. No answer in time means no: the exit code is not zero.
- App: buttons under the message, a confirmation before sending, the chosen answer shown afterwards. English and Chinese.
- Replies are refused over plain http.

## Rules to keep

- Silence is never consent.
- The server never runs anything because of a reply.
- A reply can only be one of the labels the sender offered.

## Tests needed

Offered choices only; one reply per message; expiry; wrong token or pairing code; plain-http refusal; archived and deleted messages; both languages.

## Decisions for the owner

1. Choices only (A), or free text too (B)?
2. Should answering require Face ID?
3. Buttons inside the notification itself need Apple's push service, which needs the paid Developer Program. Until then, answering happens inside the app.
