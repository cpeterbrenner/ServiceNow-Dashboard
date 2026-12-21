#Requires -Version 7.4
function Get-SnExtractFieldList {
    <#
    .SYNOPSIS
        Returns the sysparm_fields list for an extract table.

    .DESCRIPTION
        Field lists follow docs/BRIEF.md ServiceNow sources, plus .name dot-walks for
        opened_by / assigned_to / resolved_by / closed_by / caller_id / requested_for
        on tickets. Ticket tables also include active (required for retention). Journal
        and state-change sources include sys_id so raw CSV merge can key by row sys_id.

    .PARAMETER Table
        Logical extract table: incident, sc_req_item, sc_task, sys_journal_field,
        sys_audit, or metric_instance.

    .EXAMPLE
        Get-SnExtractFieldList -Table incident
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet(
            'incident',
            'sc_req_item',
            'sc_task',
            'sys_journal_field',
            'sys_audit',
            'metric_instance'
        )]
        [string]$Table
    )

    switch ($Table) {
        'incident' {
            return @(
                'sys_id', 'number', 'opened_at', 'opened_by', 'opened_by.name',
                'caller_id', 'caller_id.name', 'caller_id.user_name', 'company', 'company.name',
                'service_offering.name', 'priority', 'state', 'contact_type',
                'short_description', 'category', 'subcategory', 'assigned_to', 'assigned_to.name',
                'assignment_group.name', 'resolved_at', 'resolved_by', 'resolved_by.name',
                'closed_at', 'reopen_count', 'reassignment_count', 'hold_reason',
                'active', 'sys_updated_on'
            ) -join ','
        }
        'sc_req_item' {
            return @(
                'sys_id', 'number', 'opened_at', 'opened_by', 'opened_by.name',
                'requested_for', 'requested_for.name', 'requested_for.user_name', 'company', 'company.name',
                'service_offering.name', 'priority', 'state', 'contact_type',
                'short_description', 'cat_item.name', 'assigned_to', 'assigned_to.name', 'closed_at',
                'closed_by', 'closed_by.name', 'reassignment_count',
                'active', 'sys_updated_on'
            ) -join ','
        }
        'sc_task' {
            return @(
                'sys_id', 'number', 'request_item', 'assigned_to', 'opened_at',
                'closed_at', 'closed_by', 'state', 'reassignment_count', 'sys_updated_on'
            ) -join ','
        }
        'sys_journal_field' {
            return 'sys_id,element_id,name,element,sys_created_on,sys_created_by'
        }
        'sys_audit' {
            return 'sys_id,documentkey,tablename,oldvalue,newvalue,sys_created_on,user'
        }
        'metric_instance' {
            return 'sys_id,id,definition.name,field_value,start,end'
        }
    }
}
