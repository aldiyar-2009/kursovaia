// Shared screen description DSL: the same tree is rendered to HTML (for pixel
// comparison with the app) and built as Figma auto-layout layers by the plugin.

var COLORS = {
  background: '#FAFAFA', surface: '#FFFFFF', surfaceMuted: '#F4F4F5', border: '#E4E4E7',
  textPrimary: '#18181B', textSecondary: '#52525B', textTertiary: '#6B6B74',
  primary: '#18181B', onPrimary: '#FAFAFA', accent: '#2563EB',
  success: '#146C37', successMuted: '#E8F5EC', warning: '#A15C07', warningMuted: '#FBF1DE',
  danger: '#B91C1C', dangerMuted: '#FBEAEA',
};
var COLORS_DARK = {
  background: '#0B0B0C', surface: '#141416', surfaceMuted: '#1C1C1F', border: '#27272A',
  textPrimary: '#F4F4F5', textSecondary: '#A1A1AA', textTertiary: '#85858E',
  primary: '#F4F4F5', onPrimary: '#18181B', accent: '#6EA8FE',
  success: '#5CB87F', successMuted: '#15241A', warning: '#D9A441', warningMuted: '#2A2113',
  danger: '#EA6F6F', dangerMuted: '#2E1718',
};

// [figma style name, size, weight, letter spacing px, line height]
var TEXT_STYLES = {
  display: ['Display / 28', 28, 600, -0.5, 1.2],
  titleL: ['Title / Large 22', 22, 600, -0.3, 1.25],
  titleM: ['Title / Medium 17', 17, 600, -0.2, 1.3],
  titleS: ['Title / Small 15', 15, 600, -0.1, 1.35],
  bodyL: ['Body / Large 17', 17, 400, -0.2, 1.35],
  bodyM: ['Body / Medium 15', 15, 400, -0.1, 1.4],
  bodyMm: ['Body / Medium 15 Medium', 15, 500, -0.1, 1.4],
  bodyS: ['Body / Small 13', 13, 400, 0, 1.35],
  labelL: ['Label / Large 15', 15, 500, -0.1, 1.35],
  labelM: ['Label / Medium 13', 13, 500, 0, 1.35],
  labelMs: ['Label / Medium 13 Semi', 13, 600, 0, 1.35],
  labelS: ['Label / Small 12', 12, 500, 0, 1.3],
  labelSs: ['Label / Small 12 Semi', 12, 600, 0, 1.3],
};

function F(props, children) { var n = { t: 'f', kids: children || [] }; for (var k in props) n[k] = props[k]; return n; }
function H(props, children) { props = props || {}; props.dir = 'H'; return F(props, children); }
function V(props, children) { props = props || {}; props.dir = 'V'; return F(props, children); }
function T(v, s, c, props) { var n = { t: 'x', v: v, s: s || 'bodyM', c: c || 'textPrimary' }; for (var k in props || {}) n[k] = props[k]; return n; }
function I(name, size, c, props) { var n = { t: 'i', n: name, size: size || 24, c: c || 'textPrimary' }; for (var k in props || {}) n[k] = props[k]; return n; }
function R(w, h, fill, props) { var n = { t: 'r', w: w, h: h, fill: fill }; for (var k in props || {}) n[k] = props[k]; return n; }
function SP(h, w) { return { t: 'r', w: w == null ? 1 : w, h: h, fill: null, name: 'spacer' }; }
function GROW() { return { t: 'r', w: 'fill', h: 1, fill: null, name: 'spacer', grow: true }; }
