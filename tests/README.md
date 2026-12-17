# Tests

Pester 5+ tests: one file per public function (see `docs/BRIEF.md`).

```powershell
Import-Module ./src/SnMetrics -Force
Invoke-Pester ./tests
```

| File | Covers |
| --- | --- |
| `Get-SnConfig.Tests.ps1` | Config load and validation (Phase 1) |
