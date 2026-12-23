# Power BI measures

Every measure in `powerbi/ServiceDesk` (`_Measures` table), with DAX and a one-line plain-English definition. Format strings: percentages `0.0%`, minutes whole numbers (`0`), scores `0`.

Source of truth for business rules: [BRIEF.md](BRIEF.md). Report page wiring: [REPORT_BUILD.md](REPORT_BUILD.md). The Dictionary page shows plain-language definitions from calculated table `DimMeasureDictionary`. It includes the Leaderboard measures except AgentName, Shift-left %, and the Executive summary measures except Data As Of.

## Conventions

- Resolved metrics use `USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )`.
- Agent metrics use `TREATAS` on the role column (no physical DimAgent–FactTicket relationship).
- Leaderboard metrics honor `ScoreWindow[Days]` (30 or 90) ending at `[Latest Data Date]`.
- Score components read `Weight`, `FloorOrCeiling`, `Target`, and `MinSample` from `ConfigScore` via `LOOKUPVALUE`. Rate measures are 0–1; config anchors are percentage points (for example 60 / 95). `ResolveVsTargetPct` is already stored as percentage points.

## Volume

### Tickets Created

Count of tickets in the current filter context (opened-date relationship).

- Display folder: `Volume`
- Format: `#,##0`

```dax
COUNTROWS ( FactTicket )
```

### Tickets Resolved

Count of resolved tickets attributed to EndDate via the inactive date relationship.

- Display folder: `Volume`
- Format: `#,##0`

```dax
CALCULATE (
    COUNTROWS ( FactTicket ),
    FactTicket[IsResolved] = 1,
    USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
)
```

### Net Flow

Tickets created minus tickets resolved; positive means backlog is growing.

- Display folder: `Volume`
- Format: `#,##0`

```dax
[Tickets Created] - [Tickets Resolved]
```

### Avg Reassignment Count

Average reassignment_count on resolved tickets.

- Display folder: `Volume`
- Format: `0.0`

```dax
CALCULATE (
    AVERAGE ( FactTicket[ReassignmentCount] ),
    FactTicket[IsResolved] = 1,
    USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
)
```

### Data As Of

EndedAtUtc of the latest successful RunLog row, returned as text via `FORMAT` (avoids invalid TMDL/datetime `formatString` on the measure). Period slicers end on the date of this timestamp.

- Display folder: `Volume`
- Format: embedded in DAX as `yyyy-MM-dd HH:mm`

```dax
FORMAT ( CALCULATE ( MAX ( RunLog[EndedAtUtc] ), RunLog[Status] = "Success" ), "yyyy-MM-dd HH:mm" )
```

Keep this measure on one TMDL line: a multi-line DAX body containing `"yyyy-MM-dd HH:mm"` confuses the TMDL parser (colon), so `displayFolder` gets treated as DAX.

## Speed

### Median Resolve Min

Median resolve time in target-clock minutes for resolved tickets.

- Display folder: `Speed`
- Format: `0`

```dax
CALCULATE (
    MEDIAN ( FactTicket[ResolveMin] ),
    FactTicket[IsResolved] = 1,
    USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
)
```

### P90 Resolve Min

90th percentile resolve time in target-clock minutes.

- Display folder: `Speed`
- Format: `0`

```dax
CALCULATE (
    PERCENTILE.INC ( FactTicket[ResolveMin], 0.9 ),
    FactTicket[IsResolved] = 1,
    USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
)
```

### Median Response Min

Median first-response time in target-clock minutes.

- Display folder: `Speed`
- Format: `0`

```dax
MEDIAN ( FactTicket[ResponseMin] )
```

## Compliance

### Resolve Target Met %

Share of resolved tickets that met their resolution target.

- Display folder: `Compliance`
- Format: `0.0%`

```dax
DIVIDE (
    CALCULATE (
        COUNTROWS ( FactTicket ),
        FactTicket[MetResolve] = 1,
        USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
    ),
    [Tickets Resolved]
)
```

### Response Target Met %

Share of tickets with a known first-response result that met the response target.

- Display folder: `Compliance`
- Format: `0.0%`

```dax
DIVIDE (
    CALCULATE ( COUNTROWS ( FactTicket ), FactTicket[MetResponse] = 1 ),
    CALCULATE ( COUNTROWS ( FactTicket ), NOT ISBLANK ( FactTicket[MetResponse] ) )
)
```

