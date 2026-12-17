@{
    RootModule        = 'SnMetrics.psm1'
    ModuleVersion     = '0.2.0'
    GUID              = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890'
    Author            = 'AAES North American IT'
    CompanyName       = 'AAES'
    Copyright         = '(c) AAES. All rights reserved.'
    Description       = 'ServiceNow help desk metrics: extract, transform, and curated CSV pipeline for Power BI.'
    PowerShellVersion = '7.4'
    FunctionsToExport = @(
        'Get-SnConfig'
        'Get-SnCredential'
        'Set-SnCredential'
        'Get-SnTableRecords'
        'Get-SnRecordsByIdBatch'
        'Test-SnAccess'
        'Write-SnLog'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{
        PSData = @{
            Tags       = @('ServiceNow', 'HelpDesk', 'Metrics', 'PowerBI')
            ProjectUri = ''
        }
    }
}
