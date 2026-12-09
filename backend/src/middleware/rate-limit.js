import { HttpError } from '../utils/http-error.js';

const PRUNE_AT = 10_000;

/**
 * Minimal fixed-window limiter, kept in memory (one server process). Counts per client
 * IP by default; `key` counts per something else (e.g. the signed-in user, so that
 * classmates behind one campus IP do not share a limit). With `failuresOnly` only
 * requests answered with an error count, e.g. wrong invite codes: every request takes a
 * slot up front (so a burst of parallel requests is bounded too) and a successful
 * answer returns it. Once the limit is reached every request is refused until the
 * window ends.
 */
export function rateLimit({
  windowMs,
  max,
  key: keyOf = (req) => req.ip ?? 'unknown',
  failuresOnly = false,
}) {
  const hits = new Map();

  const entryFor = (key, now) => {
    let entry = hits.get(key);
    if (!entry || now - entry.start >= windowMs) {
      if (hits.size >= PRUNE_AT) {
        for (const [k, e] of hits) if (now - e.start >= windowMs) hits.delete(k);
      }
      entry = { start: now, count: 0 };
      hits.set(key, entry);
    }
    return entry;
  };

  return (req, res, next) => {
    const key = keyOf(req);
    const entry = entryFor(key, Date.now());
    if (entry.count >= max) {
      return next(new HttpError(429, 'TOO_MANY_REQUESTS', 'Too many requests, try again later'));
    }
    // Reserve the slot before handling, so parallel requests cannot all slip past the
    // check; with `failuresOnly` a successful answer gives it back afterwards.
    entry.count += 1;
    if (failuresOnly) {
      res.on('finish', () => {
        // A 429 from another limiter in the chain is not a failed attempt either.
        const failed = res.statusCode >= 400 && res.statusCode !== 429;
        if (!failed && hits.get(key) === entry) entry.count = Math.max(0, entry.count - 1);
      });
    }
    return next();
  };
}