## Quality

### FCR %

First contact resolution rate among FCR-eligible live-channel incidents.

- Display folder: `Quality`
- Format: `0.0%`

```dax
DIVIDE (
    CALCULATE (
        COUNTROWS ( FactTicket ),
        FactTicket[IsFCR] = 1,
        USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
    ),
    CALCULATE (
        COUNTROWS ( FactTicket ),
        FactTicket[FCREligible] = 1,
        USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
    )
)
```

### Reopen Rate %

Share of resolved incidents with reopen_count above zero.

- Display folder: `Quality`
- Format: `0.0%`

```dax
DIVIDE (
    CALCULATE (
        COUNTROWS ( FactTicket ),
        FactTicket[IsReopened] = 1,
        FactTicket[TicketType] = "Incident",
        USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
    ),
    CALCULATE ( [Tickets Resolved], FactTicket[TicketType] = "Incident" )
)
```

### Reassignment Rate %

Share of resolved tickets with at least one reassignment.

- Display folder: `Quality`
- Format: `0.0%`

```dax
DIVIDE (
    CALCULATE (
        COUNTROWS ( FactTicket ),
        FactTicket[IsReassigned] = 1,
        FactTicket[IsResolved] = 1,
        USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] )
    ),
    [Tickets Resolved]
)
```

### Shift-left %

Share of created tickets whose contact type is self-service.

- Display folder: `Quality`
- Format: `0.0%`

```dax
DIVIDE (
    CALCULATE ( COUNTROWS ( FactTicket ), FactTicket[ContactType] = "self-service" ),
    [Tickets Created]
)
```

## Backlog

### Backlog As Of Date

Earlier of the latest selected `DimDate[Date]` and today. `DimDate` extends one month ahead, so an unfiltered Period slicer uses today instead of that future date.

- Display folder: `Backlog`
- Format: `yyyy-MM-dd`

```dax
VAR PeriodEnd = MAX ( DimDate[Date] )
RETURN
    IF ( ISBLANK ( PeriodEnd ), BLANK (), MIN ( PeriodEnd, TODAY () ) )
```

### Backlog by Month

Count of tickets that were still in the backlog on the month as-of date. The as-of date is `[Backlog As Of Date]` in the current month context, so it is the earlier of that month end, the selected period end, and today. A ticket counts when it was opened on or before that date and either its current state is still open or it was resolved after that date. Open state uses the same exclusion list as `[Open Backlog]`. Cancelled and closed-incomplete tickets are left out because they have no resolved `EndDate`. Ticket type and priority slicers still apply.

- Display folder: `Backlog`
- Format: `#,##0`

```dax
VAR AsOf = [Backlog As Of Date]
RETURN
    IF (
        ISBLANK ( AsOf ),
        BLANK (),
        COUNTROWS (
            FILTER (
                CALCULATETABLE ( FactTicket, REMOVEFILTERS ( DimDate ) ),
                FactTicket[OpenedDate] <= AsOf
                    && (
                        NOT FactTicket[State]
                            IN {
                                "Closed",
                                "Resolved",
                                "Closed Complete",
                                "Fulfilled",
                                "Closed Incomplete",
                                "Closed Skipped",
                                "Cancelled",
                                "Canceled"
                            }
                        || (
                            FactTicket[IsResolved] = 1
                                && FactTicket[EndDate] > AsOf
                        )
                    )
            )
        )
    )
```

### Open Backlog

Tickets opened on or before `[Backlog As Of Date]` whose `State` is not Closed / Resolved / Closed Complete / Fulfilled / Closed Incomplete / Closed Skipped / Cancelled / Canceled (same open definition as report visuals; not `IsOpen` or EndDate).

- Display folder: `Backlog`
- Format: `#,##0`

```dax
VAR AsOf = [Backlog As Of Date]
RETURN
    CALCULATE (
        COUNTROWS ( FactTicket ),
        REMOVEFILTERS ( DimDate ),
        FactTicket[OpenedDate] <= AsOf,
        FILTER (
            ALL ( FactTicket[State] ),
            NOT FactTicket[State]
                IN {
                    "Closed",
                    "Resolved",
                    "Closed Complete",
                    "Fulfilled",
                    "Closed Incomplete",
                    "Closed Skipped",
                    "Cancelled",
                    "Canceled"
                }
        )
    )
```

