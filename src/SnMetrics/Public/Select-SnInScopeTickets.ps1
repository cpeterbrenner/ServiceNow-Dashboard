#Requires -Version 7.4
function Select-SnInScopeTickets {
    <#
    .SYNOPSIS
        Defensive transform scope filter: drop BSI companies, wrong offering, and excluded openers.

    .DESCRIPTION
        Drops rows whose company.name starts with CompanyExcludePrefix (case-insensitive),
        whose service_offering.name differs from ServiceOfferingName, or whose opener
        matches OpenedByExcludeName (default Guest Guest). Empty company is kept.
        Returns kept rows plus drop counts for logging.

    .PARAMETER Tickets
        Raw incident or sc_req_item rows.

    .PARAMETER Settings
        Settings with CompanyExcludePrefix, ServiceOfferingName, and optional OpenedByExcludeName.

    .EXAMPLE
        Select-SnInScopeTickets -Tickets $incidents -Settings $settings
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Tickets = @(),

        [Parameter(Mandatory)]
        [pscustomobject]$Settings
    )

    $prefix = [string]$Settings.CompanyExcludePrefix
    if ([string]::IsNullOrWhiteSpace($prefix)) {
        $prefix = 'BSI'
    }
    $offering = [string]$Settings.ServiceOfferingName
    $openedByExcludeName = Get-SnOpenedByExcludeName -Settings $Settings

    $kept = [System.Collections.Generic.List[object]]::new()
    $droppedBsi = 0
    $droppedOffering = 0
    $droppedOpenedBy = 0

    foreach ($row in @($Tickets)) {
        if ($null -eq $row) { continue }

        $companyName = Get-SnRowProperty -Row $row -Name 'company.name'
        if (-not [string]::IsNullOrWhiteSpace($companyName) -and
            $companyName.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            $droppedBsi++
            continue
        }

        $offeringName = Get-SnRowProperty -Row $row -Name 'service_offering.name'
        if (-not [string]::IsNullOrWhiteSpace($offering) -and
            ( [string]::IsNullOrWhiteSpace($offeringName) -or
              -not $offeringName.Equals($offering, [System.StringComparison]::OrdinalIgnoreCase) )) {
            $droppedOffering++
            continue
        }

        if (Test-SnOpenedByExcluded -Row $row -OpenedByExcludeName $openedByExcludeName) {
            $droppedOpenedBy++
            continue
        }

        $kept.Add($row)
    }

    return [pscustomobject]@{
        Tickets                 = @($kept)
        DroppedBsiCount         = $droppedBsi
        DroppedOfferingCount    = $droppedOffering
        DroppedOpenedByCount    = $droppedOpenedBy
        DroppedTotal            = $droppedBsi + $droppedOffering + $droppedOpenedBy
    }
}
