/**
 * Text extraction from group materials for content search (stage B).
 * Pure functions over a file buffer: PDF (per page, `unpdf`), DOCX / PPTX (zip + XML,
 * `jszip`), TXT / MD / CSV (UTF-8). Never throws: a broken file gives `failed`,
 * an unknown format `unsupported`.
 */
import JSZip from 'jszip';

export const LIMITS = Object.freeze({
  maxPages: 300, // pages / slides indexed per file
  maxChars: 2_000_000, // characters of text kept per file
  maxXmlBytes: 50 * 1024 * 1024, // unpacked XML of a docx / pptx; more -> failed
});

export const SUPPORTED_TYPES = new Set(['pdf', 'docx', 'pptx', 'txt', 'md', 'csv']);

const CHUNK_TARGET = 1200;
const SNIPPET_MAX = 200;
/** A search query may have at most this many words (more is rejected, not cut). */
export const MAX_QUERY_WORDS = 8;
/** Shorter query words are ignored («я», «и»). */
export const MIN_WORD_LENGTH = 2;

// ── normalization ──────────────────────────────────────────────────────────

const WS_RE = /[\s   ​﻿]/;

/** One rule for stored text and for queries: lower case, ё → е, whitespace runs → one space. */
export function normalizeText(value) {
  return normalizeWithMap(String(value ?? '')).norm;
}

/** Normalized text plus, for every normalized char, its index in the original string. */
function normalizeWithMap(text) {
  let norm = '';
  const map = [];
  let pendingSpace = -1;
  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i];
    if (WS_RE.test(ch)) {
      if (pendingSpace < 0) pendingSpace = i;
      continue;
    }
    if (pendingSpace >= 0 && norm.length > 0) {
      norm += ' ';
      map.push(pendingSpace);
    }
    pendingSpace = -1;
    const lower = ch.toLowerCase().replace(/ё/g, 'е');
    for (const c of lower) {
      norm += c;
      map.push(i);
    }
  }
  return { norm, map };
}

/**
 * Distinct normalized words of a search query, without words shorter than
 * MIN_WORD_LENGTH. Not capped: the caller rejects more than MAX_QUERY_WORDS.
 */
export function queryWords(q) {
  const words = normalizeText(q).split(' ').filter((w) => Array.from(w).length >= MIN_WORD_LENGTH);
  return [...new Set(words)];
}

/**
 * Up to ~200 characters of `text` (original, not normalized) around the first
 * occurrence of any of `words` (normalized), with "…" where it was cut.
 */
export function makeSnippet(text, words) {
  const source = String(text ?? '');
  const { norm, map } = normalizeWithMap(source);
  let first = -1;
  for (const w of words) {
    const at = norm.indexOf(w);
    if (at >= 0 && (first < 0 || at < first)) first = at;
  }
  const origin = first >= 0 ? map[first] : 0;
  const compact = (s) => s.replace(/\s+/g, ' ').trim();
  if (compact(source).length <= SNIPPET_MAX) return compact(source);

  let start = Math.max(0, origin - 60);
  if (start > 0) {
    const space = source.lastIndexOf(' ', start);
    if (space >= 0 && origin - space < 90) start = space + 1;
  }
  let piece = compact(source.slice(start, start + SNIPPET_MAX * 2));
  const prefix = start > 0 ? '…' : '';
  const room = SNIPPET_MAX - prefix.length;
  let suffix = '';
  if (piece.length > room) {
    let cut = piece.lastIndexOf(' ', room - 1);
    if (cut < room / 2) cut = room - 1;
    piece = piece.slice(0, cut).trimEnd();
    suffix = '…';
  } else if (start + SNIPPET_MAX * 2 < source.length) {
    suffix = '…';
  }
  return `${prefix}${piece}${suffix}`;
}

// ── chunking ───────────────────────────────────────────────────────────────

/** Splits one over-long paragraph at whitespace into pieces of at most CHUNK_TARGET. */
function splitLong(paragraph) {
  const parts = [];
  let rest = paragraph;
  while (rest.length > CHUNK_TARGET) {
    let cut = rest.lastIndexOf(' ', CHUNK_TARGET);
    if (cut < CHUNK_TARGET / 2) cut = CHUNK_TARGET;
    parts.push(rest.slice(0, cut).trim());
    rest = rest.slice(cut).trim();
  }
  if (rest) parts.push(rest);
  return parts;
}