### Aged Backlog (over 10 bd)

Open tickets (State not in closed/cancelled family) older than 10 business days as of `[Backlog As Of Date]`.

- Display folder: `Backlog`
- Format: `#,##0`

```dax
VAR AsOf = [Backlog As Of Date]
VAR AsOfIdx =
    LOOKUPVALUE ( DimDate[BusinessDayIndex], DimDate[Date], AsOf )
RETURN
    SUMX (
        CALCULATETABLE (
            FactTicket,
            REMOVEFILTERS ( DimDate ),
            FactTicket[OpenedDate] <= AsOf,
            FILTER (
                ALL ( FactTicket[State] ),
                NOT FactTicket[State]
                    IN {
                        "Closed",
                        "Resolved",
                        "Closed Complete",
                        "Fulfilled",
                        "Closed Incomplete",
                        "Closed Skipped",
                        "Cancelled",
                        "Canceled"
                    }
            )
        ),
        IF (
            AsOfIdx
                - LOOKUPVALUE ( DimDate[BusinessDayIndex], DimDate[Date], FactTicket[OpenedDate] )
                > 10,
            1
        )
    )
```

### Open Backlog Detail Ticket

Hidden row flag for the Open backlog tickets drill page. Returns 1 when the current `FactBacklogDetail` row is in `[Open Backlog]` for the selected period, ticket type, and priority. `FactBacklogDetail` is a disconnected copy of ticket attributes so the Period slicer does not drop tickets opened before the period start.

- Display folder: `Backlog`
- Format: `0`
- Hidden

### Aged Backlog Detail Ticket

Hidden row flag for the Aged backlog tickets drill page. Returns 1 when the current `FactBacklogDetail` row is in `[Aged Backlog (over 10 bd)]`.

- Display folder: `Backlog`
- Format: `0`
- Hidden

### Aged Backlog Share %

Aged backlog divided by open backlog.

- Display folder: `Backlog`
- Format: `0.0%`

```dax
DIVIDE ( [Aged Backlog (over 10 bd)], [Open Backlog] )
```

## Agent

### Agent Resolved

Resolved tickets for the selected agent(s) as ResolvedByKey (TREATAS).

- Display folder: `Agent`
- Format: `#,##0`

```dax
CALCULATE (
    [Tickets Resolved],
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[ResolvedByKey] )
)
```

### Agent Resolve Target Met %

Resolution target compliance for the selected agent as resolver.

- Display folder: `Agent`
- Format: `0.0%`

```dax
CALCULATE (
    [Resolve Target Met %],
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[ResolvedByKey] )
)
```

### Agent Reopen Rate %

Reopen rate for incidents resolved by the selected agent.

- Display folder: `Agent`
- Format: `0.0%`

```dax
CALCULATE (
    [Reopen Rate %],
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[ResolvedByKey] )
)
```

### Agent Reassignment Rate %

Reassignment rate for tickets resolved by the selected agent.

- Display folder: `Agent`
- Format: `0.0%`

```dax
CALCULATE (
    [Reassignment Rate %],
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[ResolvedByKey] )
)
```

### Agent FCR %

FCR % where the agent is OpenedByKey.

- Display folder: `Agent`
- Format: `0.0%`

```dax
CALCULATE (
    [FCR %],
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[OpenedByKey] )
)
```

### Agent Response Target Met %

First-response target compliance for the agent as FirstResponderKey.

- Display folder: `Agent`
- Format: `0.0%`

```dax
CALCULATE (
    [Response Target Met %],
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[FirstResponderKey] )
)
```

### Agent Open Backlog

Open backlog (State not in closed/cancelled family) for the selected agent as AssignedToKey.

- Display folder: `Agent`
- Format: `#,##0`

```dax
CALCULATE (
    [Open Backlog],
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[AssignedToKey] )
)
```

### Agent Aged Backlog (over 10 bd)

Aged open backlog (same State open definition) for the selected agent as assignee.

- Display folder: `Agent`
- Format: `#,##0`

```dax
CALCULATE (
    [Aged Backlog (over 10 bd)],
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[AssignedToKey] )
)
```

### Agent Aged Backlog Share %

Aged share of the agent open backlog.

