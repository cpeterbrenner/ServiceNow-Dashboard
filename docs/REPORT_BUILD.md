# Report build checklist

The BRIEF pages and the Dictionary page are **scaffolded in PBIR** under `powerbi/ServiceDesk/ServiceDesk.Report/definition/pages/` (shared slicers + primary visuals wired to `_Measures`). Regenerate with `node scripts/scaffold-report-pages.mjs` after a `powerbi-report-author scaffold` into `%TEMP%\SnPbipScaffold` if needed. This checklist is for finishing polish in Desktop (sparklines, age bands, conditional formatting, filters). Measure definitions: [MEASURES.md](MEASURES.md). The Dictionary page reads plain-language definitions from `DimMeasureDictionary`.

## Before you start

1. Run extract + transform so `data/curated/` has CSV files (and `config/` is populated). Run `Test-Reconciliation.ps1` so `Reconciliation.csv` exists. Transform writes `TicketUrl` from `config/settings.json` `InstanceUrl`. Ticket Number cells use that URL to open the ServiceNow record.
2. Open `powerbi/ServiceDesk/ServiceDesk.pbip` in Power BI Desktop (Project + TMDL; enable **PBIR / enhanced report format** if Desktop prompts).
3. Set parameters **DataFolder** (absolute path to `data/curated`) and **ConfigFolder** (absolute path to `config`).
4. Refresh the semantic model. Confirm tables: `FactTicket`, `FactBacklogDetail` (hidden), `DimDate` (date table), `DimAgent`, `DimAgentDay`, `DimTarget`, `ConfigScore`, `RunLog`, `Reconciliation`, `ScoreWindow`, `DimMeasureDictionary`, `_Measures`.
5. Confirm there is **no** relationship between `DimAgent` and `FactTicket`.
6. Mark `DimDate[Date]` as the date table if Desktop did not auto-detect it.
7. Confirm eight pages open: Executive summary, Operations queue, VIP Tickets, Agent leaderboard, Agent detail, Trends and demand, Dictionary, Data health (hidden in view mode). Open backlog tickets and Aged backlog tickets are also hidden in view mode and open from the Executive summary backlog cards.

### Shared chrome (every page)

| Element | Type | Fields / measures | Placement / notes |
| --- | --- | --- | --- |
| Title | Text box | ServiceNow Metrics | Top of every page. Deep Blue `#0B1D47` from the ASSA ABLOY theme. Visual titles on cards, charts, tables, and slicers use the same Deep Blue and sit inside the card at the top left. |
| Card chrome | Cards, charts, tables, pivots, and slicers | — | White fill, thin light border `#E8E8E8`, rounded corners (radius 8), and a light gray shadow. Page titles and action buttons stay uncarded. |
| Period | Slicer | `DimDate[Date]` (between) or MonthStart | Below the title, top-left; same position on every page. Default end date is the Data As Of date: the slicer only offers `DimDate` rows with `IsOnOrBeforeLatestDataDate = 1`. |
| Ticket type | Slicer | `FactTicket[TicketType]` | Beside period |
| Priority | Slicer | `FactTicket[Priority]` | Beside ticket type (optional on Executive summary) |
| Data as of | Card | `[Data As Of]` | Top-right stamp |

Design conventions from the brief: green / amber / red only for target status (met, within 10 points, below); show **n** beside percentages on agent pages; show P1/P2 times in hours and P3+ / requests in business days in visuals that display durations.

---

## 1. Executive summary

**Audience:** Peter, senior leadership  
**Question:** Are we meeting our service targets, and which way is it moving?

