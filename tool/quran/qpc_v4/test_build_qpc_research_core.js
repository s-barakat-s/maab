'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');

const {
  COMMIT,
  HAFS_RUB_START_GLOBAL_IDS,
  JUZ_STARTS,
  REPOSITORY,
  SourceValidationError,
  buildResearchDataset,
  serializeDataset,
} = require('./build_qpc_research_core.js');

const expectations = Object.freeze({
  sourceRows: 8,
  wordTokens: 5,
  markers: 3,
  surahs: 2,
  ayahs: 3,
});

const csv = [
  'id,location,surah,ayah,word,text',
  '1,1:1:1,1,1,1,بِسۡمِ',
  '2,1:1:2,1,1,2,ٱللَّهِ',
  '3,1:1:3,1,1,3,١',
  '4,1:2:1,1,2,1,قُلۡ',
  '5,1:2:2,1,2,2,2',
  '6,2:1:1,2,1,1,هُوَ',
  '7,2:1:2,2,1,2,ٱللَّهُ',
  '8,2:1:3,2,1,3,٣',
  '',
].join('\n');

function inputs(source = csv, catalog = { names_arabic: ['الفاتحة', 'الإخلاص'], ayah_counts: [2, 1] }) {
  const wordsBytes = Buffer.from(source, 'utf8');
  return {
    wordsBytes,
    catalog,
    sourceManifest: {
      repository: REPOSITORY,
      commit: COMMIT,
      archive_sha256: 'a'.repeat(64),
      files: [{
        path: 'data/words.csv',
        bytes: wordsBytes.length,
        sha256: crypto.createHash('sha256').update(wordsBytes).digest('hex'),
      }],
    },
    expectations,
  };
}

test('preserves Quran tokens, joins with U+0020, and excludes numeric markers', () => {
  const dataset = buildResearchDataset(inputs());
  assert.equal(dataset.metadata.dataset_kind, 'research');
  assert.equal(dataset.metadata.source_acquired_at, 'unavailable');
  assert.equal(dataset.ayahs[0].text_uthmani, 'بِسۡمِ ٱللَّهِ');
  assert.equal(dataset.ayahs[1].text_uthmani, 'قُلۡ');
  assert.equal(dataset.ayahs[2].text_uthmani, 'هُوَ ٱللَّهُ');
  assert.deepEqual(dataset.ayahs.map((ayah) => ayah.global_index), [1, 2, 3]);
  assert.deepEqual(dataset.juz_boundaries, []);
  assert.deepEqual(dataset.hizb_boundaries, []);
  assert.deepEqual(dataset.rub_el_hizb_boundaries, []);
  assert.deepEqual(dataset.sajdah_markers, []);
});

test('ships the same complete canonical 30-Juz starts used by the QPC runtime', () => {
  assert.equal(JUZ_STARTS.length, 30);
  assert.deepEqual(JUZ_STARTS[0], [1, 1]);
  assert.deepEqual(JUZ_STARTS[29], [78, 1]);
  for (let index = 1; index < JUZ_STARTS.length; index += 1) {
    const previous = JUZ_STARTS[index - 1];
    const current = JUZ_STARTS[index];
    assert.ok(current[0] > previous[0] || (current[0] === previous[0] && current[1] > previous[1]));
  }
  const runtimeSource = fs.readFileSync(
    path.resolve(__dirname, '../../../lib/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart'),
    'utf8',
  );
  const runtimeStarts = [...runtimeSource.matchAll(/AyahKey\((\d+), (\d+)\),/g)]
    .slice(-30)
    .map((match) => [Number(match[1]), Number(match[2])]);
  assert.deepEqual(JUZ_STARTS, runtimeStarts);
});

test('ships 240 strictly ordered authenticated Hafs quarter starts', () => {
  assert.equal(HAFS_RUB_START_GLOBAL_IDS.length, 240);
  assert.equal(HAFS_RUB_START_GLOBAL_IDS[0], 1);
  assert.equal(HAFS_RUB_START_GLOBAL_IDS.at(-1), 6155);
  for (let index = 1; index < HAFS_RUB_START_GLOBAL_IDS.length; index += 1) {
    assert.ok(HAFS_RUB_START_GLOBAL_IDS[index] > HAFS_RUB_START_GLOBAL_IDS[index - 1]);
  }
});

test('derives one Hizb start from every four Rub starts', () => {
  const dataset = buildResearchDataset({
    ...inputs(),
    rubStartGlobalIds: [1, 2, 3],
  });
  assert.equal(dataset.rub_el_hizb_boundaries.length, 3);
  assert.equal(dataset.hizb_boundaries.length, 1);
  assert.deepEqual(dataset.hizb_boundaries[0], {
    number: 1,
    surah_number: 1,
    ayah_number: 1,
  });
});

test('emits numbered Juz boundaries when the authoritative starts are supplied', () => {
  const dataset = buildResearchDataset({ ...inputs(), juzStarts: [[1, 1], [2, 1]] });
  assert.deepEqual(dataset.juz_boundaries, [
    { number: 1, surah_number: 1, ayah_number: 1 },
    { number: 2, surah_number: 2, ayah_number: 1 },
  ]);
});

test('rejects malformed locations', () => {
  const malformed = csv.replace('1,1:1:1,1,1,1,', '1,1:1:9,1,1,1,');
  assert.throws(() => buildResearchDataset(inputs(malformed)), SourceValidationError);
});

test('rejects duplicate or non-contiguous IDs', () => {
  const duplicate = csv.replace('4,1:2:1', '3,1:2:1');
  assert.throws(() => buildResearchDataset(inputs(duplicate)), /unique and contiguous/);
});

test('rejects missing Ayahs', () => {
  const missing = csv
    .replace('4,1:2:1,1,2,1,', '4,2:1:4,2,1,4,')
    .replace('5,1:2:2,1,2,2,', '5,2:1:5,2,1,5,');
  assert.throws(() => buildResearchDataset(inputs(missing)), /Missing Ayah 1:2/);
});

test('rejects incorrect Surah catalog counts', () => {
  assert.throws(
    () => buildResearchDataset(inputs(csv, { names_arabic: ['الفاتحة'], ayah_counts: [3] })),
    /Expected 2 Surah names/,
  );
});

test('rejects a missing source row rather than repairing it', () => {
  const missingRow = csv.split('\n').filter((line) => !line.startsWith('7,')).join('\n');
  assert.throws(() => buildResearchDataset(inputs(missingRow)), /Expected 8 source rows/);
});

test('serialization is byte deterministic', () => {
  const first = Buffer.from(serializeDataset(buildResearchDataset(inputs())));
  const second = Buffer.from(serializeDataset(buildResearchDataset(inputs())));
  assert.deepEqual(second, first);
});
