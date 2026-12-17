# ServiceNow help desk metrics

PowerShell extract from ServiceNow → curated CSV → Power BI report for the AAES North American IT help desk.

Design, metrics, and build phases: **[docs/BRIEF.md](docs/BRIEF.md)**.

## Layout

| Path | Purpose |
| --- | --- |
| `config/` | Settings, targets, holidays, roster, absences, channels, score weights |
| `src/SnMetrics/` | PowerShell module (public/private functions) |
| `scripts/` | Credential, extract, transform, daily run, scheduler, reconciliation |
| `tests/` | Pester 5 tests (one file per public function) |
| `data/raw/`, `data/curated/`, `data/state/` | Pipeline data (git-ignored contents) |
| `logs/` | Run logs (git-ignored contents) |
| `powerbi/` | Power BI Project files (Phase 5) |
| `docs/` | BRIEF and report-build notes |

## Status

Phase 6 complete: `scripts/Test-Reconciliation.ps1` compares Aggregate API monthly opened/resolved counts to `FactTicket.csv`, runs data-quality checks, writes `data/curated/Reconciliation.csv`, and exits 1 on FAIL. Transform remains in `scripts/Invoke-SnTransform.ps1`; extract in `scripts/Invoke-SnExtract.ps1`. Power BI semantic model arrives in Phase 5 (page build notes include Data health / reconciliation).

## Prerequisites

- PowerShell 7.4+ (`pwsh`)
- Pester 5 (for tests)
- Windows Credential Manager + `TUN.CredentialManager` (installed on first credential save)
- Power BI Desktop (for Phase 5+)
- ServiceNow login stored via `scripts/Set-SnCredential.ps1` — never commit credentials

## Quick check

```powershell
Import-Module ./src/SnMetrics -Force
Get-SnConfig
# On Windows, after setting InstanceUrl in config/settings.json:
#   ./scripts/Set-SnCredential.ps1
#   Test-SnAccess   # writes data/state/access.json
#   ./scripts/Invoke-SnExtract.ps1 -Mode Auto
#   ./scripts/Invoke-SnTransform.ps1
#   ./scripts/Test-Reconciliation.ps1
Invoke-Pester ./tests
```

## Config notes

- Replace `InstanceUrl` in `config/settings.json` with your instance hostname (no secrets in that file).
- **Holidays:** `config/holidays.csv` is seeded with US federal holidays (observed dates where the holiday falls on a weekend) for about 12 months back and 12 months ahead. **Peter must confirm** these against the AAES calendar and edit the file before relying on metrics.
- **Roster:** Replace the two example rows in `config/roster.csv` with real agents. Leave `EndDate` blank for current agents. To find a user `sys_id`, open the user record in ServiceNow — the id is in the URL (`sys_id=…`) or add the Sys ID column on a `sys_user` list view.
- Absences (`config/absences.csv`) are optional PTO days keyed by `UserSysId` and `Date`.
- Score component weights in `config/score_config.csv` must sum to 100; `Get-SnConfig` enforces that.
- `docs/validation-sample.csv` is rewritten by each transform run (up to 25 resolved tickets for manual ServiceNow checks). The committed file is a synthetic fixture sample until you run transform against real extract data.
