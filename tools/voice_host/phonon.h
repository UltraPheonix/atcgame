/* The second set of voices: Phonon 31M (Gradium, Apache 2.0) on the ONNX Runtime that lies beside the engine anyway. Whole lines, no playing while it is being made.
 *
 *   int ph_load(dir, threads)      dir holds text.onnx, sound.onnx and tables.bin (tools/voice_host/phonon_pack.py). 0 = not there or not usable; the reason is in the log
 *   ph.voices, ph.name[v]
 *   float *ph_speak(voice, text, seed, &count, &ended)      24 kHz, to be freed; NULL = the engine failed. ended = 0: no end was found, the line cannot be used
 *
 * The text becomes word pieces, 125 rows describe the voice, and then one row makes 80 ms of sound after the other: a point in 32 dimensions, drawn with a
 * little chance (the same seed gives the same line for ever), until the model says that the line is over. sound.onnx turns four of them into 320 ms. */
#ifndef PHONON_H
#define PHONON_H
#include "onnxruntime/onnxruntime_c_api.h"

#define PH_LAYERS 6
#define PH_HEADS 8
#define PH_PART 64                    /* K and V of one head */
#define PH_BLOCKS (PH_LAYERS * PH_HEADS)
#define PH_DIM 512
#define PH_POINT 32
#define PH_ROWS 125                   /* rows that describe a voice */
#define PH_KEEP 10                    /* so many voices stay ready to speak, 3 MB each */
#define PH_WARMTH 0.3                 /* how much chance: 0 = none */
#define PH_OVER 4.0f                  /* above this the line is over */
#define PH_STATES 13

typedef struct { int voice; long used; float *k, *v; } Ready;
static struct {
  const OrtApi *o; OrtEnv *env; OrtMemoryInfo *mem; OrtSession *text, *sound; int voices, pieces; char (*name)[24];
  float bos[PH_POINT], cond[PH_DIM], *in; uint16_t *embed, *rows; char **piece; float *score; int *sorted; int longest; float unknown;
  float *k, *v; int cap, at; Ready ready[PH_KEEP]; long clock; unsigned char *file;
} ph;

static int ph_ok(OrtStatus *s) { if (!s) return 1; fprintf(stderr, "phonon: %s\n", ph.o->GetErrorMessage(s)); ph.o->ReleaseStatus(s); return 0; }

/* ---------------------------------------------------------------- word pieces */
static int by_piece(const void *a, const void *b) { return strcmp(ph.piece[*(const int *)a], ph.piece[*(const int *)b]); }
static int find_piece(const char *s, int n) {
  int lo = 0, hi = ph.pieces - 1;
  while (lo <= hi) { int m = (lo + hi) / 2, i = ph.sorted[m], c = strncmp(ph.piece[i], s, (size_t)n); if (!c && ph.piece[i][n]) c = 1; if (!c) return i; if (c < 0) lo = m + 1; else hi = m - 1; }
  return -1;
}
/* The likeliest way to cut one word (it begins with the sign for a space). Returns how many pieces it wrote. */
static int cut_word(const char *w, int *out, int room) {
  int n = (int)strlen(w), k = 0; if (n > 250) n = 250;
  double best[256]; int from[256], id[256]; for (int i = 0; i <= n; i++) best[i] = -1e18; best[0] = 0;
  for (int i = 0; i < n; i++) for (int j = i + 1; j <= n && j <= i + ph.longest; j++) {
    int p = find_piece(w + i, j - i); if (p < 0 && j > i + 1) continue;
    double x = best[i] + (p < 0 ? ph.unknown : ph.score[p]); if (x > best[j]) { best[j] = x; from[j] = i; id[j] = p; }
  }
  int back[256], m = 0; for (int j = n; j > 0; j = from[j]) back[m++] = j;
  while (m-- > 0 && k < room) { int j = back[m]; if (id[j] < 0) { char b[8]; snprintf(b, sizeof b, "<0x%02X>", (unsigned char)w[from[j]]); id[j] = find_piece(b, 6); } out[k++] = id[j] < 0 ? 0 : id[j]; }
  return k;
}
static int cut_text(const char *t, int *out, int room) {
  int k = 0; char w[256];
  while (*t) {
    while (*t == ' ') t++;
    if (!*t) break;
    int n = (int)strcspn(t, " "), m = n < 240 ? n : 240; memcpy(w, "\xE2\x96\x81", 3); memcpy(w + 3, t, (size_t)m); w[3 + m] = 0; t += n; k += cut_word(w, out + k, room - k);
  }
  return k;
}

