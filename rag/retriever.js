'use strict';

const STOP_WORDS = new Set([
  'a', 'an', 'and', 'are', 'as', 'at', 'be', 'been', 'by', 'can', 'do', 'does',
  'for', 'from', 'how', 'i', 'if', 'in', 'into', 'is', 'it', 'its', 'me', 'my',
  'no', 'not', 'of', 'on', 'or', 'our', 'so', 'that', 'the', 'their', 'there',
  'this', 'to', 'up', 'use', 'using', 'via', 'was', 'we', 'what', 'when',
  'where', 'which', 'who', 'why', 'will', 'with', 'you', 'your',
]);

const DEFAULT_VECTOR_DIM = 1024;
const DEFAULT_BM25_K1 = 1.5;
const DEFAULT_BM25_B = 0.75;
const DEFAULT_RRF_K = 60;
const DEFAULT_ABSTAIN_MIN_BM25 = 2.0;
const DEFAULT_ABSTAIN_MIN_COSINE = 0.14;
const DEFAULT_ABSTAIN_MIN_IDF_COVERAGE = 0.52;

function normalizeText(text) {
  return String(text || '')
    .toLowerCase()
    .replace(/[`*_[\]()<>{}|,;:!?"'“”‘’]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function lightStem(token) {
  if (token.length <= 4 || /\d/.test(token) || token.includes('-') || token.includes('_')) {
    return token;
  }
  if (token.endsWith('ies') && token.length > 5) return `${token.slice(0, -3)}y`;
  if (token.endsWith('ing') && token.length > 6) return token.slice(0, -3);
  if (token.endsWith('ed') && token.length > 5) return token.slice(0, -2);
  if (token.endsWith('s') && !token.endsWith('ss') && token.length > 4) return token.slice(0, -1);
  return token;
}

/**
 * Tokenizes text while preserving hardware identifiers (e.g. HC-SR04, GPIO18,
 * DRISHTI_101, HMAC-SHA256) and splitting hyphen/underscore components too.
 */
function tokenize(text) {
  const cleaned = normalizeText(text);
  if (!cleaned) return [];

  const rawTokens = cleaned.split(' ');
  const tokens = [];

  for (const raw of rawTokens) {
    const trimmed = raw.replace(/^[-./\\]+|[-./\\]+$/g, '');
    if (!trimmed || trimmed.length < 2) continue;

    if (STOP_WORDS.has(trimmed)) continue;

    // Keep composite identifier intact (e.g. hc-sr04, drishti_101, hmac-sha256)
    tokens.push(lightStem(trimmed));

    // Also emit sub-parts for flexible recall (e.g. "gpio18" stays, "hc-sr04" -> "hc", "sr04")
    if (/[-_/]/.test(trimmed)) {
      for (const part of trimmed.split(/[-_/]+/)) {
        if (part.length >= 2 && !STOP_WORDS.has(part)) {
          tokens.push(lightStem(part));
        }
      }
    }
  }

  return tokens;
}

function fnv1a32(str, seed = 2166136261) {
  let hash = seed >>> 0;
  for (let i = 0; i < str.length; i++) {
    hash ^= str.charCodeAt(i);
    hash = Math.imul(hash, 16777619) >>> 0;
  }
  return hash >>> 0;
}

function extractVectorFeatures(text) {
  const words = tokenize(text);
  const features = new Map();
  const bump = (key, weight = 1) => {
    features.set(key, (features.get(key) || 0) + weight);
  };

  for (let i = 0; i < words.length; i++) {
    const w = words[i];
    bump(`w:${w}`, 1.4);
    if (i + 1 < words.length) {
      bump(`b:${w}_${words[i + 1]}`, 1.2);
    }
    const compact = w.replace(/[^a-z0-9]/g, '');
    if (compact.length >= 3) {
      const padded = `<${compact}>`;
      for (let len = 3; len <= 5 && len <= padded.length; len++) {
        for (let j = 0; j + len <= padded.length; j++) {
          bump(`c:${padded.slice(j, j + len)}`, 0.75);
        }
      }
    }
  }

  return features;
}

function l2Normalize(vec) {
  let sumSq = 0;
  for (let i = 0; i < vec.length; i++) {
    sumSq += vec[i] * vec[i];
  }
  if (sumSq === 0) return vec;
  const inv = 1 / Math.sqrt(sumSq);
  for (let i = 0; i < vec.length; i++) {
    vec[i] *= inv;
  }
  return vec;
}

function hashFeaturesToVector(features, idfMap, dim = DEFAULT_VECTOR_DIM) {
  const vec = new Float32Array(dim);
  for (const [feature, rawTf] of features.entries()) {
    const idf = idfMap ? (idfMap.get(feature) || 1.0) : 1.0;
    const tf = 1 + Math.log(rawTf);
    const bucket = fnv1a32(feature, 2166136261) % dim;
    const sign = (fnv1a32(feature, 0x9e3779b1) & 1) === 0 ? 1 : -1;
    vec[bucket] += sign * tf * idf;
  }
  return l2Normalize(vec);
}

function cosineSimilarity(a, b) {
  const len = Math.min(a.length, b.length);
  let dot = 0;
  for (let i = 0; i < len; i++) {
    dot += a[i] * b[i];
  }
  return dot;
}

function splitSentences(text) {
  return String(text || '')
    .replace(/\r\n/g, '\n')
    .split(/\n+/)
    .map((line) => line.replace(/^#{1,6}\s+/, '').replace(/^\s*[-*]\s+/, '').trim())
    .filter((line) => line.length >= 16 && !/^```/.test(line) && !/^\|[\s:|-]+\|$/.test(line))
    .flatMap((line) => {
      if (line.startsWith('|')) return [line];
      return line
        .split(/(?<=[.!?])\s+(?=[A-Z0-9`])/)
        .map((s) => s.trim())
        .filter((s) => s.length >= 16);
    });
}

class HybridRagIndex {
  constructor(chunks, options = {}) {
    this.chunks = chunks;
    this.dim = options.vectorDim || DEFAULT_VECTOR_DIM;
    this.k1 = options.k1 ?? DEFAULT_BM25_K1;
    this.b = options.b ?? DEFAULT_BM25_B;
    this.rrfK = options.rrfK ?? DEFAULT_RRF_K;
    this.bm25Weight = options.bm25Weight ?? 1.0;
    this.vectorWeight = options.vectorWeight ?? 1.0;
    this.abstainMinBm25 = options.abstainMinBm25 ?? DEFAULT_ABSTAIN_MIN_BM25;
    this.abstainMinCosine = options.abstainMinCosine ?? DEFAULT_ABSTAIN_MIN_COSINE;
    this.abstainMinIdfCoverage = options.abstainMinIdfCoverage ?? DEFAULT_ABSTAIN_MIN_IDF_COVERAGE;
    this.embedFn = typeof options.embedFn === 'function' ? options.embedFn : null;
    this.embeddingBackend = this.embedFn ? 'custom-neural-embedFn' : `hashed-idf-ngram-${this.dim}d`;

    this._buildBm25();
    this._buildDefaultVectors();
  }

  _buildBm25() {
    const N = this.chunks.length;
    const df = new Map();
    this.docTermFreqs = new Array(N);
    this.docLengths = new Float64Array(N);
    let totalLength = 0;

    for (let i = 0; i < N; i++) {
      const tokens = tokenize(this.chunks[i].searchText || this.chunks[i].text);
      const tf = new Map();
      for (const tok of tokens) {
        tf.set(tok, (tf.get(tok) || 0) + 1);
      }
      this.docTermFreqs[i] = tf;
      this.docLengths[i] = tokens.length;
      totalLength += tokens.length;
      for (const tok of tf.keys()) {
        df.set(tok, (df.get(tok) || 0) + 1);
      }
    }

    this.avgDocLen = N > 0 ? totalLength / N : 0;
    this.idf = new Map();
    for (const [tok, count] of df.entries()) {
      this.idf.set(tok, Math.log(1 + (N - count + 0.5) / (count + 0.5)));
    }
  }

  _buildDefaultVectors() {
    const N = this.chunks.length;
    const featureSets = new Array(N);
    const df = new Map();

    for (let i = 0; i < N; i++) {
      const features = extractVectorFeatures(this.chunks[i].searchText || this.chunks[i].text);
      featureSets[i] = features;
      for (const feat of features.keys()) {
        df.set(feat, (df.get(feat) || 0) + 1);
      }
    }

    this.vectorIdf = new Map();
    for (const [feat, count] of df.entries()) {
      this.vectorIdf.set(feat, Math.log(1 + (N - count + 0.5) / (count + 0.5)));
    }

    this.docVectors = new Array(N);
    for (let i = 0; i < N; i++) {
      this.docVectors[i] = hashFeaturesToVector(featureSets[i], this.vectorIdf, this.dim);
    }
  }

  async hydrateExternalEmbeddings() {
    if (!this.embedFn) return this;
    const texts = this.chunks.map((c) => c.searchText || c.text);
    const embeddings = await this.embedFn(texts);
    if (!Array.isArray(embeddings) || embeddings.length !== this.chunks.length) {
      throw new Error('embedFn must return one vector per chunk.');
    }
    this.docVectors = embeddings.map((e) => l2Normalize(Float32Array.from(e)));
    return this;
  }

  _scoreBm25(query) {
    const qTokens = tokenize(query);
    const scores = new Float64Array(this.chunks.length);
    if (qTokens.length === 0 || this.avgDocLen === 0) return scores;

    for (let i = 0; i < this.chunks.length; i++) {
      const tfMap = this.docTermFreqs[i];
      const dl = this.docLengths[i];
      let score = 0;

      for (const qTok of qTokens) {
        const tf = tfMap.get(qTok);
        if (!tf) continue;
        const idf = this.idf.get(qTok) || 0;
        const denom = tf + this.k1 * (1 - this.b + this.b * (dl / this.avgDocLen));
        score += idf * ((tf * (this.k1 + 1)) / denom);
      }
      scores[i] = score;
    }

    return scores;
  }

  _scoreVectorSync(queryVec) {
    const scores = new Float64Array(this.chunks.length);
    for (let i = 0; i < this.chunks.length; i++) {
      scores[i] = cosineSimilarity(queryVec, this.docVectors[i]);
    }
    return scores;
  }

  _rankIndices(scores) {
    const indices = [];
    for (let i = 0; i < scores.length; i++) {
      if (scores[i] > 0) indices.push(i);
    }
    indices.sort((a, b) => scores[b] - scores[a] || a - b);
    return indices;
  }

  search(query, options = {}) {
    const mode = options.mode || 'hybrid';
    const topK = options.topK ?? 5;
    const candidateDepth = Math.max(topK * 4, 25);

    const bm25Scores = this._scoreBm25(query);
    const queryVec = hashFeaturesToVector(extractVectorFeatures(query), this.vectorIdf, this.dim);
    const vecScores = this._scoreVectorSync(queryVec);

    const bm25Ranked = this._rankIndices(bm25Scores);
    const vecRanked = this._rankIndices(vecScores);

    return this._fuseAndFormat({
      mode,
      topK,
      candidateDepth,
      bm25Scores,
      vecScores,
      bm25Ranked,
      vecRanked,
    });
  }

  async searchAsync(query, options = {}) {
    if (!this.embedFn) {
      return this.search(query, options);
    }
    const mode = options.mode || 'hybrid';
    const topK = options.topK ?? 5;
    const candidateDepth = Math.max(topK * 4, 25);

    const bm25Scores = this._scoreBm25(query);
    const [rawQVec] = await this.embedFn([query]);
    const vecScores = this._scoreVectorSync(l2Normalize(Float32Array.from(rawQVec)));

    const bm25Ranked = this._rankIndices(bm25Scores);
    const vecRanked = this._rankIndices(vecScores);

    return this._fuseAndFormat({
      mode,
      topK,
      candidateDepth,
      bm25Scores,
      vecScores,
      bm25Ranked,
      vecRanked,
    });
  }

  _fuseAndFormat({ mode, topK, candidateDepth, bm25Scores, vecScores, bm25Ranked, vecRanked }) {
    let ranked;
    const rrfScores = new Map();

    if (mode === 'bm25') {
      ranked = bm25Ranked.slice(0, topK).map((idx) => ({
        idx,
        score: bm25Scores[idx],
      }));
    } else if (mode === 'vector') {
      ranked = vecRanked.slice(0, topK).map((idx) => ({
        idx,
        score: vecScores[idx],
      }));
    } else {
      bm25Ranked.slice(0, candidateDepth).forEach((idx, rank) => {
        rrfScores.set(idx, (rrfScores.get(idx) || 0) + this.bm25Weight / (this.rrfK + rank + 1));
      });
      vecRanked.slice(0, candidateDepth).forEach((idx, rank) => {
        rrfScores.set(idx, (rrfScores.get(idx) || 0) + this.vectorWeight / (this.rrfK + rank + 1));
      });
      ranked = Array.from(rrfScores.entries())
        .map(([idx, score]) => ({ idx, score }))
        .sort((a, b) => b.score - a.score || a.idx - b.idx)
        .slice(0, topK);
    }

    return ranked.map((entry, rank) => {
      const chunk = this.chunks[entry.idx];
      return {
        rank: rank + 1,
        score: Number(entry.score.toFixed(6)),
        bm25Score: Number(bm25Scores[entry.idx].toFixed(4)),
        vectorScore: Number(vecScores[entry.idx].toFixed(4)),
        id: chunk.id,
        source: chunk.source,
        section: chunk.section,
        anchor: chunk.anchor,
        startLine: chunk.startLine,
        endLine: chunk.endLine,
        text: chunk.text,
      };
    });
  }

  /**
   * Composes a deterministic extractive answer grounded strictly in retrieved
   * chunk sentences, with verbatim `[source:Lstart-Lend]` citations and
   * calibrated abstention when evidence is weak or missing.
   */
  answer(query, options = {}) {
    const mode = options.mode || 'hybrid';
    const topK = options.topK ?? 5;
    const maxSentences = options.maxSentences ?? 3;
    const results = this.search(query, { mode, topK });

    const topBm25 = results.length > 0 ? Math.max(...results.map((r) => r.bm25Score)) : 0;
    const topCosine = results.length > 0 ? Math.max(...results.map((r) => r.vectorScore)) : 0;
    const queryTerms = Array.from(new Set(tokenize(query)));

    const weakEvidence =
      results.length === 0 ||
      (mode === 'bm25' && topBm25 < this.abstainMinBm25) ||
      (mode === 'vector' && topCosine < this.abstainMinCosine) ||
      (mode === 'hybrid' && topBm25 < this.abstainMinBm25 && topCosine < this.abstainMinCosine);

    // Require meaningful IDF-weighted query-term coverage so out-of-scope
    // queries mentioning generic words (like "pricing", "tier", "secret")
    // alongside unknown entities (like "Stripe") still abstain cleanly.
    const oovIdf = Math.log(1 + (this.chunks.length + 0.5) / 0.5);
    const termWeight = (t) => (this.idf.has(t) ? this.idf.get(t) : oovIdf);
    const totalQueryIdf = queryTerms.reduce((acc, t) => acc + termWeight(t), 0);

    let bestTermOverlap = 0;
    let bestIdfCoverage = 0;
    for (const r of results) {
      const chunkTerms = new Set(tokenize(`${r.section} ${r.text}`));
      let overlap = 0;
      let matchedIdf = 0;
      for (const t of queryTerms) {
        if (chunkTerms.has(t)) {
          overlap += 1;
          matchedIdf += termWeight(t);
        }
      }
      if (overlap > bestTermOverlap) bestTermOverlap = overlap;
      const coverage = totalQueryIdf > 0 ? matchedIdf / totalQueryIdf : 0;
      if (coverage > bestIdfCoverage) bestIdfCoverage = coverage;
    }
    const minRequiredOverlap =
      queryTerms.length <= 2 ? queryTerms.length : Math.max(2, Math.ceil(queryTerms.length * 0.45));

    if (
      weakEvidence ||
      bestTermOverlap < minRequiredOverlap ||
      bestIdfCoverage < this.abstainMinIdfCoverage
    ) {
      return {
        abstained: true,
        mode,
        answer: 'Not documented in indexed repository docs.',
        citations: [],
        claims: [],
        results,
      };
    }

    const qSet = new Set(queryTerms);
    const scoredSentences = [];
    const seen = new Set();

    for (const r of results.slice(0, 3)) {
      const sentences = splitSentences(r.text);
      for (const s of sentences) {
        if (seen.has(s)) continue;
        seen.add(s);
        const sTokens = tokenize(s);
        if (sTokens.length === 0) continue;
        let overlap = 0;
        for (const t of new Set(sTokens)) {
          if (qSet.has(t)) overlap += 1;
        }
        if (overlap === 0) continue;
        const density = overlap / Math.max(1, queryTerms.length);
        const rankBoost = 1 / (r.rank + 1);
        scoredSentences.push({
          text: s,
          score: density * 2.0 + overlap * 0.25 + rankBoost,
          source: r.source,
          section: r.section,
          startLine: r.startLine,
          endLine: r.endLine,
          chunkId: r.id,
        });
      }
    }

    scoredSentences.sort((a, b) => b.score - a.score);
    const picked = scoredSentences.slice(0, maxSentences);

    if (picked.length === 0) {
      return {
        abstained: true,
        mode,
        answer: 'Not documented in indexed repository docs.',
        citations: [],
        claims: [],
        results,
      };
    }

    const citationKey = (c) => `${c.source}:L${c.startLine}-L${c.endLine}`;
    const citations = [];
    const seenCites = new Set();
    for (const p of picked) {
      const key = citationKey(p);
      if (!seenCites.has(key)) {
        seenCites.add(key);
        citations.push({
          source: p.source,
          section: p.section,
          startLine: p.startLine,
          endLine: p.endLine,
          chunkId: p.chunkId,
        });
      }
    }

    const answerText = picked
      .map((p) => `${p.text} [${citationKey(p)}]`)
      .join(' ');

    return {
      abstained: false,
      mode,
      answer: answerText,
      citations,
      claims: picked.map((p) => ({
        text: p.text,
        chunkId: p.chunkId,
        source: p.source,
      })),
      results,
    };
  }
}

module.exports = {
  DEFAULT_VECTOR_DIM,
  DEFAULT_BM25_K1,
  DEFAULT_BM25_B,
  DEFAULT_RRF_K,
  normalizeText,
  lightStem,
  tokenize,
  extractVectorFeatures,
  hashFeaturesToVector,
  cosineSimilarity,
  HybridRagIndex,
};
