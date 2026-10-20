#!/usr/bin/env node
'use strict';

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const SCHEMA_VERSION = 1;
const PAGE_COUNT = 604;
const EXPECTED_SURAH_COUNT = 114;
const EXPECTED_AYAH_COUNT = 6236;
const SOURCE_COMMIT = 'f84ccb5688d5404748a0d38e6c53e09df4469ec9';
const SOURCE_ARCHIVE_SHA256 =
  '862e6afcdbb0d61329351513f18bf73fbebf9c871f9291a26155c65ddc2008bd';
const FONT_RESOURCE_URL = 'https://qul.tarteel.ai/resources/font/240';
const FONT_URL_PREFIX =
  'https://static-cdn.tarteel.ai/qul/fonts/quran_fonts/v4-tajweed/ttf';
const DOWNLOAD_CONCURRENCY = 8;
const DOWNLOAD_ATTEMPTS = 3;
const DOWNLOAD_TIMEOUT_MS = 30_000;

const repoRoot = path.resolve(__dirname, '..', '..', '..');
const sourceRoot = path.join(
  repoRoot,
  'quran_resources',
  '.cache',
  'qpc_v4_source',
  SOURCE_COMMIT,
);
const outputRoot = path.join(repoRoot, 'quran_resources', 'qpc_v4_reflow');
const fontsRoot = path.join(outputRoot, 'fonts');
const artifactFile = path.join(outputRoot, 'qpc_v4_reflow_glyphs.json');
const manifestFile = path.join(outputRoot, 'manifest.json');

class InvariantError extends Error {
  constructor(message) {
    super(message);
    this.name = 'InvariantError';
  }
}

function invariant(condition, message) {
  if (!condition) throw new InvariantError(message);
}

function sha256(bytes) {
  return crypto.createHash('sha256').update(bytes).digest('hex');
}

function parseCsv(text) {
  const rows = [];
  let row = [];
  let field = '';
  let quoted = false;
  for (let index = 0; index < text.length; index += 1) {
    const character = text[index];
    if (quoted) {
      if (character === '"' && text[index + 1] === '"') {
        field += '"';
        index += 1;
      } else if (character === '"') {
        quoted = false;
      } else {
        field += character;
      }
    } else if (character === '"') {
      quoted = true;
    } else if (character === ',') {
      row.push(field);
      field = '';
    } else if (character === '\n') {
      row.push(field.replace(/\r$/, ''));
      if (row.some((value) => value.length > 0)) rows.push(row);
      row = [];
      field = '';
    } else {
      field += character;
    }
  }
  if (field.length > 0 || row.length > 0) {
    row.push(field.replace(/\r$/, ''));
    rows.push(row);
  }
  invariant(!quoted, 'CSV ends inside a quoted field');
  const headers = rows.shift();
  invariant(headers && headers.length > 0, 'CSV header is missing');
  return rows.map((values, rowIndex) => {
    invariant(
      values.length === headers.length,
      `CSV row ${rowIndex + 2} has ${values.length} fields; expected ${headers.length}`,
    );
    return Object.fromEntries(headers.map((header, index) => [header, values[index]]));
  });
}

function readSource(relativePath) {
  const file = path.join(sourceRoot, ...relativePath.split('/'));
  invariant(fs.existsSync(file), `Pinned source is missing: ${file}`);
  return fs.readFileSync(file);
}

