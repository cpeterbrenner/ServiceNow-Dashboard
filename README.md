# ServiceNow help desk metrics

PowerShell extract from ServiceNow → curated CSV → Power BI report for the AAES North American IT help desk (service offering **AAES North America User IT Workplace**).

Design, metrics, and build phases: **[docs/BRIEF.md](docs/BRIEF.md)**.

## Purpose

Measure help desk effectiveness with twelve ITIL-aligned metrics (plus a CSAT placeholder): first contact resolution, response and resolution target compliance, backlog age, reopen rate, and an eight-component agent composite score. Heavy logic runs once in PowerShell; Power BI stays a thin star schema.

## Prerequisites

- Windows machine with PowerShell 7.4+ (`pwsh`)
- Google Chrome (interactive ServiceNow login; default extract transport)
- Pester 5 (for tests)
- Power BI Desktop (current release; enable Power BI Project / TMDL preview options if still listed)
- A ServiceNow login that can open list views for `incident`, `sc_req_item`, and `core_company`, and that can read Table API rows for `sc_task`, `sys_journal_field`, and `sys_audit` or `metric_instance` (needed for related-row extract; Basic auth is optional)
- Optional: Windows Credential Manager + `TUN.CredentialManager` only if you set `AuthMode` to `Basic`

## First-time setup

1. **Clone** this repository and open it in a terminal as your Windows user.
2. **Instance URL** — set `InstanceUrl` in `config/settings.json` to `https://<instance>.service-now.com`. Never put passwords in that file.
3. **Auth (default: Chrome list.do CSV)** — `AuthMode` is `Browser`. Close leftover Chrome windows that use `%LOCALAPPDATA%\SnMetrics\ChromeProfile` before extract. Extract opens Chrome with that profile and remote debugging, navigates to `{InstanceUrl}/sp`, waits for you to sign in and press Enter, then downloads `{table}_list.do?CSV&sysparm_query=…&sysparm_fields=…` into your Downloads folder (same mechanics as the working KPI `Export-ServiceNow*.ps1` scripts). After login it captures the Chrome SSO cookies and uses the Table API for related `sc_task`, journal, and state-change rows. Scope filters still follow **BRIEF** (`service_offering` + BSI prefix and `CompanyExcludeContains` company exclusion + opener Guest Guest excluded unless short description contains BSP New Hire Equipment Request), not the KPI scripts’ `assignment_group` filters. No Credential Manager step is required.
   - Optional Basic auth (Table API with username/password REST): set `"AuthMode": "Basic"` and run `./scripts/Set-SnCredential.ps1`.
4. **Roster** — replace the example rows in `config/roster.csv` (`AgentName`, `UserSysId`, `UserName`, `StartDate`, `EndDate`). Leave `EndDate` blank for current agents. To find a user `sys_id`, open the user record in ServiceNow — the id is in the URL (`sys_id=…`) or add the Sys ID column on a `sys_user` list view.
5. **Holidays** — `config/holidays.csv` is seeded with US federal holidays (observed dates where the holiday falls on a weekend) for about 12 months back and 12 months ahead. **Peter must confirm** these against the AAES calendar before relying on business-hours metrics.
6. **Optional absences** — add PTO days to `config/absences.csv` (`UserSysId`, `Date`) so productivity scoring is fair.
7. **VIP users** — add display names to `config/vip.csv` (`VipName`), one name per row, matching ServiceNow caller / requested-for names. Re-run extract and transform after edits so the VIP Tickets page can list their open tickets.
8. **Access probe** — `Test-SnAccess` uses the Table API. Browser extract captures Chrome SSO cookies after list.do login and runs the probe automatically so related-row pulls know whether `sys_audit` or `metric_instance` is readable.
9. **Validate config**:
   ```powershell
   Get-SnConfig
   Invoke-Pester ./tests
   ```

## Running an extract with Chrome list.do CSV

From the repository root (interactive desktop session — Chrome must be able to open a window):

```powershell
Import-Module ./src/SnMetrics -Force

# Full extract: Chrome opens /sp → sign in → press Enter → CSV downloads for
# core_company, incident, and sc_req_item (BRIEF service_offering queries)
./scripts/Invoke-SnExtract.ps1 -Mode Full

# Or live helper with an InstanceUrl override (does not rewrite settings.json)
./scripts/Invoke-LiveBrowserExtract.ps1 -InstanceUrl 'https://<instance>.service-now.com'
```

How it mirrors the KPI scripts:

1. Build encoded `sysparm_query` + `sysparm_fields` (query from `New-SnTicketQuery` / BRIEF; fields from `Get-SnExtractFieldList`).
2. Navigate Chrome to `{InstanceUrl}/{table}_list.do?CSV&sysparm_query=…&sysparm_fields=…`.
3. Use Chrome `--user-data-dir` (SnMetrics profile) and wait for a finished CSV in `%USERPROFILE%\Downloads` (ignore prior files; skip `*.crdownload`; require stable file size).
4. User logs in in Chrome when prompted (`/sp` + Enter), then exports reuse that profile.
5. Extract captures SSO cookies from the same Chrome window and pulls related rows with `Get-SnRecordsByIdBatch` (Table API, 100-id batches).