| # | Visual | Type | Fields / measures | Sort / format | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | FCR % | KPI / card + sparkline | `[FCR %]`; sparkline: `[FCR %]` by `DimDate[MonthStart]` (13 months) | Format `0.0%`; target line 70% | Headline |
| 2 | Resolve Target Met % | KPI + sparkline | `[Resolve Target Met %]` by month | Target 90% | Headline |
| 3 | Response Target Met % | KPI + sparkline | `[Response Target Met %]` by month | Target 90% | Headline |
| 4 | Open backlog | Card | `[Open Backlog]` | Whole number | Headline. Click the card to open the hidden Open backlog tickets page. The list uses the same open-state, as-of, ticket type, and priority rules as the card, including tickets opened before the selected period. Columns: Ticket Number, Assigned To, Priority (centered), State, Opened Date, Short Description. Row color applies only when State is exactly Open: Accent Yellow `#FFF472` background and Deep Blue `#0B1D47` font at 5 or more business days and fewer than 10, Accent Red `#FF715B` background and Deep Blue font at 10 or more. Other states and younger Open rows keep Deep Blue font and the normal row background. Age uses the Aged Backlog business-day definition. |
| 5 | Aged backlog | Card | `[Aged Backlog (over 10 bd)]` | Conditional format when aged share > 10% of open | Headline. Click the card to open the hidden Aged backlog tickets page. The list uses the same aged rule as the card. Columns match the Open backlog tickets list. The same Open-only row background colors apply, with Deep Blue font. |
| 6 | Reopen Rate % | KPI + sparkline | `[Reopen Rate %]` by month | Target under 5% | Headline |
| 7 | Compliance & FCR trend | Line chart | Legend: `[Resolve Target Met %]`, `[FCR %]`; X: `MonthStart`; constant lines at targets | Month ascending | |
| 8 | Volume | Clustered column | `[Tickets Created]`, `[Tickets Resolved]` by `MonthStart`; optional line `[Net Flow]` | Month ascending | |

**Slicers on this page:** period, ticket type (priority optional).

**Prior period:** for each KPI, use visual “previous period” or a report-level calculation based on the period slicer; no separate prior-period measures are required in the model.

---

## 2. Operations queue

**Audience:** Team leads, agents  
**Question:** What needs attention today?

**Open-ticket definition:** use `FactTicket[State]` **not in** `Closed`, `Resolved`, `Closed Complete`, `Fulfilled`, `Closed Incomplete`, `Closed Skipped`, `Cancelled`, `Canceled`. Do not use `IsOpen`. Keep `IsOnHold` (and other non-open) filters where specified. `[Open Backlog]` / `[Aged Backlog (over 10 bd)]` (and agent wrappers) use the same State exclusion in DAX, plus `OpenedDate <= [Backlog As Of Date]`. `[Backlog As Of Date]` is the earlier of the selected period end and today, so an unfiltered Period slicer does not use the future dates in `DimDate`.

| # | Visual | Type | Fields / measures | Sort / format | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Open by Priority | Matrix | Rows: `FactTicket[Priority]`; Values: `[Open Backlog]` until age bands exist | Sort `[Open Backlog]` descending; center the value column | Filter `State` not in Closed / Resolved / Closed Complete / Fulfilled / Closed Incomplete / Closed Skipped / Cancelled / Canceled (scaffold uses `[Open Backlog]` by priority until age bands exist) |
| 2 | At Risk / Open Tickets | Table | `TicketNumber` as Ticket Number, `Priority`, `AssignedToName` as Assigned To, `ResolveVsTargetPct` as Resolve vs Target Pct, `OpenedDate` as Opened Date, `State` | Sort `ResolveVsTargetPct` ascending; center Priority and Resolve vs Target Pct | Filter `State` not in Closed / Resolved / Closed Complete / Fulfilled / Closed Incomplete / Closed Skipped / Cancelled / Canceled; `ResolveVsTargetPct >= 80`. `AssignedToName` is the ServiceNow display name, including assignees who are not on the roster. Ticket Number opens `TicketUrl`. Row color applies only when State is exactly Open: Accent Yellow `#FFF472` background and Deep Blue `#0B1D47` font at 5 or more business days and fewer than 10, Accent Red `#FF715B` background and Deep Blue font at 10 or more. |
| 3 | Aged On Hold | Table | `TicketNumber` as Ticket Number, `AssignedToName` as Assigned To, `Priority`, `State`, `OpenedDate` as Opened Date, `BusinessDaysSinceUpdate` as BD Since Update, `ShortDescription` as Short Description | Center Priority and BD Since Update | Filter `State` not in Closed / Resolved / Closed Complete / Fulfilled / Closed Incomplete / Closed Skipped / Cancelled / Canceled; `IsOnHold = 1`; flag rows > 5 business days since update. Ticket Number opens `TicketUrl`. Row color applies only when State is exactly Open, using the same 5-day and 10-day background colors and Deep Blue font. |
| 4 | Unassigned open | Card | Count of open tickets with blank `AssignedToKey` | | Filter `State` not in Closed / Resolved / Closed Complete / Fulfilled / Closed Incomplete / Closed Skipped / Cancelled / Canceled; blank `AssignedToKey` |

