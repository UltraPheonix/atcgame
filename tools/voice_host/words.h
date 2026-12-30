/* words.h: from English text to the sounds Kokoro understands. Plain C, no other library.
 * Two word lists of the model (American, British), our own list in front of them, endings and compounds,
 * and spelling rules for names nobody has listed: a word is never left out. */
#include <ctype.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_WORD 64
#define MAX_SOUND 192
enum { US = 0, GB = 1 };

typedef struct { char *text; uint32_t *slot; uint32_t mask; int count; } Lexicon;   /* "word s o u n d s\n", slot = offset + 1 */

static uint32_t hash_word(const char *w, size_t n) {
  uint32_t h = 2166136261u;
  for (size_t i = 0; i < n; i++) h = (h ^ (unsigned char)w[i]) * 16777619u;
  return h ^ (h >> 15);
}
static char *read_file(const char *path, size_t *size) {
  FILE *f = fopen(path, "rb");
  if (!f) return NULL;
  char *b = NULL; long n = -1;
  if (fseek(f, 0, SEEK_END) == 0) n = ftell(f);
  if (n >= 0 && n < (64l << 20) && fseek(f, 0, SEEK_SET) == 0 && (b = malloc((size_t)n + 2))) {
    size_t got = fread(b, 1, (size_t)n, f); b[got] = '\n'; b[got + 1] = 0; *size = got + 1;
  }
  fclose(f);
  return b;
}
static const char *lex_find(const Lexicon *l, const char *w, size_t n) {
  if (!l->slot || n == 0) return NULL;
  for (uint32_t i = hash_word(w, n) & l->mask; l->slot[i]; i = (i + 1) & l->mask) {
    const char *e = l->text + l->slot[i] - 1;
    if (memcmp(e, w, n) == 0 && (e[n] == ' ' || e[n] == '\t')) return e + n + 1;
  }
  return NULL;
}
/* The first entry of a word wins. Returns the number of words, 0 when the file cannot be read. */
static int lex_load(Lexicon *l, const char *path) {
  size_t size = 0; int lines = 0;
  memset(l, 0, sizeof *l);
  l->text = read_file(path, &size);
  if (!l->text) return 0;
  for (size_t i = 0; i < size; i++) lines += l->text[i] == '\n';
  uint32_t cap = 1024;
  while (cap < (uint32_t)lines * 2 + 2) cap <<= 1;
  l->slot = calloc(cap, sizeof *l->slot); l->mask = cap - 1;
  if (!l->slot) return 0;
  for (char *p = l->text; p < l->text + size;) {
    char *end = memchr(p, '\n', (size_t)(l->text + size - p)); if (!end) break;
    size_t n = strcspn(p, " \t\n");
    if (*p != '#' && n > 0 && p + n < end && !lex_find(l, p, n)) {
      uint32_t i = hash_word(p, n) & l->mask;
      while (l->slot[i]) i = (i + 1) & l->mask;
      l->slot[i] = (uint32_t)(p - l->text) + 1; l->count++;
    }
    p = end + 1;
  }
  return l->count;
}

typedef struct { Lexicon own, main[2]; } Words;