`CsvDownloadTimeoutSec` in settings (default 600) caps the download wait. Passwords are never prompted by the module and never written to disk or logs.

## Running manually

From the repository root:

```powershell
# Full daily pipeline (Extract Auto → Transform → Reconciliation)
# Extract opens Chrome for list.do CSV when AuthMode=Browser
./scripts/Invoke-DailyRun.ps1

# Or step by step
./scripts/Invoke-SnExtract.ps1 -Mode Auto    # Full if no watermarks; else Incremental
./scripts/Invoke-SnTransform.ps1
./scripts/Test-Reconciliation.ps1            # Aggregate API — needs AuthMode=Basic today
```

Optional: copy curated outputs and config to a synced OneDrive/SharePoint folder for Power BI service refresh:

```powershell
./scripts/Invoke-DailyRun.ps1 -CopyTo "$env:OneDrive\ServiceDeskMetrics"
```

Logs append to `logs/run-yyyyMMdd.log`. Each run writes a row to `data/curated/RunLog.csv`. Exit code `0` = success; `1` = failure (pipeline stops at the first failed step).

## Scheduling

Register a weekday morning Task Scheduler job (current user, logged-on only; 60-minute limit). **Chrome list.do extract requires an interactive desktop** so you can complete SSO and press Enter — unattended Basic auth (`AuthMode=Basic` + Credential Manager) is the path for fully non-interactive runs if your instance allows REST:

```powershell
./scripts/Register-DailyTask.ps1
# or with OneDrive sync:
./scripts/Register-DailyTask.ps1 -CopyTo "$env:OneDrive\ServiceDeskMetrics"
```

Task name: **ServiceDesk Metrics Daily**, Monday–Friday at **06:00**, runs `pwsh` with `scripts/Invoke-DailyRun.ps1`.

Remove it with:

```powershell
./scripts/Register-DailyTask.ps1 -Unregister
```

Schedule Power BI service refresh about an hour later if you use `-CopyTo` with a SharePoint/OneDrive folder connector.

## Opening the Power BI report

1. Ensure curated CSV files exist under `data/curated/` (and config under `config/`) after a successful transform.
2. Open `powerbi/ServiceDesk/ServiceDesk.pbip` in Power BI Desktop (enable Project / TMDL preview features if still listed).
3. Set the `DataFolder` parameter to the absolute path of `data/curated` and `ConfigFolder` to the absolute path of `config` (or the synced `-CopyTo` folders). See `powerbi/README.md`.
4. Refresh the model. Build the report pages, including Dictionary, using [docs/REPORT_BUILD.md](docs/REPORT_BUILD.md). Measure DAX: [docs/MEASURES.md](docs/MEASURES.md).

## Changing targets, weights, roster, holidays and VIPs

| Change | File | Notes |
| --- | --- | --- |
| Response / resolve targets | `config/targets.csv` | Priorities 1–5 for Incident and Request; clocks are Business minutes |
| Composite score weights / anchors | `config/score_config.csv` | Weights must sum to **100**; `Get-SnConfig` enforces this |
| Agents on the leaderboard | `config/roster.csv` | Must use ServiceNow user `sys_id` values |
| VIP users | `config/vip.csv` | `VipName` is the ServiceNow display name; unique, case-insensitive |
| Business-day calendar | `config/holidays.csv` | Unique dates; confirm AAES list |
| Live channels for FCR | `config/channels.csv` | `IsLive=true` for phone, walk-in, chat |
| PTO / absences | `config/absences.csv` | Optional; affects productivity score |
| Instance, offering, overlap, etc. | `config/settings.json` | No secrets |

After edits, re-run transform (or the full daily run) so curated fact/dim tables pick up roster, holiday, VIP, and target-driven flags. A full extract is needed after adding VIP names if raw files were captured before `caller_id.name` / `requested_for.name` were added to the extract fields. `DimTarget` and `ConfigScore` in the Power BI model read directly from `ConfigFolder` (`targets.csv`, `score_config.csv`), so weight/anchor/target edits apply on the next model refresh without rewriting curated copies.

## How each metric is calculated

- **Metric catalog, formulas, and targets:** [docs/BRIEF.md](docs/BRIEF.md) (Metric catalog, Precise definitions, Agent composite score).
- **Power BI measure list (DAX + plain English):** [docs/MEASURES.md](docs/MEASURES.md).
- **Business rules in code:** each rule is a public function under `src/SnMetrics/Public/` with a matching Pester test (for example `Get-BusinessMinutes`, `Get-FcrFlags`, `Get-TargetResult`).

Curated flags such as `MetResolve`, `IsFCR`, and `ResolveMin` are computed in PowerShell so DAX only aggregates.

## Troubleshooting

