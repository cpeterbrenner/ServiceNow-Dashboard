import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const pagesRoot = path.join(repoRoot, 'powerbi', 'ServiceDesk', 'ServiceDesk.Report', 'definition', 'pages');
const openPage = 'b10c0e00000000000001';
const agedPage = 'b10c0e00000000000002';

function readJson(filePath) {
  return JSON.parse(fs.readFileSync(filePath, 'utf8'));
}

function writeJson(filePath, value) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, `${JSON.stringify(value, null, 2)}\n`, 'utf8');
}

function findPage(displayName) {
  for (const entry of fs.readdirSync(pagesRoot, { withFileTypes: true })) {
    if (!entry.isDirectory()) continue;
    const pagePath = path.join(pagesRoot, entry.name, 'page.json');
    if (!fs.existsSync(pagePath)) continue;
    const page = readJson(pagePath);
    if (page.displayName === displayName) return page.name;
  }
  throw new Error(`Page not found: ${displayName}`);
}

function findVisual(page, predicate) {
  const visualsRoot = path.join(pagesRoot, page, 'visuals');
  for (const entry of fs.readdirSync(visualsRoot, { withFileTypes: true })) {
    if (!entry.isDirectory()) continue;
    const visual = readJson(path.join(visualsRoot, entry.name, 'visual.json'));
    if (predicate(visual)) return visual;
  }
  throw new Error(`Visual not found on page ${page}`);
}

function visualPath(page, name) {
  return path.join(pagesRoot, page, 'visuals', name, 'visual.json');
}

function addSync(page, visualName, groupName) {
  const filePath = visualPath(page, visualName);
  const visual = readJson(filePath);
  visual.visual.syncGroup = {
    groupName,
    fieldChanges: true,
    filterChanges: true,
  };
  writeJson(filePath, visual);
}

function cloneVisual(source, targetPage, targetName, mutate) {
  const visual = structuredClone(source);
  visual.name = targetName;
  mutate?.(visual);
  writeJson(visualPath(targetPage, targetName), visual);
}

function literal(value) {
  return { expr: { Literal: { Value: value } } };
}

function actionButton(name, position, link, label) {
  const labeled = Boolean(label);
  return {
    $schema: 'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/visualContainer/2.9.0/schema.json',
    name,
    position,
    visual: {
      visualType: 'actionButton',
      objects: {
        icon: [
          { properties: { show: literal('false') } },
          {
            properties: { shapeType: literal("'blank'") },
            selector: { id: 'default' },
          },
        ],
        text: [
          { properties: { show: literal(labeled ? 'true' : 'false') } },
          ...(labeled
            ? [{
                properties: {
                  text: literal(`'${label}'`),
                  fontColor: { solid: { color: literal("'#0B1D47'") } },
                  fontSize: literal('10D'),
                },
                selector: { id: 'default' },
              }]
            : []),
        ],
        fill: [
          { properties: { show: literal('true') } },
          {
            properties: {
              fillColor: { solid: { color: literal("'#FFFFFF'") } },
              transparency: literal(labeled ? '0D' : '100D'),
            },
            selector: { id: 'default' },
          },
          {
            properties: {
              fillColor: { solid: { color: literal("'#FFFFFF'") } },
              transparency: literal(labeled ? '0D' : '100D'),
            },
            selector: { id: 'hover' },
          },
        ],
        outline: [{ properties: { show: literal(labeled ? 'true' : 'false') } }],
      },
      visualContainerObjects: {
        background: [{ properties: { show: literal('false') } }],
        border: [{ properties: { show: literal('false') } }],
        visualLink: [{ properties: link }],
        title: [{ properties: { show: literal('false') } }],
      },
      drillFilterOtherVisuals: true,
    },
    howCreated: 'InsertVisualButton',
  };
}

function measureFilter(name, measure) {
  return {
    name,
    field: {
      Measure: {
        Expression: { SourceRef: { Entity: '_Measures' } },
        Property: measure,
      },
    },
    type: 'Advanced',
    filter: {
      Version: 2,
      From: [{ Name: '_Measures', Entity: '_Measures', Type: 0 }],
      Where: [
        {
          Condition: {
            Comparison: {
              ComparisonKind: 0,
              Left: {
                Measure: {
                  Expression: { SourceRef: { Source: '_Measures' } },
                  Property: measure,
                },
              },
              Right: { Literal: { Value: '1L' } },
            },
          },
        },
      ],
    },
    howCreated: 'User',
    isHiddenInViewMode: true,
    isLockedInViewMode: true,
  };
}

