# ServiceNow help desk metrics

PowerShell extract from ServiceNow → curated CSV → Power BI report for the AAES North American IT help desk (service offering **AAES North American IT Workspace**).

Design, metrics, and build phases: **[docs/BRIEF.md](docs/BRIEF.md)**.

## Purpose

Measure help desk effectiveness with twelve ITIL-aligned metrics (plus a CSAT placeholder): first contact resolution, response and resolution target compliance, backlog age, reopen rate, and an eight-component agent composite score. Heavy logic runs once in PowerShell; Power BI stays a thin star schema.

## Prerequisites

- Windows machine with PowerShell 7.4+ (`pwsh`)
- Google Chrome (interactive ServiceNow login; default auth)
- Pester 5 (for tests)
- Power BI Desktop (current release; enable Power BI Project / TMDL preview options if still listed)
- A ServiceNow login that can read the tables listed in the brief (see First-time setup → access probe)
- Optional: Windows Credential Manager + `TUN.CredentialManager` only if you set `AuthMode` to `Basic`

## First-time setup

1. **Clone** this repository and open it in a terminal as your Windows user.
2. **Instance URL** — set `InstanceUrl` in `config/settings.json` to `https://<instance>.service-now.com`. Never put passwords in that file.
3. **Auth (default: browser)** — `AuthMode` is `Browser`. Extract and access probes open Chrome to `InstanceUrl`, wait while you complete SSO/MFA, then reuse that session’s cookies for Table/Aggregate API calls. No Credential Manager step is required.
   - Optional Basic auth (only if your instance allows username/password REST): set `"AuthMode": "Basic"` and run `./scripts/Set-SnCredential.ps1`.
4. **Roster** — replace the example rows in `config/roster.csv` (`AgentName`, `UserSysId`, `UserName`, `StartDate`, `EndDate`). Leave `EndDate` blank for current agents. To find a user `sys_id`, open the user record in ServiceNow — the id is in the URL (`sys_id=…`) or add the Sys ID column on a `sys_user` list view.
5. **Holidays** — `config/holidays.csv` is seeded with US federal holidays (observed dates where the holiday falls on a weekend) for about 12 months back and 12 months ahead. **Peter must confirm** these against the AAES calendar before relying on business-hours metrics.
6. **Optional absences** — add PTO days to `config/absences.csv` (`UserSysId`, `Date`) so productivity scoring is fair.
7. **Access probe** — confirm which tables your login can read (Chrome will open for login):
   ```powershell
   Import-Module ./src/SnMetrics -Force
   Test-SnAccess   # writes data/state/access.json
   ```
   Review `data/state/access.json`. First-response quality depends on `sys_journal_field` plus `sys_audit` or `metric_instance`.
8. **Validate config**:
   ```powershell
   Get-SnConfig
   Invoke-Pester ./tests
   ```

## Running an extract with browser login

From the repository root (interactive desktop session — Chrome must be able to open a window):

```powershell
Import-Module ./src/SnMetrics -Force

# Access probe (opens Chrome; log in when prompted)
Test-SnAccess

# Full extract (opens Chrome again unless you pass -Session)
./scripts/Invoke-SnExtract.ps1 -Mode Full

# Or connect once and reuse the session for several commands:
$session = Connect-SnBrowserSession
try {
    Test-SnAccess -Session $session
    Invoke-SnExtract -Mode Full -Session $session
}
finally {
    Disconnect-SnBrowserSession -Session $session
}
```

Login detection: Chrome is started with a temporary profile and remote debugging; the module polls until the active page is on the instance host (not `login.do` / SSO) and session cookies such as `JSESSIONID` / `glide_session_store` are present. Cookie values are never written to logs. If login is not finished before `BrowserLoginTimeoutSec` (default 300), the command fails with a clear timeout message.

## Running manually

From the repository root:

```powershell
# Full daily pipeline (Extract Auto → Transform → Reconciliation)
# Extract/reconciliation open Chrome for login when AuthMode=Browser
./scripts/Invoke-DailyRun.ps1

# Or step by step
./scripts/Invoke-SnExtract.ps1 -Mode Auto    # Full if no watermarks; else Incremental
./scripts/Invoke-SnTransform.ps1
./scripts/Test-Reconciliation.ps1
```

Optional: copy curated outputs and config to a synced OneDrive/SharePoint folder for Power BI service refresh:

```powershell
./scripts/Invoke-DailyRun.ps1 -CopyTo "$env:OneDrive\ServiceDeskMetrics"
```

Logs append to `logs/run-yyyyMMdd.log`. Each run writes a row to `data/curated/RunLog.csv`. Exit code `0` = success; `1` = failure (pipeline stops at the first failed step).

## Scheduling

