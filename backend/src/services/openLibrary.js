import { AppError } from '../lib/errors.js';

/** Keeps the first paragraph, drops markdown links/footers, caps the length. */
export function cleanDescription(d) {
  if (!d) return '';
  const first = String(d)
    .split(/\r?\n\s*\r?\n|\r?\n-{3,}|\r?\n\*\*\*/)[0]
    .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
    .replace(/\s+/g, ' ')
    .replace(/^[\s>"']+|[\s"']+$/g, '')
    .trim();
  return first.length > 600 ? `${first.slice(0, 597).trimEnd()}...` : first;
}

const BASE = 'https://openlibrary.org';
const FIELDS = 'key,title,author_name,cover_i,subject,language,first_publish_year,first_sentence';
const hasArabic = (s) => /[\u0600-\u06FF]/.test(s || '');

/** Maps one Open Library search doc to our book-candidate shape. */
const PREFERRED = [
  'Fiction',
  'History',
  'Science',
  'Philosophy',
  'Poetry',
  'Biography',
  'Religion',
  'Computer science',
  'Computers',
  'Mathematics',
  'Politics',
  'Economics',
  'Psychology',
  'Fantasy',
  'Science fiction',
  'Children',
];
const pickCategory = (subjects) => {
  const low = subjects.map((s) => s.toLowerCase());
  const i = PREFERRED.findIndex((p) => low.includes(p.toLowerCase()));
  return i >= 0 ? PREFERRED[i] : subjects[0];
};

export function mapDoc(d) {
  const subjects = Array.isArray(d.subject) ? d.subject : [];
  const first = Array.isArray(d.first_sentence) ? d.first_sentence[0] : d.first_sentence;
  return {
    externalId: d.key, // e.g. /works/OL45804W
    title: d.title || '',
    author: Array.isArray(d.author_name) ? d.author_name[0] || 'Unknown' : d.author_name || 'Unknown',
    category: (subjects.length && pickCategory(subjects)) || (hasArabic(d.title) ? 'عام' : 'General'),
    subjects: subjects.slice(0, 60),
    description: first || '',
    coverUrl: d.cover_i ? `https://covers.openlibrary.org/b/id/${d.cover_i}-M.jpg` : null,
    year: d.first_publish_year || null,
    languages: Array.isArray(d.language) ? d.language : [],
  };
}

/**
 * Open Library client with a persistent cache.
 * - Fresh cache hit: no network call.
 * - Network failure or non-200: serve stale cache if any (stale: true),
 *   otherwise a 502 error the API turns into a clean JSON message.
 * - Rate limit: simple spacing so we stay under 1 request/second... we identify
 *   ourselves with a User-Agent, which allows 3/s, so we keep >= 400ms between calls.
 */
export function openLibraryService({
  cache,
  userAgent,
  ttlMs,
  fetchImpl = fetch,
  minGapMs = 400,
  timeoutMs = 25000,
}) {
  let last = 0;
  const gap = async () => {
    const wait = last + minGapMs - Date.now();
    last = Math.max(Date.now(), last + minGapMs);
    if (wait > 0) await new Promise((r) => setTimeout(r, wait));
  };
  return {
    /**
     * Work details (the real description lives here, not in search results).
     * Returns { description } or null when unavailable. Never throws.
     */
    async work(externalId) {
      const key = `work:${externalId}`;
      const hit = cache.get(key, ttlMs);
      if (hit?.fresh) return hit.data;
      try {
        await gap();
        const res = await fetchImpl(`${BASE}${externalId}.json`, {
          headers: { 'User-Agent': userAgent, Accept: 'application/json' },
          signal: AbortSignal.timeout(timeoutMs),
        });
        if (!res.ok) throw new Error(`Open Library HTTP ${res.status}`);
        const json = await res.json();
        const d = typeof json.description === 'string' ? json.description : json.description?.value;
        const data = { description: cleanDescription(d) };
        cache.set(key, data);
        return data;
      } catch {
        return hit ? hit.data : null;
      }
    },
    async search(q, limit = 10) {
      const query = q.trim().toLowerCase();
      const key = `search:${limit}:${query}`;
      const hit = cache.get(key, ttlMs);
      if (hit?.fresh) return { results: hit.data, cached: true, stale: false };
      try {
        await gap();
        const url = `${BASE}/search.json?q=${encodeURIComponent(q.trim())}&limit=${limit}&fields=${FIELDS}`;
        const res = await fetchImpl(url, {
          headers: { 'User-Agent': userAgent, Accept: 'application/json' },
          signal: AbortSignal.timeout(timeoutMs),
        });
        if (!res.ok) throw new Error(`Open Library HTTP ${res.status}`);
        const json = await res.json();
        const results = (json.docs || []).filter((d) => d.title).map(mapDoc);
        cache.set(key, results);
        return { results, cached: false, stale: false };
      } catch {
        if (hit) return { results: hit.data, cached: true, stale: true };
        throw new AppError(
          502,
          'external_unavailable',
          'Book catalogue service is unavailable right now. Try again later or enter the book manually.',
        );
      }
    },
  };
}
