/* Pitch, melody and pace of a finished piece of speech, with the colour of the voice left alone: pitch-synchronous overlap-add on the piece itself.
 * Own work, no foreign code. 24 kHz.
 *   Bend b = bend_look(x, n);                        finds the periods of the voice, once; most of the work
 *   float *y = bend_make(&b, tempo, pitch, range, keep, late, faster, &count);
 *       tempo 1.1 = ten percent faster, pitch 1.25 = a quarter higher, range 0.6 = melody 0.6 times as wide (in semitones, around its middle),
 *       keep = pauses keep their length when the words get faster; from sample `late` of the piece on it is said `faster` times as fast again (late = n: nothing)
 *   bend_free(&b); */
#ifndef BEND_H
#define BEND_H
#define FRAME 120               /* 5 ms */
#define DOWN 4                  /* the pitch is looked for at 6 kHz */

typedef struct { const float *x; int n, frames, marks; float *level, *period, *gap; int *mark; char *voiced; float top, middle, quiet; } Bend;      /* quiet: what is softer is a pause */

static float alike(const float *x, int n, int a, int b, int w) {      /* how much the sound around a is the sound around b, -1..1 */
  double s = 0, p = 1e-9, q = 1e-9;
  for (int i = -w; i < w; i++) { int u = a + i, v = b + i; if (u < 0 || v < 0 || u >= n || v >= n) continue; s += x[u] * x[v]; p += x[u] * x[u]; q += x[v] * x[v]; }
  return (float)(s / sqrt(p * q));
}
static void *many(size_t n, size_t size) { return need(calloc(n ? n : 1, size)); }

/* Period of the voice in every frame (samples, 0 = no voice): the best path through the likeness at every period between 62 and 400 Hz. */
static void bend_periods(Bend *b) {
  const float *x = b->x; int n = b->n, m = n / DOWN, T = b->frames; float sr = (float)rate / DOWN;
  int lo = (int)(sr / 400), hi = (int)(sr / 62), wide = (int)(sr * 0.016f), hop = FRAME / DOWN, L = hi - lo + 1, S = L + 1;      /* state L = no voice */
  float *y = many((size_t)m + 1, 4), *like = many((size_t)T * (size_t)L, 4), *score = many((size_t)T * (size_t)S, 4); int *from = many((size_t)T * (size_t)S, sizeof(int));
  double l1 = 0, l2 = 0; float a = 1 - expf(-6.2832f * 900 / (float)rate);
  for (int i = 0; i < n; i++) { l1 += a * (x[i] - l1); l2 += a * (l1 - l2); if (i % DOWN == 0 && i / DOWN < m) y[i / DOWN] = (float)l2; }
  for (int t = 0; t < T; t++) for (int k = 0; k < L; k++) { int lag = lo + k, c = t * hop; like[t * L + k] = b->level[t] < b->top * 0.012f ? 0 : alike(y, m, c - lag / 2, c - lag / 2 + lag, wide > lag * 3 / 4 ? wide : lag * 3 / 4); }
  for (int t = 0; t < T; t++) for (int k = 0; k <= L; k++) {
    float here = k == L ? 0.48f : like[t * L + k] - 0.0011f * (float)k; if (t == 0) { score[k] = here; continue; }
    float best = -1e9f; int bi = 0; const float *p = score + (t - 1) * S;
    if (k == L) { for (int j = 0; j <= L; j++) { float v = p[j] - (j == L ? 0 : 0.22f); if (v > best) { best = v; bi = j; } } }
    else {
      int u = k - (lo + k) / 6 - 1, z = k + (lo + k) / 6 + 1; u = u < 0 ? 0 : u; z = z >= L ? L - 1 : z;
      for (int j = u; j <= z; j++) { float v = p[j] - 2.2f * fabsf(logf((float)(lo + j) / (float)(lo + k))); if (v > best) { best = v; bi = j; } }
      if (p[L] - 0.22f > best) { best = p[L] - 0.22f; bi = L; }
    }
    score[t * S + k] = best + here; from[t * S + k] = bi;
  }
  int k = 0; float best = -1e9f; for (int j = 0; j <= L; j++) if (score[(T - 1) * S + j] > best) { best = score[(T - 1) * S + j]; k = j; }
  for (int t = T - 1; t >= 0; t--) {
    if (k < L) {      /* between two lags: the top of a parabola */
      float p = k > 0 ? like[t * L + k - 1] : 0, c = like[t * L + k], q = k < L - 1 ? like[t * L + k + 1] : 0, u = p - 2 * c + q, o = fabsf(u) > 1e-6f ? 0.5f * (p - q) / u : 0;
      o = o > 0.5f ? 0.5f : o < -0.5f ? -0.5f : o; b->period[t] = ((float)(lo + k) + o) * DOWN;
    }
    k = from[t * S + k];
  }
  free(y); free(like); free(score); free(from);
}

