'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { loadCorpus, chunkMarkdownDocument } = require('../rag/chunker');
const { HybridRagIndex } = require('../rag/retriever');
const { runEvaluation } = require('../rag/eval');

test('chunkMarkdownDocument preserves headings and line numbers with zero empty chunks', () => {
  const md = '# Title\nIntro line.\n\n## Section A\nGPIO18 echo divider 1 kΩ and 2 kΩ.\n';
  const chunks = chunkMarkdownDocument('sample.md', md);
  assert.ok(chunks.length >= 2);
  for (const c of chunks) {
    assert.ok(c.text.trim().length > 0);
    assert.ok(c.startLine >= 1);
    assert.ok(c.endLine >= c.startLine);
  }
  assert.equal(chunks[1].section, 'Section A');
});

test('loadCorpus indexes real repository docs without errors', () => {
  const corpus = loadCorpus();
  assert.ok(corpus.files.length >= 10);
  assert.ok(corpus.chunks.length >= 50);
  assert.ok(corpus.files.includes('README.md'));
  assert.ok(corpus.files.includes('SECURITY.md'));
});

test('hybrid retrieval finds exact hardware pin wiring facts', () => {
  const corpus = loadCorpus();
  const index = new HybridRagIndex(corpus.chunks);
  const ans = index.answer('Which GPIO pin connects to HC-SR04 ECHO?');
  assert.equal(ans.abstained, false);
  assert.ok(ans.citations.length >= 1);
  const combined = ans.results.map((r) => r.text).join('\n');
  assert.ok(combined.includes('GPIO18'));
});

test('vector mode handles typo queries via char n-gram embeddings', () => {
  const corpus = loadCorpus();
  const index = new HybridRagIndex(corpus.chunks);
  const results = index.search('geofncing hystresis gps drift', { mode: 'vector', topK: 5 });
  assert.ok(results.length >= 1);
  const blob = results.map((r) => r.text.toLowerCase()).join('\n');
  assert.ok(blob.includes('hysteresis'));
});

test('extractive answers are 100% verbatim grounded and unanswerable queries abstain', () => {
  const corpus = loadCorpus();
  const index = new HybridRagIndex(corpus.chunks);

  const grounded = index.answer('What headers authenticate ESP32 HMAC-SHA256 requests?');
  assert.equal(grounded.abstained, false);
  const chunkMap = new Map(grounded.results.map((r) => [r.id, r.text]));
  for (const claim of grounded.claims) {
    assert.ok((chunkMap.get(claim.chunkId) || '').includes(claim.text));
  }

  const outOfScope = index.answer('What is the Stripe subscription pricing tier webhook secret?');
  assert.equal(outOfScope.abstained, true);
  assert.equal(outOfScope.citations.length, 0);
});

test('pluggable embedFn works asynchronously for custom neural embeddings', async () => {
  const chunks = chunkMarkdownDocument(
    'doc.md',
    '# Alpha\nFirst note about apples.\n\n# Beta\nSecond note about orbits.\n',
  );
  const fakeEmbed = async (texts) =>
    texts.map((t) => (t.toLowerCase().includes('orbit') ? [0, 1] : [1, 0]));
  const index = new HybridRagIndex(chunks, { embedFn: fakeEmbed });
  await index.hydrateExternalEmbeddings();
  const results = await index.searchAsync('planets in orbit', { mode: 'vector', topK: 1 });
  assert.equal(results.length, 1);
  assert.ok(results[0].text.includes('orbits'));
});

test('eval runner produces bounded real metrics across bm25, vector, and hybrid modes', () => {
  const report = runEvaluation({ iterations: 1 });
  assert.ok(report.corpus.chunks > 0);
  assert.equal(report.modes.length, 3);
  for (const m of report.modes) {
    assert.ok(m.relevance.hitAt1 >= 0 && m.relevance.hitAt1 <= 1);
    assert.ok(m.relevance.hitAt5 >= 0 && m.relevance.hitAt5 <= 1);
    assert.ok(m.relevance.mrr >= 0 && m.relevance.mrr <= 1);
    assert.ok(m.relevance.ndcgAt5 >= 0 && m.relevance.ndcgAt5 <= 1);
    assert.ok(m.faithfulness.citationGrounding >= 0 && m.faithfulness.citationGrounding <= 1);
    assert.ok(m.faithfulness.abstentionAccuracy >= 0 && m.faithfulness.abstentionAccuracy <= 1);
    assert.ok(m.latencyMs.p95 >= m.latencyMs.p50 && m.latencyMs.p50 >= 0);
  }
});
