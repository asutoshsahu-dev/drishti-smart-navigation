'use strict';

const fs = require('node:fs');
const path = require('node:path');

const DEFAULT_CORPUS_FILES = [
  'README.md',
  'SECURITY.md',
  'CHANGELOG.md',
  'architecture-review.md',
  'design.md',
  'info/README.md',
  'info/api.md',
  'info/authentication-and-security.md',
  'info/database.md',
  'info/design.md',
  'info/prd.md',
];

const DEFAULT_MAX_CHUNK_CHARS = 1000;
const DEFAULT_OVERLAP_LINES = 2;

function slugifyHeading(heading) {
  return String(heading || '')
    .toLowerCase()
    .replace(/[`*_~]/g, '')
    .replace(/[^a-z0-9\s-]/g, '')
    .trim()
    .replace(/\s+/g, '-')
    .replace(/-+/g, '-');
}

function splitSectionLines(lines, startLineOffset, maxChunkChars, overlapLines) {
  const chunks = [];
  let cursor = 0;

  while (cursor < lines.length) {
    let end = cursor;
    let charCount = 0;

    while (end < lines.length) {
      const lineLen = lines[end].length + 1;
      if (end > cursor && charCount + lineLen > maxChunkChars) {
        break;
      }
      charCount += lineLen;
      end += 1;
    }

    const slice = lines.slice(cursor, end);
    const text = slice.join('\n').trim();
    if (text.length > 0) {
      chunks.push({
        text,
        startLine: startLineOffset + cursor,
        endLine: startLineOffset + end - 1,
      });
    }

    if (end >= lines.length) break;
    const nextCursor = Math.max(cursor + 1, end - overlapLines);
    cursor = nextCursor;
  }

  return chunks;
}

function chunkMarkdownDocument(source, content, options = {}) {
  const maxChunkChars = options.maxChunkChars || DEFAULT_MAX_CHUNK_CHARS;
  const overlapLines = options.overlapLines ?? DEFAULT_OVERLAP_LINES;
  const normalized = String(content || '').replace(/\r\n/g, '\n');
  const lines = normalized.split('\n');

  const sections = [];
  const headingStack = [];
  let currentTitle = path.basename(source);
  let currentAnchor = '';
  let currentLines = [];
  let currentStartLine = 1;
  let inCodeFence = false;

  const flushSection = () => {
    const joined = currentLines.join('\n').trim();
    if (joined.length > 0) {
      sections.push({
        section: currentTitle,
        anchor: currentAnchor,
        lines: currentLines,
        startLine: currentStartLine,
      });
    }
    currentLines = [];
  };

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const lineNo = i + 1;

    if (/^\s*```/.test(line)) {
      inCodeFence = !inCodeFence;
      currentLines.push(line);
      continue;
    }

    const headingMatch = !inCodeFence ? /^(#{1,3})\s+(.+?)\s*$/.exec(line) : null;
    if (headingMatch) {
      flushSection();
      const level = headingMatch[1].length;
      const rawTitle = headingMatch[2].replace(/\s*#+\s*$/, '').trim();
      while (headingStack.length >= level) {
        headingStack.pop();
      }
      headingStack.push(rawTitle);
      currentTitle = level >= 3 && headingStack.length >= 2
        ? headingStack.slice(-2).join(' > ')
        : rawTitle;
      currentAnchor = slugifyHeading(rawTitle);
      currentStartLine = lineNo;
      currentLines = [line];
    } else {
      currentLines.push(line);
    }
  }
  flushSection();

  const chunks = [];
  let index = 0;
  for (const sec of sections) {
    const subChunks = splitSectionLines(sec.lines, sec.startLine, maxChunkChars, overlapLines);
    for (const sub of subChunks) {
      // Prepend section context only for retrieval matching while keeping verbatim text clean
      chunks.push({
        id: `${source}#${index}`,
        source,
        section: sec.section,
        anchor: sec.anchor,
        startLine: sub.startLine,
        endLine: sub.endLine,
        text: sub.text,
        searchText: `${sec.section}\n${sub.text}`,
      });
      index += 1;
    }
  }

  return chunks;
}

function loadCorpus(repoRoot = path.resolve(__dirname, '..'), files = DEFAULT_CORPUS_FILES, options = {}) {
  const chunks = [];
  const loadedFiles = [];

  for (const relPath of files) {
    const absPath = path.resolve(repoRoot, relPath);
    if (!fs.existsSync(absPath)) continue;
    const raw = fs.readFileSync(absPath, 'utf8');
    const docChunks = chunkMarkdownDocument(relPath.replace(/\\/g, '/'), raw, options);
    chunks.push(...docChunks);
    loadedFiles.push(relPath.replace(/\\/g, '/'));
  }

  return { files: loadedFiles, chunks };
}

module.exports = {
  DEFAULT_CORPUS_FILES,
  slugifyHeading,
  chunkMarkdownDocument,
  loadCorpus,
};