/* ---------------------------------------------------------------- numbers */
static float half(uint16_t h) {
  int e = h >> 10 & 31, m = h & 1023; float v = e ? ldexpf((float)(1024 + m), e - 25) : ldexpf((float)m, -24);
  return h & 0x8000 ? -v : v;
}
static uint64_t ph_next(uint64_t *s) { uint64_t z = (*s += 0x9E3779B97F4A7C15ull); z = (z ^ z >> 30) * 0xBF58476D1CE4E5B9ull; z = (z ^ z >> 27) * 0x94D049BB133111EBull; return z ^ z >> 31; }
static void ph_chance(uint64_t *s, float *o) {
  for (int i = 0; i < PH_POINT; i += 2) {
    double u = ((double)(ph_next(s) >> 11) + 1) / 9007199254740993.0, a = 2 * M_PI * (double)(ph_next(s) >> 11) / 9007199254740992.0, r = sqrt(-2 * log(u) * PH_WARMTH);
    o[i] = (float)(r * cos(a)); o[i + 1] = (float)(r * sin(a));
  }
}
static void turns(int from, int n, float *c, float *s) {      /* where in the line a row stands */
  for (int i = 0; i < n; i++) for (int d = 0; d < 32; d++) { double x = (from + i) / pow(10000.0, d / 32.0); c[i * 32 + d] = (float)cos(x); s[i * 32 + d] = (float)sin(x); }
}

/* ---------------------------------------------------------------- the two networks */
static OrtValue *tensor(float *p, size_t n, const int64_t *shape, size_t dims) { OrtValue *v = NULL; ph_ok(ph.o->CreateTensorWithDataAsOrtValue(ph.mem, p, n * sizeof(float), shape, dims, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &v)); return v; }
static int ph_run(OrtSession *s, const char *const *in, OrtValue **iv, int n, const char *const *out, OrtValue **ov, int m) {
  int ok = 1; for (int i = 0; i < n; i++) if (!iv[i]) ok = 0;
  for (int i = 0; i < m; i++) ov[i] = NULL;
  ok = ok && ph_ok(ph.o->Run(s, NULL, in, (const OrtValue *const *)iv, (size_t)n, out, (size_t)m, ov));
  for (int i = 0; i < n; i++) if (iv[i]) ph.o->ReleaseValue(iv[i]);
  return ok;
}
static float *data_of(OrtValue *v) { void *p = NULL; return v && ph_ok(ph.o->GetTensorMutableData(v, &p)) ? p : NULL; }