- Display folder: `Agent`
- Format: `0.0%`

```dax
DIVIDE (
    [Agent Aged Backlog (over 10 bd)],
    [Agent Open Backlog]
)
```

### Active Business Days

Non-absent DimAgentDay rows in the score window.

- Display folder: `Agent`
- Format: `#,##0`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    COUNTROWS ( DimAgentDay ),
    DimAgentDay[IsAbsent] = 0,
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

### Resolved per Active Day

Agent resolved tickets per active business day in the score window.

- Display folder: `Agent`
- Format: `0.00`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
DIVIDE (
    CALCULATE (
        [Agent Resolved],
        DimDate[Date] >= WindowStart,
        DimDate[Date] <= WindowEnd
    ),
    [Active Business Days]
)
```

### Agent Median Resolve Min

Median resolve minutes for tickets resolved by the selected agent.

- Display folder: `Agent`
- Format: `0`

```dax
CALCULATE (
    [Median Resolve Min],
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[ResolvedByKey] )
)
```

### Agent Median Resolve Vs Target %

Median ResolveVsTargetPct (percent of priority target) for the agent in the window.

- Display folder: `Agent`
- Format: `0.0`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    MEDIAN ( FactTicket[ResolveVsTargetPct] ),
    FactTicket[IsResolved] = 1,
    USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] ),
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[ResolvedByKey] ),
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

### Agent FCR Eligible Count

FCR-eligible incidents for the agent opener in the score window.

- Display folder: `Agent`
- Format: `#,##0`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    COUNTROWS ( FactTicket ),
    FactTicket[FCREligible] = 1,
    USERELATIONSHIP ( FactTicket[EndDate], DimDate[Date] ),
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[OpenedByKey] ),
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

### Agent Response Sample Count

Tickets with a known MetResponse for the agent first responder in the window.

- Display folder: `Agent`
- Format: `#,##0`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    COUNTROWS ( FactTicket ),
    NOT ISBLANK ( FactTicket[MetResponse] ),
    TREATAS ( VALUES ( DimAgent[AgentKey] ), FactTicket[FirstResponderKey] ),
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

### Agent Resolve Target Met % (Window)

Agent resolution compliance restricted to the score window.

- Display folder: `Agent`
- Format: `0.0%`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    [Agent Resolve Target Met %],
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

### Agent FCR % (Window)

Agent FCR restricted to the score window.

- Display folder: `Agent`
- Format: `0.0%`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    [Agent FCR %],
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

### Agent Response Target Met % (Window)

Agent response compliance restricted to the score window.

- Display folder: `Agent`
- Format: `0.0%`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    [Agent Response Target Met %],
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

### Agent Reopen Rate % (Window)

Agent reopen rate restricted to the score window.

- Display folder: `Agent`
- Format: `0.0%`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    [Agent Reopen Rate %],
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

### Agent Reassignment Rate % (Window)

Agent reassignment rate restricted to the score window.

- Display folder: `Agent`
- Format: `0.0%`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    [Agent Reassignment Rate %],
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

### Agent Resolved (Window)

Agent resolved count restricted to the score window.

- Display folder: `Agent`
- Format: `#,##0`

```dax
VAR WindowStart = [Score Window Start]
VAR WindowEnd = [Latest Data Date]
RETURN
CALCULATE (
    [Agent Resolved],
    DimDate[Date] >= WindowStart,
    DimDate[Date] <= WindowEnd
)
```

## Score

### Score Window Days

Selected leaderboard window in days from ScoreWindow (default 90).

- Display folder: `Score`
- Format: `0`

```dax
SELECTEDVALUE ( ScoreWindow[Days], 90 )
```

### Latest Data Date

Latest ticket opened or end date used as the score-window anchor.

- Display folder: `Score`
- Format: `yyyy-MM-dd`

```dax
VAR MaxOpened = MAX ( FactTicket[OpenedDate] )
VAR MaxEnded = MAX ( FactTicket[EndDate] )
RETURN
    IF (
        ISBLANK ( MaxOpened ),
        MaxEnded,
        IF ( ISBLANK ( MaxEnded ), MaxOpened, MAX ( MaxOpened, MaxEnded ) )
    )
```

### Score Window Start

First calendar day of the rolling score window.

- Display folder: `Score`
- Format: `yyyy-MM-dd`