| Symptom | What to do |
| --- | --- |
| **Chrome login / CSV timeout** | Close leftover Chrome windows that use `%LOCALAPPDATA%\SnMetrics\ChromeProfile`, complete SSO on `/sp`, press Enter, and leave Downloads writable. If no CSV appears within `CsvDownloadTimeoutSec`, check the Chrome tab for ACL/login redirects and clear stuck `*.crdownload` files. |
| **401 or 403 (Basic/REST)** | Do not retry repeatedly (account lockout risk). Run `Set-SnCredential.ps1`, confirm roles, and check `Test-SnAccess`. |
| **429 rate limiting** | REST client waits for `Retry-After` (default 60s). Applies to `AuthMode=Basic` / reconciliation Aggregate API only. |
| **Short pages / missing rows** | REST only: `sysparm_limit` applies before ACLs; pagination continues while `Link` has `rel=next`. |
| **Missing first response source** | Browser extract uses list.do for tickets, then Table API with the Chrome SSO cookies for comments and state changes. If cookie capture or those Table API calls fail, first response falls back per `FirstResponseSourceOrder` (often resolution). Close leftover Chrome windows using `%LOCALAPPDATA%\SnMetrics\ChromeProfile` and re-run extract. |
| **Company exclusion** | Extract builds `companyNOT IN` from `core_company` for names that start with `BSI` or contain a `CompanyExcludeContains` phrase (list.do CSV when Browser; Table API when Basic). Browser list.do omits `company.name` LIKE filters and drops matching companies after download. Transform drops any remaining matching `company.name` (case-insensitive). Empty company is kept, including Guest Guest tickets whose short description contains `BSP New Hire Equipment Request`. |
| **Guest Guest opener** | Guest Guest tickets are excluded except those whose short description contains `BSP New Hire Equipment Request` (`OpenedByExcludeKeepShortDescription`). REST queries exclude other Guest Guest tickets and add a second `^NQ` query for that exception. Browser list.do downloads the scope query, then extract and transform keep only the exception. A full extract is required to load previously excluded BSP New Hire tickets. |
| **Daylight saving time** | Business minutes use `TimeZoneInfo` id `Eastern Standard Time`, which handles DST. Spot-check tickets around spring-forward / fall-back with `docs/validation-sample.csv`. |
| **Reconciliation FAIL** | Open `data/curated/Reconciliation.csv`. Differences over 1% vs Aggregate API are FAIL; explain scope moves or re-run full extract. |
| **Module / config errors** | `Get-SnConfig` names the file and row. Score weights must sum to 100; targets must cover priorities 1–5 for both types. |

## Data retention

- Rolling **HistoryMonths** (default 12) of ticket history. After each extract merge, inactive tickets older than that window (and their child rows) are dropped from `data/raw`.
- Watermarks live in `data/state/watermarks.json` and advance only after a successful extract write.
- `data/`, `logs/` contents are git-ignored; keep credentials out of the repo.

## Known limitations

- **Deleted or out-of-scope open tickets** are not detected by incremental extract. A Full extract looks up previously open incidents and requests that the full download did not return, then updates or drops those rows when the lookup confirms the change. If the full download looks short, or the lookup cannot run, the stored row is kept.
- **Personal login dependency** — default extract uses Peter’s interactive Chrome/SSO session on this machine (list.do CSV). `Set-SnCredential` / Credential Manager remain available only for `AuthMode=Basic`.
- **Browser related rows** — ticket tables still download via list.do. Related `sc_task`, journal, and state-change rows use the Table API with Chrome SSO cookies and the ServiceNow `X-UserToken`. If the Table API is not readable for those tables, extract logs a warning and first-response / request-agent attribution stay partial.
- **Reconciliation** (`Test-Reconciliation.ps1`) still uses the Aggregate API and needs `AuthMode=Basic` (or another REST path).
- Reopen rate applies to **incidents only**; requested items have no reopen count.
- FCR requires the opener and resolver to be the same agent; hand-offs in the same contact are not counted as FCR.

## Layout

| Path | Purpose |
| --- | --- |
| `config/` | Settings, targets, holidays, roster, absences, channels, score weights |
| `src/SnMetrics/` | PowerShell module (public/private functions) |
| `scripts/` | Credential, extract, transform, daily run, scheduler, reconciliation |
| `tests/` | Pester 5 tests (one file per public function) |
| `data/raw/`, `data/curated/`, `data/state/` | Pipeline data (git-ignored contents) |
| `logs/` | Run logs (git-ignored contents) |
| `powerbi/ServiceDesk/` | ServiceDesk.pbip + TMDL semantic model + report stub |
| `docs/` | BRIEF, REPORT_BUILD, MEASURES, validation sample |

## Quick check

```powershell
Import-Module ./src/SnMetrics -Force
Get-SnConfig
# On Windows, after setting InstanceUrl (AuthMode=Browser → Chrome list.do CSV):
#   ./scripts/Invoke-SnExtract.ps1 -Mode Full
#   ./scripts/Invoke-DailyRun.ps1
Invoke-Pester ./tests
```
