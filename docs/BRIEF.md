# Help desk effectiveness dashboard: ITIL metrics and Cursor build brief

Dec 17, 2026 · @Peter Brenner

## Purpose and scope

This brief defines how the AAES North American IT help desk will measure effectiveness, and gives step-by-step instructions to build the solution in Cursor AI: a PowerShell extract from ServiceNow feeding a Power BI report. Part 1 (metrics, scorecard, data model, pages) is the design. Part 2 (Cursor instructions) is the build. Paste the Part 2 phases into Cursor one at a time, in order.

### Decisions this design is built on

| Area | Decision |
| --- | --- |
| Source system | ServiceNow: Incidents (`incident`) and Requested Items (`sc_req_item`), with Catalog Tasks (`sc_task`) for agent work attribution |
| Scope filter | Service offering = “AAES North America User IT Workplace” |
| Exclusion | Any ticket whose Company name starts with “BSI” is excluded everywhere. Any ticket whose Company name starts with or contains “M.C.F. Equipment”, “Lenworth Building Services”, “Nex Industries Supplies”, “Dock & Door Holding”, “Mar-Lin Distributing”, “SDA Sales US”, “J. H. Enterprises”, “Pro-Door & Dock Systems”, “Door Doctor Ottawa”, or “Door Doctor” is excluded everywhere. Any ticket opened by **Guest Guest** is excluded everywhere, except tickets whose Short Description contains **BSP New Hire Equipment Request** |
| Team definition | A roster CSV maintained by Peter (name, ServiceNow user sys\_id, start and end dates). One group, no tiers, same targets for all |
| VIP list | A `vip.csv` maintained by Peter. Each row is a VIP user’s display name. The VIP Tickets page lists currently open tickets whose caller (incidents) or requested\_for (requests) matches that name |
| Targets | Defined by Peter in a config table, computed from timestamps (no ServiceNow SLA records) |
| Business hours | Monday to Friday, 8:00 AM to 5:00 PM Eastern, with a holiday table |
| Clock rules | All response and resolution targets run on business hours, P1 and P2 included. On Hold and Awaiting User time counts toward resolution (no pause). Aged On Hold is reported separately |
| Quality signal | Reopen rate today. CSAT placeholder for later |
| Headline metric | First Contact Resolution (contact type is reliable) |
| Leaderboard | Full named leaderboard, visible to everyone, ranked by a balanced composite score |
| Audience | Peter (primary), team leads, senior leadership, agents. Role-oriented pages |
| Data pipeline | User-run PowerShell script, Peter’s own ServiceNow login from Windows Credential Manager, 12 months rolling, daily incremental by `sys_updated_on` |
| Front end | Power BI Desktop, reading CSV files from a local or shared folder |

### Recommendations outside the build

- Enable ServiceNow surveys (one question, sent on resolution) so CSAT can replace reopen rate as the primary quality measure within one quarter.
- Ask the ServiceNow administrator whether a read-only integration account can be created later. A personal login works for a pilot but ties the report to one person.
- Review the targets after 90 days of data. Targets set before measurement are a starting point, not a commitment.

## Metric catalog

Twelve live metrics plus a CSAT placeholder cover the four questions ITIL 4 asks of a service desk: is it fast, is it right first time, is it keeping up, and is the work balanced. Five are headline metrics for leadership; the rest explain why a headline moved. ITIL 4 (Service Desk, Incident Management and Service Request Management practices) favors a balanced set over any single number, because every single metric can be gamed.

### Headline metrics (executive summary)

| # | Metric | Why it matters (ITIL rationale) | Definition and formula | Team | Agent | Starting target |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | First Contact Resolution (FCR) % | Strongest single driver of user satisfaction and cost per ticket; core Service Desk practice outcome | Of incidents opened through a live channel (phone, walk-in, chat), the share resolved by the agent who opened them, with no reassignment, no reopen, within the FCR window (default 30 business minutes). FCR % = FCR incidents ÷ live-channel incidents resolved | Yes | Yes (agent = opened\_by) | 70% |
| 2 | Resolution target compliance % | Measures delivery against agreed service levels (Service Level Management practice) | Tickets resolved within the resolution target for their type and priority ÷ tickets resolved in the period. Incidents use resolved\_at; Requested Items use closed\_at | Yes | Yes (agent = resolved\_by) | 90% |
| 3 | First response target compliance % | Users judge the desk first on how quickly someone engages | Tickets whose first response falls within the response target ÷ tickets with a first response in the period. First response is defined below | Yes | Yes (agent = first responder) | 90% |
| 4 | Open backlog and aged backlog | Shows whether the desk is keeping up; aged work is the leading indicator of complaints | Open tickets at period end, banded by business-day age: 0 to 2, 3 to 5, 6 to 10, 11 to 20, over 20. Aged backlog = open over 10 business days | Yes | Yes (agent = assigned\_to) | Aged backlog under 10% of open |
| 5 | Reopen rate % | Quality proxy until CSAT exists; a reopened ticket was not truly resolved | Incidents resolved in the period with reopen\_count above 0 ÷ incidents resolved in the period | Yes | Yes (agent = resolved\_by) | Under 5% |

### Diagnostic metrics (operational and trend pages)

| # | Metric | Why it matters (ITIL rationale) | Definition and formula | Team | Agent | Starting target |
| --- | --- | --- | --- | --- | --- | --- |
| 6 | Median and 90th percentile time to resolve (business hours) | Mean hides the long tail; the 90th percentile shows the experience of the worst-served users | Business minutes from opened\_at to resolved\_at (incidents) or closed\_at (requests), on-hold time included. Report median and P90 by priority | Yes | Yes | Within target per priority |
| 7 | Median time to first response (business minutes) | Explains changes in metric 3 | Business minutes from opened\_at to first response | Yes | Yes | P1 under 15 min, P2 under 30 min |
| 8 | Reassignment rate % | Hand-offs add delay and frustrate users; signals skill or routing gaps | Tickets resolved with reassignment\_count above 0 ÷ tickets resolved. Also show average reassignment\_count | Yes | Yes (agent = resolved\_by) | Under 15% |
| 9 | Volume: created, resolved, net flow | Workload and demand trend; net flow (created minus resolved) predicts backlog growth | Count of tickets created and resolved per day, week, month; by type, priority, channel, category | Yes | Resolved count | Net flow at or below 0 over 4 weeks |
| 10 | Aged On Hold | On Hold counts against the clock here, so stalled tickets must be visible | Open tickets currently in On Hold or Awaiting User, by business days since opened and since last update; flag over 5 business days without update | Yes | Yes | Zero over 10 business days without update |
| 11 | Channel mix and shift-left % | ITIL encourages shift-left to self-service; tracks adoption | Share of tickets by contact\_type; shift-left % = self-service tickets ÷ all tickets | Yes | No | Rising trend |
| 12 | Top categories and repeat callers | Feeds Problem Management: recurring categories and frequent callers point to root causes | Top 10 category and subcategory by volume and trend; callers with 5 or more incidents in 30 days | Yes | No | Informational |
| 13 | CSAT (placeholder) | The direct measure of user experience; replaces reopen rate as primary quality metric once surveys exist | Average survey score and response rate. Hidden until data exists | Yes | Yes | 4.5 of 5 |

