@{
    RootModule        = 'SnMetrics.psm1'
    ModuleVersion     = '1.0.0'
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
        'Connect-SnBrowserSession'
        'Disconnect-SnBrowserSession'
        'Get-SnTableRecords'
        'Get-SnRecordsByIdBatch'
        'Test-SnAccess'
        'Write-SnLog'
        'Export-SnCsv'
        'Import-SnCsv'
        'Resolve-SnExtractMode'
        'New-SnBsiExclusionClause'
        'New-SnTicketQuery'
        'Get-SnExtractFieldList'
        'Merge-SnRawRecords'
        'Select-SnRetainedRawData'
        'Get-SnWatermarks'
        'Save-SnWatermarks'
        'Get-SnMaxSysUpdatedOn'
        'Write-SnRunLog'
        'Get-SnExcludedCompanies'
        'Get-SnStateChangeSource'
        'Invoke-SnExtract'
        'Get-BusinessMinutes'
        'Get-CalendarMinutes'
        'Get-FirstResponse'
        'Get-TargetResult'
        'Get-FcrFlags'
        'Get-RequestResolver'
        'Get-TicketStatusFlags'
        'Select-SnInScopeTickets'
        'New-SnDimDate'
        'New-SnDimAgent'
        'New-SnDimAgentDay'
        'New-SnValidationSample'
        'Invoke-SnTransform'
        'Get-SnAggregateCount'
        'Get-SnReconciliationMonths'
        'New-SnReconciliationQuery'
        'Measure-SnCountDifference'
        'Test-FactTicketDataQuality'
        'Invoke-SnReconciliation'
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
