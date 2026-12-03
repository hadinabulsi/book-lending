export function cacheRepo(db) {
  return {
    get(key, ttlMs, now = Date.now()) {
      const r = db.prepare('SELECT payload, fetched_at FROM external_cache WHERE key = ?').get(key);
      if (!r) return null;
      let data;
      try {
        data = JSON.parse(r.payload);
      } catch {
        return null; // corrupt row: treat as a miss so one bad entry cannot fail the whole request
      }
      return { data, fresh: now - r.fetched_at < ttlMs };
    },
    set(key, data, now = Date.now()) {
      db.prepare(
        'INSERT INTO external_cache (key, payload, fetched_at) VALUES (?,?,?) ON CONFLICT(key) DO UPDATE SET payload=excluded.payload, fetched_at=excluded.fetched_at',
      ).run(key, JSON.stringify(data), now);
      db.prepare('DELETE FROM external_cache WHERE fetched_at < ?').run(now - 7 * 86400000);
    },
  };
}