The starting targets for FCR (70%) and reopen rate (under 5%) reflect commonly cited service desk benchmarks; treat them as hypotheses to revisit after 90 days of baseline data.

### Precise definitions used by every metric

- **Ticket.** One Incident or one Requested Item in scope. Catalog Tasks are used only to attribute request work to agents and are not counted as tickets.
- **In scope.** service\_offering is “AAES North America User IT Workplace”, company name does not start with “BSI” and does not contain any `CompanyExcludeContains` phrase (empty company is kept), opener is not Guest Guest unless Short Description contains BSP New Hire Equipment Request, and the ticket was opened within the 12-month window or is still open.
- **Team ticket.** A ticket where the attributed agent appears in the roster and was active on the relevant date. Team-level totals use all in-scope tickets; agent views use only roster agents.
- **Resolved.** Incident state Resolved or Closed with resolved\_at populated. Requested Item state Closed Complete (closed\_at populated). Closed Incomplete and Cancelled requests are excluded from compliance and time metrics but counted in volume.
- **VIP ticket.** The person the ticket is for is on `config/vip.csv`. Incidents match `caller_id.name` (or the list.do display name in `caller_id`); Requested Items match `requested_for.name` (or `requested_for`). Comparison is trimmed and case-insensitive. The transform writes `CallerName` and `IsVip` (1 or 0).
- **First response.** The earliest of: the first customer-visible comment by anyone other than the caller; the first change of state away from New; or the resolution time. Work notes do not count. The build uses the best available source (see the data model).
- **Business minutes.** Minutes between two timestamps that fall Monday to Friday, 8:00 AM to 5:00 PM Eastern, excluding holidays in the holiday table. One business day = 540 business minutes.
- **Clock type.** Each target row in the config table says whether it is measured in calendar minutes or business minutes. All targets use the business clock. The column exists so a 24x7 target can be added later without code changes.
- **Period attribution.** Created metrics attach to the opened date; resolved metrics attach to the resolved or closed date; backlog is a snapshot at the end of the period, capped at today when the selected period end is later than today. `DimDate` extends one month ahead, so an unfiltered Period slicer must not age the queue into that future date.

## Agent composite score and leaderboard

The leaderboard ranks agents on one 0 to 100 composite score built from eight weighted components, so no agent can climb by pushing a single number. Speed is offset by quality, volume is capped, and cherry-picking easy tickets shows up as aged backlog. Weights live in a config file so Peter can tune them without code changes.

| Component | Source metric | Direction | Weight |
| --- | --- | --- | --- |
| Resolution target compliance | Metric 2 | Higher is better | 20% |
| First Contact Resolution | Metric 1 | Higher is better | 20% |
| Productivity (resolved per active business day) | Metric 9 | Higher is better, capped | 15% |
| First response target compliance | Metric 3 | Higher is better | 10% |
| Median time to resolve vs target | Metric 6 | Lower is better | 10% |
| Reopen rate | Metric 5 | Lower is better | 10% |
| Aged backlog share | Metric 4 | Lower is better | 10% |
| Reassignment rate | Metric 8 | Lower is better | 5% |

### Normalization

Each component converts to a 0 to 100 score against fixed anchors, not against peers, so one agent improving does not lower another agent’s score. Anchors (floor, target, ceiling) live in the config file.

```latex
\text{Higher is better: } S = 100 \times \min\left(1, \max\left(0, \frac{v - \text{floor}}{\text{target} - \text{floor}}\right)\right)
```

```latex
\text{Lower is better: } S = 100 \times \min\left(1, \max\left(0, \frac{\text{ceiling} - v}{\text{ceiling} - \text{target}}\right)\right)
```

```latex
\text{Productivity: } S = 100 \times \min\left(1, \frac{\text{agent resolved per active business day}}{\text{team 75th percentile}}\right)
```

```latex
\text{Composite} = \frac{\sum_i w_i S_i}{\sum_i w_i} \quad \text{over the components the agent is eligible for}
```

| Component | Floor or ceiling | Target (scores 100) |
| --- | --- | --- |
| Resolution target compliance | Floor 60% | 95% |
| First Contact Resolution | Floor 40% | 80% |
| First response target compliance | Floor 60% | 95% |
| Median time to resolve, as % of priority target | Ceiling 150% | 50% |
| Reopen rate | Ceiling 15% | 2% |
| Aged backlog share | Ceiling 40% | 5% |
| Reassignment rate | Ceiling 40% | 5% |

### Eligibility and fairness rules

- **Window.** The leaderboard uses a rolling 90 days by default, selectable to 30 days. Short windows are noisy for low-volume agents.
- **Minimum sample.** An agent needs 10 resolved tickets and 20 active business days in the window to be ranked. Below that the row shows “Not ranked” with the component values.
- **Component minimums.** FCR needs 10 live-channel incidents; first response needs 10 tickets with a response. Below the minimum, that component is dropped and its weight is shared across the others (the formula above does this).
- **Active days.** Active business days come from roster start and end dates minus holidays. Peter can add an optional absence file (agent, date) for PTO so productivity is fair.
- **Show the parts.** The leaderboard always shows each component score beside the composite, so a rank can be explained in a one-to-one.
- **Use it as a coaching tool.** Rank changes of one or two places are noise. Discuss trends over a month or more, not daily position.

## Data model

All heavy logic (business minutes, first response, target compliance, FCR flags) is computed once in PowerShell and written to curated CSV files, so Power BI stays a thin, fast star schema and every rule can be unit-tested. DAX only aggregates.

### Pipeline

