# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Full extract looks up stored open incidents and requests that the full download did not return, then updates or drops those rows. Incremental extract, the 1440-minute overlap, merge, and retention are unchanged.
- Open backlog tickets and Aged backlog tickets list Ticket Number, Assigned To, Priority, State, Opened Date, and Short Description. Priority is centered. Transform writes `ShortDescription` from ServiceNow `short_description`.
- Ticket Number cells on the report tables open the matching ServiceNow incident or requested item. Transform writes `TicketUrl` from `InstanceUrl`, ticket type, and `TicketKey`.
- Executive summary Open Backlog and Aged Backlog cards open a ticket list for that count. The list keeps the selected period, ticket type, and priority, and includes still-open tickets opened before the period start.
- Dictionary report page with a Measure / Definition table. Entries include the Leaderboard card measures except AgentName, Shift-left %, and the Executive summary measures except Data As Of, stored in calculated table `DimMeasureDictionary`. The Composite Score entry describes the 0 to 100 leaderboard score, its eight component weights, and how blank components and rank eligibility work. Each component score entry describes what the score measures, its weight, direction, anchors, and sample minimum.
- Transform writes `AssignedToName` from ServiceNow `assigned_to.name` (or the list.do display name). Report tables show that name in Assigned To, including assignees who are not on the roster.
- Browser extract keeps list.do for tickets and, after Chrome SSO, captures session cookies to pull related `sc_task`, journal comments, and state-change rows through the Table API.
- VIP Tickets report page listing currently open tickets whose caller (incidents) or requested_for (requests) matches a name in `config/vip.csv`. Transform writes `CallerName` and `IsVip`. Extract adds `caller_id.name` and `requested_for.name`.
- Power BI report pages scaffolded in PBIR (`ServiceDesk.Report/definition/pages/`): Executive summary, Operations queue, Agent leaderboard, Agent detail, Trends and demand, Data health (hidden). Shared period / ticket type / priority slicers and Data As Of stamp. `Reconciliation` table + data-health measures. Generator: `scripts/scaffold-report-pages.mjs`.

### Changed

- Open backlog tickets, Aged backlog tickets, At Risk / Open Tickets, and Aged On Hold color a row only when State is exactly Open. Age uses the Aged Backlog business-day definition. Five or more business days and fewer than 10 uses Accent Yellow `#FFF472` as the row background with Deep Blue `#0B1D47` font. Ten or more business days uses Accent Red `#FF715B` as the row background with Deep Blue font. Accent Red wins over Accent Yellow. Other states and younger Open rows keep Deep Blue font and the normal row background.
- Every report page shows the title ServiceNow Metrics in Deep Blue `#0B1D47` from the ASSA ABLOY theme. Visual titles on cards, charts, tables, pivots, and slicers use the same Deep Blue.
- Cards, charts, tables, pivots, and slicers use white fill, a thin light border, rounded corners, and a light gray shadow. Titles stay Deep Blue and sit inside the card at the top left.
- Tickets whose company name starts with or contains `Door Doctor` are excluded everywhere through `CompanyExcludeContains`. `Door Doctor Ottawa` stays on the list.
- Tickets whose company name starts with or contains `Pro-Door & Dock Systems` or `Door Doctor Ottawa` are excluded everywhere through `CompanyExcludeContains`.
- Guest Guest tickets stay excluded, except tickets whose short description contains `BSP New Hire Equipment Request`. REST queries keep that exception inside the same scope filters. Extract, transform, and reconciliation apply the same rule.
- Browser list.do extract no longer applies `company.nameNOT LIKE` filters, which dropped tickets with an empty company. Extract now drops excluded companies after download and keeps empty company, so Guest Guest BSP New Hire tickets with no company are loaded.
- Operations queue no longer shows the Tickets Created and Tickets Resolved cards. Aged On Hold fills that space and lists Ticket Number, Assigned To, Priority, State, Opened Date, BD Since Update, and Short Description.
- Agent detail Composite Trend card title is `Composite Trend`, and the subtitle is `Composite Score by Week`.
- Tickets whose company name starts with or contains `M.C.F. Equipment`, `Lenworth Building Services`, `Nex Industries Supplies`, `Dock & Door Holding`, `Mar-Lin Distributing`, `SDA Sales US`, or `J. H. Enterprises` are excluded everywhere, using the same extract, transform, and reconciliation path as the BSI company exclusion. Empty company is still kept.
- Period slicers on every page end at the Data As Of date, the date of the latest successful RunLog row. Dates after that stamp stay in `DimDate` for aging lookups and are hidden from the slicer.
- Executive summary no longer shows the FCR and Met definition footnote. Those definitions stay on the Dictionary page.
- Trends and demand Callers table shows `CallerName` labeled Caller Name instead of `CallerKey`.
- Desktop report polish: readable table headers, Open by Priority / At Risk titles, VIP table without CompanyName, Agent detail Open queue includes Assigned To, and Callers table title. Scaffold and report-build notes match those visuals.
- Agent rank eligibility now requires 10 resolved tickets in the score window. The 20 active-business-day minimum, Composite Score, and rank order are unchanged.
- Agent leaderboard table sorts by `[Agent Rank]` ascending by default.
- Agent leaderboard table hides the Total row.
- Extract, transform, and reconciliation exclude tickets opened by **Guest Guest** (`OpenedByExcludeName`). Extract adds `opened_by.name!=Guest Guest`, then drops matching raw rows (and their child rows). Transform drops remaining matches. Browser reconciliation counts drop those openers client-side.
- Reconciliation (`Test-Reconciliation.ps1` / `Invoke-SnReconciliation`) uses Chrome list.do CSV counts when `AuthMode=Browser` (same login pattern as extract); Aggregate API remains for `AuthMode=Basic`. Resolved queries use numeric state codes (`stateIN6,7` / `state=3`); BSI exclusion for ListDo counts is applied client-side after CSV download.
- `ServiceOfferingName` updated to **AAES North America User IT Workplace** (confirmed ServiceNow value).

