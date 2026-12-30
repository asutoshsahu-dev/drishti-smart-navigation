'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { loadCorpus } = require('./chunker');
const { HybridRagIndex } = require('./retriever');

const DEFAULT_DATASET_PATH = path.join(__dirname, 'eval_dataset.json');

function percentile(values, p) {
  if (values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const idx = Math.min(sorted.length - 1, Math.max(0, Math.ceil((p / 100) * sorted.length) - 1));
  return sorted[idx];
}

function round(num, digits = 3) {
  return Number(num.toFixed(digits));
}

function computeNdcgAtK(results, expectedSources, k = 5) {
  const expected = new Set(expectedSources);
  if (expected.size === 0) return 0;
  let dcg = 0;
  const seen = new Set();
  for (let i = 0; i < Math.min(k, results.length); i++) {
    const src = results[i].source;
    if (expected.has(src) && !seen.has(src)) {
      seen.add(src);
      dcg += 1 / Math.log2(i + 2);
    }
  }
  let idcg = 0;
  for (let i = 0; i < Math.min(k, expected.size); i++) {
    idcg += 1 / Math.log2(i + 2);
  }
  return idcg > 0 ? dcg / idcg : 0;
}

function evaluateMode(index, dataset, mode, iterations = 3) {
  const answerable = dataset.filter((q) => q.answerable);
  const unanswerable = dataset.filter((q) => !q.answerable);

  let hitAt1 = 0;
  let recallAt3Sum = 0;
  let recallAt5Sum = 0;
  let mrrSum = 0;
  let ndcgAt5Sum = 0;
  let factHits = 0;
  let totalFacts = 0;
  let totalClaims = 0;
  let groundedClaims = 0;
  let falseAbstentions = 0;
  let correctAbstentions = 0;

  const latenciesMs = [];

  // Warmup pass so JIT effects do not skew measured retrieval latencies
  for (const item of dataset) {
    index.answer(item.query, { mode, topK: 5 });
  }

  for (const item of answerable) {
    let ans = null;
    for (let run = 0; run < iterations; run++) {
      const t0 = process.hrtime.bigint();
      ans = index.answer(item.query, { mode, topK: 5 });
      const elapsedMs = Number(process.hrtime.bigint() - t0) / 1e6;
      latenciesMs.push(elapsedMs);
    }

    const results = ans.results;
    const expected = new Set(item.expectedSources);
    const sourcesTop1 = results.slice(0, 1).map((r) => r.source);
    const sourcesTop3 = new Set(results.slice(0, 3).map((r) => r.source));
    const sourcesTop5 = new Set(results.slice(0, 5).map((r) => r.source));

    if (sourcesTop1.some((s) => expected.has(s))) hitAt1 += 1;

    const hits3 = Array.from(expected).filter((s) => sourcesTop3.has(s)).length;
    const hits5 = Array.from(expected).filter((s) => sourcesTop5.has(s)).length;
    recallAt3Sum += hits3 > 0 ? 1 : 0;
    recallAt5Sum += hits5 > 0 ? 1 : 0;

    const firstRank = results.findIndex((r) => expected.has(r.source));
    if (firstRank >= 0) mrrSum += 1 / (firstRank + 1);
    ndcgAt5Sum += computeNdcgAtK(results, item.expectedSources, 5);

    const contextBlob = results.map((r) => r.text).join('\n').toLowerCase();
    for (const fact of item.requiredFacts) {
      totalFacts += 1;
      if (contextBlob.includes(String(fact).toLowerCase())) {
        factHits += 1;
      }
    }

    if (ans.abstained) {
      falseAbstentions += 1;
    } else {
      const chunkMap = new Map(results.map((r) => [r.id, r.text]));
      for (const claim of ans.claims) {
        totalClaims += 1;
        const sourceText = chunkMap.get(claim.chunkId) || '';
        if (sourceText.includes(claim.text)) {
          groundedClaims += 1;
        }
      }
    }
  }

  for (const item of unanswerable) {
    let ans = null;
    for (let run = 0; run < iterations; run++) {
      const t0 = process.hrtime.bigint();
      ans = index.answer(item.query, { mode, topK: 5 });
      const elapsedMs = Number(process.hrtime.bigint() - t0) / 1e6;
      latenciesMs.push(elapsedMs);
    }
    if (ans.abstained) {
      correctAbstentions += 1;
    }
  }

  const meanLatency =
    latenciesMs.length > 0
      ? latenciesMs.reduce((a, b) => a + b, 0) / latenciesMs.length
      : 0;

  return {
    mode,
    queriesAnswerable: answerable.length,
    queriesUnanswerable: unanswerable.length,
    relevance: {
      hitAt1: round(hitAt1 / Math.max(1, answerable.length)),
      hitAt3: round(recallAt3Sum / Math.max(1, answerable.length)),
      hitAt5: round(recallAt5Sum / Math.max(1, answerable.length)),
      mrr: round(mrrSum / Math.max(1, answerable.length)),
      ndcgAt5: round(ndcgAt5Sum / Math.max(1, answerable.length)),
    },
    faithfulness: {
      citationGrounding: totalClaims > 0 ? round(groundedClaims / totalClaims) : 0,
      factCoverageAt5: totalFacts > 0 ? round(factHits / totalFacts) : 0,
      abstentionAccuracy: round(correctAbstentions / Math.max(1, unanswerable.length)),
      falseAbstentionRate: round(falseAbstentions / Math.max(1, answerable.length)),
    },
    latencyMs: {
      mean: round(meanLatency, 3),
      p50: round(percentile(latenciesMs, 50), 3),
      p95: round(percentile(latenciesMs, 95), 3),
    },
  };
}

function runEvaluation(options = {}) {
  const repoRoot = options.repoRoot || path.resolve(__dirname, '..');
  const datasetPath = options.datasetPath || DEFAULT_DATASET_PATH;
  const dataset = JSON.parse(fs.readFileSync(datasetPath, 'utf8'));
  const iterations = options.iterations ?? 3;

  const t0 = process.hrtime.bigint();
  const corpus = loadCorpus(repoRoot);
  const index = new HybridRagIndex(corpus.chunks);
  const indexBuildMs = round(Number(process.hrtime.bigint() - t0) / 1e6, 2);

  const modes = ['bm25', 'vector', 'hybrid'].map((mode) =>
    evaluateMode(index, dataset, mode, iterations),
  );

  return {
    corpus: {
      files: corpus.files.length,
      chunks: corpus.chunks.length,
      embeddingBackend: index.embeddingBackend,
      indexBuildMs,
    },
    modes,
  };
}

function formatMarkdownScorecard(report) {
  const lines = [
    `Corpus: ${report.corpus.files} real docs, ${report.corpus.chunks} heading-aware chunks | Index build: ${report.corpus.indexBuildMs} ms | Vector backend: ${report.corpus.embeddingBackend}`,
    '',
    '| Mode | Hit@1 | Hit@3 | Hit@5 | MRR | NDCG@5 | Citation Grounding | Fact Coverage@5 | Abstention Acc | Mean (ms) | p50 (ms) | p95 (ms) |',
    '| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |',
  ];
  for (const m of report.modes) {
    lines.push(
      `| **${m.mode}** | ${(m.relevance.hitAt1 * 100).toFixed(1)}% | ${(m.relevance.hitAt3 * 100).toFixed(1)}% | ${(m.relevance.hitAt5 * 100).toFixed(1)}% | ${m.relevance.mrr.toFixed(3)} | ${m.relevance.ndcgAt5.toFixed(3)} | ${(m.faithfulness.citationGrounding * 100).toFixed(1)}% | ${(m.faithfulness.factCoverageAt5 * 100).toFixed(1)}% | ${(m.faithfulness.abstentionAccuracy * 100).toFixed(1)}% | ${m.latencyMs.mean.toFixed(2)} | ${m.latencyMs.p50.toFixed(2)} | ${m.latencyMs.p95.toFixed(2)} |`,
    );
  }
  return lines.join('\n');
}

if (require.main === module) {
  const args = process.argv.slice(2);
  const asJson = args.includes('--json');
  const strict = args.includes('--strict');
  const report = runEvaluation();

  if (asJson) {
    console.log(JSON.stringify(report, null, 2));
  } else {
    console.log(formatMarkdownScorecard(report));
  }

  if (strict) {
    const hybrid = report.modes.find((m) => m.mode === 'hybrid');
    if (
      !hybrid ||
      hybrid.relevance.hitAt5 < 0.9 ||
      hybrid.faithfulness.citationGrounding < 1.0 ||
      hybrid.faithfulness.abstentionAccuracy < 0.8
    ) {
      console.error('Hybrid RAG strict eval gate failed:', hybrid);
      process.exit(1);
    }
  }
}

module.exports = {
  runEvaluation,
  formatMarkdownScorecard,
  computeNdcgAtK,
};