1. **Extract** (`Invoke-SnExtract.ps1`): calls the ServiceNow Table API, writes raw JSON-derived CSV per table to `data\raw\`, and merges each run into the running raw files by sys\_id.
2. **Transform** (`Invoke-SnTransform.ps1`): reads raw files plus config files, applies scope rules, computes durations and flags, writes curated CSV to `data\curated\`.
3. **Report** (`ServiceDesk.pbix`): Power BI Desktop imports `data\curated\` and `config\` through a single folder-path parameter.

*Diagram: One daily run turns ServiceNow tickets into report-ready tables (data pipeline · 4 stages, 2 inputs)*

The login and the config files are the only inputs Peter maintains; everything else is regenerated on each run.

### ServiceNow sources

| Table | Purpose | Key fields to request (`sysparm_fields`) |
| --- | --- | --- |
| `incident` | Incidents | sys\_id, number, opened\_at, opened\_by, caller\_id, caller\_id.name, caller\_id.user\_name, company, company.name, service\_offering.name, priority, state, contact\_type, short\_description, category, subcategory, assigned\_to, assignment\_group.name, resolved\_at, resolved\_by, closed\_at, reopen\_count, reassignment\_count, hold\_reason, sys\_updated\_on |
| `sc_req_item` | Requested Items | sys\_id, number, opened\_at, opened\_by, requested\_for, requested\_for.name, requested\_for.user\_name, company, company.name, service\_offering.name, priority, state, contact\_type, short\_description, cat\_item.name, assigned\_to, closed\_at, closed\_by, reassignment\_count, sys\_updated\_on |
| `sc_task` | Catalog Tasks (agent attribution for requests) | sys\_id, number, request\_item, assigned\_to, opened\_at, closed\_at, closed\_by, state, reassignment\_count, sys\_updated\_on |
| `sys_journal_field` | Customer-visible comments (first response) | element\_id, name, element, sys\_created\_on, sys\_created\_by |
| `sys_audit` or `metric_instance` | State changes away from New (first response) | Whichever the login can read; see Phase 2 |
| `core_company` | Companies whose name starts with “BSI” or contains a `CompanyExcludeContains` phrase | sys\_id, name |
| `sys_user` | Names and user names for roster agents | sys\_id, name, user\_name, email |

### Scope query

ServiceNow has no “does not start with” operator, so the company exclusion is a two-step filter, then re-checked in the transform:

1. Query `core_company` with `nameSTARTSWITHBSI` and a contains `nameLIKE` clause for each `CompanyExcludeContains` phrase, and collect the sys\_ids. The phrases are “M.C.F. Equipment”, “Lenworth Building Services”, “Nex Industries Supplies”, “Dock & Door Holding”, “Mar-Lin Distributing”, “SDA Sales US”, “J. H. Enterprises”, “Pro-Door & Dock Systems”, “Door Doctor Ottawa”, and “Door Doctor”.
2. Add `^companyNOT IN<id1>,<id2>,...^ORcompanyISEMPTY` to the ticket query, so tickets with no company are kept. Browser list.do extract omits `company.nameNOT LIKE` filters because those filters drop empty-company tickets. After download, extract drops rows whose company name starts with `BSI` or contains a `CompanyExcludeContains` phrase, and keeps empty company.
3. In the transform, drop any row whose company.name starts with “BSI” or contains a `CompanyExcludeContains` phrase (case-insensitive). This catches companies created after step 1. A name that starts with a phrase is included because it also contains that phrase.
4. Exclude tickets opened by Guest Guest, except those whose short description contains BSP New Hire Equipment Request. REST extract and Aggregate reconciliation append `^opened_by.name!=Guest Guest`, then add `^NQ` plus the same scope query with `^opened_by.name=Guest Guest^short_descriptionLIKE%BSP New Hire Equipment Request%`. Browser list.do omits the company clause and the opener clause because those name filters are unreliable. Extract retention and the transform then drop excluded companies (empty company kept) and remaining Guest Guest rows whose short description does not contain that phrase.

Base ticket query (incident shown; sc\_req\_item is the same): `service_offering.name=AAES North America User IT Workplace^opened_at>=<12 months ago>^ORactive=true^<BSI clause>^opened_by.name!=Guest Guest^NQservice_offering.name=AAES North America User IT Workplace^opened_at>=<12 months ago>^ORactive=true^<BSI clause>^opened_by.name=Guest Guest^short_descriptionLIKE%BSP New Hire Equipment Request%^ORDERBYsys_updated_on`. Incremental runs replace the date clause with `sys_updated_on>=<last watermark minus overlap>`. Browser list.do uses the offering and date clause only, then applies company and opener exclusions after download.

### Curated tables

| Table | Grain | Key columns |
| --- | --- | --- |
| `FactTicket` | One row per Incident or Requested Item | TicketKey (sys\_id), TicketNumber, TicketType, TicketUrl, Priority, State, IsOpen, IsResolved, IsCancelled, ContactType, IsLiveChannel, Category, Subcategory, CatalogItem, CompanyName, ShortDescription, OpenedAtET, OpenedDate, EndAtET, EndDate, OpenedByKey, AssignedToKey, AssignedToName, ResolvedByKey, FirstResponderKey, FirstResponseAtET, FirstResponseSource, ResponseMin, ResolveMin, ResponseTargetMin, ResolveTargetMin, ClockType, MetResponse, MetResolve, ResolveVsTargetPct, ReassignmentCount, ReopenCount, IsReassigned, IsReopened, FCREligible, IsFCR, IsOnHold, BusinessDaysSinceUpdate, CallerKey, CallerName, IsVip |
| `DimDate` | One row per calendar day, 13 months back to 1 month ahead | Date, Year, MonthStart, WeekStart (Monday), IsBusinessDay, IsHoliday, BusinessDayIndex (running count of business days) |
| `DimAgent` | One row per roster agent | AgentKey (sys\_id), AgentName, UserName, StartDate, EndDate, IsActive |
| `DimAgentDay` | One row per agent per business day active | AgentKey, Date, IsAbsent |
| `DimTarget` | One row per ticket type and priority (from config) | TicketType, Priority, ResponseTargetMin, ResolveTargetMin, ClockType |
| `ConfigScore` | One row per composite component (from config) | Component, Weight, Direction, FloorOrCeiling, Target, MinSample |
| `RunLog` | One row per pipeline run | RunId, StartedAt, Mode, RowsByTable, Status, WatermarkUtc |

EndAt is resolved\_at for incidents and closed\_at for requests. ResponseMin and ResolveMin are in the clock type of the target row (calendar or business minutes). A Requested Item’s resolver is closed\_by when that person is on the roster, otherwise the closed\_by of its last closed Catalog Task.

### Relationships

- `DimDate[Date]` to `FactTicket[OpenedDate]` (active) and to `FactTicket[EndDate]` (inactive, used with USERELATIONSHIP).
- `DimAgent` has no physical relationship to `FactTicket`. Agent measures apply the agent filter to the right role column with TREATAS (resolver, opener, first responder, assignee). This keeps one agent slicer working for every metric without bidirectional filters.
- `DimTarget` and `ConfigScore` are disconnected lookup tables.

### Business-hours calculation

PowerShell function `Get-BusinessMinutes -StartUtc -EndUtc -Holidays`:

1. Convert both timestamps from UTC to Eastern with `[TimeZoneInfo]::FindSystemTimeZoneById('Eastern Standard Time')`, which handles daylight saving time.
2. For each calendar date from start to end, skip weekends and holidays; otherwise add the overlap of \[start, end\] with \[08:00, 17:00\] on that date, in minutes.
3. Return 0 when end is earlier than start; return null when either is missing.

Targets stated in business days convert at 540 minutes per day (1 business day = 540, 3 = 1,620, 5 = 2,700). A 4 business-hour target = 240.

### Core DAX measures

```dax
Tickets Created = COUNTROWS ( FactTicket )