### Fixed

- Open Backlog and Aged Backlog now age the queue to today when the Period slicer includes future `DimDate` dates. An unfiltered slicer no longer treats every open ticket as older than 10 business days.
- Browser extract no longer stalls after Chrome SSO Enter: cookie capture now uses `Storage.getCookies` on current Chrome, which removed `Network.getAllCookies` from the browser DevTools target. CDP connect/send results are no longer mixed into the cookie payload.
- Browser Table API calls now send the ServiceNow `X-UserToken` (`window.g_ck`) with the Chrome SSO cookies. Cookie-only REST calls were returning HTTP 401.
- Chrome DevTools target listing now parses `/json/list` as separate page objects so the ServiceNow tab WebSocket can be used for the user token.
- `Score Productivity`: drop `VAR`/`RETURN` inside `FILTER`; precompute `EligibleAgents` then `PERCENTILEX.INC` (Desktop flagged the measure; Composite Score cascaded).
- Windowed agent measures: materialize `[Score Window Start]` / `[Latest Data Date]` into VARs before `CALCULATE` boolean filters (Desktop PLACEHOLDER-in-table-filter error on `Agent Resolved (Window)` and dependents).
- Score measures: drop unused `VAR Weight` (Desktop reported “syntax for 'Weight' is incorrect”); nest `OR` in `Score Productivity` (DAX `OR` accepts only 2 args). Sync `docs/MEASURES.md`.
- Power BI Desktop “Something's wrong with one or more fields…” on scaffolded PBIR visuals: re-indent `_Measures` properties to TMDL depth 2 (over-indented `formatString`/`displayFolder` were parsed as DAX); quote formatStrings containing `#`/`%`; `[Data As Of]` single-line `FORMAT(...)`; Reconciliation `SourceTable`; unique `lineageTag`s; chart `active` cleanup.
- Browser reconciliation: Opened API counts were ~25–32% high because list.do `company.nameNOT LIKEBSI%` did not exclude BSI companies (exactly the Fact gap). `Get-SnListDoCount` now exports `company.name` and drops prefix matches locally. Resolved API counts were 0 because display-label filters (`stateINClosed,Resolved`) return empty list.do CSVs; queries now use choice values.
- Browser reconciliation residual gaps: month bounds now use UTC instants of Eastern midnights (Fact `OpenedDate`/`EndDate` are Eastern); Resolved queries also apply the extract `HistoryMonths` `opened_at` floor so old openings resolved in-window are not counted.
- Transform no longer skips all list.do tickets for priority: `ConvertTo-SnPriority` accepts labels like `4 - Low` / `3 - Medium`. `Get-TicketStatusFlags` also accepts list.do state labels (`Closed`, `Closed Complete`, `Waiting for response`, etc.).
- Browser/list.do extract returned 0 tickets because the BSI `companyNOT IN` clause (~4k chars, 126 companies) blew the export URL past ~5k characters. ListDo now uses compact `company.nameNOT LIKEBSI%^ORcompanyISEMPTY`; Rest/Table API still uses sys_id `NOT IN`. Warn when a list.do URL exceeds 2000 characters.
- Empty curated exports no longer break Power BI: `Export-SnCsv -ColumnNames` writes a header-only CSV when there are zero rows; `Invoke-SnTransform` passes FactTicket/dim column names; FactTicket M query returns a typed empty table when the CSV is 0 bytes.
- Power BI `DataFolder` / `ConfigFolder` defaults now point at Peter's local clone (`...\ServiceNow Dashboard\ServiceNow-Dashboard\data\curated` and `...\config`) so Desktop can find curated CSVs and config after open.
- Power BI Desktop TMDL open failure on relationships: remove comments from `relationships.tmdl`. `///` serializes as unsupported relationship `Description`; `#` is rejected as `Unexpected line type: Other` in Desktop 2.160.x.
- Power BI Desktop TMDL open failure (`Unsupported property - dataView`): remove `dataView: full` from `DimDate.tmdl`. Date-table marking remains via table `dataCategory: Time` and the `Date` column `dataCategory: Date` / `isKey` (accepted by Desktop 2.160.x).
- Power BI Desktop TMDL open failure (`Unexpected line type: ReferenceObject` on `ref table`): unindent `ref table` lines in `model.tmdl` so they sit at column 0 under `model` (Desktop does not accept tab-indented refs).

