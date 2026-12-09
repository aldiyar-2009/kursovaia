import './setup.js';
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import JSZip from 'jszip';
import {
  chunkUnits,
  extractDocumentText,
  LIMITS,
  makeSnippet,
  normalizeText,
  queryWords,
} from '../src/services/text-extract.js';
import { makeDocx, makePdf, makePptx } from './fixtures/make-docs.js';

describe('text normalization', () => {
  it('lower-cases, maps ё to е and collapses whitespace (incl. NBSP)', () => {
    assert.equal(normalizeText('  Ёлка  и   ЁЖ\n\tТест '), 'елка и еж тест');
    assert.equal(normalizeText('Production SQL'), 'production sql');
  });

  it('query words: normalized, deduplicated, short words dropped, not cut', () => {
    assert.deepEqual(queryWords('Ёж  еж ЕЖ формула'), ['еж', 'формула']);
    assert.deepEqual(queryWords('я и ёж б'), ['еж']);
    assert.equal(queryWords('a1 a2 a3 a4 a5 a6 a7 a8 a9 a10').length, 10);
  });
});

describe('document text extraction', () => {
  it('PDF: text per page with the page number', async () => {
    const pdf = makePdf(['Introduction to limits', 'Integral calculus\nNewton Leibniz formula']);
    const res = await extractDocumentText(pdf, 'pdf');
    assert.equal(res.status, 'ready');
    assert.deepEqual(res.units.map((u) => [u.kind, u.location]), [['page', 1], ['page', 2]]);
    assert.match(res.units[1].paragraphs.join(' '), /Newton Leibniz formula/);
  });

  it('broken PDF -> failed (no throw)', async () => {
    const res = await extractDocumentText(Buffer.from('%PDF-1.4 demo'), 'pdf');
    assert.equal(res.status, 'failed');
  });

  it('DOCX: paragraphs from w:p / w:t (runs are joined)', async () => {
    const docx = await makeDocx(['Лекция 5: Производная', 'Правило Лопи|таля для пределов']);
    const res = await extractDocumentText(docx, 'docx');
    assert.equal(res.status, 'ready');
    assert.deepEqual(res.units[0].paragraphs, ['Лекция 5: Производная', 'Правило Лопиталя для пределов']);
    assert.equal(res.units[0].kind, null);
  });

  it('PPTX: slides in numeric order with the slide number', async () => {
    const slides = Array.from({ length: 11 }, (_, i) => [`Slide title ${i + 1}`]);
    slides[2] = ['Нормальные формы', 'Третья нормальная форма'];
    const res = await extractDocumentText(await makePptx(slides), 'pptx');
    assert.equal(res.status, 'ready');
    assert.deepEqual(res.units.map((u) => u.location), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]);
    assert.equal(res.units[2].kind, 'slide');
    assert.deepEqual(res.units[2].paragraphs, ['Нормальные формы', 'Третья нормальная форма']);
  });

  it('TXT / MD / CSV are read as UTF-8 (BOM stripped)', async () => {
    for (const type of ['txt', 'md', 'csv']) {
      // eslint-disable-next-line no-await-in-loop
      const res = await extractDocumentText(Buffer.from('﻿Первая строка\n\nВторая', 'utf8'), type);
      assert.equal(res.status, 'ready');
      assert.deepEqual(res.units[0].paragraphs, ['Первая строка', 'Вторая']);
    }
  });

  it('other formats are unsupported', async () => {
    assert.equal((await extractDocumentText(Buffer.from('x'), 'zip')).status, 'unsupported');
    assert.equal((await extractDocumentText(Buffer.from('x'), 'png')).status, 'unsupported');
  });

  it('a zip that is not a document -> failed', async () => {
    const res = await extractDocumentText(Buffer.from('not a zip at all'), 'docx');
    assert.equal(res.status, 'failed');
  });

  it('docx whose XML unpacks beyond the limit -> failed (zip bomb)', async () => {
    const zip = new JSZip();
    // Highly compressible XML larger than a lowered limit.
    zip.file('word/document.xml', `<w:document><w:body><w:p><w:r><w:t>${'a'.repeat(200_000)}</w:t></w:r></w:p></w:body></w:document>`);
    const buf = await zip.generateAsync({ type: 'nodebuffer', compression: 'DEFLATE' });
    const res = await extractDocumentText(buf, 'docx', { maxXmlBytes: 50_000 });
    assert.equal(res.status, 'failed');
  });

  it('XML without closing tags is parsed in linear time (docx and pptx)', async () => {
    const cases = [
      ['docx', 'word/document.xml', `<w:document><w:body>${'<w:p>'.repeat(200_000)}</w:body></w:document>`],
      ['docx', 'word/document.xml', `<w:document><w:body><w:p>${'<w:r><w:t>x'.repeat(90_000)}</w:p></w:body></w:document>`],
      ['pptx', 'ppt/slides/slide1.xml', `<p:sld>${'<a:p>'.repeat(200_000)}</p:sld>`],
      ['pptx', 'ppt/slides/slide1.xml', `<p:sld><a:p>${'<a:t>y'.repeat(150_000)}</p:sld>`],
    ];
    for (const [type, name, xml] of cases) {
      assert.ok(xml.length >= 750_000);
      const zip = new JSZip();
      zip.file(name, xml);
      // eslint-disable-next-line no-await-in-loop
      const buf = await zip.generateAsync({ type: 'nodebuffer', compression: 'DEFLATE' });
      const started = Date.now();
      // eslint-disable-next-line no-await-in-loop
      const res = await extractDocumentText(buf, type);
      const took = Date.now() - started;
      assert.ok(took < 1000, `${type} ${xml.slice(0, 30)}: ${took} ms`);
      assert.ok(['ready', 'failed'].includes(res.status));
    }
  });

  it('XML entities, self-closing paragraphs and attributes are handled', async () => {
    const zip = new JSZip();
    zip.file('word/document.xml', '<w:document><w:body><w:p w:rsidR="1"><w:pPr/><w:r><w:t xml:space="preserve">A &amp; B </w:t></w:r><w:r><w:tab/><w:t>&lt;C&gt;</w:t></w:r></w:p><w:p/><w:p><w:r><w:t>Д</w:t></w:r></w:p></w:body></w:document>');
    const res = await extractDocumentText(await zip.generateAsync({ type: 'nodebuffer' }), 'docx');
    assert.deepEqual(res.units[0].paragraphs, ['A & B <C>', 'Д']);
  });

  it('only the first pages/slides and characters within the limits are kept', async () => {
    const slides = Array.from({ length: 5 }, (_, i) => [`slide ${i + 1} text`]);
    const res = await extractDocumentText(await makePptx(slides), 'pptx', { maxPages: 3 });
    assert.equal(res.units.length, 3);

    const big = Buffer.from(`${'word '.repeat(1000)}`, 'utf8');
    const cut = await extractDocumentText(big, 'txt', { maxChars: 100 });
    assert.ok(cut.units[0].paragraphs.join('').length <= 100);
    assert.equal(LIMITS.maxPages, 300);
    assert.equal(LIMITS.maxChars, 2_000_000);
    assert.equal(LIMITS.maxXmlBytes, 50 * 1024 * 1024);
  });
});

