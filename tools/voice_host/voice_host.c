/* voice_host: keeps the speech model loaded and turns lines of text into clips for the game (radio/voice_host.gd).
 *
 *   voice_host --model DIR --out DIR [--words FILE] [--phonon DIR [--spelling FILE]] [--threads N] [--nice N] [--log FILE] [--receipts] [--finish]
 *   voice_host --model DIR --phones [--words FILE]      reads "speaker text", writes the sounds; needs no speech engine
 *
 * One order a line on standard input, fields separated by tabs, UTF-8:
 *   say KEY PRIO SPEAKER TEMPO PITCH RANGE BREATH PAUSES TEXT      makes DIR/KEY.wav. Lower PRIO first; a long text makes way for an urgent one between two sentences.
 *       SPEAKER = 0..53 of Kokoro, or 16/3/7: voice 3 of Phonon with the seed 7, and Kokoro's 16 if that goes wrong.
 *       BREATH = how loud a {breath} is, 0.03 on a radio. PAUSES = "0.10:0.25", the shortest and the longest pause between two groups of words, "0:0" = as they come.
 *       PITCH 1.25 = a quarter higher with the same colour, RANGE 1.10 = the melody a tenth wider. 1 and 1 leave the voice alone (bend.h).
 *   drop KEY                             forgets a line that is not needed any more
 *   ping WORD, quit
 * Answers on standard output:
 *   ready PROTOCOL SPEAKERS RATE LOAD_MS VOICES_OF_PHONON          part KEY N OF          done KEY SECONDS WORK_MS WAIT_MS          fail KEY REASON          pong WORD
 *   got BYTES                            with --receipts: how much was read. The game on Windows writes no more than fits into the pipe (radio/voice_host.gd)
 *
 * It ends when standard input closes, when the program that started it is gone, or on "quit". It never uses the network, never starts
 * another program, and writes only DIR/KEY.wav (first as KEY.part.wav, so that a half written clip is never seen) and the log.
 * The same program on the Mac, on Linux and on Windows; what Windows does differently is in win.h. */
#define _GNU_SOURCE
#define _DARWIN_C_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <pthread.h>
#ifdef __APPLE__
#include <mach/mach.h>
#include <malloc/malloc.h>
#endif
#ifdef __GLIBC__
#include <malloc.h>
#endif
#include <signal.h>
#include <stdarg.h>
#include <strings.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>
#include "sherpa-onnx/c-api/c-api.h"
#ifdef _WIN32
#include "win.h"
#else
#include <poll.h>
#include <sys/resource.h>
#endif
#include "words.h"

#define PROTOCOL 2
#define LINE_MAX_BYTES 16384
#define MAX_PIECES 2048
#ifndef MAX_TOKENS
#define MAX_TOKENS 160          /* sounds in one go. Kokoro takes 510, but its memory grows with the longest one and is never given back; shorter ones also let an urgent line pass */
#endif
#define SPLIT_AT 150            /* a sentence that ends after this many sounds begins a new run */
#define JOBS_MAX 256
#define MB_IDLE 570             /* the engine keeps every piece of memory it ever needed. Above this it is started afresh as soon as nobody has waited for a moment, */
#define MB_BUSY 620             /* above this before a line that is not urgent, */
#define MB_MOST 670             /* above this before any line */
#define MB_FRESH 450            /* what it needs when it has just been started. If that is more on some computer, the three limits move up by as much, or it would start again and again */
#define HEAD 56
#define TAKES 4                 /* so often a line is tried with a voice of phonon.h */
#define SYLLABLES 4.4           /* a second at tempo 1, pauses included: as fast as Kokoro at tempo 1 */
#define SLOWEST 2.2             /* syllables a second without pauses: outside of this words were left out or said twice */
#define FASTEST 9.0
#define KEEP_MS 300000          /* Kokoro stays loaded so long after a line for one of its own voices */
#define RADIO_LOSS -3.7         /* what the average voice loses between 300 and 3000 Hz, in dB */
#define LEVEL_LUFS -23.0        /* every clip is equally loud; voices.gd adds what is missing to its own level */

typedef struct { int32_t *codes; int n, cap; } Codes;
typedef struct { double at; double pause; int breath; } Mark;          /* at = share of the run (0..1) where the pause belongs */
typedef struct { Codes c; char *text; Mark mark[32]; int marks; double weight; double gap, own; } Run;      /* c for Kokoro, text for Phonon */
typedef struct Job {
  char key[65], *line; int prio, speaker, voice, stop; uint64_t seed; double tempo, pitch, range, breath, rest_lo, rest_hi, t_in, work; long seq;
  Run *run; int runs, done; float *pcm; size_t n, cap; struct Job *next;
} Job;

static Words words;
static const SherpaOnnxOfflineTts *tts;
static SherpaOnnxOfflineTtsConfig setup;
static int rate = 24000, speakers = 54, out_fd = 1, finish = 0, receipts = 0;
static char out_dir[2048];
static Job *jobs; static long seq; static int job_count, closing;
static Job *current;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER, out_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t wake = PTHREAD_COND_INITIALIZER;