### Changed

- Default extract transport (`AuthMode=Browser`) is **Chrome list.do CSV download**, matching the working KPI `Export-ServiceNowIncidents.ps1` / `Export-ServiceNowRequestedItems.ps1` pattern: open `{InstanceUrl}/sp`, press Enter after SSO, then `{table}_list.do?CSV&sysparm_query=…&sysparm_fields=…` with `--user-data-dir` and Downloads-folder wait. Query filters still follow **BRIEF** (`service_offering` + BSI), not KPI `assignment_group` filters.
- `Set-SnCredential.ps1` / Credential Manager remain optional for `AuthMode=Basic` (Table API) only.
- README documents list.do extract, related-row gaps, and reconciliation REST dependency.

### Added

- `Request-SnChromeLogin`, `New-SnListDoExportUrl`, `Wait-SnChromeCsvDownload`, `ConvertFrom-SnListDoCsv`, `Invoke-SnListDoCsvExport`, plus Pester coverage for URL building and download wait (mocked).
- Settings: `AuthMode`, `BrowserLoginTimeoutSec`, `BrowserLoginPollSeconds`, `CsvDownloadTimeoutSec`.
- Legacy `Connect-SnBrowserSession` (CDP cookie capture) remains available for optional cookie REST helpers; ticket extract no longer depends on it.

- Phase 5 Power BI project `powerbi/ServiceDesk/ServiceDesk.pbip` with TMDL semantic model: `DataFolder` / `ConfigFolder` parameters, typed `Csv.Document` (en-US) queries, star schema relationships (no DimAgent–FactTicket link), `ScoreWindow`, and `_Measures` (Volume, Speed, Compliance, Quality, Backlog, Agent, Score) including TREATAS agent variants, composite score components, Productivity, Composite Score, Is Ranked, Agent Rank.
- Full `docs/MEASURES.md` (every measure: DAX + one-line English) and six-page `docs/REPORT_BUILD.md` checklist.

## [1.0.0] - 2026-12-17

### Added

