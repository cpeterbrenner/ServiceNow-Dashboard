#Requires -Version 7.4
<#
.SYNOPSIS
    SnMetrics module root for the ServiceNow help desk metrics pipeline.
.DESCRIPTION
    Loads private then public function scripts. Phase 7 completes daily ops
    scripts; module exports include extract, transform, and reconciliation.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Module folder (src/SnMetrics); repo root is two levels up for default config path.
$script:SnMetricsModuleRoot = $PSScriptRoot
$script:SnMetricsRepoRoot   = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

# Test seam for Pester mocks of Invoke-RestMethod (cannot populate *Variable params).
$script:SnIrmTestStatusCode = $null
$script:SnIrmTestHeaders = $null
$script:SnCdpCommandId = 0

$privatePath = Join-Path $PSScriptRoot 'Private'
$publicPath  = Join-Path $PSScriptRoot 'Public'

$orderedPublic = @(
    'Write-SnLog.ps1'
    'Get-SnConfig.ps1'
    'Get-SnCredential.ps1'
    'Connect-SnBrowserSession.ps1'
    'Request-SnChromeLogin.ps1'
    'Get-SnChromeCookieSession.ps1'
    'New-SnListDoExportUrl.ps1'
    'Wait-SnChromeCsvDownload.ps1'
    'ConvertFrom-SnListDoCsv.ps1'
    'Invoke-SnListDoCsvExport.ps1'
    'Get-SnTableRecords.ps1'
    'Get-SnRecordsByIdBatch.ps1'
    'Test-SnAccess.ps1'
    'Export-SnCsv.ps1'
    'Import-SnCsv.ps1'
    'Resolve-SnExtractMode.ps1'
    'New-SnBsiExclusionClause.ps1'
    'New-SnOpenedByExclusionClause.ps1'
    'Add-SnOpenedByExclusionQuery.ps1'
    'Test-SnOpenedByExcluded.ps1'
    'Test-SnCompanyExcluded.ps1'
    'Get-SnCallerDisplayName.ps1'
    'Get-SnAssigneeDisplayName.ps1'
    'Get-SnTicketUrl.ps1'
    'Test-SnVipName.ps1'
    'New-SnTicketQuery.ps1'
    'Get-SnExtractFieldList.ps1'
    'Merge-SnRawRecords.ps1'
    'ConvertTo-SnTicketStateLabel.ps1'
    'Test-SnTicketStateOpen.ps1'
    'Get-SnOpenTicketRowFontColor.ps1'
    'Get-SnOpenTicketRowBackColor.ps1'
    'Update-SnMissingOpenTickets.ps1'
    'Select-SnRetainedRawData.ps1'
    'Select-SnOpenedByExcludedRawData.ps1'
    'Select-SnCompanyExcludedRawData.ps1'
    'Get-SnWatermarks.ps1'
    'Save-SnWatermarks.ps1'
    'Get-SnMaxSysUpdatedOn.ps1'
    'Write-SnRunLog.ps1'
    'Get-SnExcludedCompanies.ps1'
    'Get-SnStateChangeSource.ps1'
    'Invoke-SnExtract.ps1'
    'Get-CalendarMinutes.ps1'
    'Get-BusinessMinutes.ps1'
    'Get-TicketStatusFlags.ps1'
    'ConvertTo-SnPriority.ps1'
    'Resolve-SnPersonKey.ps1'
    'Get-RequestResolver.ps1'
    'Get-FirstResponse.ps1'
    'Get-TargetResult.ps1'
    'Get-FcrFlags.ps1'
    'Select-SnInScopeTickets.ps1'
    'New-SnDimDate.ps1'
    'New-SnDimAgent.ps1'
    'New-SnDimAgentDay.ps1'
    'New-SnValidationSample.ps1'
    'Invoke-SnTransform.ps1'
    'Get-SnAggregateCount.ps1'
    'Get-SnListDoCount.ps1'
    'Get-SnReconciliationMonths.ps1'
    'New-SnReconciliationQuery.ps1'
    'Measure-SnCountDifference.ps1'
    'Test-FactTicketDataQuality.ps1'
    'Invoke-SnReconciliation.ps1'
)

Get-ChildItem -Path $privatePath -Filter '*.ps1' -ErrorAction SilentlyContinue |
    Sort-Object Name |
    ForEach-Object { . $_.FullName }

$loaded = @{}
foreach ($name in $orderedPublic) {
    $path = Join-Path $publicPath $name
    if (Test-Path -LiteralPath $path) {
        . $path
        $loaded[$name] = $true
    }
}

Get-ChildItem -Path $publicPath -Filter '*.ps1' -ErrorAction SilentlyContinue |
    Where-Object { -not $loaded.ContainsKey($_.Name) } |
    ForEach-Object { . $_.FullName }

$exportList = @(
    'Get-SnConfig'
    'Get-SnCredential'
    'Set-SnCredential'
    'Connect-SnBrowserSession'
    'Disconnect-SnBrowserSession'
    'Request-SnChromeLogin'
    'Get-SnChromeCookieSession'
    'New-SnListDoExportUrl'
    'Wait-SnChromeCsvDownload'
    'ConvertFrom-SnListDoCsv'
    'Invoke-SnListDoCsvExport'
    'Get-SnTableRecords'
    'Get-SnRecordsByIdBatch'
    'Test-SnAccess'
    'Write-SnLog'
    'Export-SnCsv'
    'Import-SnCsv'
    'Resolve-SnExtractMode'
    'New-SnBsiExclusionClause'
    'New-SnOpenedByExclusionClause'
    'Add-SnOpenedByExclusionQuery'
    'Test-SnOpenedByExcluded'
    'Test-SnCompanyExcluded'
    'Get-SnCallerDisplayName'
    'Get-SnAssigneeDisplayName'
    'Get-SnTicketUrl'
    'Test-SnVipName'
    'New-SnTicketQuery'
    'Get-SnExtractFieldList'
    'Merge-SnRawRecords'
    'ConvertTo-SnTicketStateLabel'
    'Test-SnTicketStateOpen'
    'Get-SnOpenTicketRowFontColor'
    'Get-SnOpenTicketRowBackColor'
    'Update-SnMissingOpenTickets'
    'Select-SnRetainedRawData'
    'Select-SnOpenedByExcludedRawData'
    'Select-SnCompanyExcludedRawData'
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
    'ConvertTo-SnPriority'
    'Resolve-SnPersonKey'
    'Select-SnInScopeTickets'
    'New-SnDimDate'
    'New-SnDimAgent'
    'New-SnDimAgentDay'
    'New-SnValidationSample'
    'Invoke-SnTransform'
    'Get-SnAggregateCount'
    'Get-SnListDoCount'
    'Get-SnReconciliationMonths'
    'New-SnReconciliationQuery'
    'Measure-SnCountDifference'
    'Test-FactTicketDataQuality'
    'Invoke-SnReconciliation'
)
Export-ModuleMember -Function $exportList