static double now_ms(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
static void answer(const char *fmt, ...) {
  char b[512]; va_list a; va_start(a, fmt); int n = vsnprintf(b, sizeof b - 1, fmt, a); va_end(a);
  if (n < 0) return;
  if (n > (int)sizeof b - 2) n = (int)sizeof b - 2;
  b[n++] = '\n';
  pthread_mutex_lock(&out_lock);
  for (int at = 0; at < n;) { ssize_t w = write(out_fd, b + at, (size_t)(n - at)); if (w <= 0) { if (w < 0 && errno == EINTR) continue; _exit(3); } at += (int)w; }
  pthread_mutex_unlock(&out_lock);
}
static void *need(void *p) { if (!p) { fprintf(stderr, "out of memory\n"); _exit(4); } return p; }

#include "shape.h"
#include "bend.h"

/* ---------------------------------------------------------------- text -> runs of sounds */
static int is_british(int speaker) { return (speaker >= 20 && speaker <= 27) || (speaker >= 31 && speaker <= 34); }      /* Indian English follows the British one */
static void put_code(Codes *c, int v) { if (c->n == c->cap) c->codes = need(realloc(c->codes, sizeof(int32_t) * (size_t)(c->cap = c->cap ? c->cap * 2 : 128))); c->codes[c->n++] = v; }
static void put_text(Codes *c, const char *s) { while (*s) put_code(c, utf8_next(&s)); }
static double weigh(const char *s) { double w = 0; while (*s) { int c = utf8_next(&s); w += c == 0x2C8 || c == 0x2CC || c == 0x2D0 ? 0.25 : strchr("AIOQWY", c < 128 ? c : 1) ? 1.7 : 1.0; } return w; }
static void log_unknown(const char *w) { fprintf(stderr, "spelled by rule: %s\n", w); }

static Run *new_run(Job *j) { j->run = need(realloc(j->run, sizeof(Run) * (size_t)(j->runs + 1))); Run *r = &j->run[j->runs++]; memset(r, 0, sizeof *r); return r; }
static int last_sound(const Run *r) { return r->c.n ? r->c.codes[r->c.n - 1] : 0; }

/* Cuts the pieces into runs. A pause mark stays inside its run: the voice reads the whole sentence and the silence is put into the clip afterwards. */
static void build_runs(Job *j, const char *text) {
  Piece *p = need(malloc(sizeof(Piece) * MAX_PIECES)); int n = split_line(&words, text, is_british(j->speaker) ? GB : US, p, MAX_PIECES, log_unknown);
  Run *r = new_run(j);
  for (int i = 0; i < n; i++) {
    if (!p[i].s[0]) {
      if (r->marks < 32) { Mark *m = &r->mark[r->marks++]; m->at = r->weight; m->pause = p[i].pause; m->breath = p[i].breath; }
      int l = last_sound(r);                                              /* the voice must expect the pause, too */
      if (r->c.n && !strchr(",.!?;:", l < 128 ? l : 1) && l != 0x2026 && l != 0x2014 && i + 1 < n) { put_code(&r->c, ','); r->weight += 1.5; r->mark[r->marks - 1].at = r->weight; }
      continue;
    }
    if (r->c.n && !(i > 0 && p[i - 1].glue)) put_code(&r->c, ' ');
    put_text(&r->c, p[i].s); r->weight += weigh(p[i].s);
    if (p[i].punct) { put_code(&r->c, p[i].punct == '-' ? 0x2014 : p[i].punct == '~' ? 0x2026 : p[i].punct); r->weight += strchr(".!?", p[i].punct) ? 5.0 : 2.5; }
    int full = p[i].punct && strchr(".!?", p[i].punct) != NULL;
    if (i + 1 < n && ((full && r->c.n >= SPLIT_AT) || (p[i].punct && r->c.n >= MAX_TOKENS - 60) || r->c.n >= MAX_TOKENS)) { r->gap = full ? 0.30 : 0.12; r = new_run(j); }
  }
  int l = last_sound(r); if (r->c.n && !strchr(".!?", l < 128 ? l : 1)) put_code(&r->c, '.');      /* without a full stop the last sound is swallowed */
  while (j->runs > 1 && !j->run[j->runs - 1].c.n) { free(j->run[j->runs - 1].c.codes); j->runs--; }
  free(p);
}
static void free_runs(Job *j) { for (int i = 0; i < j->runs; i++) { free(j->run[i].c.codes); free(j->run[i].text); } free(j->run); j->run = NULL; j->runs = j->done = 0; j->n = 0; }
static void free_job(Job *j) { free_runs(j); free(j->pcm); free(j->line); free(j); }
#include "plain.h"
#include "phonon.h"

/* ---------------------------------------------------------------- sound */
static void grow(Job *j, size_t n) { if (j->n + n > j->cap) j->pcm = need(realloc(j->pcm, sizeof(float) * (j->cap = (j->n + n) * 3 / 2 + 24000))); }
static void add_silence(Job *j, double sec) { size_t n = (size_t)(sec * rate); grow(j, n); memset(j->pcm + j->n, 0, n * sizeof(float)); j->n += n; }
static void add_pcm(Job *j, const float *s, size_t n) {
  grow(j, n); float *o = j->pcm + j->n; memcpy(o, s, n * sizeof(float)); j->n += n;
  size_t f = (size_t)(0.004 * rate); if (f * 2 > n) f = n / 2;
  for (size_t i = 0; i < f; i++) { float g = (float)i / (float)f; o[i] *= g; o[n - 1 - i] *= g; }
}
/* A short breath in through the mouth: soft noise that rises quickly and falls away. Hardly there: one notices when it is missing. */
static void add_breath(Job *j, double sec, float peak) {
  static uint32_t seed = 2463534242u; size_t n = (size_t)(sec * rate), lead = (size_t)(0.05 * rate); grow(j, n); float *o = j->pcm + j->n;
  double hp = 0, l1 = 0, l2 = 0, prev = 0, f = 1.0 - exp(-2 * M_PI * 3800.0 / rate), h = exp(-2 * M_PI * 700.0 / rate);
  double m = (double)(n > 2 * lead ? n - 2 * lead : 1);
  for (size_t i = 0; i < n; i++) {
    seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; double x = (double)seed / 2147483648.0 - 1.0;
    hp = h * (hp + x - prev); prev = x; l1 += f * (hp - l1); l2 += f * (l1 - l2);
    double u = i < lead || i > n - lead ? 0.0 : (double)(i - lead) / m, env = u <= 0 ? 0 : pow(sin(M_PI * pow(u, 0.62)), 1.5);
    o[i] = (float)(l2 * env * peak * j->breath);
  }
  j->n += n;
}
static double frame_rms(const float *s, size_t n) { double e = 0; for (size_t i = 0; i < n; i++) e += (double)s[i] * s[i]; return sqrt(e / (double)(n ? n : 1)); }

/* Where the voice pauses nearest to the wanted place: the middle of the quietest stretch near `want`. */
static size_t find_pause(const float *s, size_t n, double want) {
  size_t w = (size_t)(0.01 * rate), k = n / w; if (k < 4) return n;
  double best = 1e9; size_t at = (size_t)(want * (double)n), reach = (size_t)(0.45 * rate); double peak = 1e-6;
  double *e = need(malloc(sizeof(double) * k));
  for (size_t i = 0; i < k; i++) { e[i] = frame_rms(s + i * w, w); if (e[i] > peak) peak = e[i]; }
  size_t hit = at;
  for (size_t i = 1; i + 1 < k; i++) {
    size_t mid = i * w + w / 2; double off = fabs((double)mid - (double)at);
    if (off > (double)reach) continue;
    double q = 20 * log10((e[i - 1] + e[i] + e[i + 1]) / 3 / peak + 1e-5); if (q < -48) q = -48;
    q += 14.0 * off / (double)reach;
    if (q < best) { best = q; hit = mid; }
  }
  free(e);
  return hit < n ? hit : n;
}
static float trim(const float **s, size_t *n, double first, double last) {      /* what the model leaves empty at both ends. Returns the peak, 0 = nothing is there */
  size_t w = (size_t)(0.005 * rate), a = 0, b = *n; float peak = 0;
  for (size_t i = 0; i < *n; i++) if (fabsf((*s)[i]) > peak) peak = fabsf((*s)[i]);
  if (peak < 1e-4f) return 0;
  while (a + w < b && frame_rms(*s + a, w) < peak * first) a += w;
  while (b > a + w && frame_rms(*s + b - w, w) < peak * last) b -= w;
  a = a > 4 * w ? a - 4 * w : 0; b = b + 6 * w < *n ? b + 6 * w : *n; *s += a; *n = b - a; return peak;
}
static float *rests(const Job *j, const float *s, size_t *n, double *rest, float *quiet) {
  uint32_t seed = 5381; for (const char *c = j->key; *c; c++) seed = seed * 33 + (unsigned char)*c;
  double hi = j->rest_hi > 0 ? j->rest_hi : 9; return pauses(s, n, j->rest_lo, hi, j->rest_lo * 0.65 > 0.09 ? j->rest_lo * 0.65 : 0.09, seed, rest, quiet);
}
static void add_run(Job *j, Run *r, const float *s, size_t n) {
  float peak = trim(&s, &n, 0.004, 0.0025), *own = NULL; if (peak <= 0) return;
  if (j->rest_hi > 0 && j->voice < 0) s = own = rests(j, s, &n, NULL, NULL);
  size_t at = 0; double total = r->weight > 0 ? r->weight : 1;
  for (int i = 0; i < r->marks; i++) {
    Mark *m = &r->mark[i]; double x = m->at / total;
    size_t cut = x < 0.005 ? 0 : x > 0.995 ? n : find_pause(s, n, x);
    if (cut < at) cut = at;
    if (cut > at) { add_pcm(j, s + at, cut - at); at = cut; }
    if (m->breath) add_breath(j, m->pause, peak); else add_silence(j, m->pause);
  }
  if (n > at) add_pcm(j, s + at, n - at);
  free(own);
  if (r->gap > 0) add_silence(j, r->gap / j->tempo);
}

/* Loudness as the ear hears it (ITU-R BS.1770, with its pauses left out), so that no voice is louder than the next.
 * radio = 1: the same after a radio or a telephone has cut away what is below 300 and above 3000 Hz. A deep voice loses more of itself there. */
typedef struct { double b[3], a[2], z[2]; } Biquad;
static Biquad pass(double hz, int high) {
  double w = 2 * M_PI * hz / rate, c = cos(w), al = sin(w) / (2 * 0.70710678), n = 1 + al, k = high ? (1 + c) / 2 : (1 - c) / 2;
  Biquad q = {{k / n, (high ? -2 : 2) * k / n, k / n}, {-2 * c / n, (1 - al) / n}, {0, 0}};
  return q;
}
static double loudness(const float *s, size_t n, int radio) {
  double K = tan(M_PI * 1681.974450955533 / rate), Q = 0.7071752369554196, V = pow(10, 3.999843853973347 / 20), Vb = pow(V, 0.4996667741545416), d = 1 + K / Q + K * K;
  Biquad f[4] = {{{(V + Vb * K / Q + K * K) / d, 2 * (K * K - V) / d, (V - Vb * K / Q + K * K) / d}, {2 * (K * K - 1) / d, (1 - K / Q + K * K) / d}, {0, 0}}};
  K = tan(M_PI * 38.13547087602444 / rate); Q = 0.5003270373238773; d = 1 + K / Q + K * K;
  Biquad low = {{1, -2, 1}, {2 * (K * K - 1) / d, (1 - K / Q + K * K) / d}, {0, 0}}; f[1] = low; f[2] = pass(300, 1); f[3] = pass(3000, 0);
  size_t hop = (size_t)rate / 10, k = n / hop; if (k < 1) k = 1;
  double *e = need(calloc(k + 4, sizeof(double)));
  for (size_t i = 0; i < n; i++) {
    double x = s[i];
    for (int j = 0; j < (radio ? 4 : 2); j++) { Biquad *q = &f[j]; double y = q->b[0] * x + q->z[0]; q->z[0] = q->b[1] * x - q->a[0] * y + q->z[1]; q->z[1] = q->b[2] * x - q->a[1] * y; x = y; }
    if (i / hop < k) e[i / hop] += x * x;
  }
  double gate = 1e-7, mean = 0;                                             /* -70 LUFS first, then 10 dB below the mean */
  size_t blocks = k >= 4 ? k - 3 : 1, span = k >= 4 ? 4 : k;
  for (int round = 0; round < 2; round++) {
    double sum = 0; int c = 0;
    for (size_t i = 0; i < blocks; i++) { double m = 0; for (size_t q = 0; q < span; q++) m += e[i + q]; m /= (double)(span * hop); if (m > gate) { sum += m; c++; } }
    mean = c ? sum / c : 0; gate = mean * 0.1;
  }
  free(e);
  return mean > 0 ? -0.691 + 10 * log10(mean) : -120;
}
static void u32(unsigned char *p, uint32_t v) { for (int i = 0; i < 4; i++) p[i] = (unsigned char)(v >> (8 * i)); }
static const char *write_clip(Job *j) {
  double l = loudness(j->pcm, j->n, 0), more = RADIO_LOSS - (loudness(j->pcm, j->n, 1) - l); float peak = 0;
  if (more > 8) more = 8; else if (more < -8) more = -8;
  if (j->n < (size_t)rate / 20 || l < -60) return "silence";
  double g = pow(10, (LEVEL_LUFS - l) / 20);
  for (size_t i = 0; i < j->n; i++) if (fabsf(j->pcm[i]) > peak) peak = fabsf(j->pcm[i]);
  if (peak * g > 0.98) g = 0.98 / peak;
  size_t bytes = j->n * 2; unsigned char *b = need(malloc(bytes + HEAD));       /* a chunk "lvl " in front of the samples: dB to add on a radio, in hundredths */
  memcpy(b, "RIFF\0\0\0\0WAVEfmt ", 16); u32(b + 4, (uint32_t)bytes + HEAD - 8); u32(b + 16, 16); u32(b + 20, 1 | 1 << 16); u32(b + 24, (uint32_t)rate); u32(b + 28, (uint32_t)rate * 2); u32(b + 32, 2 | 16 << 16);
  memcpy(b + 36, "lvl ", 4); u32(b + 40, 4); u32(b + 44, (uint32_t)(int32_t)lrint(more * 100)); memcpy(b + 48, "data", 4); u32(b + 52, (uint32_t)bytes);
  for (size_t i = 0; i < j->n; i++) { int v = (int)lrint(j->pcm[i] * g * 32767.0); b[HEAD + 2 * i] = (unsigned char)v; b[HEAD + 1 + 2 * i] = (unsigned char)(v >> 8); }
  char part[2200], full[2200]; snprintf(part, sizeof part, "%s/%s.part.wav", out_dir, j->key); snprintf(full, sizeof full, "%s/%s.wav", out_dir, j->key);
  const char *err = NULL; int fd = open(part, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  if (fd < 0) err = "cannot write the clip";
  for (size_t at = 0; !err && at < bytes + HEAD;) { ssize_t w = write(fd, b + at, bytes + HEAD - at); if (w < 0 && errno == EINTR) continue; if (w <= 0) err = "disk full"; else at += (size_t)w; }
  if (fd >= 0 && close(fd) != 0 && !err) err = "disk full";
  if (!err && rename(part, full) != 0) err = "cannot rename the clip";
  if (err) unlink(part);
  free(b);
  return err;
}

/* ---------------------------------------------------------------- the two threads */
static void unlink_job(Job *j) { for (Job **p = &jobs; *p; p = &(*p)->next) if (*p == j) { *p = j->next; job_count--; return; } }

#ifndef _WIN32
static int is_folder(const char *path) { struct stat st; return stat(path, &st) == 0 && S_ISDIR(st.st_mode); }
static void go_easy(int by) { setpriority(PRIO_PROCESS, 0, by); }
/* What was freed goes back to the system, otherwise the next engine is put beside the empty rooms of the last one. */
static void give_back(void) {
#ifdef __APPLE__
  malloc_zone_pressure_relief(NULL, 0);
#elif defined(__GLIBC__)
  malloc_trim(0);
#endif
}
static long memory_mb(void) {
#ifdef __APPLE__                      /* the number the activity monitor shows; freed pages still count as resident there */
  task_vm_info_data_t i; mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
  return task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&i, &n) == KERN_SUCCESS ? (long)(i.phys_footprint >> 20) : 0;
#else
  long all, here = 0; FILE *f = fopen("/proc/self/statm", "r"); if (!f) return 0;
  if (fscanf(f, "%ld %ld", &all, &here) != 2) here = 0;
  fclose(f); return here * (sysconf(_SC_PAGESIZE) / 1024) / 1024;
#endif
}
#endif
static double wanted;               /* when a line last asked for a voice of Kokoro itself */
static long shift = 0;               /* measured once, at the start. Measured again after a renewal it would lift the limits each time */
static void measure(void) { long mb = memory_mb() - MB_FRESH; shift = mb < 0 ? 0 : mb > 400 ? 400 : mb; }
/* Kokoro, when it is needed: at the start if there are no other voices, else when somebody speaks who has no other voice, or when a line went wrong. */
static int kokoro(void) {
  if (tts) return 1;
  double t = now_ms(); if (!(tts = SherpaOnnxCreateOfflineTts(&setup))) { fprintf(stderr, "the engine does not start\n"); return 0; }
  static int first = 1; if (first) measure();
  first = 0; fprintf(stderr, "the engine stands after %.0f ms, %ld MB\n", now_ms() - t, memory_mb());
  if (SherpaOnnxOfflineTtsSampleRate(tts) != rate || SherpaOnnxOfflineTtsNumSpeakers(tts) != speakers) { fprintf(stderr, "this is not Kokoro 1.0\n"); return 0; }
  return 1;
}
/* Only the thread that speaks uses the engine, so nothing else has to know. */
static void renew(long mb) {
  double t = now_ms(); SherpaOnnxDestroyOfflineTts(tts); give_back(); long low = memory_mb(); tts = SherpaOnnxCreateOfflineTts(&setup);
  if (!tts) { fprintf(stderr, "the engine does not start again\n"); _exit(4); }                 /* the game starts the helper once more */
  fprintf(stderr, "engine started afresh in %.0f ms, %ld MB -> %ld MB (empty %ld MB, limits +%ld MB)\n", now_ms() - t, mb, memory_mb(), low, shift);
}

/* One run with a voice of phonon.h. A take that cannot be right (no end, far too short or too long for its words) is made again with another seed. 0 = it cannot be done.
 * The pace is worked out from the first look: so many syllables, so much of it pauses, therefore the words have to be so much faster. */
static int phonon_run(Job *j, Run *r) {
  int syl = syllables(r->text);
  for (int take = 0; take < TAKES && !j->stop; take++) {
    double t0 = now_ms(), rest; size_t n; int ended; float quiet, *x = ph_speak(j->voice, r->text, j->seed + (uint64_t)take, &n, &ended); if (!x) return 0;
    const float *s = x; double t1 = now_ms(); float peak = trim(&s, &n, 0.012, 0.012), *y = peak > 0 ? rests(j, s, &n, &rest, &quiet) : NULL; free(x);
    double words = y ? (double)n / rate - rest : 0, pace = words > 0 ? syl / words : 0; const char *bad = !y ? "silence" : !ended ? "no end" : syl > 3 && pace < SLOWEST ? "too long" : syl > 3 && pace > FASTEST ? "too short" : rest > 0.6 * n / rate + 0.5 ? "too many pauses" : NULL;
    if (!bad) {
      double left = syl / (SYLLABLES * j->tempo) - rest, tempo = left > 0.2 * words ? words / left : 1.32; tempo = tempo < 0.87 ? 0.87 : tempo > 1.32 ? 1.32 : tempo;
      size_t late = r->own > 0 ? find_pause(y, n, r->own / r->weight) : n;      /* the own callsign at the end: said without thinking, a little faster and softer */
      for (size_t i = late, k = (size_t)rate / 50; i < n; i++) y[i] *= i - late < k ? 1 - 0.16f * (float)(i - late) / (float)k : 0.84f;
      Bend b = bend_look(y, (int)n); b.quiet = quiet; float *z = bend_make(&b, (float)tempo, (float)j->pitch, (float)j->range, 1, (int)late, 1.10f, &n); bend_free(&b); add_run(j, r, z, n); free(z);
      fprintf(stderr, "%s: voice %d take %d, %d syllables, %.1f a second, tempo %.2f, %.0f + %.0f ms\n", j->key, j->voice, take, syl, pace, tempo, t1 - t0, now_ms() - t1);
    } else fprintf(stderr, "%s: voice %d take %d: %s (%d syllables, %.1f a second): %s\n", j->key, j->voice, take, bad, syl, pace, r->text);
    free(y); if (!bad) return 1;
  }
  return j->stop;
}

static void *work(void *arg) {
  (void)arg; int fresh = 1;                                                 /* 1 = nothing was spoken since it was started */
  for (;;) {
    pthread_mutex_lock(&lock);
    while (!jobs) {
      if (closing) { pthread_mutex_unlock(&lock); _exit(0); }
      if (fresh) { pthread_cond_wait(&wake, &lock); continue; }
      struct timespec until; clock_gettime(CLOCK_REALTIME, &until); until.tv_sec += 2;
      if (pthread_cond_timedwait(&wake, &lock, &until) == 0 || jobs || closing) continue;
      long mb = memory_mb(); if (tts && ph.voices && now_ms() - wanted > KEEP_MS) { SherpaOnnxDestroyOfflineTts(tts); tts = NULL; give_back(); fprintf(stderr, "Kokoro is not needed any more, %ld MB -> %ld MB\n", mb, memory_mb()); }
      else if (tts && mb > MB_IDLE + shift) { pthread_mutex_unlock(&lock); renew(mb); pthread_mutex_lock(&lock); }
      fresh = 1;
    }
    Job *j = jobs; for (Job *q = jobs; q; q = q->next) if (q->prio < j->prio || (q->prio == j->prio && q->seq < j->seq)) j = q;
    current = j; int stop = j->stop;
    pthread_mutex_unlock(&lock);
    const char *err = NULL; double t0 = now_ms(); Run *r = &j->run[j->done];
    if (!stop && j->voice >= 0) {
      fresh = 0;
      if (!phonon_run(j, r)) {      /* then somebody else speaks, the whole line */
        fprintf(stderr, "%s: Kokoro speaks instead\n", j->key); free_runs(j); build_runs(j, j->line); pthread_mutex_lock(&lock); j->voice = -1; current = NULL; pthread_mutex_unlock(&lock); continue;
      }
    } else if (!stop && r->c.n && !kokoro()) { if (!ph.voices) _exit(4); err = "Kokoro does not start"; }      /* the game starts the helper once more */
    else if (!stop && r->c.n) {
      if (!fresh) { long mb = memory_mb(); if (mb > MB_MOST + shift || (mb > MB_BUSY + shift && j->prio > 0)) renew(mb); }
      fresh = 0;
      SherpaOnnxGenerationConfig g; memset(&g, 0, sizeof g);
      g.speed = (float)j->tempo; g.sid = j->speaker; g.silence_scale = 1.0f; int32_t len = r->c.n;
      g.phoneme_codepoints = r->c.codes; g.phoneme_codepoints_lens = &len; g.phoneme_codepoints_num_sentences = 1;
      const SherpaOnnxGeneratedAudio *a = SherpaOnnxOfflineTtsGenerateWithConfig(tts, "", &g, NULL, NULL);
      if (!a || a->n <= 0 || !a->samples) err = "the engine gave nothing";
      else if (j->pitch != 1 || j->range != 1) { size_t n; Bend b = bend_look(a->samples, a->n); float *s = bend_make(&b, 1, (float)j->pitch, (float)j->range, 0, a->n, 1, &n); add_run(j, r, s, n); free(s); bend_free(&b); }
      else add_run(j, r, a->samples, (size_t)a->n);
      if (a) SherpaOnnxDestroyOfflineTtsGeneratedAudio(a);
    }
    j->work += now_ms() - t0; j->done++;
    int last = err || j->done >= j->runs;
    pthread_mutex_lock(&lock); stop = j->stop; if (stop || last) unlink_job(j); current = NULL; pthread_mutex_unlock(&lock);
    if (stop) { answer("fail\t%s\tdropped", j->key); free_job(j); continue; }
    if (!last) { answer("part\t%s\t%d\t%d", j->key, j->done, j->runs); continue; }
    if (!err) err = write_clip(j);
    if (err) answer("fail\t%s\t%s", j->key, err);
    else fprintf(stderr, "%s %.1f s, %ld MB\n", j->key, (double)j->n / rate, memory_mb()), answer("done\t%s\t%.3f\t%.0f\t%.0f", j->key, (double)j->n / rate, j->work, now_ms() - j->t_in - j->work);
    free_job(j);
  }
  return NULL;
}
static int good_key(const char *k) { size_t n = strlen(k); if (n < 1 || n > 64) return 0; for (; *k; k++) if (!isalnum((unsigned char)*k) && *k != '_' && *k != '-') return 0; return 1; }

static int number(const char *s, double lo, double hi, double *v) { char *e; *v = strtod(s, &e); return e != s && !*e && *v >= lo && *v <= hi; }      /* not a number is refused as well */

#define FIELDS 10
static void order(char *line) {
  char *f[FIELDS]; int n = 0;
  for (char *p = line; n < FIELDS;) { f[n++] = p; char *t = n < FIELDS ? strchr(p, '\t') : NULL; if (!t) break; *t = 0; p = t + 1; }
  if (!strcmp(f[0], "say")) {
    if (n < 2 || !good_key(f[1])) { answer("fail\t?\tbad key"); return; }
    if (n < FIELDS) { answer("fail\t%s\ttoo few fields", f[1]); return; }
    char *e1, *e2, *rest = strchr(f[8], ':'), *more = strchr(f[3], '/'); long voice = -1; unsigned long long luck = 1; if (more) { *more++ = 0; if (sscanf(more, "%ld/%llu", &voice, &luck) < 1 || voice < 0 || voice >= ph.voices) voice = -1; }
    long prio = strtol(f[2], &e1, 10), sp = strtol(f[3], &e2, 10); double tempo, pitch, range, breath, lo, hi; if (rest) *rest++ = 0;
    if (*e1 || *e2 || e1 == f[2] || e2 == f[3] || sp < 0 || sp >= speakers || !number(f[4], 0.4, 2.5, &tempo)) { answer("fail\t%s\tbad speaker or tempo", f[1]); return; }
    if (!number(f[5], 0.5, 2.0, &pitch) || !number(f[6], 0.0, 3.0, &range) || !number(f[7], 0.0, 0.5, &breath) || !rest || !number(f[8], 0.0, 3.0, &lo) || !number(rest, lo, 3.0, &hi)) { answer("fail\t%s\tbad manner", f[1]); return; }
    Job *j = need(calloc(1, sizeof *j)); strcpy(j->key, f[1]); j->prio = (int)prio; j->speaker = (int)sp; j->voice = (int)voice; j->seed = luck; j->line = need(strdup(f[FIELDS - 1])); j->tempo = tempo; j->pitch = pitch; j->range = range; j->breath = breath; j->rest_lo = lo; j->rest_hi = hi; j->t_in = now_ms();
    if (j->voice >= 0) plain_runs(j, j->line); else { build_runs(j, j->line); wanted = now_ms(); }
    if (!j->run[0].c.n && !j->run[0].text) { answer("fail\t%s\tnothing to say", j->key); free_job(j); return; }
    pthread_mutex_lock(&lock);
    Job *same = jobs; while (same && (strcmp(same->key, j->key) || same->stop)) same = same->next;
    int full = job_count >= JOBS_MAX;
    if (same) { if (j->prio < same->prio) same->prio = j->prio; } else if (!full) { j->seq = ++seq; j->next = jobs; jobs = j; job_count++; pthread_cond_signal(&wake); }
    pthread_mutex_unlock(&lock);
    if (same) free_job(j); else if (full) { answer("fail\t%s\ttoo many lines", j->key); free_job(j); }
  } else if (!strcmp(f[0], "drop") && n > 1) {
    Job *gone = NULL; char key[65] = "";
    pthread_mutex_lock(&lock);
    for (Job *j = jobs; j; j = j->next) if (!strcmp(j->key, f[1])) { if (j == current) j->stop = 1; else { gone = j; strcpy(key, j->key); } break; }
    if (gone) unlink_job(gone);
    pthread_mutex_unlock(&lock);
    if (gone) { answer("fail\t%s\tdropped", key); free_job(gone); }
  } else if (!strcmp(f[0], "ping")) answer("pong\t%.200s", n > 1 ? f[1] : "");
  else if (!strcmp(f[0], "mem")) answer("mem\t%ld", memory_mb());      /* tests/voices_speed_test.gd */
  else if (!strcmp(f[0], "quit")) _exit(0);
  else if (f[0][0]) answer("fail\t?\tunknown order");
}

static void listen_to_orders(void) {
  static char b[LINE_MAX_BYTES]; size_t n = 0; int skip = 0;
#ifdef _WIN32
  if (!finish) watch_parent();
#else
  pid_t parent = getppid();
#endif
  for (;;) {
#ifndef _WIN32
    struct pollfd p = {0, POLLIN, 0}; int r = poll(&p, 1, 1000);
    if (!finish && getppid() != parent) _exit(0);                        /* the game is gone, even if somebody else holds the pipe */
    if (r == 0 || (r < 0 && errno == EINTR)) continue;
#endif
    char in[4096]; ssize_t got = read(0, in, sizeof in);
    if (got < 0 && (errno == EINTR || errno == EAGAIN)) continue;
    if (got <= 0) { if (!finish) _exit(0); pthread_mutex_lock(&lock); closing = 1; pthread_cond_signal(&wake); pthread_mutex_unlock(&lock); return; }
    if (receipts) answer("got\t%d", (int)got);
    for (ssize_t i = 0; i < got; i++) {
      char c = in[i];
      if (c == '\n') { if (skip) answer("fail\t?\tline too long"); else { b[n] = 0; order(b); } n = 0; skip = 0; continue; }
      if (c == 0 || c == '\r' || c == 0x1b) c = ' ';
      if (n < sizeof b - 1) b[n++] = c; else skip = 1;
    }
  }
}

/* ---------------------------------------------------------------- start */
static void show_sounds(void) {              /* for the tests: "speaker text" in, sounds out, guessed words marked with a question mark */
  char line[LINE_MAX_BYTES]; Piece *p = need(malloc(sizeof(Piece) * MAX_PIECES));
  while (fgets(line, sizeof line, stdin)) {
    line[strcspn(line, "\r\n")] = 0; char *t; long sp = strtol(line, &t, 10); while (*t == ' ' || *t == '\t') t++;
    int n = split_line(&words, t, is_british((int)sp) ? GB : US, p, MAX_PIECES, NULL);
    for (int i = 0; i < n; i++) {
      char s[MAX_SOUND]; int known = 1;
      if (!p[i].s[0]) { printf(p[i].breath ? "{breath} " : "{%.2f} ", p[i].pause); continue; }
      if (strcmp(p[i].word, "=")) say_word(&words, p[i].word, is_british((int)sp) ? GB : US, s, &known);
      if (!known) printf("?%s=", p[i].word);
      printf("%s", p[i].s); if (p[i].punct) printf("%s", p[i].punct == '-' ? "—" : p[i].punct == '~' ? "…" : (char[]){p[i].punct, 0});
      if (!p[i].glue && i + 1 < n) printf(" ");
    }
    printf("\n"); fflush(stdout);
  }
}
static int arg(int argc, char **argv, const char *name) { for (int i = 1; i < argc; i++) if (!strcmp(argv[i], name)) return i; return 0; }
static const char *value(int argc, char **argv, const char *name, const char *other) { int i = arg(argc, argv, name); return i && i + 1 < argc ? argv[i + 1] : other; }

int main(int argc, char **argv) {
#ifdef _WIN32
  SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);      /* no windows with errors in them: the game reads the log */
  setmode(0, O_BINARY); setmode(1, O_BINARY); setmode(2, O_BINARY); if (!(argv = win_words(&argc))) return 4;
#endif
  const char *model = value(argc, argv, "--model", NULL), *out = value(argc, argv, "--out", NULL), *own = value(argc, argv, "--words", NULL), *more = value(argc, argv, "--phonon", NULL), *other = value(argc, argv, "--spelling", NULL), *log = value(argc, argv, "--log", NULL);
  int phones = arg(argc, argv, "--phones"), threads = atoi(value(argc, argv, "--threads", "2")), nice_by = atoi(value(argc, argv, "--nice", "0")); double t0 = now_ms();
  finish = arg(argc, argv, "--finish") != 0; receipts = arg(argc, argv, "--receipts") != 0;
  if (!model || (!out && !phones)) { fprintf(stderr, "voice_host --model DIR --out DIR [--words FILE] [--phonon DIR [--spelling FILE]] [--threads N] [--nice N] [--log FILE] [--receipts] [--finish]\nvoice_host --model DIR --phones [--words FILE]\n"); return 2; }
#ifdef _WIN32
  static char whole_out[6600], whole_more[6600]; if (out) out = full_path(out, whole_out, sizeof whole_out); if (more) more = full_path(more, whole_more, sizeof whole_more);
#else
  signal(SIGPIPE, SIG_IGN);
#endif
  char p[5][2200]; static const char *names[] = {"model.onnx", "voices.bin", "tokens.txt", "lexicon-us-en.txt", "lexicon-gb-en.txt"};
  for (int i = 0; i < 5; i++) snprintf(p[i], sizeof p[i], "%s/%s", model, names[i]);
  if (access(p[0], R_OK) != 0) snprintf(p[0], sizeof p[0], "%s/model.int8.onnx", model);
  if (own && !lex_load(&words.own, own)) fprintf(stderr, "no words in %s\n", own);
  if (!lex_load(&words.main[US], p[3]) || !lex_load(&words.main[GB], p[4])) { fprintf(stderr, "the word lists are missing in %s\n", model); return 1; }
  if (phones) { show_sounds(); return 0; }
  out_fd = dup(1);                                                          /* answers only; whatever a library prints goes to the log */
  int lf = log ? open(log, O_WRONLY | O_CREAT | O_TRUNC, 0644) : -1; if (lf >= 0) { dup2(lf, 2); close(lf); }
  dup2(2, 1);
#ifdef _WIN32
  setvbuf(stderr, NULL, _IONBF, 0);                                         /* there are no lines in the buffers of Windows */
  SetStdHandle(STD_OUTPUT_HANDLE, (HANDLE)_get_osfhandle(2)); SetStdHandle(STD_ERROR_HANDLE, (HANDLE)_get_osfhandle(2));
#else
  setvbuf(stderr, NULL, _IOLBF, 0);
#endif
  snprintf(out_dir, sizeof out_dir, "%s", out);
  if (!is_folder(out_dir)) { fprintf(stderr, "no folder %s\n", out_dir); return 1; }
  if (nice_by > 0) go_easy(nice_by);
  for (int i = 0; i < 3; i++) if (access(p[i], R_OK) != 0) { fprintf(stderr, "missing %s\n", p[i]); return 1; }
  static char keep[3][2200]; for (int i = 0; i < 3; i++) memcpy(keep[i], p[i], sizeof keep[i]);
#ifdef _WIN32
  if (!enter_folder(model) || !load_engine()) return 1;
  for (int i = 0; i < 3; i++) strcpy(keep[i], strrchr(p[i], '/') + 1);
#endif
  setup.model.kokoro.model = keep[0]; setup.model.kokoro.voices = keep[1]; setup.model.kokoro.tokens = keep[2]; setup.model.kokoro.length_scale = 1.0f; setup.model.kokoro.lexicon = "";
  setup.model.num_threads = threads < 1 ? 1 : threads > 8 ? 8 : threads; setup.model.provider = "cpu"; setup.max_num_sentences = 1; setup.silence_scale = 1.0f;
  if (other && !spelling_load(other)) fprintf(stderr, "no words in %s\n", other);
  if (more && ph_load(more, setup.model.num_threads)) fprintf(stderr, "%ld MB\n", memory_mb()); else ph.voices = 0;
  if (!ph.voices && !kokoro()) return 1;
  answer("ready\t%d\t%d\t%d\t%.0f\t%d", PROTOCOL, speakers, rate, now_ms() - t0, ph.voices);
  pthread_t w; pthread_attr_t at; pthread_attr_init(&at); pthread_attr_setstacksize(&at, 8u << 20);
  if (pthread_create(&w, &at, work, NULL) != 0) return 1;
  listen_to_orders(); pthread_join(w, NULL);
  return 0;
}