static void ph_room(int n) {          /* the memory of the line grows with it */
  if (n <= ph.cap) return;
  int cap = (n + 127) / 64 * 64; size_t row = PH_PART * sizeof(float); float *k = need(calloc((size_t)(PH_BLOCKS * cap), row)), *v = need(calloc((size_t)(PH_BLOCKS * cap), row));
  for (int b = 0; b < PH_BLOCKS && ph.at; b++) { memcpy(k + b * cap * PH_PART, ph.k + b * ph.cap * PH_PART, (size_t)ph.at * row); memcpy(v + b * cap * PH_PART, ph.v + b * ph.cap * PH_PART, (size_t)ph.at * row); }
  free(ph.k); free(ph.v); ph.k = k; ph.v = v; ph.cap = cap;
}
/* One or many rows. next (32 numbers) and over may be NULL. */
static int ph_rows(float *emb, int n, float *chance, float *next, float *over) {
  static const char *const in[] = {"emb", "cos", "sin", "mask", "k_all_in", "v_all_in", "noise"}, *const out[] = {"k_new", "v_new", "next_latent", "eos"};
  ph_room(ph.at + n); int wide = ph.cap + n; float none[PH_POINT] = {0};
  float *c = need(malloc(sizeof(float) * 32 * (size_t)n)), *s = need(malloc(sizeof(float) * 32 * (size_t)n)), *mask = need(malloc(sizeof(float) * (size_t)n * (size_t)wide)); turns(ph.at, n, c, s);
  for (int i = 0; i < n; i++) for (int j = 0; j < wide; j++) mask[i * wide + j] = j < ph.at || (j >= ph.cap && j - ph.cap <= i) ? 0.0f : -1e4f;
  int64_t e[] = {1, n, PH_DIM}, r[] = {1, 1, n, 32}, m[] = {1, 1, n, wide}, kv[] = {PH_LAYERS, PH_HEADS, ph.cap, PH_PART}, z[] = {1, PH_POINT}; size_t all = (size_t)(PH_BLOCKS * ph.cap * PH_PART);
  OrtValue *iv[] = {tensor(emb, (size_t)n * PH_DIM, e, 3), tensor(c, (size_t)n * 32, r, 4), tensor(s, (size_t)n * 32, r, 4), tensor(mask, (size_t)n * (size_t)wide, m, 4), tensor(ph.k, all, kv, 4), tensor(ph.v, all, kv, 4), tensor(chance ? chance : none, PH_POINT, z, 2)}, *ov[4];
  int ok = ph_run(ph.text, in, iv, 7, out, ov, 4); float *k = ok ? data_of(ov[0]) : NULL, *v = ok ? data_of(ov[1]) : NULL, *p = ok ? data_of(ov[2]) : NULL, *o = ok ? data_of(ov[3]) : NULL;
  ok = k && v && p && o;
  if (ok) {
    for (int b = 0; b < PH_BLOCKS; b++) { size_t row = sizeof(float) * PH_PART * (size_t)n; memcpy(ph.k + (b * ph.cap + ph.at) * PH_PART, k + b * n * PH_PART, row); memcpy(ph.v + (b * ph.cap + ph.at) * PH_PART, v + b * n * PH_PART, row); }
    if (next) memcpy(next, p, sizeof(float) * PH_POINT);
    if (over) *over = *o;
    ph.at += n;
  }
  for (int i = 0; i < 4; i++) if (ov[i]) ph.o->ReleaseValue(ov[i]);
  free(c); free(s); free(mask); return ok;
}
static int ph_voice(int voice) {      /* the memory begins with whoever speaks */
  Ready *r = &ph.ready[0]; size_t row = sizeof(float) * PH_ROWS * PH_PART; for (int i = 0; i < PH_KEEP; i++) { if (ph.ready[i].k && ph.ready[i].voice == voice) { r = &ph.ready[i]; break; } if (ph.ready[i].used < r->used) r = &ph.ready[i]; }
  r->used = ++ph.clock; ph.at = 0; ph_room(PH_ROWS + 1);
  if (!r->k || r->voice != voice) {
    float *e = need(malloc(sizeof(float) * PH_ROWS * PH_DIM)); const uint16_t *h = ph.rows + (size_t)voice * PH_ROWS * PH_DIM; for (int i = 0; i < PH_ROWS * PH_DIM; i++) e[i] = half(h[i]);
    int ok = ph_rows(e, PH_ROWS, NULL, NULL, NULL); free(e); if (!ok) return 0;
    if (!r->k) { r->k = need(malloc(row * PH_BLOCKS)); r->v = need(malloc(row * PH_BLOCKS)); }
    r->voice = voice; for (int b = 0; b < PH_BLOCKS; b++) { memcpy(r->k + b * PH_ROWS * PH_PART, ph.k + b * ph.cap * PH_PART, row); memcpy(r->v + b * PH_ROWS * PH_PART, ph.v + b * ph.cap * PH_PART, row); }
    return 1;
  }
  for (int b = 0; b < PH_BLOCKS; b++) { memcpy(ph.k + b * ph.cap * PH_PART, r->k + b * PH_ROWS * PH_PART, row); memcpy(ph.v + b * ph.cap * PH_PART, r->v + b * PH_ROWS * PH_PART, row); }
  ph.at = PH_ROWS; return 1;
}
static float *ph_sound(float *points, int n) {      /* n points of 80 ms -> n * 1920 samples */
  static const struct { const char *in, *out; int64_t d[4]; } st[PH_STATES] = {{"up_partial", "up_partial_out", {1, 512, 16}}, {"c0_prev", "c0_prev_out", {1, 512, 6}}, {"t2_partial", "t2_partial_out", {1, 256, 6}}, {"r3_prev", "r3_prev_out", {1, 256, 2}},
    {"t5_partial", "t5_partial_out", {1, 128, 5}}, {"r6_prev", "r6_prev_out", {1, 128, 2}}, {"t8_partial", "t8_partial_out", {1, 64, 4}}, {"r9_prev", "r9_prev_out", {1, 64, 2}}, {"c11_prev", "c11_prev_out", {1, 64, 2}},
    {"k0", "k0_out", {1, 8, 250, 64}}, {"v0", "v0_out", {1, 8, 250, 64}}, {"k1", "k1_out", {1, 8, 250, 64}}, {"v1", "v1_out", {1, 8, 250, 64}}};
  const char *in[4 + PH_STATES] = {"latent", "cos", "sin", "mask"}, *out[1 + PH_STATES] = {"pcm"}; float *s[PH_STATES]; size_t size[PH_STATES]; int ok = 1;
  for (int i = 0; i < PH_STATES; i++) { in[4 + i] = st[i].in; out[1 + i] = st[i].out; size[i] = (size_t)(st[i].d[1] * st[i].d[2] * (st[i].d[3] ? st[i].d[3] : 1)); s[i] = need(calloc(size[i], sizeof(float))); }
  float *pcm = need(malloc(sizeof(float) * 1920 * (size_t)(n + 4))), *c = need(malloc(sizeof(float) * 64 * 32)), *z = need(malloc(sizeof(float) * 64 * 32)), *mask = need(malloc(sizeof(float) * 64 * 314)), four[4 * PH_POINT];
  for (int i = 0; i < n && ok; i += 4) {
    for (int q = 0; q < 4; q++) memcpy(four + q * PH_POINT, points + (i + q < n ? i + q : n - 1) * PH_POINT, sizeof(float) * PH_POINT);
    turns(i * 16, 64, c, z); for (int a = 0; a < 64; a++) for (int j = 0; j < 314; j++) mask[a * 314 + j] = j > a && j <= 250 + a && i * 16 + j >= 250 ? 0.0f : -1e4f;
    int64_t l[] = {1, 4, PH_POINT}, r[] = {1, 1, 64, 32}, m[] = {1, 1, 64, 314}; OrtValue *iv[4 + PH_STATES] = {tensor(four, 4 * PH_POINT, l, 3), tensor(c, 64 * 32, r, 4), tensor(z, 64 * 32, r, 4), tensor(mask, 64 * 314, m, 4)}, *ov[1 + PH_STATES];
    for (int k = 0; k < PH_STATES; k++) iv[4 + k] = tensor(s[k], size[k], st[k].d, st[k].d[3] ? 4 : 3);
    ok = ph_run(ph.sound, in, iv, 4 + PH_STATES, out, ov, 1 + PH_STATES);
    for (int k = 0; k <= PH_STATES; k++) { float *p = ok ? data_of(ov[k]) : NULL; if (!p) ok = 0; else if (k) memcpy(s[k - 1], p, size[k - 1] * sizeof(float)); else memcpy(pcm + i * 1920, p, sizeof(float) * 7680); }
    for (int k = 0; k <= PH_STATES; k++) if (ov[k]) ph.o->ReleaseValue(ov[k]);
  }
  for (int i = 0; i < PH_STATES; i++) free(s[i]);
  free(c); free(z); free(mask); if (!ok) { free(pcm); return NULL; }
  return pcm;
}