Tickets Resolved =
CALCULATE (
    COUNTROWS ( FactTicket ),
    FactTicket[IsResolved] = 1,
    USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
)

Resolve Target Met % =
DIVIDE (
    CALCULATE ( COUNTROWS ( FactTicket ), FactTicket[MetResolve] = 1,
        USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] ) ),
    [Tickets Resolved]
)

Response Target Met % =
DIVIDE (
    CALCULATE ( COUNTROWS ( FactTicket ), FactTicket[MetResponse] = 1 ),
    CALCULATE ( COUNTROWS ( FactTicket ), NOT ISBLANK ( FactTicket[MetResponse] ) )
)

FCR % =
DIVIDE (
    CALCULATE ( COUNTROWS ( FactTicket ), FactTicket[IsFCR] = 1,
        USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] ) ),
    CALCULATE ( COUNTROWS ( FactTicket ), FactTicket[FCREligible] = 1,
        USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] ) )
)

Reopen Rate % =
DIVIDE (
    CALCULATE ( COUNTROWS ( FactTicket ), FactTicket[IsReopened] = 1,
        FactTicket[TicketType] = "Incident",
        USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] ) ),
    CALCULATE ( [Tickets Resolved], FactTicket[TicketType] = "Incident" )
)

Median Resolve Min =
CALCULATE ( MEDIAN ( FactTicket[ResolveMin] ), FactTicket[IsResolved] = 1,
    USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] ) )

P90 Resolve Min =
CALCULATE ( PERCENTILE.INC ( FactTicket[ResolveMin], 0.9 ), FactTicket[IsResolved] = 1,
    USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] ) )

Backlog As Of Date =
VAR PeriodEnd = MAX ( DimDate[Date] )
RETURN
    IF ( ISBLANK ( PeriodEnd ), BLANK (), MIN ( PeriodEnd, TODAY () ) )

Open Backlog =
VAR AsOf = [Backlog As Of Date]
RETURN
    CALCULATE (
        COUNTROWS ( FactTicket ),
        REMOVEFILTERS ( DimDate ),
        FactTicket[OpenedDate] <= AsOf,
        FILTER (
            ALL ( FactTicket[State] ),
            NOT FactTicket[State] IN {
                "Closed", "Resolved", "Closed Complete", "Fulfilled",
                "Closed Incomplete", "Closed Skipped", "Cancelled", "Canceled"
            }
        )
    )

Aged Backlog (over 10 bd) =
VAR AsOf = [Backlog As Of Date]
VAR AsOfIdx = LOOKUPVALUE ( DimDate[BusinessDayIndex], DimDate[Date], AsOf )
RETURN
    SUMX (
        CALCULATETABLE (
            FactTicket,
            REMOVEFILTERS ( DimDate ),
            FactTicket[OpenedDate] <= AsOf,
            FILTER (
                ALL ( FactTicket[State] ),
                NOT FactTicket[State] IN {
                    "Closed", "Resolved", "Closed Complete", "Fulfilled",
                    "Closed Incomplete", "Closed Skipped", "Cancelled", "Canceled"
                }
            )
        ),
        IF ( AsOfIdx - LOOKUPVALUE ( DimDate[BusinessDayIndex], DimDate[Date], FactTicket[OpenedDate] ) > 10, 1 )
    )

-- Agent versions: same measure, filter applied to the role column
Agent Resolved =
CALCULATE ( [Tickets Resolved], TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[ResolvedByKey] ) )

Agent FCR % =
CALCULATE ( [FCR %], TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[OpenedByKey] ) )
```

The composite score uses one measure per component score (reading Weight, FloorOrCeiling and Target from `ConfigScore` with SELECTEDVALUE or LOOKUPVALUE), an eligibility check per component, and a final weighted average over eligible components. Productivity uses PERCENTILEX.INC over eligible roster agents to find the team 75th percentile. Phase 6 in Part 2 spells these out for Cursor.

## Report pages

Seven metric pages, each built for one audience and one question, plus a Dictionary page that explains how measures are defined. Every page carries the same slicers in the same place (period, ticket type, priority) and a “data as of” stamp from RunLog. The Period slicer ends at the Data As Of date, the date of the latest successful RunLog row, so the default range matches the data as of stamp and does not include the future dates in `DimDate`. No row-level security is needed because the leaderboard is open to everyone.

| Page | Primary audience | Question it answers | Visuals |
| --- | --- | --- | --- |
| 1. Executive summary | Peter, senior leadership | Are we meeting our service targets, and which way is it moving? | Five KPI cards (FCR %, Resolve Target Met %, Response Target Met %, Open and aged backlog, Reopen Rate %), each with target, prior period and a 13-month sparkline. Open backlog and aged backlog cards open a ticket list for that count. Line chart: monthly Resolve Target Met % and FCR % against target lines. Column chart: tickets created vs resolved per month with net flow. Slicers: period, ticket type |
| 2. Operations queue | Team leads, agents | What needs attention today? | Matrix: open tickets by priority (rows) and age band (columns), conditional formatting on aged cells. Table: open tickets at or past 80% of their resolution target, sorted by percent of target used. Table: Aged On Hold (On Hold or Awaiting User; columns Ticket Number, Assigned To, Priority, State, Opened Date, BD Since Update, Short Description). Card: unassigned open tickets |
| 3. VIP Tickets | Peter, team leads | Which VIP users currently have open tickets? | Table: open tickets whose caller or requested\_for name is on `config/vip.csv`. Columns: ticket number, type, priority, state, VIP name, assigned to, opened date, business days since update, company |
| 4. Agent leaderboard | Everyone | How does each agent perform on a balanced view? | Table: rank, agent, composite score, the eight component scores (data bars), tickets resolved, ranked or “Not ranked” flag, 30-day trend arrow. Scatter: median time to resolve (x) vs reopen rate (y), bubble size = resolved count. Window toggle: 30 or 90 days |
| 5. Agent detail | Agents, team leads in one-to-ones | Where does this agent stand against the team, and what should they work on? | Agent slicer. Cards: each headline metric for the agent with team value beside it. Line chart: agent vs team composite by week. Bar chart: agent tickets by category. Table: agent’s open queue with age and target status |
| 6. Trends and demand | Peter, leadership | What is driving the workload, and where would problem management or self-service help? | Stacked area: weekly volume by channel. Heatmap: arrivals by weekday and hour (Eastern). Bar: top 10 categories with change vs prior period. Table: repeat callers (5 or more incidents in 30 days). Line: shift-left % by month |
| 7. Data health | Peter | Can I trust today’s numbers? | RunLog table (last 30 runs, rows, status). Cards: tickets missing first response source, resolved tickets with a non-roster resolver, rows excluded by the company exclusion rule, tickets with no company. Hidden from other audiences by page visibility |
| 8. Dictionary | Everyone | How is each measure defined? | Table: measure name and plain-language definition. Includes the Leaderboard card measures except AgentName, Shift-left %, and the Executive summary measures except Data As Of |

### Design conventions

- Green, amber and red only for target status: met, within 10 points of target, below that. Everything else in neutral colors.
- Show the count (n) beside every percentage on agent pages so small samples are visible.
- Time is always shown in hours for P1 and P2 and in business days for P3, P4 and requests.

### Sharing

Power BI Desktop works with a local folder. To share in the Power BI service with scheduled refresh, write `data\curated\` and `config\` to a OneDrive or SharePoint synced folder and use the SharePoint Folder connector; that avoids installing an on-premises data gateway. The PowerShell extract still runs on Peter’s machine each morning (Task Scheduler), and the service refresh runs an hour later.

## Part 2: Cursor build instructions

Eight phases, each a self-contained prompt. Run them in order, one per Cursor Agent chat, and do not start a phase until the previous phase meets its acceptance criteria. Every prompt refers to `@docs/BRIEF.md`, which is this document exported to Markdown, so Cursor always has the full design.

### Before you start

- [ ] Windows machine with PowerShell 7.4 or later (`pwsh`), Pester 5, Git, and Power BI Desktop (current release)
- [ ] In Power BI Desktop: Options, Preview features, enable "Power BI Project (.pbip) save option" and "Store semantic model using TMDL format" if they are still listed as preview
- [ ] Store your ServiceNow username and password with Set-SnCredential.ps1 (Phase 2). Your login uses username and password, so Basic authentication over HTTPS works as designed
- [ ] Export this document to Markdown and save it as `docs\BRIEF.md` in an empty project folder, then open that folder in Cursor
- [ ] Fill in `config\roster.csv`, `config\holidays.csv`, and `config\vip.csv` after Phase 1 creates them

### Phase 0: Project scaffold and Cursor rules

```text
Read @docs/BRIEF.md in full. It is the design for a help desk metrics pipeline: PowerShell extracts ServiceNow data, transforms it to curated CSV files, and Power BI reports on them.

