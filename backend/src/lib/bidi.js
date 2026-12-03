/**
 * Wraps text that may be in another script (a book title, a person's name) in Unicode
 * first-strong isolates, so it keeps its own word order inside an Arabic sentence and the
 * punctuation around it does not jump to the wrong side.
 */
export const FSI = '\u2068';
const PDI = '\u2069';
export const isolate = (s) => `${FSI}${s}${PDI}`;

/** Isolates the names/titles inside notice texts that were stored before isolation existed. */
const OLD_PATTERNS = [
  [/^(طلب استعارة جديد من )(.+)$/s, (a, n) => `${a}${isolate(n)}`],
  [/^(New borrow request from )(.+)$/s, (a, n) => `${a}${isolate(n)}`],
  [/^(ألغى )(.+?)( طلبه رقم \d+)$/s, (a, n, c) => `${a}${isolate(n)}${c}`],
  [/^(.+?)( cancelled order #\d+)$/s, (n, c) => `${isolate(n)}${c}`],
];
export function isolateOldNotice(text) {
  if (text.includes(FSI)) return text;
  for (const [re, fn] of OLD_PATTERNS) {
    const m = text.match(re);
    if (m) return fn(...m.slice(1));
  }
  return text;
}
