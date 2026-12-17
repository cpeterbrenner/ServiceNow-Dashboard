# Power BI measures

Plain-English definitions and DAX for every measure in the ServiceDesk semantic model.

> **Status:** Stub for Phase 7 README linkage. Full DAX listings land with Phase 5 (`powerbi/ServiceDesk.pbip`). Until then, formulas and definitions live in `docs/BRIEF.md` (Core DAX measures, Metric catalog, Agent composite score).

## How to use this file

After Phase 5, each measure below will include:

1. Display folder (Volume, Speed, Compliance, Quality, Backlog, Agent, Score)
2. One-line plain English definition
3. Full DAX expression
4. Format string

## Headline metrics (from the brief)

| Measure | Plain English | Brief reference |
| --- | --- | --- |
| FCR % | Share of live-channel incidents resolved by the opener with no reassignment/reopen inside the FCR window | Metric 1 |
| Resolve Target Met % | Share of resolved tickets that met their resolution target | Metric 2 |
| Response Target Met % | Share of tickets whose first response met the response target | Metric 3 |
| Open Backlog | Open tickets as of the selected period end | Metric 4 |
| Aged Backlog (over 10 bd) | Open tickets older than 10 business days | Metric 4 |
| Reopen Rate % | Share of resolved incidents with reopen_count > 0 | Metric 5 |

## Diagnostic metrics

| Measure | Plain English | Brief reference |
| --- | --- | --- |
| Median Resolve Min / P90 Resolve Min | Median and 90th percentile resolve time (business minutes) | Metric 6 |
| Median Response Min | Median time to first response | Metric 7 |
| Reassignment Rate % | Share of resolved tickets with reassignment_count > 0 | Metric 8 |
| Tickets Created / Tickets Resolved | Volume and net flow drivers | Metric 9 |

## Agent and composite score

Agent variants use `TREATAS` on the role column (`ResolvedByKey`, `OpenedByKey`, `FirstResponderKey`, `AssignedToKey`). Composite Score weights and anchors come from `ConfigScore` / `config/score_config.csv`. See the Agent composite score section in `docs/BRIEF.md`.

## Related

- Metric catalog and precise definitions: [BRIEF.md](BRIEF.md)
- Report page visuals: [REPORT_BUILD.md](REPORT_BUILD.md)