Create this project structure (empty files where content comes in later phases):

config/            settings.json, targets.csv, holidays.csv, roster.csv, absences.csv, channels.csv, vip.csv, score_config.csv
src/SnMetrics/     SnMetrics.psd1, SnMetrics.psm1, Public/, Private/
scripts/           Set-SnCredential.ps1, Invoke-SnExtract.ps1, Invoke-SnTransform.ps1, Invoke-DailyRun.ps1, Register-DailyTask.ps1, Test-Reconciliation.ps1
tests/             (Pester 5 tests, one file per public function)
data/raw/, data/curated/, data/state/, logs/   (git-ignored, keep a .gitkeep)
powerbi/           (Power BI Project files, Phase 5)
docs/              BRIEF.md (exists), REPORT_BUILD.md (Phase 5)
README.md, .gitignore, CHANGELOG.md

Create .cursor/rules/project.mdc with these always-apply rules:
- Target PowerShell 7.4+ only. Use approved verbs, CmdletBinding, parameter validation, comment-based help on every public function.
- Never write credentials, tokens or passwords to disk, logs or console. Never hard-code the instance URL; read it from config/settings.json.
- All timestamps from ServiceNow are UTC strings in 'yyyy-MM-dd HH:mm:ss'. Parse with InvariantCulture as UTC. Convert to Eastern only in the transform, using TimeZoneInfo 'Eastern Standard Time'.
- Every business rule lives in one function with a Pester test. No business logic in Power BI beyond aggregation.
- CSV output: UTF-8 without BOM, header row, ISO 8601 dates, invariant culture numbers.
- Read @docs/BRIEF.md before changing metric logic; if code and brief disagree, stop and ask.

Initialise a Git repository and make a first commit.
```

**Acceptance criteria**

- [ ] Folder tree matches the list; `data`, `logs` contents are git-ignored
- [ ] `.cursor/rules/project.mdc` exists with the rules above
- [ ] `Import-Module ./src/SnMetrics` runs without error in pwsh

### Phase 1: Configuration files

```text
Using @docs/BRIEF.md, populate the config files and add a loader.

