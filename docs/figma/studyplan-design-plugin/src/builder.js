// Figma side: builds variables, text styles, components and screens from the
// DSL trees (dsl.js + screens*.js). Uses only the standard Plugin API.

var log = [];
var VARS = {};        // token -> Variable (Light collection)
var STYLES = {};      // style key -> TextStyle
var COMPS = {};       // signature -> ComponentNode
var COMP_NAMES = {};  // name -> count of signatures
var DS = {};          // design-system page frames

function hex(h) { return { r: parseInt(h.slice(1, 3), 16) / 255, g: parseInt(h.slice(3, 5), 16) / 255, b: parseInt(h.slice(5, 7), 16) / 255 }; }
function paint(token) {
  return figma.variables.setBoundVariableForPaint({ type: 'SOLID', color: hex(COLORS[token]) }, 'color', VARS[token]);
}
var WEIGHT = { 400: 'Regular', 500: 'Medium', 600: 'Semi Bold' };

async function getPage(name, index) {
  var page = figma.root.children.find(function (p) { return p.name === name; });
  if (!page && index === 0 && figma.root.children.length) {
    var first = figma.root.children[0];
    await first.loadAsync();
    if (first.children.length === 0) { first.name = name; page = first; }
  }
  if (!page) page = figma.createPage();
  page.name = name;
  await page.loadAsync();
  page.children.slice().forEach(function (n) { n.remove(); });
  return page;
}

async function setupTokens() {
  var cols = await figma.variables.getLocalVariableCollectionsAsync();
  cols.forEach(function (c) { if (c.name.indexOf('StudyPlan') === 0) c.remove(); });
  var scopes = function (k) {
    if (/^text|onPrimary|accent/.test(k)) return ['TEXT_FILL', 'SHAPE_FILL', 'FRAME_FILL', 'STROKE_COLOR'];
    if (k === 'border') return ['STROKE_COLOR', 'SHAPE_FILL', 'FRAME_FILL'];
    return ['FRAME_FILL', 'SHAPE_FILL', 'STROKE_COLOR', 'TEXT_FILL'];
  };
  [['StudyPlan / Light', COLORS, 'Light'], ['StudyPlan / Dark', COLORS_DARK, 'Dark']].forEach(function (spec) {
    var c = figma.variables.createVariableCollection(spec[0]);
    c.renameMode(c.modes[0].modeId, spec[2]);
    Object.keys(spec[1]).forEach(function (k) {
      var v = figma.variables.createVariable(k, c, 'COLOR');
      v.setValueForMode(c.modes[0].modeId, hex(spec[1][k]));
      v.scopes = scopes(k);
      if (spec[2] === 'Light') VARS[k] = v;
    });
  });
  var existing = await figma.getLocalTextStylesAsync();
  Object.keys(TEXT_STYLES).forEach(function (key) {
    var d = TEXT_STYLES[key];
    var s = existing.find(function (e) { return e.name === d[0]; }) || figma.createTextStyle();
    s.name = d[0];
    s.fontName = { family: 'Inter', style: WEIGHT[d[2]] };
    s.fontSize = d[1];
    s.letterSpacing = { unit: 'PIXELS', value: d[3] };
    s.lineHeight = { unit: 'PERCENT', value: Math.round(d[4] * 100) };
    STYLES[key] = s;
  });
}

function pad(p) {
  if (p == null) return [0, 0, 0, 0];
  if (typeof p === 'number') return [p, p, p, p];
  if (p.length === 2) return [p[0], p[1], p[0], p[1]];
  return p;
}
var ALIGN = { start: 'MIN', center: 'CENTER', end: 'MAX', between: 'SPACE_BETWEEN' };

