#Requires -Version 7.4
function New-SnTicketQuery {
    <#
    .SYNOPSIS
        Builds the encoded query for incident or sc_req_item extract.

    .DESCRIPTION
        Full mode uses opened_at within HistoryMonths OR active=true.
        Incremental mode uses sys_updated_on >= watermark minus IncrementalOverlapMinutes.
        Optionally appends a BSI exclusion clause and an opened_by exclusion clause.
        Does not append ORDERBY (Get-SnTableRecords adds ORDERBYsys_id).

    .PARAMETER Mode
        Full or Incremental (resolved; not Auto).

    .PARAMETER ServiceOfferingName
        Exact service_offering.name filter value.

    .PARAMETER HistoryMonths
        Rolling history window for Full mode opened_at lower bound.

    .PARAMETER WatermarkUtc
        Last successful max sys_updated_on for Incremental mode (SN string or DateTime).

    .PARAMETER OverlapMinutes
        Minutes subtracted from the watermark for Incremental overlap.

    .PARAMETER BsiClause
        Optional clause from New-SnBsiExclusionClause (may be empty).

    .PARAMETER OpenedByClause
        Optional clause from New-SnOpenedByExclusionClause (may be empty).

    .PARAMETER AsOfUtc
        Reference "now" for HistoryMonths (defaults to current UTC).

    .EXAMPLE
        New-SnTicketQuery -Mode Full -ServiceOfferingName 'AAES North American IT Workspace' -HistoryMonths 12
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Full', 'Incremental')]
        [string]$Mode,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceOfferingName,

        [Parameter()]
        [ValidateRange(1, 120)]
        [int]$HistoryMonths = 12,

        [Parameter()]
        [object]$WatermarkUtc,

        [Parameter()]
        [ValidateRange(0, 10080)]
        [int]$OverlapMinutes = 1440,

        [Parameter()]
        [string]$BsiClause = '',

        [Parameter()]
        [string]$OpenedByClause = '',

        [Parameter()]
        [datetime]$AsOfUtc = [datetime]::UtcNow
    )

    $offering = "service_offering.name=$ServiceOfferingName"

    if ($Mode -eq 'Full') {
        $asOf = $AsOfUtc.ToUniversalTime()
        $openedFrom = $asOf.AddMonths(-1 * $HistoryMonths)
        $datePart = $openedFrom.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        $query = "$offering^opened_at>=javascript:gs.dateGenerate('$datePart','00:00:00')^ORactive=true"
    }
    else {
        if ($null -eq $WatermarkUtc -or ([string]$WatermarkUtc).Trim() -eq '') {
            throw 'Incremental mode requires a WatermarkUtc value.'
        }

        if ($WatermarkUtc -is [datetime]) {
            $wm = ([datetime]$WatermarkUtc).ToUniversalTime()
        }
        else {
            $wm = ConvertFrom-SnDateTime -Value ([string]$WatermarkUtc)
            if ($null -eq $wm) {
                throw "WatermarkUtc value '$WatermarkUtc' is not a valid ServiceNow UTC timestamp."
            }
        }

        $since = $wm.AddMinutes(-1 * $OverlapMinutes)
        $datePart = $since.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        $timePart = $since.ToString('HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
        $query = "$offering^sys_updated_on>=javascript:gs.dateGenerate('$datePart','$timePart')"
    }

    if (-not [string]::IsNullOrWhiteSpace($BsiClause)) {
        $clause = $BsiClause.Trim()
        if (-not $clause.StartsWith('^')) {
            $clause = "^$clause"
        }
        $query = "$query$clause"
    }

    if (-not [string]::IsNullOrWhiteSpace($OpenedByClause)) {
        $clause = $OpenedByClause.Trim()
        if (-not $clause.StartsWith('^')) {
            $clause = "^$clause"
        }
        $query = "$query$clause"
    }

    return $query
}
