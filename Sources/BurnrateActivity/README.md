# BurnrateActivity

Reads Claude Code's transcript files and rolls them into daily activity totals.

Incremental: it remembers where it stopped in each file and resumes there, so a
rescan over a corpus of hundreds of megabytes costs almost nothing. It consumes
only whole lines, because these files are appended to live and the tail of a
read is often a record the writer has not finished flushing.

```swift
var store = ActivityStore(cursorsURL: stateURL)
store.load()

for file in transcriptFiles {
    if let result = try? TranscriptScanner.scan(file: file, from: store.cursor(for: file)) {
        store.ingest(rows: result.rows)
        store.setCursor(result.cursor, for: file)
    }
}
try store.save()

let days = store.days(endingOn: Date(), weeks: 12)   // [DayActivity]
```

---

## What this library deliberately does not do

**This list is the point of the library, not an oversight.** It is extracted
from a closed application, and the line between what was published and what was
not is a deliberate one. Please do not "complete" it.

**It does not read credentials, and does not touch the Keychain.** The
application it came from reads the OAuth credentials Claude Code stores, in
order to ask Anthropic for usage percentages. That code was kept closed on
purpose: a polished, permissively licensed library whose function is extracting
another company's credentials from a user's Keychain is a materially different
thing from an application that does so for its own user, and publishing one
invites uses nobody here intends.

If you need that, you are asking for something this project declined to hand
out. Write it yourself, deliberately, and own the decision.

**It makes no network requests.** Everything here reads local files the user
already owns. There is no endpoint, no client, and no API key. That is also why
this half could be published at all: it has no dependency on an undocumented
service that could change or be withdrawn.

**It knows nothing about usage limits, percentages, or spend.** Those come from
a server. This library counts tokens and messages per day, which is a different
question with a different answer, and it is the question that can be answered
entirely from disk.

**It stores no paths.** `ActivityStore` keys its cursors by a salted SHA-256 of
each file's path rather than by the path itself, so the state file it writes
cannot say which projects you work on. The store only ever looks a path *up*; it
never needs to recover one. Any change that makes it store paths — for
debugging, for a nicer error message — undoes that, and should not be made.

**It has no dependencies.** Foundation and CryptoKit. If a change here wants a
dependency, that is worth a hard look: it usually means the change belongs on
the application side of the line rather than in the library.

## If a future change seems to need credentials here

It does not. Add a protocol to this library describing what you need, and let
the application inject a concrete type that lives on its side of the boundary.
That keeps the dependency pointing the right way — the application knows about
the library, the library knows nothing about the application — and keeps this
package publishable.

## Licence

MIT.
