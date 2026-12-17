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

Phase 0 scaffold only. Config CSVs have schema headers; populate them in Phase 1. Module and scripts are stubs that load cleanly; business logic arrives in later phases.

## Prerequisites (later phases)

- PowerShell 7.4+ (`pwsh`)
- Pester 5
- Power BI Desktop (for Phase 5+)
- ServiceNow login stored via `scripts/Set-SnCredential.ps1` (Phase 2) — never commit credentials

## Quick check

```powershell
Import-Module ./src/SnMetrics -Force
```

## Config notes (for Phase 1)

- Replace `InstanceUrl` in `config/settings.json` with your instance (no secrets in that file).
- Fill `roster.csv` and `holidays.csv` with real values; confirm holidays against the AAES calendar.
- To find a user `sys_id`, open the user record in ServiceNow — the id is in the URL or the list column.
