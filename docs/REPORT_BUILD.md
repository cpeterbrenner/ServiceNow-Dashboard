# Report build checklist

Step-by-step checklist to build the six report pages in Power BI Desktop after the Phase 5 semantic model exists in `powerbi/`. Follow the Report pages table in `docs/BRIEF.md`. Until Phase 5 lands, treat this file as the page-level instruction set (visual types, fields, and Data health reconciliation notes).

Shared on every page:

- Slicers (same placement): period (`DimDate`), ticket type, priority
- “Data as of” stamp from `RunLog` (latest successful run)

---

## 1. Executive summary

Audience: Peter, senior leadership. Question: Are we meeting targets, and which way is it moving?

| Visual | Type | Fields / measures | Notes |
| --- | --- | --- | --- |
| FCR % | KPI card | `[FCR %]`, target, prior period, 13-month sparkline | Headline |
| Resolve Target Met % | KPI card | `[Resolve Target Met %]` + sparkline | Headline |
| Response Target Met % | KPI card | `[Response Target Met %]` + sparkline | Headline |
| Open / aged backlog | KPI cards | `[Open Backlog]`, `[Aged Backlog (over 10 bd)]` | Headline |
| Reopen Rate % | KPI card | `[Reopen Rate %]` + sparkline | Headline |
| Compliance & FCR trend | Line chart | Monthly Resolve Target Met % and FCR % vs target lines | |
| Volume | Column chart | Tickets created vs resolved per month; net flow | |

Slicers: period, ticket type.

---

## 2. Operations queue

Audience: Team leads, agents. Question: What needs attention today?

| Visual | Type | Fields / measures | Notes |
| --- | --- | --- | --- |
| Open by age | Matrix | Priority (rows) × age band (columns); conditional format aged cells | |
| At risk | Table | Open tickets ≥ 80% of resolve target; sort by % of target used | |
| Aged On Hold | Table | On Hold / Awaiting User; business days since last update | |
| Today cards | Cards | Unassigned open, created today, resolved today | |

---

## 3. Agent leaderboard

Audience: Everyone. Question: How does each agent perform on a balanced view?

| Visual | Type | Fields / measures | Notes |
| --- | --- | --- | --- |
| Leaderboard | Table | Rank, agent, Composite Score, eight component scores (data bars), tickets resolved, ranked / Not ranked, 30-day trend | Window toggle 30 / 90 via `ScoreWindow` |
| Scatter | Scatter | Median time to resolve (x) vs reopen rate (y); bubble = resolved count | |

---

## 4. Agent detail

Audience: Agents, team leads. Question: Where does this agent stand vs the team?

| Visual | Type | Fields / measures | Notes |
| --- | --- | --- | --- |
| Agent slicer | Slicer | `DimAgent` | Required |
| Headline cards | Cards | Each headline metric for agent with team value beside it | TREATAS role columns |
| Composite trend | Line | Agent vs team composite by week | |
| Category mix | Bar | Agent tickets by category | |
| Open queue | Table | Agent open tickets with age and target status | |

---

## 5. Trends and demand

Audience: Peter, leadership. Question: What drives workload?

| Visual | Type | Fields / measures | Notes |
| --- | --- | --- | --- |
| Channel volume | Stacked area | Weekly volume by channel | |
| Arrival heatmap | Matrix / heatmap | Weekday × hour (Eastern) | |
| Top categories | Bar | Top 10 categories; change vs prior period | |
| Repeat callers | Table | Callers with ≥ 5 incidents in 30 days | |
| Shift-left | Line | Shift-left % by month | |

---

## 6. Data health

Audience: Peter. Question: Can I trust today’s numbers? Hide this page from other audiences via page visibility when publishing.

| Visual | Type | Fields / measures | Notes |
| --- | --- | --- | --- |
| Run history | Table | `RunLog` last 30 runs (StartedAt, Mode, RowsByTable, Status, Watermark) | |
| Missing first response | Card | Count of tickets with blank `FirstResponseSource` | |
| Non-roster resolver | Card | Resolved tickets whose `ResolvedByKey` is not on `DimAgent` | Matches reconciliation INFO check |
| BSI excluded | Card | Rows dropped by CompanyExcludePrefix (from transform log / optional staging) | |
| No company | Card | Tickets with blank `CompanyName` | |
| Reconciliation | Table | `Reconciliation.csv` from `scripts/Test-Reconciliation.ps1` | See below |

### Reconciliation table (Phase 6)

After extract + transform, run:

```powershell
./scripts/Test-Reconciliation.ps1
```

The script writes `data/curated/Reconciliation.csv` (UTF-8, no BOM) and prints a PASS/FAIL/INFO summary. Exit code **1** when any row has `Status = FAIL`.

Import `Reconciliation.csv` into the model (same `DataFolder` as other curated files) or bind a table visual to it after refresh.

| Column | Meaning |
| --- | --- |
| `CheckType` | `Opened`, `Resolved`, or `DataQuality` |
| `CheckName` | Stable check id (for example `Opened\|incident\|2026-06` or `DuplicateTicketKey`) |
| `MonthKey` | `yyyy-MM` for Aggregate comparisons; blank for DQ |
| `Table` | `incident`, `sc_req_item`, or `FactTicket` |
| `TicketType` | `Incident` / `Request` when applicable |
| `ApiCount` | ServiceNow Aggregate API count (blank for DQ) |
| `FactCount` | Matching `FactTicket` count, or DQ hit count |
| `DiffAbs` / `DiffPct` | Absolute and percent difference (Aggregate vs Fact) |
| `Status` | `PASS`, `FAIL`, or `INFO` |
| `Message` | Short explanation |

Suggested visual:

- **Table:** all columns; sort `Status` (FAIL first), then `MonthKey`, `CheckType`
- **Conditional formatting** on `Status`: red = FAIL, green = PASS, neutral = INFO
- **Card:** count of rows where `Status = FAIL` (should be 0 after a clean run)

Aggregate rules (must match the script):

- Last **six full** calendar months (current partial month excluded)
- Scope: same `service_offering.name` and BSI company exclusion as extract
- Opened / resolved compared per table; **FAIL** when `|API − Fact| / max(API, Fact) > 1%`
- DQ **FAIL**: duplicate `TicketKey`; resolved with blank `ResolveMin`; negative `ResolveMin`; `Priority` outside 1–5; `CompanyName` starts with exclude prefix
- DQ **INFO** (does not fail the run): resolved tickets with non-roster `ResolvedByKey`