function columnProj(property, display) {
  const label = display ?? property;
  const proj = {
    field: {
      Column: {
        Expression: { SourceRef: { Entity: 'FactBacklogDetail' } },
        Property: property,
      },
    },
    queryRef: `FactBacklogDetail.${property}`,
    nativeQueryRef: label,
  };
  if (label !== property) proj.displayName = label;
  return proj;
}

function measureProj(measure) {
  return {
    field: {
      Measure: {
        Expression: { SourceRef: { Entity: '_Measures' } },
        Property: measure,
      },
    },
    queryRef: `_Measures.${measure}`,
    nativeQueryRef: measure,
  };
}

function ticketTable(name, measure, title) {
  return {
    $schema: 'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/visualContainer/2.9.0/schema.json',
    name,
    position: { x: 16, y: 240, z: 5000, height: 472, width: 1248, tabOrder: 5000 },
    visual: {
      visualType: 'tableEx',
      query: {
        queryState: {
          Values: {
            projections: [
              columnProj('TicketNumber', 'Ticket Number'),
              columnProj('AssignedToName', 'Assigned To'),
              columnProj('Priority'),
              columnProj('State'),
              columnProj('OpenedDate', 'Opened Date'),
              columnProj('ShortDescription', 'Short Description'),
              measureProj(measure),
              measureProj('Open Backlog Detail Row Font Color'),
              measureProj('Open Backlog Detail Row Back Color'),
            ],
          },
        },
        sortDefinition: {
          sort: [
            {
              field: {
                Column: {
                  Expression: { SourceRef: { Entity: 'FactBacklogDetail' } },
                  Property: 'OpenedDate',
                },
              },
              direction: 'Ascending',
            },
          ],
        },
      },
      objects: {
        columnHeaders: [
          {
            properties: {
              columnAdjustment: literal("'growToFit'"),
              autoSizeColumnWidth: literal('true'),
              fontColor: { solid: { color: literal("'#0B1D47'") } },
              backColor: { solid: { color: literal("'#FFFFFF'") } },
            },
          },
        ],
        values: [
          {
            properties: {
              fontColor: { solid: { color: literal("'#0B1D47'") } },
              backColor: { solid: { color: literal("'#FFFFFF'") } },
            },
          },
          {
            properties: {
              webURL: {
                expr: {
                  Aggregation: {
                    Expression: {
                      Column: {
                        Expression: { SourceRef: { Entity: 'FactBacklogDetail' } },
                        Property: 'TicketUrl',
                      },
                    },
                    Function: 3,
                  },
                },
              },
            },
            selector: {
              data: [{ dataViewWildcard: { matchingOption: 1 } }],
              metadata: 'FactBacklogDetail.TicketNumber',
            },
          },
          ...[
            'FactBacklogDetail.TicketNumber',
            'FactBacklogDetail.AssignedToName',
            'FactBacklogDetail.Priority',
            'FactBacklogDetail.State',
            'FactBacklogDetail.OpenedDate',
            'FactBacklogDetail.ShortDescription',
            `_Measures.${measure}`,
            '_Measures.Open Backlog Detail Row Font Color',
            '_Measures.Open Backlog Detail Row Back Color',
          ].flatMap((metadata) => [
            {
              properties: {
                fontColor: {
                  solid: {
                    color: {
                      expr: {
                        Measure: {
                          Expression: { SourceRef: { Entity: '_Measures' } },
                          Property: 'Open Backlog Detail Row Font Color',
                        },
                      },
                    },
                  },
                },
              },
              selector: {
                data: [{ dataViewWildcard: { matchingOption: 1 } }],
                metadata,
              },
            },
            {
              properties: {
                backColor: {
                  solid: {
                    color: {
                      expr: {
                        Measure: {
                          Expression: { SourceRef: { Entity: '_Measures' } },
                          Property: 'Open Backlog Detail Row Back Color',
                        },
                      },
                    },
                  },
                },
              },
              selector: {
                data: [{ dataViewWildcard: { matchingOption: 1 } }],
                metadata,
              },
            },
          ]),
        ],
        columnFormatting: [
          {
            properties: {
              styleHeader: literal('true'),
              alignment: literal("'Center'"),
            },
            selector: { metadata: 'FactBacklogDetail.Priority' },
          },
        ],
        columnWidth: [
          {
            properties: { value: literal('0D') },
            selector: { metadata: `_Measures.${measure}` },
          },
          {
            properties: { value: literal('0D') },
            selector: { metadata: '_Measures.Open Backlog Detail Row Font Color' },
          },
          {
            properties: { value: literal('0D') },
            selector: { metadata: '_Measures.Open Backlog Detail Row Back Color' },
          },
        ],
      },
      visualContainerObjects: {
        title: [
          {
            properties: {
              show: literal('true'),
              text: literal(`'${title}'`),
              alignment: literal("'left'"),
              fontColor: { solid: { color: literal("'#0B1D47'") } },
            },
          },
        ],
        background: [
          {
            properties: {
              show: literal('true'),
              color: { solid: { color: literal("'#FFFFFF'") } },
              transparency: literal('0D'),
            },
          },
        ],
        border: [
          {
            properties: {
              show: literal('true'),
              color: { solid: { color: literal("'#E8E8E8'") } },
              width: literal('1D'),
              radius: literal('8D'),
            },
          },
        ],
        dropShadow: [
          {
            properties: {
              show: literal('true'),
              color: { solid: { color: literal("'#A6A6A6'") } },
              transparency: literal('65D'),
              position: literal("'Outer'"),
              preset: literal("'BottomRight'"),
            },
          },
        ],
      },
      drillFilterOtherVisuals: true,
    },
    filterConfig: { filters: [measureFilter(`${name}filter00000001`, measure)] },
  };
}