static float *ph_speak(int voice, const char *text, uint64_t seed, size_t *count, int *ended) {
  int piece[512], n = cut_text(text, piece, 512), words = 1, more = -1, k = 0; *ended = 0; *count = 0; if (n < 1 || !ph_voice(voice)) return NULL;
  for (const char *c = text; *c; c++) words += *c == ' ';
  float *e = need(malloc(sizeof(float) * PH_DIM * (size_t)n));
  for (int i = 0; i < n; i++) for (int d = 0; d < PH_DIM; d++) { union { uint32_t u; float f; } b = {.u = (uint32_t)ph.embed[piece[i] * PH_DIM + d] << 16}; e[i * PH_DIM + d] = b.f; }
  int ok = ph_rows(e, n, NULL, NULL, NULL); free(e); if (!ok) return NULL;
  int most = 40 + words * 11; float *points = need(malloc(sizeof(float) * PH_POINT * (size_t)most)), row[PH_DIM], chance[PH_POINT], last[PH_POINT], over = 0; memcpy(last, ph.bos, sizeof last);      /* nobody needs 0.9 s for a word */
  uint64_t dice = seed * 0xD1342543DE82EF95ull + 0x632BE59BD9B4E019ull;
  while (k < most && more != 0) {
    for (int d = 0; d < PH_DIM; d++) { float v = ph.cond[d]; for (int i = 0; i < PH_POINT; i++) v += ph.in[d * PH_POINT + i] * last[i]; row[d] = v; }
    ph_chance(&dice, chance); if (!ph_rows(row, 1, chance, last, &over)) { free(points); return NULL; }
    memcpy(points + k++ * PH_POINT, last, sizeof last);
    if (more > 0) more--; else if (over > PH_OVER) more = words <= 4 ? 3 : 1;
  }
  *ended = more == 0; float *pcm = ph_sound(points, k); free(points); if (pcm) *count = (size_t)k * 1920; return pcm;
}