```dax
[Latest Data Date] - [Score Window Days] + 1
```

### Score Resolution Compliance

0–100 higher-is-better score from ConfigScore anchors for resolution compliance.

- Display folder: `Score`
- Format: `0`

```dax
VAR ComponentName = "Resolution target compliance"
VAR FloorVal =
    LOOKUPVALUE ( ConfigScore[FloorOrCeiling], ConfigScore[Component], ComponentName )
VAR TargetVal =
    LOOKUPVALUE ( ConfigScore[Target], ConfigScore[Component], ComponentName )
VAR MinSample =
    LOOKUPVALUE ( ConfigScore[MinSample], ConfigScore[Component], ComponentName )
VAR Sample = [Agent Resolved (Window)]
VAR V = [Agent Resolve Target Met % (Window)] * 100
RETURN
    IF (
        OR ( ISBLANK ( Sample ), Sample < MinSample ),
        BLANK (),
        100
            * MIN (
                1,
                MAX ( 0, DIVIDE ( V - FloorVal, TargetVal - FloorVal ) )
            )
    )
```

### Score FCR

0–100 higher-is-better FCR score; blank when under MinSample.

- Display folder: `Score`
- Format: `0`

```dax
VAR ComponentName = "First Contact Resolution"
VAR FloorVal =
    LOOKUPVALUE ( ConfigScore[FloorOrCeiling], ConfigScore[Component], ComponentName )
VAR TargetVal =
    LOOKUPVALUE ( ConfigScore[Target], ConfigScore[Component], ComponentName )
VAR MinSample =
    LOOKUPVALUE ( ConfigScore[MinSample], ConfigScore[Component], ComponentName )
VAR Sample = [Agent FCR Eligible Count]
VAR V = [Agent FCR % (Window)] * 100
RETURN
    IF (
        OR ( ISBLANK ( Sample ), Sample < MinSample ),
        BLANK (),
        100
            * MIN (
                1,
                MAX ( 0, DIVIDE ( V - FloorVal, TargetVal - FloorVal ) )
            )
    )
```

### Score Response Compliance

0–100 higher-is-better first-response compliance score.

- Display folder: `Score`
- Format: `0`

```dax
VAR ComponentName = "First response target compliance"
VAR FloorVal =
    LOOKUPVALUE ( ConfigScore[FloorOrCeiling], ConfigScore[Component], ComponentName )
VAR TargetVal =
    LOOKUPVALUE ( ConfigScore[Target], ConfigScore[Component], ComponentName )
VAR MinSample =
    LOOKUPVALUE ( ConfigScore[MinSample], ConfigScore[Component], ComponentName )
VAR Sample = [Agent Response Sample Count]
VAR V = [Agent Response Target Met % (Window)] * 100
RETURN
    IF (
        OR ( ISBLANK ( Sample ), Sample < MinSample ),
        BLANK (),
        100
            * MIN (
                1,
                MAX ( 0, DIVIDE ( V - FloorVal, TargetVal - FloorVal ) )
            )
    )
```

### Score Median Resolve Vs Target

0–100 lower-is-better score for median resolve time vs target.

- Display folder: `Score`
- Format: `0`

```dax
VAR ComponentName = "Median time to resolve vs target"
VAR CeilingVal =
    LOOKUPVALUE ( ConfigScore[FloorOrCeiling], ConfigScore[Component], ComponentName )
VAR TargetVal =
    LOOKUPVALUE ( ConfigScore[Target], ConfigScore[Component], ComponentName )
VAR MinSample =
    LOOKUPVALUE ( ConfigScore[MinSample], ConfigScore[Component], ComponentName )
VAR Sample = [Agent Resolved (Window)]
VAR V = [Agent Median Resolve Vs Target %]
RETURN
    IF (
        OR ( ISBLANK ( Sample ), Sample < MinSample ),
        BLANK (),
        100
            * MIN (
                1,
                MAX ( 0, DIVIDE ( CeilingVal - V, CeilingVal - TargetVal ) )
            )
    )
```

### Score Reopen Rate

0–100 lower-is-better reopen-rate score.

- Display folder: `Score`
- Format: `0`