function buildArtifact() {
  const wordBytes = readSource('data/words.csv');
  const mappingBytes = readSource('data/qpc_mapping.csv');
  const wordRows = parseCsv(wordBytes.toString('utf8'));
  const mappingRows = parseCsv(mappingBytes.toString('utf8'));
  const mappings = new Map();
  for (const row of mappingRows) {
    invariant(!mappings.has(row.word_id), `Duplicate mapping for word ${row.word_id}`);
    const page = Number(row.page_number);
    const codes = row.code.split(/\s+/).map(Number);
    invariant(
      Number.isInteger(page) && page >= 1 && page <= PAGE_COUNT,
      `Invalid page for word ${row.word_id}`,
    );
    invariant(
      codes.length > 0 && codes.every((value) => Number.isInteger(value) && value > 0),
      `Invalid glyph code for word ${row.word_id}`,
    );
    mappings.set(row.word_id, [page, ...codes]);
  }
  invariant(mappings.size === wordRows.length, 'Word/mapping row counts differ');

  const ayahs = {};
  const surahs = new Set();
  const seenLocations = new Set();
  let previousSurah = 0;
  let previousAyah = 0;
  let previousWord = 0;
  for (const row of wordRows) {
    const surah = Number(row.surah);
    const ayah = Number(row.ayah);
    const word = Number(row.word);
    invariant(
      Number.isInteger(surah) && surah >= 1 && surah <= EXPECTED_SURAH_COUNT,
      `Invalid Surah at ${row.location}`,
    );
    invariant(Number.isInteger(ayah) && ayah >= 1, `Invalid Ayah at ${row.location}`);
    invariant(Number.isInteger(word) && word >= 1, `Invalid word at ${row.location}`);
    invariant(!seenLocations.has(row.location), `Duplicate word location ${row.location}`);
    seenLocations.add(row.location);
    const continuesAyah = surah === previousSurah && ayah === previousAyah;
    invariant(
      continuesAyah ? word === previousWord + 1 : word === 1,
      `Non-contiguous word ordering at ${row.location}`,
    );
    const key = `${surah}:${ayah}`;
    if (!continuesAyah) {
      invariant(!ayahs[key], `Duplicate Ayah group ${key}`);
      ayahs[key] = [];
    }
    const mapping = mappings.get(row.id);
    invariant(mapping, `Missing glyph mapping for word ${row.id}`);
    ayahs[key].push(mapping);
    surahs.add(surah);
    previousSurah = surah;
    previousAyah = ayah;
    previousWord = word;
  }
  invariant(surahs.size === EXPECTED_SURAH_COUNT, 'Expected 114 Surahs');
  invariant(Object.keys(ayahs).length === EXPECTED_AYAH_COUNT, 'Expected 6,236 Ayahs');
  invariant(
    Object.values(ayahs).every((words) => words.length > 1),
    'Each Ayah must contain text and an Ayah marker',
  );

  const artifact = {
    schema_version: SCHEMA_VERSION,
    edition: 'QPC V4 Tajweed',
    mapping_commit: SOURCE_COMMIT,
    ayah_count: EXPECTED_AYAH_COUNT,
    ayahs,
  };
  const bytes = Buffer.from(`${JSON.stringify(artifact)}\n`, 'utf8');
  fs.mkdirSync(outputRoot, { recursive: true });
  fs.writeFileSync(artifactFile, bytes);
  return {
    bytes,
    wordSourceSha256: sha256(wordBytes),
    mappingSourceSha256: sha256(mappingBytes),
  };
}

function validTtf(bytes) {
  return bytes.length > 10_000 &&
    bytes[0] === 0x00 &&
    bytes[1] === 0x01 &&
    bytes[2] === 0x00 &&
    bytes[3] === 0x00;
}

async function downloadFont(page) {
  const destination = path.join(fontsRoot, `p${page}.ttf`);
  if (fs.existsSync(destination)) {
    const existing = fs.readFileSync(destination);
    if (validTtf(existing)) return;
  }
  const proofCopy = path.join(
    repoRoot,
    'quran_resources',
    'qpc_v4_reflow_proof',
    'fonts',
    `p${page}.ttf`,
  );
  if (fs.existsSync(proofCopy)) {
    const existing = fs.readFileSync(proofCopy);
    if (validTtf(existing)) {
      fs.copyFileSync(proofCopy, destination);
      return;
    }
  }
  const url = `${FONT_URL_PREFIX}/p${page}.ttf`;
  let lastError;
  for (let attempt = 1; attempt <= DOWNLOAD_ATTEMPTS; attempt += 1) {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), DOWNLOAD_TIMEOUT_MS);
    try {
      const response = await fetch(url, { signal: controller.signal });
      invariant(response.ok, `HTTP ${response.status} for ${url}`);
      const bytes = Buffer.from(await response.arrayBuffer());
      invariant(validTtf(bytes), `Downloaded file is not a valid TTF: ${url}`);
      const temporary = `${destination}.download`;
      fs.writeFileSync(temporary, bytes);
      fs.renameSync(temporary, destination);
      return;
    } catch (error) {
      lastError = error;
      if (attempt < DOWNLOAD_ATTEMPTS) {
        await new Promise((resolve) => setTimeout(resolve, 300 * attempt));
      }
    } finally {
      clearTimeout(timeout);
    }
  }
  throw new Error(`Unable to acquire p${page}.ttf: ${lastError}`);
}

async function acquireFonts() {
  fs.mkdirSync(fontsRoot, { recursive: true });
  let nextPage = 1;
  let completed = 0;
  const worker = async () => {
    while (nextPage <= PAGE_COUNT) {
      const page = nextPage;
      nextPage += 1;
      await downloadFont(page);
      completed += 1;
      if (completed % 50 === 0 || completed === PAGE_COUNT) {
        process.stdout.write(`Acquired ${completed}/${PAGE_COUNT} page fonts\n`);
      }
    }
  };
  await Promise.all(Array.from({ length: DOWNLOAD_CONCURRENCY }, worker));
}