**Age band column (create in Power Query or as a calculated column on FactTicket if preferred):** using `OpenedBusinessDayIndex` and current `BusinessDayIndex`, band open age into `0-2`, `3-5`, `6-10`, `11-20`, `over 20`. If you keep banding in the report only, use a local calculated column in Desktop while building.

---

## 3. VIP Tickets

**Audience:** Peter, team leads  
**Question:** Which VIP users currently have open tickets?

Fill `config/vip.csv` with one `VipName` per row (ServiceNow display name). Re-run extract and transform after adding names so `FactTicket[CallerName]` and `FactTicket[IsVip]` populate. REST extracts need `caller_id.name` / `requested_for.name`; list.do can fall back to the display name already stored in `caller_id` / `requested_for`.

**Open-ticket definition:** same `FactTicket[State]` exclusion as Operations queue.

| # | Visual | Type | Fields / measures | Sort / format | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Open VIP tickets | Table | `TicketNumber` as Ticket Number, `TicketType` as Ticket Type, `Priority`, `State`, `CallerName` (VIP), `AssignedToName` as Assigned To, `OpenedDate` as Opened Date, `BusinessDaysSinceUpdate` as Business Days Since Update | Sort `OpenedDate` ascending; center Priority and Business Days Since Update | Filter `State` not in Closed / Resolved / Closed Complete / Fulfilled / Closed Incomplete / Closed Skipped / Cancelled / Canceled; `IsVip = 1`. Hide the Total row. Ticket Number opens `TicketUrl` |

---

## 4. Agent leaderboard

**Audience:** Everyone  
**Question:** How does each agent perform on a balanced view?

| # | Visual | Type | Fields / measures | Sort / format | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Window toggle | Slicer | `ScoreWindow[Days]` (30 / 90) | Single select; default 90 | Disconnected table |
| 2 | Leaderboard | Table | `DimAgent[AgentName]`, `[Agent Rank]`, `[Composite Score]`, eight score measures, `[Agent Resolved (Window)]`, `[Rank Status]` | Sort `[Agent Rank]` ascending; data bars on score columns; hide Total row | Show “Not ranked” via `[Rank Status]` when `[Is Ranked] = 0`. An agent is ranked with at least 10 resolved tickets and 20 active business days in the window |
| 3 | Component scores | Same table columns | `[Score Resolution Compliance]`, `[Score FCR]`, `[Score Productivity]`, `[Score Response Compliance]`, `[Score Median Resolve Vs Target]`, `[Score Reopen Rate]`, `[Score Aged Backlog Share]`, `[Score Reassignment Rate]` | Format `0`; data bars 0–100 | |
| 4 | Scatter | Scatter chart | X: `[Agent Median Resolve Min]`; Y: `[Agent Reopen Rate %]`; size: `[Agent Resolved (Window)]`; legend: agent | | Window slicer applies |

**Trend arrow (optional):** add a small sparkline or delta of `[Composite Score]` vs prior 30 days in a separate measure later; not required in the Phase 5 model.

---

## 5. Agent detail

**Audience:** Agents, team leads in one-to-ones  
**Question:** Where does this agent stand against the team, and what should they work on?

| # | Visual | Type | Fields / measures | Sort / format | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Agent | Slicer | `DimAgent[AgentName]` (single select) | Required | |
| 2 | Headline cards | Cards | Agent: `[Agent FCR %]`, `[Agent Resolve Target Met %]`, `[Agent Response Target Met %]`, `[Agent Open Backlog]`, `[Agent Reopen Rate %]`; beside each, team measure without TREATAS | Show n via `[Agent Resolved]` / eligible counts | |
| 3 | Composite Trend | Line | `[Composite Score]` by `DimDate[WeekStart]` for agent; team average as second series (report measure or visual calc). Subtitle: Composite Score by Week | Week ascending | Honor ScoreWindow or page period |
| 4 | Category mix | Bar | Axis: `FactTicket[Category]`; value: `[Agent Resolved]` | Descending by value | |
| 5 | Open queue | Table | `TicketNumber` as Ticket Number, `Priority`, `State`, `AssignedToName` as Assigned To, `ResolveVsTargetPct` as Resolve Vs Target Pct, `OpenedDate` | Sort `ResolveVsTargetPct` ascending; center Priority and Resolve Vs Target Pct | Filter `State` not in Closed / Resolved / Closed Complete / Fulfilled / Closed Incomplete / Closed Skipped / Cancelled / Canceled. Ticket Number opens `TicketUrl` |