Register a weekday morning Task Scheduler job (current user, logged-on only; 60-minute limit). **Browser auth requires an interactive desktop** so Chrome can open for login — unattended Basic auth (`AuthMode=Basic` + Credential Manager) is the path for fully non-interactive runs if your instance allows it:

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
4. Refresh the model. Build the six pages using [docs/REPORT_BUILD.md](docs/REPORT_BUILD.md). Measure DAX: [docs/MEASURES.md](docs/MEASURES.md).

## Changing targets, weights, roster and holidays

| Change | File | Notes |
| --- | --- | --- |
| Response / resolve targets | `config/targets.csv` | Priorities 1–5 for Incident and Request; clocks are Business minutes |
| Composite score weights / anchors | `config/score_config.csv` | Weights must sum to **100**; `Get-SnConfig` enforces this |
| Agents on the leaderboard | `config/roster.csv` | Must use ServiceNow user `sys_id` values |
| Business-day calendar | `config/holidays.csv` | Unique dates; confirm AAES list |
| Live channels for FCR | `config/channels.csv` | `IsLive=true` for phone, walk-in, chat |
| PTO / absences | `config/absences.csv` | Optional; affects productivity score |
| Instance, offering, overlap, etc. | `config/settings.json` | No secrets |

After edits, re-run transform (or the full daily run) so curated fact/dim tables pick up roster, holiday, and target-driven flags. `DimTarget` and `ConfigScore` in the Power BI model read directly from `ConfigFolder` (`targets.csv`, `score_config.csv`), so weight/anchor/target edits apply on the next model refresh without rewriting curated copies.

## How each metric is calculated

- **Metric catalog, formulas, and targets:** [docs/BRIEF.md](docs/BRIEF.md) (Metric catalog, Precise definitions, Agent composite score).
- **Power BI measure list (DAX + plain English):** [docs/MEASURES.md](docs/MEASURES.md).
- **Business rules in code:** each rule is a public function under `src/SnMetrics/Public/` with a matching Pester test (for example `Get-BusinessMinutes`, `Get-FcrFlags`, `Get-TargetResult`).

Curated flags such as `MetResolve`, `IsFCR`, and `ResolveMin` are computed in PowerShell so DAX only aggregates.

## Troubleshooting

| Symptom | What to do |
| --- | --- |
| **401 or 403** | Do not retry repeatedly (account lockout risk). Re-run the command and complete Chrome login (or `Set-SnCredential.ps1` only when `AuthMode=Basic`), confirm roles, and check `Test-SnAccess`. |
| **429 rate limiting** | The client waits for `Retry-After` (default 60s) and logs rate-limit headers. Reduce concurrency; ask admin if a strict inbound REST rule applies. |
| **Short pages / missing rows** | `sysparm_limit` applies before ACLs; pagination continues while `Link` has `rel=next`. Never stop on a short page alone. Compare totals to `X-Total-Count`. |
| **Missing first response source** | Check `access.json` for journal/audit/metric readability. Transform falls back per `FirstResponseSourceOrder`; a high “resolution” share means weaker first-response data. |
| **BSI exclusion** | Extract builds `companyNOT IN` from `core_company` names starting with the prefix; transform drops any remaining `company.name` that starts with the prefix (case-insensitive). Empty company is kept. |
| **Daylight saving time** | Business minutes use `TimeZoneInfo` id `Eastern Standard Time`, which handles DST. Spot-check tickets around spring-forward / fall-back with `docs/validation-sample.csv`. |
| **Reconciliation FAIL** | Open `data/curated/Reconciliation.csv`. Differences over 1% vs Aggregate API are FAIL; explain scope moves or re-run full extract. |
| **Module / config errors** | `Get-SnConfig` names the file and row. Score weights must sum to 100; targets must cover priorities 1–5 for both types. |

## Data retention

- Rolling **HistoryMonths** (default 12) of ticket history. After each extract merge, inactive tickets older than that window (and their child rows) are dropped from `data/raw`.
- Watermarks live in `data/state/watermarks.json` and advance only after a successful extract write.
- `data/`, `logs/` contents are git-ignored; keep credentials out of the repo.

## Known limitations

- **Deleted ServiceNow records** are not detected by incremental extract. Run `./scripts/Invoke-SnExtract.ps1 -Mode Full` periodically (for example monthly) to drop them.
- **Personal login dependency** — default auth uses Peter’s interactive Chrome/SSO session on this machine. `Set-SnCredential` / Credential Manager remain available only for `AuthMode=Basic`. A later service account or OAuth client would replace browser login.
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
# On Windows, after setting InstanceUrl (AuthMode=Browser opens Chrome for login):
#   Test-SnAccess
#   ./scripts/Invoke-SnExtract.ps1 -Mode Full
#   ./scripts/Invoke-DailyRun.ps1
Invoke-Pester ./tests
```