/** Sizing after the node is in its parent. */
function size(node, n, inLayout) {
  var w = n.w, h = n.h;
  if (typeof w === 'number' || typeof h === 'number') {
    node.resize(typeof w === 'number' ? w : Math.max(node.width, 0.01), typeof h === 'number' ? h : Math.max(node.height, 0.01));
  }
  if (node.type === 'FRAME' || node.type === 'COMPONENT') {
    if (w == null || w === 'hug') node.layoutSizingHorizontal = 'HUG';
    if (h == null || h === 'hug') node.layoutSizingVertical = 'HUG';
  }
  if (inLayout) {
    if (w === 'fill') node.layoutSizingHorizontal = 'FILL';
    if (h === 'fill') node.layoutSizingVertical = 'FILL';
    if (n.grow) node.layoutGrow = 1;
  }
}

function strokeOf(node, n) {
  if (!n.stroke) { node.strokes = []; return; }
  node.strokes = [paint(n.stroke)];
  node.strokeAlign = 'INSIDE';
  var sw = n.sw || 1;
  var sides = n.sides || 'all';
  if (sides === 'all') node.strokeWeight = sw;
  else {
    node.strokeTopWeight = sides.indexOf('t') >= 0 ? sw : 0;
    node.strokeBottomWeight = sides.indexOf('b') >= 0 ? sw : 0;
    node.strokeLeftWeight = sides.indexOf('l') >= 0 ? sw : 0;
    node.strokeRightWeight = sides.indexOf('r') >= 0 ? sw : 0;
  }
}

function signature(n) {
  return JSON.stringify(n, function (k, v) { return k === 'v' ? undefined : v; });
}
function textsOf(n, out) {
  out = out || [];
  if (n.t === 'x') out.push(n.v);
  (n.kids || []).forEach(function (k) { textsOf(k, out); });
  return out;
}

async function build(n, parent) {
  var inLayout = parent.type !== 'PAGE' && parent.layoutMode && parent.layoutMode !== 'NONE';
  if (n.comp && parent !== DS.board) return instance(n, parent, inLayout);
  var node;
  if (n.t === 'f') {
    node = figma.createFrame();
    node.name = n.name || 'Frame';
    node.layoutMode = n.dir === 'H' ? 'HORIZONTAL' : 'VERTICAL';
    node.primaryAxisSizingMode = 'AUTO';
    node.counterAxisSizingMode = 'AUTO';
    var p = pad(n.p);
    node.paddingTop = p[0]; node.paddingRight = p[1]; node.paddingBottom = p[2]; node.paddingLeft = p[3];
    node.itemSpacing = n.gap || 0;
    node.primaryAxisAlignItems = ALIGN[n.main || 'start'];
    node.counterAxisAlignItems = ALIGN[n.cross || 'start'] === 'SPACE_BETWEEN' ? 'MIN' : ALIGN[n.cross || 'start'];
    node.fills = n.fill ? [paint(n.fill)] : [];
    strokeOf(node, n);
    node.strokesIncludedInLayout = true;
    if (n.r) node.cornerRadius = n.r;
    node.clipsContent = !!n.clip;
    if (n.wrap) { node.layoutWrap = 'WRAP'; node.counterAxisSpacing = n.rowGap || 0; }
    parent.appendChild(node);
    size(node, n, inLayout);
    if (n.minH) node.minHeight = n.minH;
    for (var i = 0; i < n.kids.length; i++) await build(n.kids[i], node);
  } else if (n.t === 'x') {
    var d = TEXT_STYLES[n.s];
    node = figma.createText();
    node.fontName = { family: 'Inter', style: WEIGHT[d[2]] };
    node.characters = n.v;
    await node.setTextStyleIdAsync(STYLES[n.s].id);
    node.fills = [paint(n.c)];
    node.name = n.v.length > 40 ? n.v.slice(0, 40) + '…' : n.v;
    if (n.ta) node.textAlignHorizontal = n.ta === 'right' ? 'RIGHT' : n.ta === 'center' ? 'CENTER' : 'LEFT';
    parent.appendChild(node);
    if (n.w === 'fill') { node.textAutoResize = 'HEIGHT'; if (inLayout) node.layoutSizingHorizontal = 'FILL'; }
    else if (typeof n.w === 'number') { node.resize(n.w, node.height); node.textAutoResize = 'HEIGHT'; }
    else node.textAutoResize = 'WIDTH_AND_HEIGHT';
    if (n.lines) { node.textTruncation = 'ENDING'; node.maxLines = n.lines; }
  } else if (n.t === 'i') {
    node = figma.createNodeFromSvg(ICONS[n.n]);
    node.name = 'icon/' + n.n.split('/').pop();
    node.fills = [];
    node.findAll(function (c) { return c.type === 'VECTOR' || c.type === 'BOOLEAN_OPERATION'; }).forEach(function (v) { if (v.fills && v.fills.length) v.fills = [paint(n.c)]; });
    parent.appendChild(node);
    node.resize(n.size, n.size);
  } else if (n.t === 'r') {
    node = n.round ? figma.createEllipse() : figma.createRectangle();
    node.name = n.name || (n.round ? 'Dot' : 'Rectangle');
    node.fills = n.fill ? [paint(n.fill)] : [];
    strokeOf(node, n);
    if (n.r) node.cornerRadius = n.r;
    parent.appendChild(node);
    node.resize(typeof n.w === 'number' ? n.w : 1, typeof n.h === 'number' ? n.h : 1);
    if (inLayout) {
      if (n.w === 'fill') node.layoutSizingHorizontal = 'FILL';
      if (n.h === 'fill') node.layoutSizingVertical = 'FILL';
      if (n.grow) node.layoutGrow = 1;
    }
  }
  return node;
}