describe('chunking and snippets', () => {
  it('chunks join paragraphs up to ~1200 chars and never cross a page', () => {
    const para = 'x'.repeat(500);
    const chunks = chunkUnits([
      { kind: 'page', location: 1, paragraphs: [para, para, para] },
      { kind: 'page', location: 2, paragraphs: ['short'] },
    ]);
    assert.deepEqual(chunks.map((c) => c.location), [1, 1, 2]);
    assert.ok(chunks.every((c) => c.text.length <= 1500));
    assert.equal(chunks[2].text, 'short');
    assert.deepEqual(chunks.map((c) => c.position), [0, 1, 2]);
    assert.equal(chunks[0].norm, normalizeText(chunks[0].text));
  });

  it('a very long paragraph is split', () => {
    const chunks = chunkUnits([{ kind: null, location: null, paragraphs: ['слово '.repeat(1000)] }]);
    assert.ok(chunks.length >= 4);
    assert.ok(chunks.every((c) => c.text.length <= 1500));
  });

  it('snippet comes from the original text around the first match', () => {
    const text = `${'Начало текста. '.repeat(30)}Здесь Ёмкость конденсатора равна Q/U. ${'Хвост. '.repeat(40)}`;
    const snippet = makeSnippet(text, ['емкость']);
    assert.ok(snippet.length <= 202);
    assert.match(snippet, /Ёмкость конденсатора/);
  });
});
