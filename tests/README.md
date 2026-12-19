# Tests

Pester 5+ tests: one file per public function (see `docs/BRIEF.md`).

```powershell
Import-Module ./src/SnMetrics -Force
Invoke-Pester ./tests
```

| File | Covers |
| --- | --- |
| `Get-SnConfig.Tests.ps1` | Config load and validation (Phase 1) |
| `Get-SnCallerDisplayName.Tests.ps1` | Caller / requested_for display name for VIP matching |
| `Test-SnVipName.Tests.ps1` | VIP name match against `config/vip.csv` |