```dax
VAR ComponentName = "Reopen rate"
VAR CeilingVal =
    LOOKUPVALUE ( ConfigScore[FloorOrCeiling], ConfigScore[Component], ComponentName )
VAR TargetVal =
    LOOKUPVALUE ( ConfigScore[Target], ConfigScore[Component], ComponentName )
VAR MinSample =
    LOOKUPVALUE ( ConfigScore[MinSample], ConfigScore[Component], ComponentName )
VAR Sample = [Agent Resolved (Window)]
VAR V = [Agent Reopen Rate % (Window)] * 100
RETURN
    IF (
        OR ( ISBLANK ( Sample ), Sample < MinSample ),
        BLANK (),
        100
            * MIN (
                1,
                MAX ( 0, DIVIDE ( CeilingVal - V, CeilingVal - TargetVal ) )
            )
    )
```

### Score Aged Backlog Share

0–100 lower-is-better aged-backlog-share score.

- Display folder: `Score`
- Format: `0`

```dax
VAR ComponentName = "Aged backlog share"
VAR CeilingVal =
    LOOKUPVALUE ( ConfigScore[FloorOrCeiling], ConfigScore[Component], ComponentName )
VAR TargetVal =
    LOOKUPVALUE ( ConfigScore[Target], ConfigScore[Component], ComponentName )
VAR MinSample =
    LOOKUPVALUE ( ConfigScore[MinSample], ConfigScore[Component], ComponentName )
VAR Sample = [Agent Open Backlog]
VAR V = [Agent Aged Backlog Share %] * 100
RETURN
    IF (
        OR ( ISBLANK ( Sample ), Sample < MinSample ),
        BLANK (),
        100
            * MIN (
                1,
                MAX ( 0, DIVIDE ( CeilingVal - V, CeilingVal - TargetVal ) )
            )
    )
```

### Score Reassignment Rate

0–100 lower-is-better reassignment-rate score.

- Display folder: `Score`
- Format: `0`

```dax
VAR ComponentName = "Reassignment rate"
VAR CeilingVal =
    LOOKUPVALUE ( ConfigScore[FloorOrCeiling], ConfigScore[Component], ComponentName )
VAR TargetVal =
    LOOKUPVALUE ( ConfigScore[Target], ConfigScore[Component], ComponentName )
VAR MinSample =
    LOOKUPVALUE ( ConfigScore[MinSample], ConfigScore[Component], ComponentName )
VAR Sample = [Agent Resolved (Window)]
VAR V = [Agent Reassignment Rate % (Window)] * 100
RETURN
    IF (
        OR ( ISBLANK ( Sample ), Sample < MinSample ),
        BLANK (),
        100
            * MIN (
                1,
                MAX ( 0, DIVIDE ( CeilingVal - V, CeilingVal - TargetVal ) )
            )
    )
```

### Score Productivity

0–100 score of resolved-per-active-day vs team 75th percentile.

- Display folder: `Score`
- Format: `0`

```dax
VAR ComponentName = "Productivity"
VAR MinSample =
    LOOKUPVALUE ( ConfigScore[MinSample], ConfigScore[Component], ComponentName )
VAR SampleResolved = [Agent Resolved (Window)]
VAR SampleDays = [Active Business Days]
VAR AgentProd = [Resolved per Active Day]
VAR EligibleAgents =
    FILTER (
        ALLSELECTED ( DimAgent ),
        AND (
            CALCULATE ( [Agent Resolved (Window)] ) >= MinSample,
            CALCULATE ( [Active Business Days] ) >= MinSample
        )
    )
VAR TeamP75 =
    CALCULATE (
        PERCENTILEX.INC (
            EligibleAgents,
            CALCULATE ( [Resolved per Active Day] ),
            0.75
        )
    )
RETURN
    IF (
        OR (
            OR ( ISBLANK ( SampleResolved ), SampleResolved < MinSample ),
            OR ( ISBLANK ( SampleDays ), SampleDays < MinSample )
        ),
        BLANK (),
        IF (
            OR ( OR ( ISBLANK ( AgentProd ), ISBLANK ( TeamP75 ) ), TeamP75 <= 0 ),
            BLANK (),
            100 * MIN ( 1, DIVIDE ( AgentProd, TeamP75 ) )
        )
    )
```

### Composite Score

Weighted average of eligible component scores over the sum of those weights.

- Display folder: `Score`
- Format: `0`

