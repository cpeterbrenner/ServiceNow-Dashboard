# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Phase 2 ServiceNow REST client: `Invoke-SnRequest` (Basic auth, 429/5xx/timeout retries, no retry on 401/403), `Get-SnTableRecords` (Link `rel=next` pagination), `Get-SnRecordsByIdBatch` (IN batches of 100), `Test-SnAccess` → `data/state/access.json`, `Write-SnLog`, and credential helpers (`Get-SnCredential` / `Set-SnCredential` + `scripts/Set-SnCredential.ps1` via TUN.CredentialManager).
- Pester tests mocking `Invoke-RestMethod` for three-page Link pagination, short page with `rel=next`, 429 + Retry-After, 503 then success, and 401 with no retry.
- Phase 1 configuration: populated `config/` files (settings, targets, holidays, roster, absences, channels, score_config) and public `Get-SnConfig` with validation (required settings keys, score weights sum to 100, targets for Incident/Request priorities 1–5, roster dates, unique holiday dates).
- Pester tests for `Get-SnConfig`, including one failing case per validation rule.
- Initial Phase 0 project scaffold: folder layout, config schema headers, loadable `SnMetrics` module stubs, script shells, Cursor project rules, `docs/BRIEF.md`, and `docs/REPORT_BUILD.md` placeholder.
