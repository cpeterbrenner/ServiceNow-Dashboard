# Power BI — ServiceDesk

Open `ServiceDesk/ServiceDesk.pbip` in Power BI Desktop (enable **Power BI Project (.pbip)** and **TMDL** if still listed under Preview features).

## Parameters

| Parameter | Points to | Used by |
| --- | --- | --- |
| `DataFolder` | Absolute path to `data/curated` | `FactTicket`, `DimDate`, `DimAgent`, `DimAgentDay`, `RunLog` |
| `ConfigFolder` | Absolute path to `config` | `DimTarget` (`targets.csv`), `ConfigScore` (`score_config.csv`) |

Default parameter values point at Peter's local clone (`C:\Users\pebren\Development\ServiceNow Dashboard\ServiceNow-Dashboard\...`). On another machine, change them once after clone, then refresh.

## Model notes

- `DimDate` is the date table; `FactTicket[OpenedDate]` is the active relationship; `FactTicket[EndDate]` is inactive (use `USERELATIONSHIP` in resolved measures).
- **No** relationship between `DimAgent` and `FactTicket` — agent measures use `TREATAS` on role columns.
- `ScoreWindow` is a disconnected table (`30` / `90` days) for the leaderboard.
- Measures live in `_Measures` (display folders Volume, Speed, Compliance, Quality, Backlog, Agent, Score).

Build the six report pages by hand using `docs/REPORT_BUILD.md`. Measure DAX: `docs/MEASURES.md`.
