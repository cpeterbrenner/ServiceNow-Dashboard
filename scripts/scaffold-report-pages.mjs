#!/usr/bin/env node
/**
 * Migrates ServiceDesk.Report to PBIR and scaffolds the BRIEF report pages
 * plus the Dictionary page, with shared chrome + primary visuals.
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '..');
const reportDir = path.join(repoRoot, 'powerbi', 'ServiceDesk', 'ServiceDesk.Report');
const scaffoldSrc = path.join(process.env.TEMP || '/tmp', 'SnPbipScaffold', 'ServiceDesk.Report');

const SCHEMA = {
  visual:
    'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/visualContainer/2.9.0/schema.json',
  page: 'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/page/2.1.0/schema.json',
  pages:
    'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/pagesMetadata/1.1.0/schema.json',
};

const MEASURES = '_Measures';
const TITLE_FONT_COLOR = {
  solid: { color: { expr: { Literal: { Value: "'#0B1D47'" } } } },
};

function literal(value) {
  return { expr: { Literal: { Value: value } } };
}

function solidColor(hex) {
  return { solid: { color: literal(`'${hex}'`) } };
}

// White card, thin light border, rounded corners, and a light gray shadow.
// Titles stay Deep Blue and sit inside the card at the top left.
function cardChrome() {
  return {
    background: [
      {
        properties: {
          show: literal('true'),
          color: solidColor('#FFFFFF'),
          transparency: literal('0D'),
        },
      },
    ],
    border: [
      {
        properties: {
          show: literal('true'),
          color: solidColor('#E8E8E8'),
          width: literal('1D'),
          radius: literal('8D'),
        },
      },
    ],
    dropShadow: [
      {
        properties: {
          show: literal('true'),
          color: solidColor('#A6A6A6'),
          transparency: literal('65D'),
          position: literal("'Outer'"),
          preset: literal("'BottomRight'"),
        },
      },
    ],
  };
}

function withCardChrome(visualContainerObjects, { alignTitle = false } = {}) {
  const next = { ...visualContainerObjects, ...cardChrome() };
  if (alignTitle && next.title?.[0]?.properties) {
    next.title = [
      {
        ...next.title[0],
        properties: {
          ...next.title[0].properties,
          alignment: literal("'left'"),
          fontColor: TITLE_FONT_COLOR,
        },
      },
    ];
  }
  return next;
}

function hex(n) {
  return crypto.randomBytes(n).toString('hex');
}

function pageId() {
  return hex(10);
}

function visualId() {
  return hex(10);
}

function writeJson(filePath, obj) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, `${JSON.stringify(obj, null, 2)}\n`, 'utf8');
}

function measureProj(nameOrSpec) {
  const name = typeof nameOrSpec === 'string' ? nameOrSpec : nameOrSpec.measure;
  const display =
    typeof nameOrSpec === 'string' ? nameOrSpec : (nameOrSpec.display ?? nameOrSpec.measure);
  const proj = {
    field: {
      Measure: {
        Expression: { SourceRef: { Entity: MEASURES } },
        Property: name,
      },
    },
    queryRef: `${MEASURES}.${name}`,
    nativeQueryRef: display,
  };
  // Card/visual captions use displayName; nativeQueryRef alone does not relabel in Desktop.
  if (display !== name) {
    proj.displayName = display;
  }
  return proj;
}

function columnProj(entity, property, display) {
  const label = display ?? property;
  const proj = {
    field: {
      Column: {
        Expression: { SourceRef: { Entity: entity } },
        Property: property,
      },
    },
    queryRef: `${entity}.${property}`,
    nativeQueryRef: label,
  };
  if (label !== property) {
    proj.displayName = label;
  }
  return proj;
}

function cardVisual(name, measureNames, position) {
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'cardVisual',
      query: {
        queryState: {
          Data: {
            projections: measureNames.map(measureProj),
          },
        },
      },
      objects: {
        value: [
          {
            properties: {
              fontSize: { expr: { Literal: { Value: '20D' } } },
            },
            selector: { id: 'default' },
          },
        ],
        label: [
          {
            properties: {
              fontSize: { expr: { Literal: { Value: '9D' } } },
            },
            selector: { id: 'default' },
          },
        ],
      },
      visualContainerObjects: withCardChrome({
        title: [
          {
            properties: {
              show: { expr: { Literal: { Value: 'false' } } },
              fontColor: { solid: { color: { expr: { Literal: { Value: "'#0B1D47'" } } } } },
            },
          },
        ],
        padding: [
          {
            properties: {
              top: { expr: { Literal: { Value: '4D' } } },
              bottom: { expr: { Literal: { Value: '4D' } } },
              left: { expr: { Literal: { Value: '4D' } } },
              right: { expr: { Literal: { Value: '4D' } } },
            },
          },
        ],
      }),
    },
  };
}

function dropdownSlicer(name, entity, property, header, position) {
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'slicer',
      query: {
        queryState: {
          Values: { projections: [columnProj(entity, property)] },
        },
      },
      objects: {
        data: [
          {
            properties: {
              mode: { expr: { Literal: { Value: "'Dropdown'" } } },
            },
          },
        ],
        header: [
          {
            properties: {
              show: { expr: { Literal: { Value: 'true' } } },
              text: { expr: { Literal: { Value: `'${header}'` } } },
            },
          },
        ],
      },
      visualContainerObjects: withCardChrome({
        padding: [
          {
            properties: {
              top: { expr: { Literal: { Value: '8D' } } },
              bottom: { expr: { Literal: { Value: '8D' } } },
              left: { expr: { Literal: { Value: '8D' } } },
              right: { expr: { Literal: { Value: '8D' } } },
            },
          },
        ],
        title: [
          {
            properties: {
              fontColor: TITLE_FONT_COLOR,
            },
          },
        ],
      }),
    },
  };
}

// Period slicers only offer DimDate rows on or before the Data As Of date.
function periodSlicerLatestDataFilter(name) {
  return {
    name,
    field: {
      Column: {
        Expression: { SourceRef: { Entity: 'DimDate' } },
        Property: 'IsOnOrBeforeLatestDataDate',
      },
    },
    type: 'Categorical',
    filter: {
      Version: 2,
      From: [{ Name: 'd', Entity: 'DimDate', Type: 0 }],
      Where: [
        {
          Condition: {
            In: {
              Expressions: [
                {
                  Column: {
                    Expression: { SourceRef: { Source: 'd' } },
                    Property: 'IsOnOrBeforeLatestDataDate',
                  },
                },
              ],
              Values: [[{ Literal: { Value: '1L' } }]],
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

function betweenDateSlicer(name, position) {
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'slicer',
      query: {
        queryState: {
          Values: { projections: [columnProj('DimDate', 'Date')] },
        },
      },
      objects: {
        data: [
          {
            properties: {
              mode: { expr: { Literal: { Value: "'Between'" } } },
            },
          },
        ],
        header: [
          {
            properties: {
              show: { expr: { Literal: { Value: 'true' } } },
              text: { expr: { Literal: { Value: "'Period'" } } },
            },
          },
        ],
      },
      visualContainerObjects: withCardChrome({
        padding: [
          {
            properties: {
              top: { expr: { Literal: { Value: '8D' } } },
              bottom: { expr: { Literal: { Value: '8D' } } },
              left: { expr: { Literal: { Value: '8D' } } },
              right: { expr: { Literal: { Value: '8D' } } },
            },
          },
        ],
        title: [
          {
            properties: {
              fontColor: TITLE_FONT_COLOR,
            },
          },
        ],
      }),
    },
    filterConfig: {
      filters: [periodSlicerLatestDataFilter(hex(10))],
    },
  };
}

function lineChart(name, categoryEntity, categoryProp, measures, position, title, subTitle) {
  const visualContainerObjects = {
    title: [
      {
        properties: {
          show: { expr: { Literal: { Value: 'true' } } },
          text: { expr: { Literal: { Value: `'${title}'` } } },
          fontColor: TITLE_FONT_COLOR,
        },
      },
    ],
  };
  if (subTitle) {
    visualContainerObjects.subTitle = [
      {
        properties: {
          text: { expr: { Literal: { Value: `'${subTitle}'` } } },
        },
      },
    ];
  }
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'lineChart',
      query: {
        queryState: {
          Category: {
            projections: [columnProj(categoryEntity, categoryProp)],
          },
          Y: { projections: measures.map(measureProj) },
        },
      },
      drillFilterOtherVisuals: true,
      visualContainerObjects: withCardChrome(visualContainerObjects, { alignTitle: true }),
    },
  };
}

function clusteredColumn(name, categoryEntity, categoryProp, measures, position, title, categoryDisplay) {
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'clusteredColumnChart',
      query: {
        queryState: {
          Category: {
            projections: [columnProj(categoryEntity, categoryProp, categoryDisplay)],
          },
          Y: { projections: measures.map(measureProj) },
        },
      },
      drillFilterOtherVisuals: true,
      visualContainerObjects: withCardChrome({
        title: [
          {
            properties: {
              show: { expr: { Literal: { Value: 'true' } } },
              text: { expr: { Literal: { Value: `'${title}'` } } },
              fontColor: TITLE_FONT_COLOR,
            },
          },
        ],
      }, { alignTitle: true }),
    },
  };
}

function stackedArea(name, categoryEntity, categoryProp, seriesEntity, seriesProp, measure, position, title) {
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'stackedAreaChart',
      query: {
        queryState: {
          Category: {
            projections: [columnProj(categoryEntity, categoryProp)],
          },
          Series: {
            projections: [columnProj(seriesEntity, seriesProp)],
          },
          Y: { projections: [measureProj(measure)] },
        },
      },
      drillFilterOtherVisuals: true,
      visualContainerObjects: withCardChrome({
        title: [
          {
            properties: {
              show: { expr: { Literal: { Value: 'true' } } },
              text: { expr: { Literal: { Value: `'${title}'` } } },
              fontColor: TITLE_FONT_COLOR,
            },
          },
        ],
      }, { alignTitle: true }),
    },
  };
}

function barChart(name, categoryEntity, categoryProp, measure, position, title) {
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'barChart',
      query: {
        queryState: {
          Category: {
            projections: [columnProj(categoryEntity, categoryProp)],
          },
          Y: { projections: [measureProj(measure)] },
        },
        sortDefinition: {
          sort: [
            {
              field: measureProj(measure).field,
              direction: 'Descending',
            },
          ],
          isDefaultSort: true,
        },
      },
      drillFilterOtherVisuals: true,
      visualContainerObjects: withCardChrome({
        title: [
          {
            properties: {
              show: { expr: { Literal: { Value: 'true' } } },
              text: { expr: { Literal: { Value: `'${title}'` } } },
              fontColor: TITLE_FONT_COLOR,
            },
          },
        ],
      }, { alignTitle: true }),
    },
  };
}

function scatterChart(name, position, title) {
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'scatterChart',
      query: {
        queryState: {
          Category: {
            projections: [columnProj('DimAgent', 'AgentName')],
          },
          X: { projections: [measureProj('Agent Median Resolve Min')] },
          Y: { projections: [measureProj('Agent Reopen Rate %')] },
          Size: { projections: [measureProj('Agent Resolved (Window)')] },
        },
      },
      visualContainerObjects: withCardChrome({
        title: [
          {
            properties: {
              show: { expr: { Literal: { Value: 'true' } } },
              text: { expr: { Literal: { Value: `'${title}'` } } },
              fontColor: TITLE_FONT_COLOR,
            },
          },
        ],
      }, { alignTitle: true }),
    },
  };
}

function ticketLinkObjects(entity, numberQueryRef) {
  return {
    values: [
      {
        properties: {
          webURL: {
            expr: {
              Aggregation: {
                Expression: {
                  Column: {
                    Expression: { SourceRef: { Entity: entity } },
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
          metadata: numberQueryRef,
        },
      },
    ],
  };
}

function withTicketLinks(projections) {
  const numberProj = projections.find((proj) => proj.field?.Column?.Property === 'TicketNumber');
  if (!numberProj) {
    return { projections, links: null };
  }
  const entity = numberProj.field.Column.Expression.SourceRef.Entity;
  return {
    projections,
    links: ticketLinkObjects(entity, numberProj.queryRef),
  };
}

function openTicketRowColor(property, measure, metadata) {
  return {
    properties: {
      [property]: {
        solid: {
          color: {
            expr: {
              Measure: {
                Expression: { SourceRef: { Entity: MEASURES } },
                Property: measure,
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
  };
}

function withOpenTicketRowColors(visual, fontMeasure, backMeasure) {
  const projections = visual.visual.query.queryState.Values.projections;
  for (const measure of [fontMeasure, backMeasure]) {
    const queryRef = `${MEASURES}.${measure}`;
    if (!projections.some((projection) => projection.queryRef === queryRef)) {
      projections.push(measureProj(measure));
    }
  }
  if (!visual.visual.objects.values) visual.visual.objects.values = [];
  for (const projection of projections) {
    visual.visual.objects.values.push(openTicketRowColor('fontColor', fontMeasure, projection.queryRef));
    visual.visual.objects.values.push(openTicketRowColor('backColor', backMeasure, projection.queryRef));
  }
  if (!visual.visual.objects.columnWidth) visual.visual.objects.columnWidth = [];
  for (const measure of [fontMeasure, backMeasure]) {
    visual.visual.objects.columnWidth.push({
      properties: { value: { expr: { Literal: { Value: '0D' } } } },
      selector: { metadata: `${MEASURES}.${measure}` },
    });
  }
  return visual;
}

function tableEx(name, projections, position, title) {
  const linked = withTicketLinks(projections);
  const objects = {
    columnHeaders: [
      {
        properties: {
          columnAdjustment: { expr: { Literal: { Value: "'growToFit'" } } },
          autoSizeColumnWidth: { expr: { Literal: { Value: 'true' } } },
        },
      },
    ],
  };
  if (linked.links) {
    objects.values = linked.links.values;
  }
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'tableEx',
      query: {
        queryState: {
          Values: { projections: linked.projections },
        },
      },
      objects,
      visualContainerObjects: withCardChrome({
        title: [
          {
            properties: {
              show: { expr: { Literal: { Value: 'true' } } },
              text: { expr: { Literal: { Value: `'${title}'` } } },
              fontColor: TITLE_FONT_COLOR,
            },
          },
        ],
      }, { alignTitle: true }),
    },
  };
}

// Specific-column alignment applies to values by default; styleTotal carries it to the totals row.
function centerColumnTotals(visual) {
  const projections = visual.visual.query.queryState.Values.projections;
  visual.visual.objects.columnFormatting = projections.map((projection) => ({
    properties: {
      alignment: { expr: { Literal: { Value: "'Center'" } } },
      styleValues: { expr: { Literal: { Value: 'true' } } },
      styleTotal: { expr: { Literal: { Value: 'true' } } },
    },
    selector: { metadata: projection.queryRef },
  }));
  visual.visual.objects.total = [
    {
      properties: {
        totals: { expr: { Literal: { Value: 'false' } } },
      },
    },
  ];
  return visual;
}

function sortByMeasure(visual, measureName, direction = 'Ascending') {
  visual.visual.query.sortDefinition = {
    sort: [
      {
        field: measureProj(measureName).field,
        direction,
      },
    ],
    isDefaultSort: true,
  };
  return visual;
}

function sortByColumn(visual, entity, property, direction = 'Ascending') {
  visual.visual.query.sortDefinition = {
    sort: [
      {
        field: columnProj(entity, property).field,
        direction,
      },
    ],
    isDefaultSort: true,
  };
  return visual;
}

function pivotTable(name, rowProj, valueMeasure, position, title) {
  return {
    $schema: SCHEMA.visual,
    name,
    position,
    visual: {
      visualType: 'pivotTable',
      query: {
        queryState: {
          Rows: { projections: [rowProj] },
          Values: { projections: [measureProj(valueMeasure)] },
        },
      },
      objects: {
        columnHeaders: [
          {
            properties: {
              columnAdjustment: { expr: { Literal: { Value: "'growToFit'" } } },
              autoSizeColumnWidth: { expr: { Literal: { Value: 'true' } } },
            },
          },
        ],
      },
      visualContainerObjects: withCardChrome({
        title: [
          {
            properties: {
              show: { expr: { Literal: { Value: 'true' } } },
              text: { expr: { Literal: { Value: `'${title}'` } } },
              fontColor: TITLE_FONT_COLOR,
            },
          },
        ],
      }, { alignTitle: true }),
    },
  };
}

function pageTitle(name) {
  return {
    $schema: SCHEMA.visual,
    name,
    position: { x: 16, y: 8, z: 0, height: 28, width: 960, tabOrder: 0 },
    visual: {
      visualType: 'textbox',
      objects: {
        general: [
          {
            properties: {
              paragraphs: [
                {
                  textRuns: [
                    {
                      value: 'ServiceNow Metrics',
                      textStyle: {
                        fontFamily: 'DIN',
                        fontSize: '20px',
                        fontWeight: 'bold',
                        color: '#0B1D47',
                      },
                    },
                  ],
                },
              ],
            },
          },
        ],
      },
      visualContainerObjects: {
        background: [{ properties: { show: { expr: { Literal: { Value: 'false' } } } } }],
        title: [{ properties: { show: { expr: { Literal: { Value: 'false' } } } } }],
        visualHeader: [{ properties: { show: { expr: { Literal: { Value: 'false' } } } } }],
        border: [{ properties: { show: { expr: { Literal: { Value: 'false' } } } } }],
      },
    },
  };
}

function sharedChrome(z0 = 1000) {
  return [
    pageTitle(visualId()),
    betweenDateSlicer(visualId(), {
      x: 16,
      y: 40,
      z: z0,
      width: 280,
      height: 104,
      tabOrder: z0,
    }),
    dropdownSlicer(visualId(), 'FactTicket', 'TicketType', 'Ticket type', {
      x: 312,
      y: 40,
      z: z0 + 1000,
      width: 160,
      height: 80,
      tabOrder: z0 + 1000,
    }),
    dropdownSlicer(visualId(), 'FactTicket', 'Priority', 'Priority', {
      x: 488,
      y: 40,
      z: z0 + 2000,
      width: 120,
      height: 80,
      tabOrder: z0 + 2000,
    }),
    cardVisual(visualId(), ['Data As Of'], {
      x: 1000,
      y: 40,
      z: z0 + 3000,
      width: 264,
      height: 80,
      tabOrder: z0 + 3000,
    }),
  ];
}

function writePage(pageName, displayName, visuals, opts = {}) {
  const dir = path.join(reportDir, 'definition', 'pages', pageName);
  fs.mkdirSync(path.join(dir, 'visuals'), { recursive: true });
  const page = {
    $schema: SCHEMA.page,
    name: pageName,
    displayName,
    displayOption: 'FitToPage',
    height: 720,
    width: 1280,
  };
  if (opts.visibility) {
    page.visibility = opts.visibility;
  }
  writeJson(path.join(dir, 'page.json'), page);
  for (const v of visuals) {
    writeJson(path.join(dir, 'visuals', v.name, 'visual.json'), v);
  }
  return pageName;
}

function copyScaffoldShell() {
  if (!fs.existsSync(scaffoldSrc)) {
    throw new Error(`Scaffold source missing: ${scaffoldSrc}. Run powerbi-report-author scaffold first.`);
  }

  // Preserve existing logicalId
  const platformPath = path.join(reportDir, '.platform');
  let logicalId = '3e3064ff-2ed0-5e5a-a79f-9aa79623c943';
  if (fs.existsSync(platformPath)) {
    logicalId = JSON.parse(fs.readFileSync(platformPath, 'utf8')).config.logicalId;
  }

  // Remove legacy report.json; keep folder
  const legacyReport = path.join(reportDir, 'report.json');
  if (fs.existsSync(legacyReport)) fs.unlinkSync(legacyReport);

  // Copy definition + StaticResources from scaffold
  const defSrc = path.join(scaffoldSrc, 'definition');
  const defDst = path.join(reportDir, 'definition');
  fs.rmSync(defDst, { recursive: true, force: true });
  fs.cpSync(defSrc, defDst, { recursive: true });

  const staticSrc = path.join(scaffoldSrc, 'StaticResources');
  const staticDst = path.join(reportDir, 'StaticResources');
  fs.rmSync(staticDst, { recursive: true, force: true });
  fs.cpSync(staticSrc, staticDst, { recursive: true });

  writeJson(path.join(reportDir, 'definition.pbir'), {
    $schema:
      'https://developer.microsoft.com/json-schemas/fabric/item/report/definitionProperties/2.0.0/schema.json',
    version: '4.0',
    datasetReference: {
      byPath: { path: '../ServiceDesk.SemanticModel' },
    },
  });

  writeJson(path.join(reportDir, '.platform'), {
    $schema:
      'https://developer.microsoft.com/json-schemas/fabric/gitIntegration/platformProperties/2.0.0/schema.json',
    metadata: { type: 'Report', displayName: 'ServiceDesk' },
    config: { version: '2.0', logicalId },
  });

  // Drop scaffold default page; we recreate all seven
  const pagesRoot = path.join(reportDir, 'definition', 'pages');
  for (const entry of fs.readdirSync(pagesRoot, { withFileTypes: true })) {
    if (entry.isDirectory()) {
      fs.rmSync(path.join(pagesRoot, entry.name), { recursive: true, force: true });
    }
  }
}

function buildPages() {
  const pages = [];

  // 1. Executive summary
  {
    const id = pageId();
    const visuals = [
      ...sharedChrome(),
      cardVisual(
        visualId(),
        [
          'FCR %',
          'Resolve Target Met %',
          'Response Target Met %',
          'Open Backlog',
          { measure: 'Aged Backlog (over 10 bd)', display: 'Aged Backlog (over 10 BD)' },
          'Reopen Rate %',
        ],
        { x: 16, y: 152, z: 5000, width: 1248, height: 112, tabOrder: 5000 },
      ),
      lineChart(
        visualId(),
        'DimDate',
        'MonthStart',
        ['Resolve Target Met %', 'FCR %'],
        { x: 16, y: 280, z: 6000, width: 616, height: 400, tabOrder: 6000 },
        'Compliance & FCR trend',
      ),
      clusteredColumn(
        visualId(),
        'DimDate',
        'MonthStart',
        ['Tickets Created', 'Tickets Resolved', 'Net Flow'],
        { x: 648, y: 280, z: 7000, width: 616, height: 400, tabOrder: 7000 },
        'Volume',
        'Month',
      ),
    ];
    pages.push(writePage(id, 'Executive summary', visuals));
  }

  // 2. Operations queue
  {
    const id = pageId();
    const visuals = [
      ...sharedChrome(),
      sortByMeasure(
        pivotTable(
          visualId(),
          columnProj('FactTicket', 'Priority'),
          'Open Backlog',
          { x: 16, y: 152, z: 5000, width: 400, height: 280, tabOrder: 5000 },
          'Open by Priority',
        ),
        'Open Backlog',
        'Descending',
      ),
      sortByColumn(
        withOpenTicketRowColors(
          tableEx(
            visualId(),
            [
              columnProj('FactTicket', 'TicketNumber', 'Ticket Number'),
              columnProj('FactTicket', 'Priority'),
              columnProj('FactTicket', 'AssignedToName', 'Assigned To'),
              columnProj('FactTicket', 'ResolveVsTargetPct', 'Resolve vs Target Pct'),
              columnProj('FactTicket', 'OpenedDate', 'Opened Date'),
              columnProj('FactTicket', 'State'),
            ],
            { x: 432, y: 152, z: 6000, width: 832, height: 280, tabOrder: 6000 },
            'At Risk / Open Tickets',
          ),
          'Open Ticket Row Font Color',
          'Open Ticket Row Back Color',
        ),
        'FactTicket',
        'ResolveVsTargetPct',
        'Ascending',
      ),
      withOpenTicketRowColors(
        tableEx(
          visualId(),
          [
            columnProj('FactTicket', 'TicketNumber', 'Ticket Number'),
            columnProj('FactTicket', 'AssignedToName', 'Assigned To'),
            columnProj('FactTicket', 'Priority'),
            columnProj('FactTicket', 'State'),
            columnProj('FactTicket', 'OpenedDate', 'Opened Date'),
            columnProj('FactTicket', 'BusinessDaysSinceUpdate', 'BD Since Update'),
            columnProj('FactTicket', 'ShortDescription', 'Short Description'),
          ],
          { x: 16, y: 448, z: 7000, width: 1248, height: 264, tabOrder: 7000 },
          'Aged On Hold',
        ),
        'Open Ticket Row Font Color',
        'Open Ticket Row Back Color',
      ),
    ];
    pages.push(writePage(id, 'Operations queue', visuals));
  }

  // 3. VIP Tickets
  {
    const id = pageId();
    const visuals = [
      ...sharedChrome(),
      sortByColumn(
        tableEx(
          visualId(),
          [
            columnProj('FactTicket', 'TicketNumber', 'Ticket Number'),
            columnProj('FactTicket', 'TicketType', 'Ticket Type'),
            columnProj('FactTicket', 'Priority'),
            columnProj('FactTicket', 'State'),
            columnProj('FactTicket', 'CallerName', 'VIP'),
            columnProj('FactTicket', 'AssignedToName', 'Assigned To'),
            columnProj('FactTicket', 'OpenedDate', 'Opened Date'),
            columnProj('FactTicket', 'BusinessDaysSinceUpdate', 'Business Days Since Update'),
          ],
          { x: 16, y: 152, z: 5000, width: 1248, height: 560, tabOrder: 5000 },
          'Open VIP tickets',
        ),
        'FactTicket',
        'OpenedDate',
        'Ascending',
      ),
    ];
    pages.push(writePage(id, 'VIP Tickets', visuals));
  }

  // 4. Agent leaderboard
  {
    const id = pageId();
    const visuals = [
      ...sharedChrome(),
      dropdownSlicer(visualId(), 'ScoreWindow', 'Days', 'Score window', {
        x: 624,
        y: 40,
        z: 4500,
        width: 140,
        height: 80,
        tabOrder: 4500,
      }),
      centerColumnTotals(
        sortByMeasure(
          tableEx(
            visualId(),
            [
              columnProj('DimAgent', 'AgentName'),
              measureProj('Agent Rank'),
              measureProj('Composite Score'),
              measureProj('Score Resolution Compliance'),
              measureProj('Score FCR'),
              measureProj('Score Productivity'),
              measureProj('Score Response Compliance'),
              measureProj('Score Median Resolve Vs Target'),
              measureProj('Score Reopen Rate'),
              measureProj('Score Aged Backlog Share'),
              measureProj('Score Reassignment Rate'),
              measureProj('Agent Resolved (Window)'),
              measureProj('Rank Status'),
            ],
            { x: 16, y: 152, z: 5000, width: 800, height: 560, tabOrder: 5000 },
            'Leaderboard',
          ),
          'Agent Rank',
        ),
      ),
      scatterChart(visualId(), { x: 832, y: 152, z: 6000, width: 432, height: 560, tabOrder: 6000 }, 'Resolve vs reopen'),
    ];
    pages.push(writePage(id, 'Agent leaderboard', visuals));
  }

  // 5. Agent detail
  {
    const id = pageId();
    const visuals = [
      ...sharedChrome(),
      dropdownSlicer(visualId(), 'DimAgent', 'AgentName', 'Agent', {
        x: 624,
        y: 40,
        z: 4500,
        width: 200,
        height: 80,
        tabOrder: 4500,
      }),
      cardVisual(
        visualId(),
        [
          'Agent FCR %',
          'Agent Resolve Target Met %',
          'Agent Response Target Met %',
          'Agent Open Backlog',
          'Agent Reopen Rate %',
          'Composite Score',
        ],
        { x: 16, y: 152, z: 5000, width: 1248, height: 112, tabOrder: 5000 },
      ),
      lineChart(
        visualId(),
        'DimDate',
        'WeekStart',
        ['Composite Score'],
        { x: 16, y: 280, z: 6000, width: 616, height: 280, tabOrder: 6000 },
        'Composite Trend',
        'Composite Score by Week',
      ),
      barChart(
        visualId(),
        'FactTicket',
        'Category',
        'Agent Resolved',
        { x: 648, y: 280, z: 7000, width: 616, height: 280, tabOrder: 7000 },
        'Category mix',
      ),
      sortByColumn(
        tableEx(
          visualId(),
          [
            columnProj('FactTicket', 'TicketNumber', 'Ticket Number'),
            columnProj('FactTicket', 'Priority'),
            columnProj('FactTicket', 'State'),
            columnProj('FactTicket', 'AssignedToName', 'Assigned To'),
            columnProj('FactTicket', 'ResolveVsTargetPct', 'Resolve Vs Target Pct'),
            columnProj('FactTicket', 'OpenedDate'),
          ],
          { x: 16, y: 576, z: 8000, width: 1248, height: 136, tabOrder: 8000 },
          'Open queue',
        ),
        'FactTicket',
        'ResolveVsTargetPct',
        'Ascending',
      ),
    ];
    pages.push(writePage(id, 'Agent detail', visuals));
  }

  // 6. Trends and demand
  {
    const id = pageId();
    const visuals = [
      ...sharedChrome(),
      stackedArea(
        visualId(),
        'DimDate',
        'WeekStart',
        'FactTicket',
        'ContactType',
        'Tickets Created',
        { x: 16, y: 152, z: 5000, width: 616, height: 280, tabOrder: 5000 },
        'Channel volume',
      ),
      barChart(
        visualId(),
        'FactTicket',
        'Category',
        'Tickets Created',
        { x: 648, y: 152, z: 6000, width: 616, height: 280, tabOrder: 6000 },
        'Top categories',
      ),
      lineChart(
        visualId(),
        'DimDate',
        'MonthStart',
        ['Shift-left %'],
        { x: 16, y: 448, z: 7000, width: 616, height: 264, tabOrder: 7000 },
        'Shift-left %',
      ),
      tableEx(
        visualId(),
        [
          columnProj('FactTicket', 'CallerName', 'Caller Name'),
          columnProj('FactTicket', 'TicketNumber', 'Ticket Number'),
          columnProj('FactTicket', 'OpenedDate', 'Opened Date'),
          columnProj('FactTicket', 'Category'),
        ],
        { x: 648, y: 448, z: 8000, width: 616, height: 264, tabOrder: 8000 },
        'Callers',
      ),
    ];
    pages.push(writePage(id, 'Trends and demand', visuals));
  }

  // 8. Dictionary
  {
    const id = pageId();
    const visuals = [
      ...sharedChrome(),
      sortByColumn(
        tableEx(
          visualId(),
          [
            columnProj('DimMeasureDictionary', 'Measure'),
            columnProj('DimMeasureDictionary', 'Definition'),
          ],
          { x: 16, y: 152, z: 5000, width: 1248, height: 560, tabOrder: 5000 },
          'Measure definitions',
        ),
        'DimMeasureDictionary',
        'SortOrder',
        'Ascending',
      ),
    ];
    pages.push(writePage(id, 'Dictionary', visuals));
  }

  // 7. Data health (hidden from consumers via page visibility when publishing)
  {
    const id = pageId();
    const visuals = [
      ...sharedChrome(),
      cardVisual(
        visualId(),
        ['Missing First Response Source', 'No Company Count', 'Recon Fail Count'],
        { x: 16, y: 152, z: 5000, width: 1248, height: 96, tabOrder: 5000 },
      ),
      tableEx(
        visualId(),
        [
          columnProj('RunLog', 'StartedAtUtc'),
          columnProj('RunLog', 'EndedAtUtc'),
          columnProj('RunLog', 'Mode'),
          columnProj('RunLog', 'RowsByTable'),
          columnProj('RunLog', 'Status'),
          columnProj('RunLog', 'WatermarkUtc'),
        ],
        { x: 16, y: 264, z: 6000, width: 616, height: 448, tabOrder: 6000 },
        'Run history',
      ),
      tableEx(
        visualId(),
        [
          columnProj('Reconciliation', 'Status'),
          columnProj('Reconciliation', 'CheckType'),
          columnProj('Reconciliation', 'CheckName'),
          columnProj('Reconciliation', 'MonthKey'),
          columnProj('Reconciliation', 'SourceTable'),
          columnProj('Reconciliation', 'ApiCount'),
          columnProj('Reconciliation', 'FactCount'),
          columnProj('Reconciliation', 'DiffPct'),
          columnProj('Reconciliation', 'Message'),
        ],
        { x: 648, y: 264, z: 7000, width: 616, height: 448, tabOrder: 7000 },
        'Reconciliation',
      ),
    ];
    pages.push(
      writePage(id, 'Data health', visuals, {
        visibility: 'HiddenInViewMode',
      }),
    );
  }

  writeJson(path.join(reportDir, 'definition', 'pages', 'pages.json'), {
    $schema: SCHEMA.pages,
    pageOrder: pages,
    activePageName: pages[0],
  });

  return pages;
}

copyScaffoldShell();
const pageIds = buildPages();
await import('./add-backlog-drilldown.mjs');
console.log(
  JSON.stringify(
    {
      reportDir,
      pages: pageIds.length,
      pageIds,
    },
    null,
    2,
  ),
);
