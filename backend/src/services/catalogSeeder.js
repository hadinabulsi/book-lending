import { cleanDescription } from './openLibrary.js';
import { writeFileSync, readFileSync, existsSync, mkdirSync, renameSync } from 'node:fs';
import { dirname } from 'node:path';

/**
 * The catalogue is a fixed list of famous English-language books, pinned by Open Library
 * work id only. Title, author, category, description and cover are never written here: they
 * come straight from Open Library's answer. Each id was checked by hand (right work, and the
 * cover image looked at). Stock and price are app-owned.
 */
export const CATALOGUE = [
  { id: 'OL1168083W', cover: 15196195 }, // 1984
  { id: 'OL1168007W' }, // Animal Farm
  { id: 'OL66554W', cover: 14665299 }, // Pride and Prejudice
  { id: 'OL3140822W' }, // To Kill a Mockingbird
  { id: 'OL468431W', cover: 13853193 }, // The Great Gatsby
  { id: 'OL27482W' }, // The Hobbit
  { id: 'OL64365W' }, // Brave New World
  { id: 'OL103123W' }, // Fahrenheit 451
  { id: 'OL3335245W' }, // The Catcher in the Rye
  { id: 'OL85892W' }, // Dracula
  { id: 'OL1095427W' }, // Jane Eyre
  { id: 'OL17075811W' }, // Sapiens
  { id: 'OL82563W' }, // Harry Potter and the Philosopher's Stone
  { id: 'OL455327W' }, // Lord of the Flies
  { id: 'OL23204W' }, // Of Mice and Men
  { id: 'OL893414W' }, // Dune
  { id: 'OL21177W' }, // Wuthering Heights
  { id: 'OL15992072W' }, // Thinking, Fast and Slow
  { id: 'OL63073W' }, // The Old Man and the Sea
  { id: 'OL71037W' }, // The Lion, the Witch and the Wardrobe
  { id: 'OL76837W' }, // The Da Vinci Code
  { id: 'OL1892617W', cover: 14589690 }, // A Brief History of Time
  { id: 'OL102749W', cover: 14597625 }, // Moby Dick
  { id: 'OL450063W', cover: 14810195 }, // Frankenstein
  { id: 'OL1089297W', cover: 14850533 }, // The Prince
  { id: 'OL27448W', cover: 12388843 }, // The Lord of the Rings
];
export const WORK_IDS = CATALOGUE.map((e) => e.id);

/**
 * Category is derived from the work's own Open Library subjects with keyword rules. Each
 * subject that matches a rule counts one point for it; the category with the most points
 * wins (ties go to the earlier rule). Nothing is assigned per book.
 */
const CATEGORY_RULES = [
  ['Dystopian', /dystopi|totalitarian|censorship|book burning|utopia/],
  ['Horror & Gothic', /vampire|horror|monster|gothic|supernatural/],
  ['Fantasy', /fantasy|wizard|hobbit|middle.earth|magic|witch/],
  ['Science fiction', /science fiction|imaginary place|space/],
  ['Mystery & Thriller', /thriller|mystery|suspense|detective|crime|cipher/],
  ['Sea & Adventure', /sea stories|whal|fishers|castaway|shipwreck|adventure/],
  ['Psychology', /^psychology$|cognit|decision making|thought and thinking/],
  ['Politics', /political science|politics|statecraft|political ethics/],
  ['Science', /cosmology|physics|universe|astronomy|black holes/],
  ['History', /world history|civilization|historia|^history$/],
  ['Romance', /romance|love stor|courtship|man-woman|regency/],
  ['Coming of age', /bildungsroman|adolescen|teenage|coming of age/],
  [
    'Social drama',
    /upper class|social class|rich people|friendship|ranch life|racial|race relations|american dream/,
  ],
];

export function deriveCategory(subjects = [], fallback = 'Fiction') {
  const low = subjects.map((x) => String(x).toLowerCase());
  let best = null;
  let bestScore = 0;
  for (const [name, re] of CATEGORY_RULES) {
    const score = low.filter((x) => re.test(x)).length;
    if (score > bestScore) {
      best = name;
      bestScore = score;
    }
  }
  return best || fallback;
}

/** Stable pseudo-random number from a string, so stock/price are reproducible. */
function hash(str) {
  let h = 2166136261;
  for (const ch of str) h = Math.imul(h ^ ch.codePointAt(0), 16777619) >>> 0;
  return h;
}

/** Stock and price are app-owned (Open Library has neither): generated, deterministic. */
export function generateStockAndPrice(externalId) {
  const h = hash(externalId);
  return {
    quantity: 1 + (h % 5), // 1..5
    price: 8000 + (Math.floor(h / 7) % 75) * 500, // 8,000..45,000 SYP
  };
}

/** One Open Library search result (+ work description) -> book fields. */
export function toBook(result, description = '', cover = null) {
  return {
    title: result.title,
    author: result.author,
    category: deriveCategory(result.subjects, result.category),
    description: cleanDescription(description || result.description || ''),
    coverUrl: cover ? `https://covers.openlibrary.org/b/id/${cover}-M.jpg` : result.coverUrl,
    externalId: result.externalId,
    ...generateStockAndPrice(result.externalId),
  };
}

/** Retries a flaky Open Library call; a transient error should not drop a whole book. */
async function withRetry(fn) {
  for (let attempt = 1; ; attempt++) {
    try {
      return await fn();
    } catch (e) {
      if (attempt >= 3) throw e;
    }
  }
}

/**
 * Builds the catalogue from Open Library (cached): for each pinned work id, one search by
 * key and one work record for the description. A work that did not answer, or has no cover,
 * is skipped. Returns the list of book field objects.
 */
export async function fetchCatalogue(ol, { ids = CATALOGUE, log = () => {} } = {}) {
  const out = [];
  for (const entry of ids) {
    const { id, cover = null } = typeof entry === 'string' ? { id: entry } : entry;
    const key = `/works/${id}`;
    let r;
    try {
      r = (await withRetry(() => ol.search(`key:${key}`, 1))).results.find((x) => x.externalId === key);
      if (!r || (!r.coverUrl && !cover)) {
        log(`skipped ${id}: not found or no cover`);
        continue;
      }
      const w = await withRetry(() => ol.work(key));
      out.push(toBook(r, w?.description || '', cover));
      log(`+ ${r.title} / ${r.author}`);
    } catch (e) {
      log(`skipped ${id}: ${e.message}`);
      continue;
    }
  }
  return out;
}

export function saveSnapshot(path, books) {
  mkdirSync(dirname(path), { recursive: true });
  const tmp = `${path}.tmp`;
  writeFileSync(
    tmp,
    `${JSON.stringify({ source: 'openlibrary.org', fetchedAt: new Date().toISOString(), books }, null, 2)}\n`,
  );
  renameSync(tmp, path);
}

export function loadSnapshot(path) {
  if (!existsSync(path)) return [];
  // A committed snapshot that cannot be parsed is a real problem, not an empty library.
  return JSON.parse(readFileSync(path, 'utf8')).books || [];
}
