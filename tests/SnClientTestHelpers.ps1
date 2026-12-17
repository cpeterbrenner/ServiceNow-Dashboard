#Requires -Version 7.4
# Shared helpers for ServiceNow client Pester mocks (not a test file).
#
# Pester mocks cannot populate -StatusCodeVariable / -ResponseHeadersVariable.
# Inside a -ModuleName SnMetrics (or InModuleScope) mock, call:
#   Set-SnMockIrmResponse -StatusCode 200 -Headers @{ Link = '...' }
# which sets $script:SnIrmTest* in the SnMetrics module for Invoke-SnRequest.

function global:Set-SnMockIrmResponse {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [int]$StatusCode,

        [Parameter()]
        [hashtable]$Headers = @{}
    )

    # When invoked from a module-scoped mock, $script: is SnMetrics.
    # When invoked from a global/helper context, fall back to the module SessionState.
    $module = Get-Module -Name SnMetrics -ErrorAction SilentlyContinue
    if ($null -ne $module) {
        $module.SessionState.PSVariable.Set('SnIrmTestStatusCode', $StatusCode)
        $module.SessionState.PSVariable.Set('SnIrmTestHeaders', $Headers)
    }
}