/* ---------------------------------------------------------------- start */
#ifdef _WIN32
#define ORT_PATH(s) W(s)
#else
#define ORT_PATH(s) (s)
#define ph_library() OrtGetApiBase()
#endif
static int ph_tables(const char *path) {
  FILE *f = fopen(path, "rb"); if (!f) return 0;
  fseek(f, 0, SEEK_END); long size = ftell(f); fseek(f, 0, SEEK_SET); unsigned char *b = need(malloc((size_t)size + 1)); size_t got = fread(b, 1, (size_t)size, f); fclose(f); uint32_t h[4]; ph.file = b;
  if (got != (size_t)size || size < 24 || memcmp(b, "HTVOICE1", 8)) return 0;
  memcpy(h, b + 8, 16); ph.pieces = (int)h[0]; ph.voices = (int)h[1]; size_t vocab = h[2], at = 24;      /* h[3] = 0 */
  if (h[0] < 100 || h[0] > 100000 || h[1] < 1 || h[1] > 500 || (size_t)size != 24 + (size_t)4 * (PH_POINT + PH_DIM + PH_DIM * PH_POINT) + (size_t)4 * h[0] + (size_t)2 * PH_DIM * h[0] + (size_t)24 * h[1] + (size_t)2 * PH_ROWS * PH_DIM * h[1] + vocab) return 0;
  memcpy(ph.bos, b + at, sizeof ph.bos); at += sizeof ph.bos; memcpy(ph.cond, b + at, sizeof ph.cond); at += sizeof ph.cond;
  ph.in = (float *)(void *)(b + at); at += (size_t)4 * PH_DIM * PH_POINT; ph.score = (float *)(void *)(b + at); at += (size_t)4 * h[0]; ph.embed = (uint16_t *)(void *)(b + at); at += (size_t)2 * PH_DIM * h[0];
  ph.name = (char (*)[24])(b + at); at += (size_t)24 * h[1]; ph.rows = (uint16_t *)(void *)(b + at); at += (size_t)2 * PH_ROWS * PH_DIM * h[1]; b[size] = 0;
  ph.piece = need(malloc(sizeof(char *) * h[0])); ph.sorted = need(malloc(sizeof(int) * h[0])); ph.unknown = 0;
  for (int i = 0; i < ph.pieces; i++) { if (at >= (size_t)size) return 0; ph.piece[i] = (char *)b + at; int n = (int)strlen(ph.piece[i]); at += (size_t)n + 1; if (n > ph.longest) ph.longest = n; if (ph.score[i] < ph.unknown) ph.unknown = ph.score[i]; ph.sorted[i] = i; }
  ph.unknown -= 10; qsort(ph.sorted, (size_t)ph.pieces, sizeof(int), by_piece); return 1;
}
static int ph_load(const char *dir, int threads) {
  char p[3][2300]; static const char *const names[] = {"text.onnx", "sound.onnx", "tables.bin"}; double t0 = now_ms();
  for (int i = 0; i < 3; i++) { snprintf(p[i], sizeof p[i], "%s/%s", dir, names[i]); if (access(p[i], R_OK) != 0) { fprintf(stderr, "no phonon voices: %s is not there\n", p[i]); return 0; } }
  const OrtApiBase *base = ph_library(); ph.o = base ? base->GetApi(ORT_API_VERSION) : NULL; if (!ph.o) { fprintf(stderr, "no phonon voices: this onnxruntime is too old\n"); return 0; }
  if (!ph_tables(p[2])) { fprintf(stderr, "no phonon voices: %s is damaged\n", p[2]); ph.voices = 0; return 0; }
  OrtSessionOptions *so = NULL; int ok = ph_ok(ph.o->CreateEnv(ORT_LOGGING_LEVEL_WARNING, "voices", &ph.env)) && ph_ok(ph.o->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &ph.mem)) && ph_ok(ph.o->CreateSessionOptions(&so))
    && ph_ok(ph.o->SetIntraOpNumThreads(so, threads)) && ph_ok(ph.o->SetInterOpNumThreads(so, 1)) && ph_ok(ph.o->DisableMemPattern(so)) && ph_ok(ph.o->DisableCpuMemArena(so)) && ph_ok(ph.o->AddSessionConfigEntry(so, "session.intra_op.allow_spinning", "0"))
    && ph_ok(ph.o->CreateSession(ph.env, ORT_PATH(p[0]), so, &ph.text)) && ph_ok(ph.o->CreateSession(ph.env, ORT_PATH(p[1]), so, &ph.sound));
  if (so) ph.o->ReleaseSessionOptions(so);
  if (!ok) { ph.voices = 0; return 0; }
  fprintf(stderr, "phonon: %d voices after %.0f ms\n", ph.voices, now_ms() - t0); return 1;
}
#endif