1. config/settings.json with keys: InstanceUrl (placeholder https://<instance>.service-now.com), ServiceOfferingName "AAES North America User IT Workplace", CompanyExcludePrefix "BSI", CompanyExcludeContains ["M.C.F. Equipment", "Lenworth Building Services", "Nex Industries Supplies", "Dock & Door Holding", "Mar-Lin Distributing", "SDA Sales US", "J. H. Enterprises", "Pro-Door & Dock Systems", "Door Doctor Ottawa", "Door Doctor"], OpenedByExcludeName "Guest Guest", OpenedByExcludeKeepShortDescription "BSP New Hire Equipment Request", HistoryMonths 12, PageSize 1000, IncrementalOverlapMinutes 1440, MaxRetries 5, RequestTimeoutSec 120, CredentialTarget "ServiceNow-HelpDeskMetrics", DataRoot "./data", FcrWindowBusinessMinutes 30, AgedBacklogBusinessDays 10, OnHoldStaleBusinessDays 5, BusinessDayStart "08:00", BusinessDayEnd "17:00", TimeZoneId "Eastern Standard Time", FirstResponseSourceOrder ["comment","state_change","resolution"].
2. config/targets.csv with columns TicketType,Priority,ResponseTargetMin,ResponseClock,ResolveTargetMin,ResolveClock and rows:
   Incident,1,15,Business,240,Business
   Incident,2,30,Business,480,Business
   Incident,3,240,Business,1620,Business
   Incident,4,540,Business,2700,Business
   Incident,5,540,Business,2700,Business
   Request,1,15,Business,240,Business
   Request,2,30,Business,540,Business
   Request,3,240,Business,1620,Business
   Request,4,540,Business,2700,Business
   Request,5,540,Business,2700,Business
3. config/holidays.csv (Date,Name) with US federal holidays for the 12 months back and 12 months ahead as a starting point, marked in the README as "Peter must confirm".
4. config/roster.csv (AgentName,UserSysId,UserName,StartDate,EndDate) with two example rows and a comment in the README on how to find a user sys_id.
4a. config/vip.csv (VipName) with a header and no example names. Peter adds one VIP display name per row.
5. config/absences.csv (UserSysId,Date) header only.
6. config/channels.csv (ContactType,IsLive): phone,true; walk-in,true; chat,true; email,false; self-service,false; virtual_agent,false.
7. config/score_config.csv (Component,Weight,Direction,FloorOrCeiling,Target,MinSample) with the eight components, weights and anchors from the composite score section of the brief. Productivity row: Direction "Relative", Target 75 (percentile), FloorOrCeiling blank.
8. Public function Get-SnConfig that loads and validates all files: required keys present, weights sum to 100, targets cover priorities 1 to 5 for both types, roster dates valid, holiday dates unique, VIP names unique. Throw a clear error naming the file and row on any failure.
9. Pester tests for Get-SnConfig, including one failing case per validation.
```

**Acceptance criteria**

- [ ] `Invoke-Pester ./tests` passes
- [ ] Editing a weight so the total is 95 makes Get-SnConfig throw a message naming `score_config.csv`
- [ ] Peter has replaced roster and holiday placeholders with real values

### Phase 2: ServiceNow client, credentials and access probe

```text
Using @docs/BRIEF.md, build the ServiceNow REST client in src/SnMetrics.

1. scripts/Set-SnCredential.ps1: prompts with Get-Credential and stores it in Windows Credential Manager under the CredentialTarget from settings, using the TUN.CredentialManager module (install for CurrentUser if missing). Public function Get-SnCredential reads it; if missing, it prompts and offers to save. Never log the password.
2. Private function Invoke-SnRequest: wraps Invoke-RestMethod with Basic auth from the credential, Accept: application/json, -ResponseHeadersVariable, timeout from settings.
   - 200: return body and headers.
   - 429: wait for Retry-After seconds (default 60 if absent), then retry; log the X-RateLimit-Rule header if present.
   - 500, 502, 503, 504 and timeouts: exponential backoff with jitter (2, 4, 8, 16, 32 seconds), up to MaxRetries.
   - 401 or 403: do NOT retry (avoid account lockout); throw a clear message telling the user to run Set-SnCredential.ps1 or check roles.
3. Public function Get-SnTableRecords -Table -Query -Fields [-PageSize]: calls GET /api/now/table/{Table} with sysparm_query (append ^ORDERBYsys_id), sysparm_fields, sysparm_limit, sysparm_offset, sysparm_display_value=false, sysparm_exclude_reference_link=true. Page with sysparm_offset until the Link header has no rel="next". Note: sysparm_limit applies before ACL checks, so a page can return fewer rows than the limit while more remain; never stop on a short page alone. Return all rows as PSCustomObjects; log pages, rows and elapsed time. Compare the total to X-Total-Count from the first page and log a warning if they differ.
4. Public function Get-SnRecordsByIdBatch -Table -IdField -Ids -ExtraQuery -Fields: splits Ids into batches of 100 and queries IdFieldIN<comma list> for each batch. Used for journal, audit and catalog task lookups.
5. Public function Test-SnAccess: for each table in [incident, sc_req_item, sc_task, sys_journal_field, sys_audit, metric_instance, core_company, sys_user], requests sysparm_limit=1 and reports Readable true or false with the HTTP status. Write the result to data/state/access.json. The transform uses it to pick the first response source.
6. Logging: Write-SnLog to logs/run-yyyyMMdd.log with timestamp, level, message. Also echo INFO and above to the console.
7. Pester tests that mock Invoke-RestMethod for: three-page pagination via Link header, a short page that still has rel=next, 429 with Retry-After, 503 then success, 401 with no retry.
```

**Acceptance criteria**

- [ ] All Pester tests pass with no network calls
- [ ] `Test-SnAccess` run against the real instance writes `access.json`; Peter reviews which tables are readable
- [ ] A wrong password produces one 401 and a clear message, not repeated attempts

### Phase 3: Extract (full and incremental)

```text
Using @docs/BRIEF.md and the client from Phase 2, write scripts/Invoke-SnExtract.ps1 [-Mode Auto|Full|Incremental].

1. Mode Auto = Full when data/state/watermarks.json is missing, else Incremental.
2. Company exclusion: query core_company with nameSTARTSWITH<CompanyExcludePrefix> OR nameLIKE each CompanyExcludeContains phrase, collect sys_ids, build the clause ^companyNOT IN<ids>^ORcompanyISEMPTY. If no companies match, omit the clause. Save the list to data/state/excluded_companies.csv. Browser list.do omits company name filters and drops excluded companies after download, keeping empty company.
3. Ticket queries for incident and sc_req_item:
   Full REST: service_offering.name=<ServiceOfferingName>^opened_at>=javascript:gs.dateGenerate('<date 12 months ago>','00:00:00')^ORactive=true<BSI clause>^opened_by.name!=Guest Guest^NQ<same scope>^opened_by.name=Guest Guest^short_descriptionLIKE%BSP New Hire Equipment Request%
   Incremental REST: service_offering.name=<ServiceOfferingName>^sys_updated_on>=javascript:gs.dateGenerate('<watermark minus overlap date>','<time>')<BSI clause>^opened_by.name!=Guest Guest^NQ<same scope>^opened_by.name=Guest Guest^short_descriptionLIKE%BSP New Hire Equipment Request%
   Browser list.do uses the same scope query without the company clause and without the opener clause, then drops excluded companies (empty company kept) and drops Guest Guest rows unless short description contains BSP New Hire Equipment Request.
   Fields exactly as listed for each table in the brief's ServiceNow sources table, plus the .name dot-walk for opened_by, assigned_to, resolved_by and closed_by.
4. For tickets returned in this run, fetch related rows with Get-SnRecordsByIdBatch:
   - sc_task where request_item IN the sc_req_item sys_ids.
   - sys_journal_field where element_id IN the ticket sys_ids and element=comments (fields element_id, name, element, sys_created_on, sys_created_by).
   - If access.json says sys_audit is readable: sys_audit where documentkey IN ids and fieldname=state (fields documentkey, tablename, oldvalue, newvalue, sys_created_on, user). Otherwise, if metric_instance is readable, metric_instance where id IN ids (fields id, definition.name, field_value, start, end). Otherwise skip and log a warning.
5. Merge: for each output file in data/raw (incident.csv, sc_req_item.csv, sc_task.csv, journal_comments.csv, state_changes.csv), upsert by sys_id (latest sys_updated_on wins) into the existing file. For journal and audit, key by sys_id of the journal or audit row.
6. Retention: after merge, drop tickets with opened_at older than HistoryMonths that are no longer active, and their child rows.
7. Watermark: save the maximum sys_updated_on per ticket table to data/state/watermarks.json only after all files are written successfully. Write a RunLog row (RunId, StartedAtUtc, EndedAtUtc, Mode, rows per table, Status, Watermark) to data/curated/RunLog.csv.
8. Exit code 0 on success, 1 on failure, with the error in the log.
9. Pester tests: query builder (full, incremental, with and without BSI ids), merge (update wins, new rows added, no duplicates), retention, and watermark not advanced on failure.
```

**Acceptance criteria**

- [ ] Full run completes and row counts match the same filter run in the ServiceNow list view within 1%
- [ ] A second run in Incremental mode adds only changed rows and produces no duplicate sys\_ids
- [ ] No row in `data\raw` has a company name starting with "BSI" or containing a `CompanyExcludeContains` phrase
- [ ] `RunLog.csv` shows both runs with Status Success

### Phase 4: Transform and business rules

```text
Using @docs/BRIEF.md (Metric catalog, Precise definitions, Data model), write scripts/Invoke-SnTransform.ps1 and the rule functions in src/SnMetrics. Each rule is its own public function with Pester tests.

1. Get-BusinessMinutes -StartUtc -EndUtc -Holidays -Settings: as described in the brief's business-hours section. Tests: same day inside hours; start before 08:00; end after 17:00; overnight; across a weekend; across a holiday; across the DST changes (2026-03-08 and 2026-11-01); end before start returns 0; null input returns null. Also Get-CalendarMinutes.
2. Get-FirstResponse: for each ticket, candidates are (a) the earliest journal comment whose sys_created_by is not the caller or requested_for user_name, (b) the earliest state change away from New (incident state 1, request state 1) from state_changes.csv, (c) the resolution or close time. Take the earliest by FirstResponseSourceOrder availability; record FirstResponseSource (comment, state_change, resolution) and FirstResponderKey (map sys_created_by user_name to sys_id via roster and the dot-walked names; blank if unknown).
3. Get-TargetResult: look up targets.csv by TicketType and Priority; compute ResponseMin and ResolveMin in each target's clock; MetResponse and MetResolve = 1 if within target, 0 if over, blank if not yet known (open and still within target). For open tickets also compute PctOfResolveTargetUsed as of the run time.
4. Get-FcrFlags: FCREligible = Incident and IsLiveChannel (channels.csv) and IsResolved. IsFCR = FCREligible and ReassignmentCount = 0 and ReopenCount = 0 and ResolvedByKey = OpenedByKey and business minutes from opened to resolved <= FcrWindowBusinessMinutes.
5. Request resolver: closed_by if on roster, else closed_by of the last closed sc_task for that request item.
6. Status flags: IsOpen, IsResolved (incident state 6 or 7 with resolved_at; request state 3), IsCancelled (incident state 8; request states 4 and 7), IsOnHold (incident state 3; request state -5), BusinessDaysSinceUpdate.
7. Defensive scope check: drop rows whose company.name starts with CompanyExcludePrefix or contains a CompanyExcludeContains phrase (case-insensitive), whose service_offering.name differs, or whose opener is Guest Guest unless short description contains BSP New Hire Equipment Request; count drops in the log.
8. Outputs to data/curated: FactTicket.csv, DimDate.csv (13 months back to 1 month ahead, IsBusinessDay, IsHoliday, BusinessDayIndex), DimAgent.csv (from roster plus sys_user names), DimAgentDay.csv (roster agents x business days between start and end, IsAbsent from absences.csv), DimTarget.csv, ConfigScore.csv. Add OpenedBusinessDayIndex to FactTicket to make backlog aging cheap in DAX.
9. Write docs/validation-sample.csv: 25 random resolved tickets (at least 3 per priority) with number, opened, first response, resolved, computed minutes and met flags, for manual checking in ServiceNow.
```

**Acceptance criteria**

- [ ] All Pester tests pass, including the DST and holiday cases
- [ ] Every FactTicket row has a TicketType, Priority and target; no null ResolveMin on resolved tickets
- [ ] Peter checks 10 rows of `validation-sample.csv` in ServiceNow and the minutes agree within 1 minute
- [ ] FirstResponseSource distribution is logged; under 10% “resolution” fallback on incidents

### Phase 5: Power BI semantic model

```text
Using @docs/BRIEF.md (Data model, Core DAX measures, Agent composite score, Report pages), create a Power BI Project in powerbi/ named ServiceDesk (ServiceDesk.pbip with a TMDL semantic model).

1. Parameter DataFolder (text) pointing to the project data/curated folder; a second parameter ConfigFolder. All queries use Csv.Document with explicit column types and culture en-US.
2. Tables: FactTicket, DimDate (mark as date table), DimAgent, DimAgentDay, DimTarget, ConfigScore, RunLog. Relationships exactly as listed in the brief (DimDate to FactTicket OpenedDate active, EndDate inactive). No relationship between DimAgent and FactTicket. DimAgentDay relates to DimAgent and DimDate.
3. Measures in a _Measures table, grouped in display folders: Volume, Speed, Compliance, Quality, Backlog, Agent, Score. Include every measure in the brief, then add:
   - Agent versions using TREATAS on the correct role column: Resolved and Resolve Target Met %, Reopen Rate % and Reassignment Rate % on ResolvedByKey; FCR % on OpenedByKey; Response Target Met % on FirstResponderKey; Open Backlog and Aged Backlog Share on AssignedToKey.
   - Active Business Days (from DimAgentDay where IsAbsent = 0) and Resolved per Active Day.
   - One score measure per component using the normalization formulas, reading Weight, FloorOrCeiling, Target and MinSample from ConfigScore with LOOKUPVALUE on Component. Return BLANK when the sample is under MinSample.
   - Productivity score: 100 x MIN(1, Resolved per Active Day / PERCENTILEX.INC over eligible roster agents of Resolved per Active Day at the 0.75 percentile).
   - Composite Score = sum of weight x score over non-blank scores divided by the sum of those weights.
   - Is Ranked = agent has at least 10 resolved and 20 active business days in the window.
   - Agent Rank = RANKX over ALLSELECTED(DimAgent) filtered to Is Ranked, by Composite Score, descending, dense.
   - Window selection: a disconnected table ScoreWindow (30, 90) and measures that restrict DimDate to the last N days ending at the latest data date.
4. Format strings: percentages 0.0%, minutes as whole numbers, scores 0.
5. Write docs/REPORT_BUILD.md: a step-by-step checklist to build the six report pages by hand in Power BI Desktop, listing for each visual the type, fields, measures, sort order, conditional formatting and slicers, following the brief's Report pages table.
6. Write docs/MEASURES.md listing every measure with its DAX and a one-line plain English definition.
```

**Acceptance criteria**

- [ ] `ServiceDesk.pbip` opens in Power BI Desktop and refreshes with no errors
- [ ] Team-level FCR %, Resolve Target Met % and Reopen Rate % for last month match a manual calculation from `FactTicket.csv` in Excel
- [ ] Composite scores re-calculate when a weight in `score_config.csv` changes and the model is refreshed
- [ ] Agents under the minimum sample show “Not ranked”

### Phase 6: Validation and reconciliation

```text
Using @docs/BRIEF.md, write scripts/Test-Reconciliation.ps1.

1. For each of the last 6 full months and each ticket table, get the count of tickets opened in the month with the same scope query using the ServiceNow Aggregate API (GET /api/now/stats/{table}?sysparm_count=true&sysparm_query=...). Compare to FactTicket.csv counts. Report differences over 1% as FAIL.
2. Same for tickets resolved or closed in each month.
3. Data quality checks on FactTicket: duplicate TicketKey; resolved tickets with ResolveMin null; ResolveMin negative; Priority outside 1 to 5; CompanyName starting with the exclude prefix or containing an exclude phrase; resolver not on roster (count, not fail).
4. Write results to data/curated/Reconciliation.csv and a summary to the console. Exit code 1 if any FAIL.
5. Add the reconciliation result as a table on the Data health page instructions in docs/REPORT_BUILD.md.
```

**Acceptance criteria**

- [ ] All months reconcile within 1%, or each difference is explained (for example, tickets moved to another offering)
- [ ] Zero duplicates and zero rows whose company name starts with BSI or contains a CompanyExcludeContains phrase

### Phase 7: Daily run, scheduling and README

```text
Using @docs/BRIEF.md, finish operations and documentation.

1. scripts/Invoke-DailyRun.ps1: runs Extract (Auto), Transform, Reconciliation in order; stops at the first failure; writes one summary line to the log; optional -CopyTo parameter that copies data/curated and config to a synced OneDrive or SharePoint folder for the Power BI service.
2. scripts/Register-DailyTask.ps1: registers a Windows Task Scheduler task "ServiceDesk Metrics Daily" at 06:00 Monday to Friday, running pwsh with Invoke-DailyRun.ps1 as the current user, "Run only when user is logged on" (Credential Manager is per-user), with a 60-minute time limit. Include -Unregister.
3. README.md sections: Purpose; Prerequisites; First-time setup (credential, config, roster, holidays, access probe); Running manually; Scheduling; Opening the Power BI report; Changing targets, weights, roster and holidays; How each metric is calculated (link to docs/MEASURES.md and the brief); Troubleshooting (401 or 403, 429 rate limiting, short pages due to ACLs, missing first response source, BSI exclusion, daylight saving time); Data retention; Known limitations (deleted ServiceNow records are not detected; personal login dependency).
4. CHANGELOG.md with version 1.0.0.
5. Run the whole Pester suite and fix anything that fails.
```

**Acceptance criteria**

- [ ] Scheduled task runs unattended at 06:00 while Peter is logged on and RunLog shows Success
- [ ] A colleague can follow the README from a clean machine to a refreshed report
- [ ] Full Pester suite passes

### Tips for working with Cursor

- Use Agent mode and start a new chat per phase. Attach `@docs/BRIEF.md` and the files from earlier phases that the prompt names.
- Ask Cursor to run the Pester tests itself before it reports the phase complete.
- Commit after each phase passes, so a bad change in a later phase is easy to roll back.
- When results look wrong, ask Cursor to explain a single ticket end to end (raw row, rule applied, curated row) rather than changing code blindly.

## Assumptions and items to verify

Check these before Phase 3. The first three can stop the build; the rest change numbers but not the design.

| # | Item to verify | Why it matters | How to check | Default if not confirmed |
| --- | --- | --- | --- | --- |
| 1 | Your roles can read `sys_journal_field` and `sys_audit` (or `metric_instance`) | Needed for an accurate first response time | Run `Test-SnAccess` in Phase 2 | Fall back to resolution time; first response metrics show as partial |
| 2 | Service offering field and value | The scope filter must match exactly | In the incident list, filter on Service offering, then copy the query; confirm the field is `service_offering` and the name is “AAES North America User IT Workplace” on both incident and sc\_req\_item | Use the copied query string in settings |
| 3 | Company field holds the customer company | The BSI exclusion depends on it | Confirm `company` on incident and sc\_req\_item is populated, and that BSI companies all begin with “BSI” | Exclude on caller’s company (`caller_id.company`) instead |
| 4 | Priority 5 (Planning) usage | Not covered in the agreed targets | Check whether any in-scope tickets use P5 | Same targets as P4 |
| 5 | State codes | Resolved, On Hold, Cancelled and “Awaiting User” are set by state values that can be customized | Check Incident and Requested Item state choice lists (Form layout or sys\_choice) | Incident 1 New, 2 In Progress, 3 On Hold, 6 Resolved, 7 Closed, 8 Canceled. RITM 1 Open, 2 Work in Progress, 3 Closed Complete, 4 Closed Incomplete, 7 Closed Skipped, -5 Pending |
| 6 | Contact type values | FCR eligibility depends on the live-channel list | Check incident contact\_type choice values | phone, walk-in, chat are live |
| 7 | Requested Item fields | `contact_type`, `company`, `service_offering` and `reassignment_count` exist on the task table, but some instances do not populate them on RITMs | Look at five recent RITMs | Use `request.requested_for.company` for company if blank |
| 8 | Inbound REST rate limits on your account | A strict rule could slow the daily run | Ask the admin whether a rate limit rule applies to your user or role | Client honors 429 and Retry-After |
| 9 | Holiday calendar | Affects every business-hours number | Replace the federal holidays in `holidays.csv` with the AAES holiday list | US federal holidays |
| 10 | Roster sys\_ids and dates | The leaderboard only includes roster agents | Fill `roster.csv`; sys\_id is in the user record URL or the list column | None; agents missing from the roster are excluded from agent pages |

### Known limitations

- Records deleted in ServiceNow are not detected by an incremental extract. A monthly full run (Mode Full) removes them.
- The pipeline depends on Peter’s login and machine. Moving to a service account and a scheduled server later needs only a credential change.
- Reopen rate applies to incidents only; requested items have no reopen count.
- FCR depends on the agent who logs the call also being the resolver. Calls logged by one agent and resolved by another in the same contact are not counted.

### Sources

- [ServiceNow Table API reference](https://www.servicenow.com/docs/r/de-DE/api-reference/rest-apis/c_TableAPI.html): parameters, Link and X-Total-Count headers, encoded query operators, limit applied before ACLs
- [Operators for filters and queries](https://www.servicenow.com/docs/r/zurich/platform-user-interface/r_OpAvailableFiltersQueries.html): STARTSWITH, LIKE and NOT LIKE (no “does not start with”)
- [Inbound REST API rate limiting (KB1834742)](https://support.servicenow.com/kb?id=kb_article_view&sysparm_article=KB1834742): 429 and Retry-After behavior
- [Exporting bulk data with REST pagination (KB0727636)](https://support.servicenow.com/kb/kb/kb/kb?id=kb_article_view&sysparm_article=KB0727636): paging pattern and 60-second transaction quota
- [Troubleshooting inbound integration performance (KB0564204)](https://support.servicenow.com/kb?id=kb_article_view&sysparm_article=KB0564204): page size, field selection and ordering guidance
