'use strict';

const { loadCorpus } = require('./chunker');
const { HybridRagIndex } = require('./retriever');

function parseArgs(argv) {
  let mode = 'hybrid';
  let topK = 5;
  const parts = [];

  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--mode' && argv[i + 1]) {
      mode = argv[i + 1];
      i += 1;
    } else if (argv[i] === '--topK' && argv[i + 1]) {
      topK = Math.max(1, Number(argv[i + 1]) || 5);
      i += 1;
    } else {
      parts.push(argv[i]);
    }
  }

  return { query: parts.join(' ').trim(), mode, topK };
}

if (require.main === module) {
  const { query, mode, topK } = parseArgs(process.argv.slice(2));
  if (!query) {
    console.error('Usage: node rag/query.js "<question>" [--mode hybrid|bm25|vector] [--topK 5]');
    process.exit(1);
  }
  const corpus = loadCorpus();
  const index = new HybridRagIndex(corpus.chunks);
  const result = index.answer(query, { mode, topK });

  console.log(`Mode: ${result.mode} | Abstained: ${result.abstained}`);
  console.log(`\nAnswer:\n${result.answer}`);
  if (result.citations.length > 0) {
    console.log('\nCitations:');
    for (const c of result.citations) {
      console.log(`- ${c.source}:L${c.startLine}-L${c.endLine} (${c.section})`);
    }
  }
}
