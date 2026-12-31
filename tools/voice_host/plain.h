/* A line for the voices of phonon.h, which read ordinary writing: the marks {0.4}, {breath} and {own} (the own callsign follows) are taken out and remembered, words they would stumble over are spelled
 * another way (radio/spelling.txt), and a long text is cut between two sentences, so that an urgent line can pass. */
#ifndef PLAIN_H
#define PLAIN_H
#define RUN_WORDS 9                   /* a full stop after so many words begins a new run */
#define RUN_MOST 45                   /* a comma after so many */

typedef struct { char *file, **from, **to; int n; } Spelling;
static Spelling spelling;
static int by_word(const void *a, const void *b) { return strcasecmp(spelling.from[*(const int *)a], spelling.from[*(const int *)b]); }
static int spelling_load(const char *path) {      /* word <tab> other spelling; the first entry counts */
  FILE *f = fopen(path, "rb"); if (!f) return 0;
  fseek(f, 0, SEEK_END); long size = ftell(f); fseek(f, 0, SEEK_SET); char *b = spelling.file = need(malloc((size_t)size + 1)); size_t got = fread(b, 1, (size_t)size, f); fclose(f); b[got] = 0;
  int cap = 1; for (char *c = b; *c; c++) cap += *c == '\n';
  char **from = need(malloc(sizeof(char *) * (size_t)cap)), **to = need(malloc(sizeof(char *) * (size_t)cap)); int *o = need(malloc(sizeof(int) * (size_t)cap)), n = 0;
  for (char *l = b; l && *l;) {
    char *next = strchr(l, '\n'); if (next) *next++ = 0;
    l[strcspn(l, "\r")] = 0; char *t = strchr(l, '\t'); if (t && l[0] != '#') { *t = 0; from[n] = l; to[n] = t + 1; o[n] = n; n++; }
    l = next;
  }
  spelling.from = from; spelling.to = to; spelling.n = n; qsort(o, (size_t)n, sizeof(int), by_word);
  char **a = need(malloc(sizeof(char *) * (size_t)cap)), **c = need(malloc(sizeof(char *) * (size_t)cap)); for (int i = 0; i < n; i++) { a[i] = from[o[i]]; c[i] = to[o[i]]; }
  free(from); free(to); free(o); spelling.from = a; spelling.to = c; return 1;
}
static const char *spelled(const char *w) {
  int lo = 0, hi = spelling.n - 1;
  while (lo <= hi) { int m = (lo + hi) / 2, c = strcasecmp(w, spelling.from[m]); if (!c) return spelling.to[m]; if (c < 0) hi = m - 1; else lo = m + 1; }
  return NULL;
}

static void put_plain(Run *r, const char *s, size_t n) {
  size_t have = r->text ? strlen(r->text) : 0; r->text = need(realloc(r->text, have + n + 2)); memcpy(r->text + have, s, n); r->text[have + n] = 0;
}
static int ends_with(const Run *r, const char *any) { size_t n = r->text ? strlen(r->text) : 0; return n && strchr(any, r->text[n - 1]) != NULL; }

static void plain_runs(Job *j, const char *t) {
  Run *r = new_run(j); int words = 0;
  while (*t) {
    if (*t == ' ') { t++; continue; }
    if (*t == '{') {
      const char *e = strchr(t, '}'); if (!e) break;
      if (!strncmp(t, "{own}", 5) && r->weight > 0) r->own = r->weight;
      double sec = strtod(t + 1, NULL); int breath = !strncmp(t, "{breath}", 8); if (breath) sec = 0.42;
      if (sec > 0 && sec < 60 && r->marks < 32) {      /* the voice must expect the pause, too */
        if (r->text && !ends_with(r, ",.!?;:")) { put_plain(r, ",", 1); r->weight += 1.5; }
        Mark *m = &r->mark[r->marks++]; m->at = r->weight; m->pause = sec > 3 ? 3 : sec; m->breath = breath;
      }
      t = e + 1; continue;
    }
    size_t n = strcspn(t, " {"), a = 0, b = n; char w[128]; while (a < n && ispunct((unsigned char)t[a])) a++; while (b > a && ispunct((unsigned char)t[b - 1])) b--;
    if (r->text) put_plain(r, " ", 1);
    if (b > a && b - a < sizeof w) {
      memcpy(w, t + a, b - a); w[b - a] = 0; const char *other = spelled(w);
      put_plain(r, t, a); if (other) put_plain(r, other, strlen(other)); else put_plain(r, w, b - a);
      put_plain(r, t + b, n - b); r->weight += weigh(other ? other : w); words++;
    } else { put_plain(r, t, n); r->weight += (double)n; words += b > a; }
    t += n; char c = t[-1]; if (strchr(",;:", c)) r->weight += 2.5; else if (strchr(".!?", c)) r->weight += 5;
    int left = 0; for (const char *q = t; *q; q++) left += *q == ' ' && q[1] && q[1] != ' ';
    if (left > 2 && ((words >= RUN_WORDS && strchr(".!?", c)) || (words >= RUN_MOST && c == ','))) { r->gap = strchr(".!?", c) ? 0.28 : 0.12; r = new_run(j); words = 0; }
  }
  for (int i = 0; i < j->runs; i++) {      /* a capital at the beginning, a full stop at the end: without it the last word hangs in the air */
    char *s = j->run[i].text; if (!s) continue;
    if (*s >= 'a' && *s <= 'z') *s = (char)(*s - 32);
    if (ends_with(&j->run[i], ",;:")) s[strlen(s) - 1] = '.'; else if (!ends_with(&j->run[i], ".!?")) put_plain(&j->run[i], ".", 1);
  }
  while (j->runs > 1 && !j->run[j->runs - 1].text) j->runs--;
}

/* About how many syllables a text has: enough to know how long it takes to say it. */
static int syllables(const char *t) {
  static const struct { const char *w; int n; } odd[] = {{"seven", 2}, {"zero", 2}, {"eleven", 3}, {"seventy", 3}, {"seventeen", 3}, {"meridian", 4}, {"aurelia", 4}, {"evening", 2}, {"engine", 2}, {"people", 2}, {"minutes", 2}, {"minute", 2}, {"runway", 2}, {"patient", 2},
    {"station", 2}, {"every", 2}, {"cleared", 1}, {"the", 1}, {"are", 1}, {"ready", 2}, {"heavy", 2}, {"information", 4}, {"maintain", 2}, {"approach", 2}, {"are", 1}, {"alpha", 2}, {"india", 3}, {"ils", 3}, {"ifr", 3}, {"vfr", 3}, {"qnh", 3}, {"sierra", 3}, {"via", 2}};
  int all = 0;
  while (*t) {
    char w[64]; int n = 0, k = 0, was = 0; while (*t && !isalpha((unsigned char)*t)) t++;
    while (isalpha((unsigned char)*t) || *t == '\'') { if (n < 63) w[n++] = (char)tolower((unsigned char)*t); t++; }
    w[n] = 0; if (!n) continue;
    for (size_t i = 0; i < sizeof odd / sizeof *odd; i++) if (!strcmp(w, odd[i].w)) k = odd[i].n;
    if (!k) {
      for (int i = 0; i < n; i++) { int v = strchr("aeiouy", w[i]) != NULL; k += v && !was; was = v; }
      if (n > 2 && k > 1 && w[n - 1] == 'e' && w[n - 2] != 'l') k--;
      if (n > 3 && k > 1 && w[n - 1] == 'd' && w[n - 2] == 'e' && w[n - 3] != 't' && w[n - 3] != 'd') k--;
      if (k < 1) k = 1;
    }
    all += k;
  }
  return all;
}
#endif