function writeDrillPage(execPage, sources, pageName, displayName, ids, measure, countLabel, tableTitle) {
  const page = readJson(path.join(pagesRoot, execPage, 'page.json'));
  page.name = pageName;
  page.displayName = displayName;
  page.visibility = 'HiddenInViewMode';
  writeJson(path.join(pagesRoot, pageName, 'page.json'), page);

  cloneVisual(sources.title, pageName, ids.title);
  cloneVisual(sources.period, pageName, ids.period, (visual) => {
    visual.visual.syncGroup = { groupName: 'PeriodSync', fieldChanges: true, filterChanges: true };
  });
  cloneVisual(sources.ticketType, pageName, ids.ticketType, (visual) => {
    visual.visual.syncGroup = { groupName: 'TicketTypeSync', fieldChanges: true, filterChanges: true };
  });
  cloneVisual(sources.priority, pageName, ids.priority, (visual) => {
    visual.visual.syncGroup = { groupName: 'PrioritySync', fieldChanges: true, filterChanges: true };
  });
  cloneVisual(sources.dataAsOf, pageName, ids.dataAsOf);
  cloneVisual(sources.dataAsOf, pageName, ids.count, (visual) => {
    visual.position = { x: 16, y: 152, z: 4600, height: 80, width: 280, tabOrder: 4600 };
    const projection = visual.visual.query.queryState.Data.projections[0];
    projection.field.Measure.Property = measure === 'Open Backlog Detail Ticket' ? 'Open Backlog' : 'Aged Backlog (over 10 bd)';
    projection.queryRef = `_Measures.${projection.field.Measure.Property}`;
    projection.nativeQueryRef = countLabel;
    projection.displayName = countLabel;
  });
  writeJson(
    visualPath(pageName, ids.back),
    actionButton(
      ids.back,
      { x: 872, y: 60, z: 4500, height: 40, width: 112, tabOrder: 4500 },
      {
        show: literal('true'),
        type: literal("'Back'"),
        tooltip: literal("'Back to Executive summary'"),
      },
      'Back',
    ),
  );
  writeJson(visualPath(pageName, ids.table), ticketTable(ids.table, measure, tableTitle));
}

