# Burnrate — Claude usage tracker for your menu bar

**Tired of typing `/usage` to check your limits?**

Burnrate draws a dithered hairline in the centre of your menu bar that drains
as you use your Claude session. Glance up: that's your usage. Hover: that's
everything else.

![Burnrate in the menu bar](screenshots/burnrate-hero.png)

![Burnrate on the desktop — the menu bar hairline, the hover panel with limits, burn rate and heatmap, and the menu](screenshots/burnrate-overview.png)

![The hover panel up close — session and weekly limits, tokens per hour, a 12-week activity heatmap, and extra-usage spend](screenshots/burnrate-expanded.png)

## What it does

- **Always-visible usage** — session and weekly limits as an ambient hairline
  in the menu bar, with reset times one hover away. No dock icon, no window,
  no `/usage`.
- **Burn rate, both ways** — tokens per hour from your transcripts, and
  percent of budget per hour from the API, projected to when you'd hit the cap.
- **A 12-week activity heatmap** built from the transcripts already on your
  disk — including extra-usage spend when your plan has it.
- **Private by construction** — everything is read locally. No telemetry, no
  account, no server. The only network request is to Anthropic's own usage
  endpoint, with the token Claude Code already holds. Nothing else leaves
  your machine.

Works even offline or if the usage endpoint changes: the heatmap and token
rate come from local files alone.

## Get Burnrate

**$29 USD — one-time.** Lifetime updates, use it on up to 3 of your Macs.
7-day free trial, no account needed.

**[Get Burnrate →](https://ccburnrate.com)**

Requires macOS 14 or later and [Claude Code](https://claude.com/claude-code).
Not affiliated with, or endorsed by, Anthropic.

## What this repository is

The **engine** that powers Burnrate's local half, MIT licensed: an incremental
scanner for Claude Code's transcript JSONL, and an activity store that rolls
usage into per-day aggregates. If you're building your own tooling on Claude
Code's local data, this is the part worth taking.

```swift
import BurnrateActivity

var store = ActivityStore(cursorsURL: cursorsFile)
store.load()
let result = try TranscriptScanner.scan(file: transcript, from: store.cursor(for: transcript))
store.ingest(rows: result.rows)
let days = store.days(endingOn: .now, weeks: 12)   // per-day message + token counts
```

What it's built to guarantee (see [the boundary doc](Sources/BurnrateActivity/README.md)):

- **Incremental** — cursors mean a 163 MB corpus is read once, not per refresh.
- **Privacy-preserving** — only aggregate day counts are ever stored; cursor
  keys are salted digests, so nothing persisted contains a path, filename, or
  any transcript content.
- **Dependency-free** — Foundation and CryptoKit. No credentials, no Keychain,
  no network — this library *can't* touch any of that, by design.

The Burnrate app itself (the menu bar widget, the dither rendering, the hover
panel) is a separate commercial product and is not in this repository.

## Architecture

```mermaid
flowchart LR
    subgraph disk["Local disk (user-owned)"]
        T["Claude Code transcripts<br/>*.jsonl, appended live"]
        S["State file<br/>cursors + daily totals"]
    end
    subgraph lib["BurnrateActivity (this repo, MIT)"]
        TS["TranscriptScanner.scan<br/>whole lines only, from cursor"]
        FC["FileCursor<br/>inode + size + offset"]
        AS["ActivityStore<br/>salted SHA-256 path keys"]
        DA["DayActivity<br/>messages + tokens per day"]
    end
    subgraph app["Burnrate app (closed source)"]
        UI["Menu bar hairline,<br/>hover panel, 12-week heatmap"]
        API["Usage % from Anthropic<br/>(credentials stay app-side)"]
    end
    T --> TS --> FC
    TS -- rows --> AS
    AS <--> S
    AS --> DA --> UI
    API --> UI
```

**Design decisions**

| Decision | Why |
|---|---|
| Resume from a `FileCursor` (inode, size, offset) | Transcripts are append-only and large; a refresh reads only new bytes. A replaced or truncated file resets the cursor instead of reading garbage. |
| Consume whole lines only | The writer is still flushing the tail; a partial JSON line is left for the next scan. |
| Key cursors by salted SHA-256, never by path | The persisted state can't reveal which projects you work on. |
| No network, no Keychain, no dependencies | Keeps the library publishable and the credential-handling code on the application side of the boundary ([boundary doc](Sources/BurnrateActivity/README.md)). |

## Running the tests

```sh
swift test   # 25 tests: incremental rescans, truncation/replacement, persistence, privacy
```

## Built with

Swift · SwiftUI · [Claude](https://claude.com/claude-code)

## License

This library is [MIT](LICENSE). The Burnrate application is commercial,
licensed separately under its own EULA.
