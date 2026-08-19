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

**[Buy Burnrate →](https://jacobbower.lemonsqueezy.com/checkout/buy/f8c690f8-f0f1-48c9-8f4b-d425ce643af5)**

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

## Built with

Swift · SwiftUI · [Claude](https://claude.com/claude-code)

## License

This library is [MIT](LICENSE). The Burnrate application is commercial,
licensed separately under its own EULA.