const execPage = findPage('Executive summary');
const period = findVisual(execPage, (visual) => visual.visual?.query?.queryState?.Values?.projections?.[0]?.queryRef === 'DimDate.Date');
const ticketType = findVisual(execPage, (visual) => visual.visual?.query?.queryState?.Values?.projections?.[0]?.queryRef === 'FactTicket.TicketType');
const priority = findVisual(execPage, (visual) => visual.visual?.query?.queryState?.Values?.projections?.[0]?.queryRef === 'FactTicket.Priority');
const dataAsOf = findVisual(execPage, (visual) => visual.visual?.query?.queryState?.Data?.projections?.[0]?.queryRef === '_Measures.Data As Of');
const title = findVisual(execPage, (visual) => visual.visual?.visualType === 'textbox' && visual.visual?.objects?.general?.[0]?.properties?.paragraphs?.[0]?.textRuns?.[0]?.value === 'ServiceNow Metrics');
const headline = findVisual(execPage, (visual) => visual.visual?.visualType === 'cardVisual' && visual.visual?.query?.queryState?.Data?.projections?.some((proj) => proj.queryRef === '_Measures.Open Backlog'));

addSync(execPage, period.name, 'PeriodSync');
addSync(execPage, ticketType.name, 'TicketTypeSync');
addSync(execPage, priority.name, 'PrioritySync');

const card = headline.position;
const cardWidth = card.width / 6;
writeJson(
  visualPath(execPage, 'c0a1b2c3d4e5f6071829'),
  actionButton(
    'c0a1b2c3d4e5f6071829',
    { x: card.x + cardWidth * 3, y: card.y, z: 9000, height: card.height, width: cardWidth, tabOrder: 9000 },
    {
      show: literal('true'),
      type: literal("'PageNavigation'"),
      navigationSection: literal(`'${openPage}'`),
      tooltip: literal("'Show the tickets in Open Backlog'"),
    },
  ),
);
writeJson(
  visualPath(execPage, 'c0a1b2c3d4e5f6071830'),
  actionButton(
    'c0a1b2c3d4e5f6071830',
    { x: card.x + cardWidth * 4, y: card.y, z: 9100, height: card.height, width: cardWidth, tabOrder: 9100 },
    {
      show: literal('true'),
      type: literal("'PageNavigation'"),
      navigationSection: literal(`'${agedPage}'`),
      tooltip: literal("'Show the tickets in Aged Backlog'"),
    },
  ),
);

const sources = { title, period, ticketType, priority, dataAsOf };
writeDrillPage(execPage, sources, openPage, 'Open backlog tickets', {
  title: 'c0a1b2c3d4e5f6071902',
  period: 'd10c0e00000000000011',
  ticketType: 'd10c0e00000000000012',
  priority: 'd10c0e00000000000013',
  dataAsOf: 'd10c0e00000000000014',
  back: 'd10c0e00000000000015',
  table: 'd10c0e00000000000016',
  count: 'd10c0e00000000000017',
}, 'Open Backlog Detail Ticket', 'Open Backlog', 'Open backlog tickets');

writeDrillPage(execPage, sources, agedPage, 'Aged backlog tickets', {
  title: 'c0a1b2c3d4e5f6071903',
  period: 'd10c0e00000000000021',
  ticketType: 'd10c0e00000000000022',
  priority: 'd10c0e00000000000023',
  dataAsOf: 'd10c0e00000000000024',
  back: 'd10c0e00000000000025',
  table: 'd10c0e00000000000026',
  count: 'd10c0e00000000000027',
}, 'Aged Backlog Detail Ticket', 'Aged Backlog', 'Aged backlog tickets');

const pagesMetaPath = path.join(pagesRoot, 'pages.json');
const pagesMeta = readJson(pagesMetaPath);
const execIndex = pagesMeta.pageOrder.indexOf(execPage);
const insertAt = execIndex >= 0 ? execIndex + 1 : pagesMeta.pageOrder.length;
for (const pageName of [agedPage, openPage]) {
  const existing = pagesMeta.pageOrder.indexOf(pageName);
  if (existing >= 0) pagesMeta.pageOrder.splice(existing, 1);
}
pagesMeta.pageOrder.splice(insertAt, 0, openPage, agedPage);
writeJson(pagesMetaPath, pagesMeta);