/* ---------------------------------------------------------------- UTF-8 */
static int utf8_next(const char **p) {     /* the next character, or '?' for a broken one; never runs past the end */
  const unsigned char *s = (const unsigned char *)*p; int n = 0, c = s[0];
  if (c < 0x80) { *p += 1; return c; }
  if (c >= 0xC2 && c < 0xE0) { n = 1; c &= 0x1F; } else if (c >= 0xE0 && c < 0xF0) { n = 2; c &= 0x0F; } else if (c >= 0xF0 && c < 0xF5) { n = 3; c &= 0x07; } else { *p += 1; return '?'; }
  for (int i = 1; i <= n; i++) { if ((s[i] & 0xC0) != 0x80) { *p += 1; return '?'; } c = c << 6 | (s[i] & 0x3F); }
  *p += n + 1;
  return c;
}
/* Letters with accents become the plain ones the lists know. 0 = not a letter. */
static const char *plain_letter(int c) {
  static const struct { int c; const char *a; } T[] = {{0xC0,"A"},{0xC1,"A"},{0xC2,"A"},{0xC3,"A"},{0xC4,"A"},{0xC5,"O"},{0xC6,"AE"},{0xC7,"C"},{0xC8,"E"},{0xC9,"E"},{0xCA,"E"},{0xCB,"E"},{0xCC,"I"},{0xCD,"I"},{0xCE,"I"},{0xCF,"I"},{0xD1,"N"},{0xD2,"O"},{0xD3,"O"},{0xD4,"O"},{0xD5,"O"},{0xD6,"O"},{0xD8,"O"},{0xD9,"U"},{0xDA,"U"},{0xDB,"U"},{0xDC,"U"},{0xDD,"Y"},{0xDF,"ss"},{0xF0,"d"},{0xDE,"Th"},{0xFE,"th"},{0x160,"Sh"},{0x161,"sh"},{0x10C,"Ch"},{0x10D,"ch"},{0x17D,"Zh"},{0x17E,"zh"},{0x142,"w"},{0x144,"n"},{0x15B,"s"},{0x17C,"zh"},{0x107,"ch"},{0x153,"oe"},{0x11F,"g"},{0x131,"i"},{0x15F,"sh"}};
  static const char *low[] = {"a","a","a","a","a","o","ae","c","e","e","e","e","i","i","i","i","d","n","o","o","o","o","o",0,"o","u","u","u","u","y","th","y"};
  static char one[2];
  if (c < 0x80) { if (!isalpha(c)) return NULL; one[0] = (char)c; one[1] = 0; return one; }
  if (c >= 0xE0 && c <= 0xFF) return low[c - 0xE0];
  for (size_t i = 0; i < sizeof T / sizeof *T; i++) if (T[i].c == c) return T[i].a;
  return NULL;
}