```dax
VAR WRes =
    IF (
        ISBLANK ( [Score Resolution Compliance] ),
        BLANK (),
        LOOKUPVALUE (
            ConfigScore[Weight],
            ConfigScore[Component],
            "Resolution target compliance"
        )
    )
VAR WFcr =
    IF (
        ISBLANK ( [Score FCR] ),
        BLANK (),
        LOOKUPVALUE (
            ConfigScore[Weight],
            ConfigScore[Component],
            "First Contact Resolution"
        )
    )
VAR WProd =
    IF (
        ISBLANK ( [Score Productivity] ),
        BLANK (),
        LOOKUPVALUE ( ConfigScore[Weight], ConfigScore[Component], "Productivity" )
    )
VAR WResp =
    IF (
        ISBLANK ( [Score Response Compliance] ),
        BLANK (),
        LOOKUPVALUE (
            ConfigScore[Weight],
            ConfigScore[Component],
            "First response target compliance"
        )
    )
VAR WMed =
    IF (
        ISBLANK ( [Score Median Resolve Vs Target] ),
        BLANK (),
        LOOKUPVALUE (
            ConfigScore[Weight],
            ConfigScore[Component],
            "Median time to resolve vs target"
        )
    )
VAR WReopen =
    IF (
        ISBLANK ( [Score Reopen Rate] ),
        BLANK (),
        LOOKUPVALUE ( ConfigScore[Weight], ConfigScore[Component], "Reopen rate" )
    )
VAR WAged =
    IF (
        ISBLANK ( [Score Aged Backlog Share] ),
        BLANK (),
        LOOKUPVALUE (
            ConfigScore[Weight],
            ConfigScore[Component],
            "Aged backlog share"
        )
    )
VAR WReassign =
    IF (
        ISBLANK ( [Score Reassignment Rate] ),
        BLANK (),
        LOOKUPVALUE (
            ConfigScore[Weight],
            ConfigScore[Component],
            "Reassignment rate"
        )
    )
VAR Num =
    COALESCE ( WRes, 0 ) * COALESCE ( [Score Resolution Compliance], 0 )
        + COALESCE ( WFcr, 0 ) * COALESCE ( [Score FCR], 0 )
        + COALESCE ( WProd, 0 ) * COALESCE ( [Score Productivity], 0 )
        + COALESCE ( WResp, 0 ) * COALESCE ( [Score Response Compliance], 0 )
        + COALESCE ( WMed, 0 ) * COALESCE ( [Score Median Resolve Vs Target], 0 )
        + COALESCE ( WReopen, 0 ) * COALESCE ( [Score Reopen Rate], 0 )
        + COALESCE ( WAged, 0 ) * COALESCE ( [Score Aged Backlog Share], 0 )
        + COALESCE ( WReassign, 0 ) * COALESCE ( [Score Reassignment Rate], 0 )
VAR Den =
    COALESCE ( WRes, 0 )
        + COALESCE ( WFcr, 0 )
        + COALESCE ( WProd, 0 )
        + COALESCE ( WResp, 0 )
        + COALESCE ( WMed, 0 )
        + COALESCE ( WReopen, 0 )
        + COALESCE ( WAged, 0 )
        + COALESCE ( WReassign, 0 )
RETURN
    DIVIDE ( Num, Den )
```

### Is Ranked

1 when the agent has ≥10 resolved and ≥20 active business days in the window.

- Display folder: `Score`
- Format: `0`

```dax
VAR Resolved = [Agent Resolved (Window)]
VAR Days = [Active Business Days]
RETURN
    IF ( AND ( Resolved >= 10, Days >= 20 ), 1, 0 )
```

### Rank Status

“Ranked” or “Not ranked” label for the leaderboard.

- Display folder: `Score`
- Format: `(default)`

```dax
IF ( [Is Ranked] = 1, "Ranked", "Not ranked" )
```

### Agent Rank

Dense RANKX of Composite Score among ranked agents in the selection.

- Display folder: `Score`
- Format: `0`

```dax
IF (
    [Is Ranked] <> 1,
    BLANK (),
    RANKX (
        FILTER ( ALLSELECTED ( DimAgent ), CALCULATE ( [Is Ranked] ) = 1 ),
        CALCULATE ( [Composite Score] ),
        ,
        DESC,
        DENSE
    )
)
```