/**
 * Chunks of ~1200 characters along paragraph boundaries, never across a page / slide.
 * @param {{ kind: 'page'|'slide'|null, location: number|null, paragraphs: string[] }[]} units
 * @returns {{ position: number, location_kind: string|null, location: number|null, text: string, norm: string }[]}
 */
export function chunkUnits(units) {
  const chunks = [];
  for (const unit of units) {
    let current = '';
    const flush = () => {
      const text = current.trim();
      if (text) {
        chunks.push({
          position: chunks.length,
          location_kind: unit.kind ?? null,
          location: unit.location ?? null,
          text,
          norm: normalizeText(text),
        });
      }
      current = '';
    };
    for (const raw of unit.paragraphs) {
      for (const para of splitLong(raw.trim())) {
        if (!para) continue;
        if (current && current.length + 1 + para.length > CHUNK_TARGET) flush();
        current = current ? `${current}\n${para}` : para;
      }
    }
    flush();
  }
  return chunks;
}

// ── extraction ─────────────────────────────────────────────────────────────

class LimitError extends Error {}

/** Keeps at most `budget.chars` characters over all units (mutates the budget). */
function takeParagraphs(paragraphs, budget) {
  const out = [];
  for (const p of paragraphs) {
    // NUL and other control characters: PostgreSQL text rejects \u0000.
    // eslint-disable-next-line no-control-regex
    const text = p.replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, ' ').replace(/[ \t ]+/g, ' ').trim();
    if (!text) continue;
    if (budget.chars <= 0) break;
    const piece = text.length > budget.chars ? text.slice(0, budget.chars) : text;
    budget.chars -= piece.length;
    out.push(piece);
  }
  return out;
}

