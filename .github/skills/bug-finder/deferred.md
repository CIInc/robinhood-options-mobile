# Bug Finder Deferred Findings

Low-severity bugs spotted during `eco` (`max_fixes=1`) crawls so future runs do
not silently lose or endlessly rediscover them. Move or remove an entry once an
issue or PR fixes it.

| Area | Severity | Finding | First Seen |
| --- | --- | --- | --- |
| History → Past Positions | 4 | Default `Past Month` filter shows `0 round trips` / `No past positions found.` in Demo Mode (demo fixtures appear older than 30 days). | 2026-12-20 |
| Search → Macro Market State | 3 | Card title truncates (`Macro Market St...`), `RISK_OFF` renders as raw enum text, and Guidance text truncates mid-sentence (`...use tighter...`). | 2026-12-20 |
| Portfolio → Action Center & Pin-Cliff Radar | 5 | Dollar figures omit thousand separators (`+$28750`, `-$77495`, `($119000)`, `($41505)`). | 2026-12-20 |
| Options → Positions list | 5 | Pluralization reads `1 positions, 6 contracts` instead of `1 position, 6 contracts`. | 2026-12-20 |
| Options → Bar chart | 5 | `Total Cost` vertical tick mark overlaps dollar labels for `WBA $450.00`, `PARA $75.00`, and `PFE $41.00`. | 2026-12-20 |
| Portfolio / Instrument charts | 5 | X-axis shows bare hour digits (`10`, `3`) without `AM`/`PM`; `close $78,450.25` annotation slightly overlaps the chart line. | 2026-12-20 |
| Signals | 5 | `AXON` card subtitle repeats `AXON`; Pro preview banner repeats `Preview` alongside a `PREVIEW` badge. | 2026-12-20 |