/** Component instance for nodes tagged with `comp`; the main component is
 * built once per structure on the design-system page. */
async function instance(n, parent, inLayout) {
  var sig = signature(n);
  var comp = COMPS[sig];
  if (!comp) {
    var master = await build(n, DS.board);
    comp = figma.createComponentFromNode(master);
    var count = (COMP_NAMES[n.comp] || 0) + 1;
    COMP_NAMES[n.comp] = count;
    comp.name = count === 1 ? n.comp : n.comp + ' ' + count;
    comp.description = 'StudyPlan: ' + n.comp;
    COMPS[sig] = comp;
  }
  var inst = comp.createInstance();
  parent.appendChild(inst);
  if (inLayout) {
    if (n.w === 'fill') inst.layoutSizingHorizontal = 'FILL';
    if (n.h === 'fill') inst.layoutSizingVertical = 'FILL';
  }
  var want = textsOf(n);
  var texts = inst.findAll(function (c) { return c.type === 'TEXT'; });
  for (var i = 0; i < texts.length && i < want.length; i++) {
    if (texts[i].characters !== want[i]) texts[i].characters = want[i];
  }
  return inst;
}

function label(page, text, x, y, style) {
  var t = figma.createText();
  t.fontName = { family: 'Inter', style: 'Semi Bold' };
  t.characters = text;
  t.fontSize = style === 'h1' ? 32 : 20;
  t.fills = [{ type: 'SOLID', color: hex('#18181B') }];
  page.appendChild(t);
  t.x = x; t.y = y;
  return t;
}