/* ---------------------------------------------------------------- sounds of one word */
static const char *VOWELS[] = {"A","I","O","Q","W","Y","i","u","æ","a","ɑ","ɒ","ɔ","ə","ɛ","ɜ","ɪ","ʊ","ʌ","ɐ","e","o","ᵻ"};
static int is_vowel(const char *s) {
  while (!strncmp(s, "ˈ", 2) || !strncmp(s, "ˌ", 2)) s += 2;
  for (size_t v = 0; v < sizeof VOWELS / sizeof *VOWELS; v++) if (!strncmp(s, VOWELS[v], strlen(VOWELS[v]))) return 1;
  return 0;
}
/* American sounds of our own list, said by a British voice: no r before a consonant, long vowels, "bath" with a. */
static void to_british(char *o) {
  static const char *R[][3] = {{"ɜɹ","ɜː","ɜːɹ"},{"ɑɹ","ɑː","ɑːɹ"},{"ɔɹ","ɔː","ɔːɹ"},{"ɛɹ","ɛː","ɛːɹ"},{"ɪɹ","ɪə","ɪəɹ"},{"ʊɹ","ʊə","ʊəɹ"},{"əɹ","ə","əɹ"},{"ɑ","ɒ","ɒ"},{"O","Q","Q"},{"æ","a","a"},{"ɾ","t","t"},{"ᵻ","ɪ","ɪ"},{"ˈi","ˈiː","ˈiː"},{"ˈu","ˈuː","ˈuː"},{"ˌu","ˌuː","ˌuː"},{"ɔ","ɔː","ɔː"}};
  char b[MAX_SOUND]; size_t n = 0;
  for (const char *p = o; *p && n < MAX_SOUND - 8;) {
    size_t r = 0, m = 0;
    for (; r < sizeof R / sizeof *R; r++) if (!strncmp(p, R[r][0], (m = strlen(R[r][0])))) break;
    if (r == sizeof R / sizeof *R) { b[n++] = *p++; continue; }
    const char *to = R[r][is_vowel(p + m) ? 2 : 1]; size_t k = strlen(to); memcpy(b + n, to, k); n += k; p += m;
  }
  b[n] = 0; memcpy(o, b, n + 1);
}
/* Copies "n ˈ I n ə ɹ" or "nˈInəɹ" without the spaces; a second tab starts the British form in our own list. */
static int copy_sound(char *o, const char *s, int accent) {
  int n = 0, shift = 0;
  if (accent == GB) { const char *t = s; while (*t != '\n' && *t != '\t') t++; if (*t == '\t' && t[1] != '\n') s = t + 1; else shift = 1; }
  for (; *s && *s != '\n' && *s != '\t' && *s != '\r' && n < MAX_SOUND - 1; s++) if (*s != ' ') o[n++] = *s;
  o[n] = 0;
  if (shift) { to_british(o); n = (int)strlen(o); }
  return n;
}
static int look_up(const Words *w, const char *word, int accent, char *o) {
  size_t n = strlen(word);
  const char *s = lex_find(&w->own, word, n);
  if (s) return copy_sound(o, s, accent);
  s = lex_find(&w->main[accent], word, n);
  if (!s) s = lex_find(&w->main[!accent], word, n);
  return s ? copy_sound(o, s, US) : 0;
}
static int ends(const char *s, const char *e) { size_t a = strlen(s), b = strlen(e); return a >= b && !strcmp(s + a - b, e); }
static int add(char *o, const char *s) { size_t n = strlen(o), m = strlen(s); if (n + m >= MAX_SOUND) return 0; memcpy(o + n, s, m + 1); return 1; }
static void add_s(char *o, int accent) {
  static const char *hiss[] = {"s", "z", "ʃ", "ʒ", "ʧ", "ʤ"}, *hard[] = {"p", "t", "k", "f", "θ"};
  for (int i = 0; i < 6; i++) if (ends(o, hiss[i])) { add(o, accent == GB ? "ɪz" : "ᵻz"); return; }
  for (int i = 0; i < 5; i++) if (ends(o, hard[i])) { add(o, "s"); return; }
  add(o, "z");
}
static void add_ed(char *o, int accent) {
  static const char *hard[] = {"p", "k", "f", "θ", "s", "ʃ", "ʧ"};
  if (ends(o, "t") || ends(o, "d")) { add(o, accent == GB ? "ɪd" : "ᵻd"); return; }
  for (int i = 0; i < 7; i++) if (ends(o, hard[i])) { add(o, "t"); return; }
  add(o, "d");
}
static void soften(char *o) {              /* the second half of a compound has the weaker stress */
  for (char *p; (p = strstr(o, "ˈ"));) memcpy(p, "ˌ", 2);
}
static int stem(const Words *w, const char *word, size_t cut, int accent, char *o) {
  char s[MAX_WORD]; size_t n = strlen(word) - cut;
  if (n < 2 || n >= MAX_WORD - 1) return 0;
  memcpy(s, word, n); s[n] = 0;
  if (look_up(w, s, accent, o)) return 1;
  if (cut >= 2) {
    s[n] = 'e'; s[n + 1] = 0; if (look_up(w, s, accent, o)) return 1;                       /* taxied, closing */
    s[n] = 0; if (n > 2 && s[n - 1] == s[n - 2]) { s[n - 1] = 0; if (look_up(w, s, accent, o)) return 1; s[n - 1] = s[n - 2]; }   /* stopped */
    if (s[n - 1] == 'i') { s[n - 1] = 'y'; if (look_up(w, s, accent, o)) return 1; }          /* carried */
  }
  return 0;
}
/* Spelling rules for a name that is in no list: longest match first, stress on the first vowel. */
static void spell_out(const char *w, int accent, char *o) {
  static const char *R[][2] = {{"tch","ʧ"},{"sch","ʃ"},{"igh","I"},{"eau","O"},{"ough","ˈO"},{"tion","ʃən"},{"sion","ʒən"},{"augh","ɔ"},{"ch","ʧ"},{"sh","ʃ"},{"th","θ"},{"ph","f"},{"wh","w"},{"ck","k"},{"qu","kw"},{"ng","ŋ"},{"gh","ɡ"},{"kn","n"},{"wr","ɹ"},{"ee","i"},{"ea","i"},{"oo","u"},{"ou","W"},{"ow","O"},{"oi","Y"},{"oy","Y"},{"ai","A"},{"ay","A"},{"ei","A"},{"ey","i"},{"au","ɔ"},{"aw","ɔ"},{"ie","i"},{"oa","O"},{"ue","u"},{"ui","u"},{"ew","u"},{"ae","A"},{"oe","O"},
    {"ar","ɑɹ"},{"er","əɹ"},{"ir","ɜɹ"},{"or","ɔɹ"},{"ur","ɜɹ"},{"ce","s"},{"ci","sɪ"},{"ge","ʤ"},{"bb","b"},{"dd","d"},{"ff","f"},{"gg","ɡ"},{"ll","l"},{"mm","m"},{"nn","n"},{"pp","p"},{"rr","ɹ"},{"ss","s"},{"tt","t"},{"zz","z"},
    {"a","æ"},{"b","b"},{"c","k"},{"d","d"},{"e","ɛ"},{"f","f"},{"g","ɡ"},{"h","h"},{"i","ɪ"},{"j","ʤ"},{"k","k"},{"l","l"},{"m","m"},{"n","n"},{"o","ɑ"},{"p","p"},{"q","k"},{"r","ɹ"},{"s","s"},{"t","t"},{"u","ʌ"},{"v","v"},{"w","w"},{"x","ks"},{"y","i"},{"z","z"}};
  int stressed = 0; size_t n = strlen(w);
  o[0] = 0;
  for (size_t i = 0; i < n;) {
    if (w[i] == '\'') { i++; continue; }
    if (i + 1 == n && i > 1 && w[i] == 'e' && !strchr("aeiou", w[i - 1])) break;             /* silent e */
    if (i + 1 == n && w[i] == 'a') { add(o, "ə"); break; }
    if (i + 1 == n && w[i] == 'o') { add(o, accent == GB ? "Q" : "O"); break; }
    int hit = 0;
    for (size_t r = 0; r < sizeof R / sizeof *R && !hit; r++) {
      size_t m = strlen(R[r][0]);
      if (strncmp(w + i, R[r][0], m)) continue;
      const char *s = R[r][1]; int vowel = strchr("aeiouy", w[i]) != NULL && !(w[i] == 'y' && i == 0);
      if (w[i] == 'y' && i == 0) s = "j";
      if (vowel && !stressed) { if (strncmp(s, "ˈ", 2)) add(o, "ˈ"); stressed = 1; }
      if (accent == GB && !strcmp(s, "O")) s = "Q";
      if (accent == GB && !strcmp(s, "æ")) s = "a";
      if (accent == GB && !strcmp(s, "ɑ")) s = "ɒ";
      add(o, s); i += m; hit = 1;
    }
    if (!hit) i++;
  }
}
static void letters(const Words *w, const char *word, int accent, char *o) {                  /* ILS: the last letter carries the stress */
  char one[2] = {0, 0}, s[MAX_SOUND]; size_t n = strlen(word); o[0] = 0;
  for (size_t i = 0; i < n; i++) {
    one[0] = (char)tolower((unsigned char)word[i]);
    const char *e = lex_find(&w->main[accent], one, 1); if (!e) continue;
    if (one[0] == 'a') strcpy(s, "ˈA"); else copy_sound(s, e, US);
    if (i + 1 < n) soften(s);
    add(o, s);
  }
}
/* Sounds of one word. `known` becomes 0 when only the spelling rules were left. */
static void say_word(const Words *w, const char *word, int accent, char *o, int *known) {
  char low[MAX_WORD]; size_t n = strlen(word); int up = 0, vowels = 0;
  *known = 1; o[0] = 0;
  if (look_up(w, word, accent, o)) return;                         /* our own list may hold capitals: ATIS */
  for (size_t i = 0; i <= n; i++) { low[i] = (char)tolower((unsigned char)word[i]); up += isupper((unsigned char)word[i]) != 0; vowels += word[i] && strchr("aeiou", low[i]) != NULL; }
  if (up == (int)n && n > 1 && (n <= 3 || !vowels) && !lex_find(&w->own, low, n)) { letters(w, word, accent, o); return; }
  if (look_up(w, low, accent, o)) return;
  if (ends(low, "'s") && stem(w, low, 2, accent, o)) { add_s(o, accent); return; }
  if (ends(low, "s'") && stem(w, low, 1, accent, o)) return;
  if (ends(low, "s") && !ends(low, "ss") && stem(w, low, 1, accent, o)) { add_s(o, accent); return; }
  if (ends(low, "es") && stem(w, low, 2, accent, o)) { add_s(o, accent); return; }
  if (ends(low, "ed") && stem(w, low, 2, accent, o)) { add_ed(o, accent); return; }
  if (ends(low, "ing") && stem(w, low, 3, accent, o)) { add(o, "ɪŋ"); return; }
  if (ends(low, "ly") && stem(w, low, 2, accent, o)) { add(o, accent == GB ? "lɪ" : "li"); return; }
  if (ends(low, "er") && stem(w, low, 2, accent, o)) { add(o, accent == GB ? "ə" : "əɹ"); return; }
  for (size_t cut = n - 3; n >= 6 && cut >= 3; cut--) {            /* two words in one: snowplough, windsock */
    char a[MAX_WORD], b[MAX_SOUND], tail[MAX_WORD];
    memcpy(a, low, cut); a[cut] = 0; strcpy(tail, low + cut);
    if (!look_up(w, a, accent, o)) continue;
    if (!look_up(w, tail, accent, b) && !(ends(tail, "s") && stem(w, tail, 1, accent, b) && (add_s(b, accent), 1))) continue;
    if (strstr(o, "ˈ") || strstr(o, "ˌ")) soften(b);
    add(o, b); return;
  }
  *known = 0; spell_out(low, accent, o);
}