- Phase 7 daily operations: `scripts/Invoke-DailyRun.ps1` runs Extract (Auto) → Transform → Reconciliation, stops on first failure, writes one summary log line, and supports optional `-CopyTo` for curated + config sync folders.
- `scripts/Register-DailyTask.ps1` registers Windows Task Scheduler task **ServiceDesk Metrics Daily** (Mon–Fri 06:00, current user, logged-on only, 60-minute limit) with `-Unregister`.
- Full README: Purpose, Prerequisites, First-time setup, Running manually, Scheduling, Opening the Power BI report, Changing targets/weights/roster/holidays, How each metric is calculated (links to `docs/MEASURES.md` and the brief), Troubleshooting, Data retention, Known limitations.
- `docs/MEASURES.md` stub linking measure definitions to `docs/BRIEF.md` until Phase 5 DAX listings land.
- Phase 6 reconciliation: `Invoke-SnReconciliation` / `scripts/Test-Reconciliation.ps1` compares ServiceNow Aggregate API opened/resolved counts to `FactTicket.csv` for the last six full months (FAIL when difference > 1%), runs FactTicket data-quality checks, writes `data/curated/Reconciliation.csv`, prints a console summary, and exits 1 on FAIL. Helpers: `Get-SnAggregateCount`, `Get-SnReconciliationMonths`, `New-SnReconciliationQuery`, `Measure-SnCountDifference`, `Test-FactTicketDataQuality`. Data health page notes updated in `docs/REPORT_BUILD.md`.
- Phase 4 transform pipeline: `Invoke-SnTransform` / `scripts/Invoke-SnTransform.ps1` applies defensive BSI/service_offering scope drops, computes business/calendar minutes, first response, targets, FCR, status flags, and request resolvers, then writes curated `FactTicket`, `DimDate`, `DimAgent`, `DimAgentDay`, `DimTarget`, `ConfigScore` (UTF-8 no BOM) plus `docs/validation-sample.csv`.
- Metric rule functions with Pester coverage: `Get-BusinessMinutes` / `Get-CalendarMinutes` (including DST 2026-03-08 and 2026-11-01), `Get-FirstResponse`, `Get-TargetResult`, `Get-FcrFlags`, `Get-RequestResolver`, `Get-TicketStatusFlags`, `Select-SnInScopeTickets`, dimension builders, and `New-SnValidationSample`.
- Phase 3 extract pipeline: `Invoke-SnExtract` / `scripts/Invoke-SnExtract.ps1` with Auto|Full|Incremental modes, BSI `core_company` exclusion (`excluded_companies.csv`), ticket + related-row pulls (`sc_task`, journal comments, `sys_audit`/`metric_instance` via `access.json`), raw CSV merge by `sys_id`, HistoryMonths retention, watermarks only after successful writes, and `RunLog.csv`.
- Extract helpers: `Resolve-SnExtractMode`, `New-SnTicketQuery`, `New-SnBsiExclusionClause`, `Get-SnExtractFieldList`, `Merge-SnRawRecords`, `Select-SnRetainedRawData`, `Export-SnCsv` / `Import-SnCsv`, watermark and RunLog helpers.
- Pester coverage for query builder (full/incremental ± BSI), merge (update wins, no duplicates), retention (tickets + children), and watermark not advanced when a raw write fails.
- Phase 2 ServiceNow REST client: `Invoke-SnRequest` (Basic auth, 429/5xx/timeout retries, no retry on 401/403), `Get-SnTableRecords` (Link `rel=next` pagination), `Get-SnRecordsByIdBatch` (IN batches of 100), `Test-SnAccess` → `data/state/access.json`, `Write-SnLog`, and credential helpers (`Get-SnCredential` / `Set-SnCredential` + `scripts/Set-SnCredential.ps1` via TUN.CredentialManager).
- Pester tests mocking `Invoke-RestMethod` for three-page Link pagination, short page with `rel=next`, 429 + Retry-After, 503 then success, and 401 with no retry.
- Phase 1 configuration: populated `config/` files (settings, targets, holidays, roster, absences, channels, score_config) and public `Get-SnConfig` with validation (required settings keys, score weights sum to 100, targets for Incident/Request priorities 1–5, roster dates, unique holiday dates).
- Pester tests for `Get-SnConfig`, including one failing case per validation rule.
- Initial Phase 0 project scaffold: folder layout, config schema headers, loadable `SnMetrics` module stubs, script shells, Cursor project rules, `docs/BRIEF.md`, and `docs/REPORT_BUILD.md` placeholder.