static Bend bend_look(const float *x, int n) {
  Bend b; memset(&b, 0, sizeof b); b.x = x; b.n = n; int T = b.frames = n / FRAME + 1; b.level = many((size_t)T, 4); b.period = many((size_t)T, 4);
  for (int t = 0; t < T; t++) { double e = 0; int c = t * FRAME; for (int i = -240; i < 240; i++) if (c + i >= 0 && c + i < n) e += x[c + i] * x[c + i]; b.level[t] = (float)sqrt(e / 480); if (b.level[t] > b.top) b.top = b.level[t]; }
  b.quiet = b.top * 0.02f; bend_periods(&b);
  float *f = many((size_t)T, 4); int nf = 0; for (int t = 0; t < T; t++) if (b.period[t] > 0) f[nf++] = (float)rate / b.period[t];
  qsort(f, (size_t)nf, sizeof(float), by_size); b.middle = nf ? f[nf / 2] : 150; free(f);
  /* marks: one in every period where there is voice, every 5 ms elsewhere */
  int cap = n / 40 + 8, M = 0, pos = 0; int *mk = b.mark = many((size_t)cap, sizeof(int)); char *vo = b.voiced = many((size_t)cap, 1);
  while (pos < n && M < cap - 2) {
    int t = pos / FRAME; if (t >= T) break;
    if (b.period[t] <= 0) { mk[M++] = pos; pos += FRAME; continue; }
    int e = t; while (e < T && b.period[e] > 0) e++;
    int z = e * FRAME < n ? e * FRAME : n, was = pos, P = (int)b.period[t], q = pos; float high = 0;      /* the first mark: the strongest point of the first period and a half */
    for (int i = pos; i < pos + P * 3 / 2 && i < z; i++) if (fabsf(x[i]) > high) { high = fabsf(x[i]); q = i; }
    if (q - pos > P) mk[M++] = pos;
    while (q < z && M < cap - 2) {
      mk[M] = q; vo[M++] = 1; int tt = q / FRAME; float pp = tt < T && b.period[tt] > 0 ? b.period[tt] : (float)P; P = (int)(pp + 0.5f);
      int s = P / 6, bi = q + P; float best = -2; for (int d = -s; d <= s; d++) { float r = alike(x, n, q, q + P + d, P * 2 / 3) - 0.15f * fabsf((float)d) / (float)P; if (r > best) { best = r; bi = q + P + d; } }
      q = bi;
    }
    pos = M && mk[M - 1] >= z ? mk[M - 1] + FRAME : z; if (pos <= was) pos = was + FRAME;
  }
  b.gap = many((size_t)M + 1, 4); for (int i = 0; i < M; i++) b.gap[i] = i + 1 < M ? (float)(mk[i + 1] - mk[i]) : FRAME;
  b.marks = M; return b;
}
static void bend_free(Bend *b) { free(b->level); free(b->period); free(b->gap); free(b->mark); free(b->voiced); memset(b, 0, sizeof *b); }

static float *bend_make(const Bend *b, float tempo, float pitch, float range, int keep, int late, float faster, size_t *count) {
  const float *x = b->x; int n = b->n, M = b->marks, room = (int)((float)n / (tempo < 1 ? tempo : 1) * 1.3f) + rate; float *out = many((size_t)room, 4);
  int O = (int)((float)n / tempo * pitch * 2 / 40) + 64, N = 0, a = 0, last = -1, rev = 0, end = 0; int *at = many((size_t)O, sizeof(int)), *of = many((size_t)O, sizeof(int)); char *back = many((size_t)O, 1); double to = 0, ti = 0;
  while (M > 0 && ti < n && N < O && to < room - 1) {      /* which mark is heard at which moment */
    while (a + 1 < M && fabs(b->mark[a + 1] - ti) <= fabs(b->mark[a] - ti)) a++;
    int t = (int)(ti / FRAME); if (t >= b->frames) t = b->frames - 1;
    float step = b->gap[a]; if (b->voiced[a] && b->period[t] > 0) step = (float)rate / (b->middle * pitch * powf((float)rate / b->gap[a] / b->middle, range));
    rev = !b->voiced[a] && a == last ? !rev : 0;      /* the same noise twice sounds like a tone: every second time backwards */
    at[N] = (int)(to + .5); of[N] = a; back[N++] = (char)rev; last = a; to += step; if (step < 8) step = 8; ti += step * (keep && b->level[t] < b->quiet ? 1.f : ti >= late ? tempo * faster : tempo);
  }
  for (int k = 0; k < N; k++) {
    int m = of[k], c = at[k], l = k ? c - at[k - 1] : 1, r = k + 1 < N ? at[k + 1] - c : FRAME, il = m ? b->mark[m] - b->mark[m - 1] : l, ir = m + 1 < M ? b->mark[m + 1] - b->mark[m] : r;
    l = il < l ? il : l; r = ir < r ? ir : r; l = l < 1 ? 1 : l; r = r < 1 ? 1 : r;
    for (int i = -l + 1; i < r; i++) {
      int u = back[k] ? b->mark[m] - i : b->mark[m] + i, v = c + i; if (u < 0 || u >= n || v < 0 || v >= room) continue;
      out[v] += x[u] * (0.5f + 0.5f * cosf(3.14159265f * (float)i / (float)(i < 0 ? l : r))); if (v > end) end = v;
    }
  }
  free(at); free(of); free(back); *count = (size_t)end; return out;
}
#endif
