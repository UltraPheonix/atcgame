/* What happens to a finished piece of speech before it becomes a clip. Own work, no foreign code. 24 kHz.
 *   pauses()   makes the pauses that are there as long as the mood wants them; words are never touched, no pause is invented */
#ifndef SHAPE_H
#define SHAPE_H

static int by_size(const void *a, const void *b) { float x = *(const float *)a, y = *(const float *)b; return (x > y) - (x < y); }
/* the level that only the loudest twentieth is above */
static float loud_level(const float *e, size_t k) { float *q = need(malloc(sizeof(float) * k)); memcpy(q, e, sizeof(float) * k); qsort(q, k, sizeof(float), by_size); float v = q[(k - 1) * 95 / 100]; free(q); return v; }
static size_t blend(float *o, size_t at, const float *s, size_t n) {      /* puts s behind o[0..at) with 4 ms of both, so that no edge clicks */
  size_t f = (size_t)rate / 250; if (f > at) f = at; if (f > n) f = n;
  for (size_t i = 0; i < f; i++) { float w = (float)(i + 1) / (float)(f + 1); o[at - f + i] = o[at - f + i] * (1 - w) + s[i] * w; }
  memcpy(o + at, s + f, (n - f) * sizeof(float)); return at + n - f;
}
/* Every pause of at least `least` s is brought between lo and hi (s), each a little different. Returns a new piece, *n is its length.
   rest (may be NULL) = how much of the new piece is pause, s. A pause is what stays 27 dB below the voice: the voices have a little hiss of their own. A longer pause gets more of that hiss, to and fro, not a hole. */
static float *pauses(const float *s, size_t *n, double lo, double hi, double least, uint32_t seed, double *rest, float *quiet_at) {
  size_t h = (size_t)rate / 200, k = *n / h, cap = *n + (size_t)rate; float *o = need(malloc(sizeof(float) * cap)); size_t at = 0, from = 0; double all = 0;
  if (rest) *rest = 0;
  if (k < 20) { memcpy(o, s, *n * sizeof(float)); return o; }
  float *p = need(malloc(sizeof(float) * k)), *e = need(malloc(sizeof(float) * k));
  for (size_t i = 0; i < k; i++) { double q = 0; for (size_t t = 0; t < h; t++) q += (double)s[i * h + t] * s[i * h + t]; p[i] = (float)(q / (double)h); }
  for (size_t i = 0; i < k; i++) { size_t a = i > 2 ? i - 2 : 0, b = i + 3 < k ? i + 3 : k; float q = 0; for (size_t t = a; t < b; t++) q += p[t]; e[i] = q / (float)(b - a); }
  float quiet = loud_level(e, k) * 0.0020f; if (quiet_at) *quiet_at = sqrtf(quiet);
  for (size_t i = 1; i < k; i++) {
    if (e[i] >= quiet) continue;
    size_t j = i; while (j < k && e[j] < quiet) j++;
    double len = (double)(j - i) * 0.005; seed = seed * 1664525u + 1013904223u; double vary = 0.85 + 0.30 * (double)(seed >> 8) / 16777216.0;
    if (j < k && len >= least) {
      double to = (len < lo ? lo : len > hi ? hi : len) * vary; size_t a = i * h, b = j * h, want = (size_t)(to * rate), half = want / 2; all += to;
      if (at + (a - from) + want + (*n - a) > cap) o = need(realloc(o, sizeof(float) * (cap = at + (a - from) + want + (*n - a) + (size_t)rate)));
      if (want < b - a) { at = blend(o, at, s + from, a + half - from); from = b - (want - half); }                       /* the middle goes */
      else {
        size_t mid = (a + b) / 2, more = want - (b - a), low = a + (b - a) / 5, high = b - (b - a) / 5, x = mid; int back = 1;
        at = blend(o, at, s + from, mid - from);
        for (size_t t = 0; t < more; t++) { if (x <= low) back = 0; else if (x >= high) back = 1; o[at++] = s[back ? --x : x++]; }
        from = mid;
      }
    } else if (j < k) all += len;
    i = j;
  }
  at = blend(o, at, s + from, *n - from); free(e); free(p); *n = at; if (rest) *rest = all;
  return o;
}
#endif