async function designSystemPage(page) {
  label(page, 'StudyPlan — дизайн-система', 0, -160, 'h1');
  // Colour swatches (Light, bound to variables) and Dark values.
  label(page, 'Цвета · Light (переменные StudyPlan / Light)', 0, -80);
  var keys = Object.keys(COLORS);
  keys.forEach(function (k, i) {
    var x = (i % 8) * 150, y = Math.floor(i / 8) * 130;
    var sw = figma.createRectangle(); page.appendChild(sw);
    sw.resize(134, 72); sw.x = x; sw.y = y - 30; sw.cornerRadius = 8;
    sw.fills = [paint(k)]; sw.strokes = [paint('border')]; sw.strokeWeight = 1; sw.name = k;
    var t = figma.createText(); page.appendChild(t);
    t.fontName = { family: 'Inter', style: 'Medium' }; t.fontSize = 12; t.characters = k + '\n' + COLORS[k] + ' / ' + COLORS_DARK[k];
    t.fills = [{ type: 'SOLID', color: hex('#52525B') }]; t.x = x; t.y = y + 48;
  });
  // Type scale.
  label(page, 'Типографика · Inter', 0, 260);
  var y = 300;
  for (var key in TEXT_STYLES) {
    var d = TEXT_STYLES[key];
    var t = figma.createText(); page.appendChild(t);
    t.fontName = { family: 'Inter', style: WEIGHT[d[2]] };
    t.characters = d[0] + ' — ' + d[1] + '/' + d[2] + ', межстрочный ' + d[4];
    await t.setTextStyleIdAsync(STYLES[key].id);
    t.fills = [paint('textPrimary')];
    t.x = 0; t.y = y; y += Math.ceil(d[1] * d[4]) + 16;
  }
  label(page, 'Компоненты', 0, y + 40);
  var board = figma.createFrame();
  board.name = 'Components';
  board.layoutMode = 'VERTICAL';
  board.primaryAxisSizingMode = 'AUTO';
  board.counterAxisSizingMode = 'FIXED';
  board.resize(390, 100);
  board.itemSpacing = 32;
  board.paddingTop = board.paddingBottom = board.paddingLeft = board.paddingRight = 0;
  board.fills = [];
  page.appendChild(board);
  board.x = 0; board.y = y + 90;
  DS.board = board;
}

async function screensPage(page, refPage) {
  var rows = [['01', '02', '03', '04', '05', '06', '07'], ['08', '09', '10', '11', '12', '13']];
  label(page, 'StudyPlan — экраны (светлая тема, 390 × 844)', 0, -140, 'h1');
  label(refPage, 'Эталон: скриншоты работающего приложения (для сверки)', 0, -140, 'h1');
  for (var r = 0; r < rows.length; r++) {
    for (var c = 0; c < rows[r].length; c++) {
      var s = SCREENS.find(function (x) { return x.id === rows[r][c]; });
      if (!s) continue;
      var x = c * 470, y = r * 1000;
      try {
        var node = await build(s.root, page);
        node.x = x; node.y = y;
        log.push('✓ ' + s.root.name);
      } catch (e) {
        log.push('✗ ' + s.root.name + ': ' + e.message);
      }
      if (REFS[s.ref]) {
        var img = figma.createImage(figma.base64Decode(REFS[s.ref]));
        var f = figma.createFrame();
        refPage.appendChild(f);
        f.resize(390, 844); f.x = x; f.y = y;
        f.name = s.root.name + ' — эталон';
        f.fills = [{ type: 'IMAGE', imageHash: img.hash, scaleMode: 'FILL' }];
      }
    }
  }
}

async function main() {
  await Promise.all(['Regular', 'Medium', 'Semi Bold'].map(function (s) { return figma.loadFontAsync({ family: 'Inter', style: s }); }));
  var screens = await getPage('Экраны', 0);
  var ds = await getPage('Дизайн-система', 1);
  var ref = await getPage('Эталон — скриншоты приложения', 2);
  await setupTokens();
  await designSystemPage(ds);
  await screensPage(screens, ref);
  await figma.setCurrentPageAsync(screens);
  figma.viewport.scrollAndZoomIntoView(screens.children);
  var msg = 'StudyPlan: ' + log.filter(function (l) { return l[0] === '✓'; }).length + ' экранов, ' + Object.keys(COMPS).length + ' компонентов';
  var failed = log.filter(function (l) { return l[0] === '✗'; });
  if (failed.length) msg += '. Ошибки: ' + failed.join('; ');
  figma.closePlugin(msg);
}

main().catch(function (e) { figma.closePlugin('StudyPlan: ошибка — ' + (e && e.message ? e.message : e)); });