/* ---------------------------------------------------------------- a whole line */
typedef struct { char s[MAX_SOUND]; char word[MAX_WORD]; char punct; int glue; double pause; int breath; } Piece;  /* a word, or a pause mark when s is empty */

static const char *DIGIT[] = {"zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"};

/* Splits text into words with their sounds, punctuation and pause marks. Returns their number. `unknown` (may be NULL) is called for guessed words. */
static int split_line(const Words *w, const char *t, int accent, Piece *out, int max, void (*unknown)(const char *)) {
  int n = 0, known;
  while (*t && n < max - 1) {
    Piece *p = &out[n];
    if (*t == '{') {                       /* {0.4} {breath} {=sounds} */
      const char *e = strchr(t, '}'); size_t m = e ? (size_t)(e - t - 1) : 0; char b[MAX_SOUND];
      if (!e || m >= sizeof b) { t++; continue; }
      memcpy(b, t + 1, m); b[m] = 0; t = e + 1; memset(p, 0, sizeof *p);
      if (b[0] == '=') { snprintf(p->s, sizeof p->s, "%s", b + 1); strcpy(p->word, "="); if (p->s[0]) n++; continue; }
      if (!strcmp(b, "breath")) { p->breath = 1; p->pause = 0.42; n++; continue; }
      double sec = strtod(b, NULL);
      if (sec > 0.0 && sec < 60.0) { p->pause = sec > 3.0 ? 3.0 : sec; n++; }
      continue;
    }
    const char *start = t; int c = utf8_next(&t); const char *a = plain_letter(c);
    if (a) {
      char word[MAX_WORD]; size_t m = 0; t = start;
      for (;;) {
        const char *q = t; c = utf8_next(&t); a = plain_letter(c);
        if (c == 0x2019) c = '\'';
        if (!a && c == '\'' && m > 0 && isalpha((unsigned char)*t)) { if (m < MAX_WORD - 4) word[m++] = '\''; continue; }
        if (!a) { t = q; break; }
        for (; *a; a++) if (m < MAX_WORD - 4) word[m++] = *a;
      }
      word[m] = 0; memset(p, 0, sizeof *p); snprintf(p->word, sizeof p->word, "%s", word);
      say_word(w, word, accent, p->s, &known);
      if (!known && unknown) unknown(word);
      if (p->s[0]) n++;
      continue;
    }
    if (c >= '0' && c <= '9') {            /* the game writes numbers as words; what is left is read digit by digit */
      memset(p, 0, sizeof *p); strcpy(p->word, DIGIT[c - '0']); say_word(w, p->word, accent, p->s, &known); n++;
      if (*t == '.' && isdigit((unsigned char)t[1])) { t++; p = &out[n]; memset(p, 0, sizeof *p); strcpy(p->word, "point"); say_word(w, "point", accent, p->s, &known); n++; }
      continue;
    }
    const char *name = c == '&' ? "and" : c == '%' ? "percent" : c == '+' ? "plus" : c == 0xB0 ? "degrees" : NULL;
    if (name) { memset(p, 0, sizeof *p); strcpy(p->word, name); say_word(w, name, accent, p->s, &known); n++; continue; }
    char mark = 0;
    if (c < 0x80 && strchr(",.!?;:", c)) mark = (char)c;
    else if (c == '(' || c == ')') mark = ',';
    else if (c == 0x2013 || c == 0x2014) mark = '-';     /* a dash: written as — */
    else if (c == 0x2026) mark = '~';                     /* … */
    if (mark == '.' && t[0] == '.' && t[1] == '.') { t += 2; mark = '~'; }
    if (mark && n > 0) {
      Piece *b = &out[n - 1];
      if (!b->s[0]) { if (n > 1 && out[n - 2].s[0] && !out[n - 2].punct) out[n - 2].punct = mark; }
      else if (!b->punct || strchr(".!?", mark)) b->punct = mark;
    }
  }
  /* small words change with their neighbours */
  for (int i = 0; i < n; i++) {
    Piece *p = &out[i]; const char *next; int before_vowel = 0, last = 1;
    if (!p->s[0]) continue;
    if (i + 1 < n && !p->punct && out[i + 1].s[0]) {
      next = out[i + 1].s; last = 0; before_vowel = is_vowel(next);
      char pair[MAX_WORD * 2 + 2]; size_t m = 0;                            /* close_the */
      for (const char *q = p->word; *q; q++) pair[m++] = (char)tolower((unsigned char)*q);
      pair[m++] = '_'; for (const char *q = out[i + 1].word; *q; q++) pair[m++] = (char)tolower((unsigned char)*q);
      const char *e = lex_find(&w->own, pair, m); if (e) copy_sound(p->s, e, accent);
    }
    if (!strcmp(p->word, "a") || (!strcmp(p->word, "A") && !last && (i == 0 || !out[i - 1].s[0] || (out[i - 1].punct && strchr(".!?", out[i - 1].punct))) && islower((unsigned char)out[i + 1].word[0]))) strcpy(p->s, "ɐ");
    else if (!strcasecmp(p->word, "a") && p->word[0] == 'A') strcpy(p->s, "ˈA");
    else if (!strcasecmp(p->word, "the")) strcpy(p->s, before_vowel ? "ði" : "ðə");
    else if (!strcasecmp(p->word, "to") && !last) strcpy(p->s, before_vowel ? "tʊ" : "tə");
    else if (accent == GB && ends(p->s, "ə") && before_vowel && ends(p->word, "r")) add(p->s, "ɹ");         /* linking r: "tower on" */
    else if (accent == GB && ends(p->s, "əɹ") && !before_vowel) p->s[strlen(p->s) - 2] = 0;                  /* and none anywhere else */
    /* letters one by one, as in "I L S": spoken like one word */
    if (strlen(p->word) == 1 && isupper((unsigned char)p->word[0]) && !p->punct && i + 1 < n && strlen(out[i + 1].word) == 1 && isupper((unsigned char)out[i + 1].word[0])) { soften(p->s); p->glue = 1; }
  }
  return n;
}