---

## 6. Trends and demand

**Audience:** Peter, leadership  
**Question:** What is driving the workload, and where would problem management or self-service help?

| # | Visual | Type | Fields / measures | Sort / format | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Channel volume | Stacked area | Legend: `ContactType`; X: `WeekStart`; Y: `[Tickets Created]` | Week ascending | |
| 2 | Arrival heatmap | Matrix | Rows: weekday from `OpenedAtET`; columns: hour (ET); values: count | Conditional format density | Requires hour/weekday columns from `OpenedAtET` in Desktop if not in CSV |
| 3 | Top categories | Bar | Top 10 `Category` by `[Tickets Created]`; optional delta vs prior period | Descending | |
| 4 | Callers | Table | `CallerName` as Caller Name, `TicketNumber` as Ticket Number, `OpenedDate` as Opened Date, `Category` | | Title is Callers. Caller Name is the incident caller or request requested-for display name. Repeat-caller threshold remains a Desktop filter if needed. Ticket Number opens `TicketUrl` |
| 5 | Shift-left | Line | `[Shift-left %]` by `MonthStart` | Month ascending | |

---

## 7. Data health

**Audience:** Peter  
**Question:** Can I trust today’s numbers?  
Hide this page from other audiences via page visibility when publishing.

| # | Visual | Type | Fields / measures | Sort / format | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Run history | Table | `RunLog` columns: `StartedAtUtc`, `EndedAtUtc`, `Mode`, `RowsByTable`, `Status`, `WatermarkUtc` | Last 30 runs; newest first | |
| 2 | Missing first response source | Card | Count of tickets with blank `FirstResponseSource` | | |
| 3 | Non-roster resolver | Card | Resolved tickets whose `ResolvedByKey` is not in `DimAgent[AgentKey]` | Matches reconciliation INFO | |
| 4 | No company | Card | Tickets with blank `CompanyName` | | |
| 5 | Reconciliation | Table | `Reconciliation.csv` (import from DataFolder or add query) | FAIL first | See below |

### Reconciliation table (Phase 6)

After extract + transform, run:

```powershell
./scripts/Test-Reconciliation.ps1
```

The script writes `data/curated/Reconciliation.csv` (UTF-8, no BOM) and prints a PASS/FAIL/INFO summary. Exit code **1** when any row has `Status = FAIL`.

Import `Reconciliation.csv` into the model (same `DataFolder` as other curated files) or bind a table visual after refresh.

| Column | Meaning |
| --- | --- |
| `CheckType` | `Opened`, `Resolved`, or `DataQuality` |
| `CheckName` | Stable check id (for example `Opened\|incident\|2026-06` or `DuplicateTicketKey`) |
| `MonthKey` | `yyyy-MM` for Aggregate comparisons; blank for DQ |
| `Table` (CSV) / `SourceTable` (model) | `incident`, `sc_req_item`, or `FactTicket` — M maps CSV `Table` to model column `SourceTable` (avoids reserved TMDL keyword `Table`) |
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
- Scope: same `service_offering.name` and company exclusion as extract
- Opened / resolved compared per table; **FAIL** when `|API − Fact| / max(API, Fact) > 1%`
- DQ **FAIL**: duplicate `TicketKey`; resolved with blank `ResolveMin`; negative `ResolveMin`; `Priority` outside 1–5; `CompanyName` starts with the exclude prefix or contains an exclude phrase
- DQ **INFO** (does not fail the run): resolved tickets with non-roster `ResolvedByKey`

---

## 8. Dictionary

**Audience:** Everyone  
**Question:** How is each measure defined?

| # | Visual | Type | Fields / measures | Sort / format | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Measure definitions | Table | `DimMeasureDictionary[Measure]`, `DimMeasureDictionary[Definition]` | Sort `SortOrder` ascending; hide totals; wrap definition text | Includes the Leaderboard card measures except `AgentName`, `Shift-left %`, and the Executive summary measures except `Data As Of`. Definitions are plain language. Shared slicers do not filter this table |
