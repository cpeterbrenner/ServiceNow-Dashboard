#Requires -Version 7.4
function Update-SnMissingOpenTickets {
    <#
    .SYNOPSIS
        Looks up stored open tickets that a Full extract download did not return.

    .DESCRIPTION
        Used only after a Full incident or request download. Candidates are stored
        open rows whose sys_id is absent from the download before the local company
        drop. The same full query is counted with Get-SnAggregateCount. When the
        download is more than 1% away from that count, or the count cannot be read,
        every candidate is kept. Otherwise each candidate is looked up by sys_id
        with no offering, company, or opener filter.

        A closed or still-open in-scope row is returned for merge. A row that left
        the offering, matches a company or Guest Guest exclusion, or no longer
        exists is marked for drop. A failed lookup keeps the stored row.

    .PARAMETER Mode
        Resolved extract mode. Incremental returns no changes.

    .PARAMETER Table
        incident or sc_req_item.

    .PARAMETER StoredRows
        Rows already saved in data/raw for this table.

    .PARAMETER DownloadedSysIds
        sys_id values from the Full download, before the local company drop.

    .PARAMETER DownloadCount
        Row count of that Full download, before the local company drop.

    .PARAMETER Query
        The same Full encoded query used for the download.

    .PARAMETER Settings
        Pipeline settings, including ServiceOfferingName and company exclusions.

    .PARAMETER Session
        Optional browser cookie session for the Aggregate API and Table API.

    .PARAMETER Credential
        Optional Basic-auth credential.

    .PARAMETER OpenedByExcludeName
        Opener display name to exclude. Default Guest Guest.

    .PARAMETER KeepShortDescription
        Short-description phrase that keeps an excluded opener.

    .EXAMPLE
        Update-SnMissingOpenTickets -Mode Full -Table incident -StoredRows $stored `
            -DownloadedSysIds $ids -DownloadCount $ids.Count -Query $query -Settings $settings `
            -Credential $credential
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Full', 'Incremental')]
        [string]$Mode,

        [Parameter(Mandatory)]
        [ValidateSet('incident', 'sc_req_item')]
        [string]$Table,

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$StoredRows = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]]$DownloadedSysIds = @(),

        [Parameter(Mandatory)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]$DownloadCount,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Query,

        [Parameter(Mandatory)]
        [pscustomobject]$Settings,

        [Parameter()]
        [pscustomobject]$Session,

        [Parameter()]
        [pscredential]$Credential,

        [Parameter()]
        [string]$OpenedByExcludeName = 'Guest Guest',

        [Parameter()]
        [string]$KeepShortDescription = 'BSP New Hire Equipment Request'
    )

    $ticketType = if ($Table -eq 'incident') { 'Incident' } else { 'Request' }
    $empty = [pscustomobject]@{
        RowsToMerge = [object[]]@()
        DropSysIds  = [string[]]@()
        Skipped     = $false
    }

    if ($Mode -ne 'Full') {
        return $empty
    }

    $downloaded = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )
    foreach ($id in @($DownloadedSysIds)) {
        if (-not [string]::IsNullOrWhiteSpace($id)) {
            [void]$downloaded.Add($id.Trim())
        }
    }

    $candidates = [System.Collections.Generic.List[object]]::new()
    foreach ($row in @($StoredRows)) {
        if ($null -eq $row) { continue }
        $sysId = Get-SnRowProperty -Row $row -Name 'sys_id'
        if ([string]::IsNullOrWhiteSpace($sysId)) { continue }
        if ($downloaded.Contains($sysId)) { continue }
        $state = Get-SnRowProperty -Row $row -Name 'state'
        if (-not (Test-SnTicketStateOpen -TicketType $ticketType -State $state)) { continue }
        $candidates.Add($row)
    }

    if ($candidates.Count -eq 0) {
        Write-SnLog -Level INFO -Message "Missing open $Table tickets: none."
        return $empty
    }

    Write-SnLog -Level INFO -Message ("Missing open {0} tickets: {1} stored open row(s) absent from the Full download." -f `
            $Table, $candidates.Count)

    $keepAll = {
        param([string]$Reason)
        Write-SnLog -Level WARN -Message $Reason
        foreach ($row in $candidates) {
            $number = Get-SnRowProperty -Row $row -Name 'number'
            if ([string]::IsNullOrWhiteSpace($number)) {
                $number = Get-SnRowProperty -Row $row -Name 'sys_id'
            }
            Write-SnLog -Level WARN -Message "Missing open ticket $number kept"
        }
        return [pscustomobject]@{
            RowsToMerge = [object[]]@()
            DropSysIds  = [string[]]@()
            Skipped     = $true
        }
    }

    if ($null -eq $Session -and $null -eq $Credential) {
        return & $keepAll "Skipping missing open $Table ticket lookup: no Table API session or credential."
    }

    try {
        $apiCount = Get-SnAggregateCount -Table $Table -Query $Query -Settings $Settings `
            -Session $Session -Credential $Credential
    }
    catch {
        return & $keepAll ("Skipping missing open {0} ticket lookup: full-query count could not be read. {1}" -f `
                $Table, $_.Exception.Message)
    }

    $cmp = Measure-SnCountDifference -ApiCount $apiCount -FactCount $DownloadCount
    if ($cmp.Status -eq 'FAIL') {
        return & $keepAll ("Skipping missing open {0} ticket lookup: Full download looks short or inconsistent (downloaded={1}, count={2}, diffPct={3})." -f `
                $Table, $DownloadCount, $apiCount, $cmp.DiffPct)
    }

    $candidateIds = @(
        foreach ($row in $candidates) {
            Get-SnRowProperty -Row $row -Name 'sys_id'
        }
    )

    try {
        $batchParams = @{
            Table    = $Table
            IdField  = 'sys_id'
            Ids      = $candidateIds
            Fields   = (Get-SnExtractFieldList -Table $Table)
            Settings = $Settings
        }
        if ($null -ne $Session) { $batchParams['Session'] = $Session }
        if ($null -ne $Credential) { $batchParams['Credential'] = $Credential }
        $lookedUp = @(Get-SnRecordsByIdBatch @batchParams)
    }
    catch {
        return & $keepAll ("Missing open {0} ticket lookup failed; keeping stored rows. {1}" -f `
                $Table, $_.Exception.Message)
    }

    $byId = @{}
    foreach ($row in $lookedUp) {
        if ($null -eq $row) { continue }
        $sysId = Get-SnRowProperty -Row $row -Name 'sys_id'
        if ([string]::IsNullOrWhiteSpace($sysId)) { continue }
        $byId[$sysId] = $row
    }

    $rowsToMerge = [System.Collections.Generic.List[object]]::new()
    $dropIds = [System.Collections.Generic.List[string]]::new()
    $offering = [string]$Settings.ServiceOfferingName

    foreach ($stored in $candidates) {
        $sysId = Get-SnRowProperty -Row $stored -Name 'sys_id'
        $number = Get-SnRowProperty -Row $stored -Name 'number'
        if ([string]::IsNullOrWhiteSpace($number)) { $number = $sysId }

        if (-not $byId.ContainsKey($sysId)) {
            $dropIds.Add($sysId)
            Write-SnLog -Level INFO -Message "Missing open ticket $number dropped"
            continue
        }

        $live = $byId[$sysId]
        $liveState = ConvertTo-SnTicketStateLabel -TicketType $ticketType -State (Get-SnRowProperty -Row $live -Name 'state')
        if ($liveState -match '^-?\d+$') {
            $storedState = Get-SnRowProperty -Row $stored -Name 'state'
            if (-not [string]::IsNullOrWhiteSpace($storedState) -and $storedState -notmatch '^-?\d+$') {
                $liveState = $storedState
            }
        }
        $live | Add-Member -NotePropertyName 'state' -NotePropertyValue $liveState -Force

        $companyName = Get-SnRowProperty -Row $live -Name 'company.name'
        if ([string]::IsNullOrWhiteSpace($companyName)) {
            $companyName = Get-SnRowProperty -Row $live -Name 'company'
        }
        $liveOffering = Get-SnRowProperty -Row $live -Name 'service_offering.name'
        if ([string]::IsNullOrWhiteSpace($liveOffering)) {
            $liveOffering = Get-SnRowProperty -Row $live -Name 'service_offering'
        }

        $drop = $false
        if ([string]::IsNullOrWhiteSpace($liveOffering)) {
            Write-SnLog -Level WARN -Message "Missing open ticket $number kept"
            continue
        }
        if (-not [string]::Equals($liveOffering.Trim(), $offering.Trim(), [System.StringComparison]::OrdinalIgnoreCase)) {
            $drop = $true
        }
        elseif (Test-SnCompanyExcluded -CompanyName $companyName -Settings $Settings) {
            $drop = $true
        }
        elseif (Test-SnOpenedByExcluded -Row $live -OpenedByExcludeName $OpenedByExcludeName `
                -KeepShortDescription $KeepShortDescription) {
            $drop = $true
        }

        if ($drop) {
            $dropIds.Add($sysId)
            Write-SnLog -Level INFO -Message "Missing open ticket $number dropped"
            continue
        }

        $rowsToMerge.Add($live)
        if (Test-SnTicketStateOpen -TicketType $ticketType -State $liveState) {
            Write-SnLog -Level WARN -Message "Missing open ticket $number updated; Full download did not return a ticket that is still open and in scope."
        }
        else {
            Write-SnLog -Level INFO -Message "Missing open ticket $number updated"
        }
    }

    return [pscustomobject]@{
        RowsToMerge = [object[]]$rowsToMerge.ToArray()
        DropSysIds  = [string[]]$dropIds.ToArray()
        Skipped     = $false
    }
}