function fontInventory() {
  const fonts = [];
  for (let page = 1; page <= PAGE_COUNT; page += 1) {
    const file = path.join(fontsRoot, `p${page}.ttf`);
    invariant(fs.existsSync(file), `Missing page font p${page}.ttf`);
    const bytes = fs.readFileSync(file);
    invariant(validTtf(bytes), `Invalid page font p${page}.ttf`);
    fonts.push({
      page,
      file: `fonts/p${page}.ttf`,
      byte_length: bytes.length,
      sha256: sha256(bytes),
    });
  }
  return fonts;
}

function writeManifest(artifactResult) {
  const fonts = fontInventory();
  const manifest = {
    schema_version: SCHEMA_VERSION,
    artifact_id: 'maab.qpc_v4_tajweed.reflow.research.v1',
    edition: 'QPC V4 Tajweed',
    research_only: true,
    production_approved: false,
    distributor: 'QUL by Tarteel AI',
    resource_page: FONT_RESOURCE_URL,
    original_publisher: 'King Fahd Glorious Quran Printing Complex',
    mapping_source: {
      repository: 'https://github.com/hussainsajib/qpc-v4-mushaf-bundle',
      commit: SOURCE_COMMIT,
      archive_sha256: SOURCE_ARCHIVE_SHA256,
      words_sha256: artifactResult.wordSourceSha256,
      qpc_mapping_sha256: artifactResult.mappingSourceSha256,
    },
    artifact: path.basename(artifactFile),
    artifact_byte_length: artifactResult.bytes.length,
    artifact_sha256: sha256(artifactResult.bytes),
    surah_count: EXPECTED_SURAH_COUNT,
    ayah_count: EXPECTED_AYAH_COUNT,
    page_font_count: PAGE_COUNT,
    font_bytes_total: fonts.reduce((sum, font) => sum + font.byte_length, 0),
    font_url_pattern: `${FONT_URL_PREFIX}/p{page}.ttf`,
    fonts,
    license_status:
      'Research/interoperability only. Verify current KFQPC and distributor terms before redistribution or production use.',
  };
  fs.writeFileSync(manifestFile, `${JSON.stringify(manifest, null, 2)}\n`);
  fs.copyFileSync(
    path.join(sourceRoot, 'LICENSE-NOTICE.md'),
    path.join(outputRoot, 'LICENSE-NOTICE.md'),
  );
  return manifest;
}

function verify() {
  invariant(fs.existsSync(manifestFile), 'Reflow manifest is missing');
  invariant(fs.existsSync(artifactFile), 'Reflow artifact is missing');
  const manifest = JSON.parse(fs.readFileSync(manifestFile, 'utf8'));
  invariant(
    manifest.artifact_id === 'maab.qpc_v4_tajweed.reflow.research.v1' &&
      manifest.research_only === true &&
      manifest.production_approved === false &&
      manifest.schema_version === SCHEMA_VERSION,
    'Reflow research identity mismatch',
  );
  const artifactBytes = fs.readFileSync(artifactFile);
  invariant(artifactBytes.length === manifest.artifact_byte_length, 'Artifact size mismatch');
  invariant(sha256(artifactBytes) === manifest.artifact_sha256, 'Artifact checksum mismatch');
  const artifact = JSON.parse(artifactBytes.toString('utf8'));
  invariant(Object.keys(artifact.ayahs).length === EXPECTED_AYAH_COUNT, 'Artifact Ayah count mismatch');
  invariant(Array.isArray(manifest.fonts) && manifest.fonts.length === PAGE_COUNT, 'Font inventory count mismatch');
  let total = 0;
  for (const entry of manifest.fonts) {
    const file = path.join(outputRoot, entry.file);
    invariant(fs.existsSync(file), `Missing ${entry.file}`);
    const bytes = fs.readFileSync(file);
    invariant(bytes.length === entry.byte_length, `Size mismatch for ${entry.file}`);
    invariant(sha256(bytes) === entry.sha256, `Checksum mismatch for ${entry.file}`);
    total += bytes.length;
  }
  invariant(total === manifest.font_bytes_total, 'Total font bytes mismatch');
  process.stdout.write(
    `QPC V4 reflow bundle verified: ${EXPECTED_AYAH_COUNT} Ayahs, ${PAGE_COUNT} page fonts, ${total} font bytes\n` +
      `Artifact SHA-256: ${manifest.artifact_sha256}\n`,
  );
}

async function main() {
  const command = process.argv[2];
  if (command === 'acquire') {
    const artifactResult = buildArtifact();
    await acquireFonts();
    const manifest = writeManifest(artifactResult);
    verify();
    process.stdout.write(`Manifest: ${manifestFile}\nFont bytes: ${manifest.font_bytes_total}\n`);
    return;
  }
  if (command === 'verify') {
    verify();
    return;
  }
  throw new Error('Usage: build_qpc_v4_reflow_bundle.js <acquire|verify>');
}

main().catch((error) => {
  process.stderr.write(`${error.stack ?? error}\n`);
  process.exitCode = 1;
});