const decodeXml = (s) => s
  .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'")
  .replace(/&#x([0-9a-f]+);/gi, (_, h) => safeCodePoint(Number.parseInt(h, 16)))
  .replace(/&#(\d+);/g, (_, d) => safeCodePoint(Number.parseInt(d, 10)))
  .replace(/&amp;/g, '&');

function safeCodePoint(n) {
  try { return String.fromCodePoint(n); } catch { return ''; }
}

/** Local tag name after `<` / `</` at `at` (e.g. `p`, `pPr`, `t`) when it has prefix `ns`. */
function tagName(xml, at, ns) {
  if (!xml.startsWith(`${ns}:`, at)) return null;
  let end = at + ns.length + 1;
  while (end < xml.length) {
    const c = xml.charCodeAt(end);
    // stop at whitespace, '>' or '/'
    if (c === 32 || c === 9 || c === 10 || c === 13 || c === 62 || c === 47) break;
    end += 1;
  }
  return xml.slice(at + ns.length + 1, end);
}

/**
 * Text of every paragraph element `<ns:p>` as a join of its `<ns:t>` runs.
 * A single forward scan (every character is looked at a bounded number of times),
 * so malformed XML — e.g. thousands of unclosed `<w:p>` — cannot make it quadratic.
 */
function xmlParagraphs(xml, ns) {
  const paragraphs = [];
  const closeText = `</${ns}:t>`;
  let current = null; // text of the open paragraph
  let pos = 0;
  while (pos < xml.length) {
    const lt = xml.indexOf('<', pos);
    if (lt < 0) break;
    const gt = xml.indexOf('>', lt + 1);
    if (gt < 0) break;
    const closing = xml.charCodeAt(lt + 1) === 47; // '</'
    const name = tagName(xml, closing ? lt + 2 : lt + 1, ns);
    const selfClosing = xml.charCodeAt(gt - 1) === 47;
    pos = gt + 1;
    if (name === 'p') {
      if (closing) {
        if (current !== null) paragraphs.push(current);
        current = null;
      } else {
        // An unclosed previous paragraph ends where the next one starts.
        if (current !== null) paragraphs.push(current);
        current = selfClosing ? null : '';
        if (selfClosing) paragraphs.push('');
      }
    } else if (name === 't' && !closing && !selfClosing) {
      const end = xml.indexOf(closeText, pos);
      if (end < 0) break; // unclosed text run: the rest of the file is broken
      current = (current ?? '') + decodeXml(xml.slice(pos, end));
      pos = end + closeText.length;
    }
  }
  if (current !== null) paragraphs.push(current);
  return paragraphs;
}

/**
 * Reads one zip entry as UTF-8, counting unpacked bytes against `budget.xml`;
 * stops (LimitError) as soon as the limit is passed, without unpacking the rest.
 */
function readZipEntry(entry, budget) {
  // eslint-disable-next-line no-underscore-dangle
  const declared = Number(entry._data?.uncompressedSize);
  if (Number.isFinite(declared) && declared > budget.xml) {
    return Promise.reject(new LimitError('unpacked size limit'));
  }
  return new Promise((resolve, reject) => {
    const parts = [];
    let done = false;
    const stream = entry.internalStream('uint8array');
    stream.on('data', (chunk) => {
      if (done) return;
      budget.xml -= chunk.length;
      if (budget.xml < 0) {
        done = true;
        stream.pause();
        reject(new LimitError('unpacked size limit'));
        return;
      }
      parts.push(Buffer.from(chunk));
    });
    stream.on('error', (err) => { if (!done) { done = true; reject(err); } });
    stream.on('end', () => { if (!done) { done = true; resolve(Buffer.concat(parts).toString('utf8')); } });
    stream.resume();
  });
}

async function extractDocx(buffer, opts, budget) {
  const zip = await JSZip.loadAsync(buffer);
  const entry = zip.file('word/document.xml');
  if (!entry) throw new Error('not a docx');
  const xml = await readZipEntry(entry, budget);
  return [{ kind: null, location: null, paragraphs: takeParagraphs(xmlParagraphs(xml, 'w'), budget) }];
}

async function extractPptx(buffer, opts, budget) {
  const zip = await JSZip.loadAsync(buffer);
  const slides = zip.file(/^ppt\/slides\/slide\d+\.xml$/)
    .map((entry) => ({ entry, no: Number(entry.name.match(/slide(\d+)\.xml$/)[1]) }))
    .sort((a, b) => a.no - b.no);
  if (!slides.length) throw new Error('not a pptx');
  const units = [];
  for (const [i, { entry }] of slides.slice(0, opts.maxPages).entries()) {
    // eslint-disable-next-line no-await-in-loop
    const xml = await readZipEntry(entry, budget);
    units.push({ kind: 'slide', location: i + 1, paragraphs: takeParagraphs(xmlParagraphs(xml, 'a'), budget) });
    if (budget.chars <= 0) break;
  }
  return units;
}

let unpdfModule;
async function extractPdf(buffer, opts, budget) {
  unpdfModule ??= await import('unpdf');
  const { getDocumentProxy, extractText } = unpdfModule;
  const doc = await getDocumentProxy(new Uint8Array(buffer), { verbosity: 0 });
  try {
    const units = [];
    const pages = Math.min(doc.numPages, opts.maxPages);
    for (let page = 1; page <= pages; page += 1) {
      // eslint-disable-next-line no-await-in-loop
      const { text } = await extractText(doc, { pages: [page] });
      const pageText = Array.isArray(text) ? text.join('\n') : String(text ?? '');
      units.push({ kind: 'page', location: page, paragraphs: takeParagraphs(pageText.split(/\n/), budget) });
      if (budget.chars <= 0) break;
    }
    return units;
  } finally {
    await doc.loadingTask?.destroy?.().catch?.(() => {});
  }
}

function extractPlain(buffer, opts, budget) {
  let text = buffer.toString('utf8');
  if (text.charCodeAt(0) === 0xfeff) text = text.slice(1);
  return [{ kind: null, location: null, paragraphs: takeParagraphs(text.split(/\r?\n/), budget) }];
}

const EXTRACTORS = { pdf: extractPdf, docx: extractDocx, pptx: extractPptx, txt: extractPlain, md: extractPlain, csv: extractPlain };

/**
 * @param {Buffer} buffer file contents
 * @param {string} fileType lower-case extension (`course_materials.file_type`)
 * @param {Partial<typeof LIMITS>} [limits] overrides for tests
 * @returns {Promise<{ status: 'ready'|'failed'|'unsupported', units: { kind: 'page'|'slide'|null, location: number|null, paragraphs: string[] }[], error?: string }>}
 */
export async function extractDocumentText(buffer, fileType, limits = {}) {
  const opts = { ...LIMITS, ...limits };
  const extractor = EXTRACTORS[String(fileType ?? '').toLowerCase()];
  if (!extractor) return { status: 'unsupported', units: [] };
  const budget = { chars: opts.maxChars, xml: opts.maxXmlBytes };
  try {
    const units = await extractor(buffer, opts, budget);
    return { status: 'ready', units: units.filter((u) => u.paragraphs.length) };
  } catch (err) {
    return { status: 'failed', units: [], error: err instanceof LimitError ? 'limit' : String(err?.message ?? err) };
  }
}
