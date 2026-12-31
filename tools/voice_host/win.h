/* What Windows does differently, for voice_host.c. Nothing of this is compiled on the Mac or on Linux.
 *
 * Paths      come in as UTF-8 and go to the wide functions of Windows, so that a user name with accents works on every Windows, whatever its code page is.
 *            The speech engine opens the model by names of plain letters: the program goes into the folder of the model first (enter_folder).
 * Pipes      are read and written byte by byte ("binary"): Windows would put a \r in front of every \n and stop at a byte 26.
 * The engine is loaded by hand after the output has been turned to the log. Its libraries carry their own C library, which takes the output as it is at
 *            that moment; whatever they print must not get between our answers. A missing library is a line in the log and not a window with an error in it.
 *            Only our own folder and System32 are searched, ours first: Windows has an onnxruntime.dll of its own, and an older one.
 * The end    when standard input closes, or when the program that started us is gone (watch_parent). */
#ifndef VOICE_HOST_WIN_H
#define VOICE_HOST_WIN_H
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <io.h>
#include <malloc.h>
#include <psapi.h>
#include <shellapi.h>
#include <stdio.h>
#include <stdlib.h>
#include <tlhelp32.h>
#include <wchar.h>

static wchar_t *wide(const char *s, wchar_t *b, int n) { if (!MultiByteToWideChar(CP_UTF8, 0, s, -1, b, n)) b[0] = 0; return b; }
#define W(s) wide((s), (wchar_t[2200]){0}, 2200)

static FILE *win_fopen(const char *path, const char *mode) { wchar_t m[8]; return _wfopen(W(path), wide(mode, m, 8)); }
static int win_open(const char *path, int flags, int mode) { (void)mode; return _wopen(W(path), flags | _O_BINARY | _O_NOINHERIT, _S_IREAD | _S_IWRITE); }
static int win_access(const char *path, int mode) { (void)mode; return _waccess(W(path), 4); }
static int win_unlink(const char *path) { return _wunlink(W(path)); }
/* Puts the finished clip in place of an old one. A virus scanner likes to hold a new file for a moment. */
static int win_rename(const char *from, const char *to) {
  for (int i = 0; i < 25; i++) {
    if (MoveFileExW(W(from), W(to), MOVEFILE_REPLACE_EXISTING)) return 0;
    DWORD e = GetLastError(); if (e != ERROR_SHARING_VIOLATION && e != ERROR_ACCESS_DENIED) break;
    Sleep(20);
  }
  return -1;
}
static int is_folder(const char *path) { DWORD a = GetFileAttributesW(W(path)); return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY); }
#define fopen win_fopen
#define open win_open
#define access win_access
#define unlink win_unlink
#define rename win_rename
#ifndef R_OK
#define R_OK 4
#endif

/* The words of the command line in UTF-8 */
static char **win_words(int *n) {
  wchar_t **w = CommandLineToArgvW(GetCommandLineW(), n); if (!w) return NULL;
  char **v = calloc((size_t)*n + 1, sizeof *v); if (!v) return NULL;
  for (int i = 0; i < *n; i++) { int len = WideCharToMultiByte(CP_UTF8, 0, w[i], -1, NULL, 0, NULL, NULL); v[i] = calloc(1, (size_t)len + 1); if (!v[i]) return NULL; WideCharToMultiByte(CP_UTF8, 0, w[i], -1, v[i], len, NULL, NULL); }
  LocalFree(w); return v;
}
/* The full name of a path, so that it still means the same after enter_folder */
static const char *full_path(const char *path, char *b, int n) {
  wchar_t w[2200]; DWORD k = GetFullPathNameW(W(path), 2200, w, NULL);
  return k && k < 2200 && WideCharToMultiByte(CP_UTF8, 0, w, -1, b, n, NULL, NULL) ? b : path;
}
static int enter_folder(const char *path) { return SetCurrentDirectoryW(W(path)) != 0; }

static long memory_mb(void) { PROCESS_MEMORY_COUNTERS c; c.cb = sizeof c; return K32GetProcessMemoryInfo(GetCurrentProcess(), &c, sizeof c) ? (long)(c.WorkingSetSize >> 20) : 0; }
static void give_back(void) { _heapmin(); }
static void go_easy(int by) { (void)by; SetPriorityClass(GetCurrentProcess(), BELOW_NORMAL_PRIORITY_CLASS); }

/* The program that started us; 0 when it is gone already. Windows gives the numbers of programs away again: who is younger than we are is not our parent. */
static HANDLE parent_process(void) {
  DWORD me = GetCurrentProcessId(), up = 0; HANDLE s = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0); PROCESSENTRY32W e; e.dwSize = sizeof e;
  if (s != INVALID_HANDLE_VALUE) { for (BOOL ok = Process32FirstW(s, &e); ok; ok = Process32NextW(s, &e)) if (e.th32ProcessID == me) { up = e.th32ParentProcessID; break; } CloseHandle(s); }
  HANDLE p = up ? OpenProcess(SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION, FALSE, up) : NULL; if (!p) return NULL;
  FILETIME a, b, x, y, z;
  if (GetProcessTimes(p, &a, &x, &y, &z) && GetProcessTimes(GetCurrentProcess(), &b, &x, &y, &z) && CompareFileTime(&a, &b) > 0) { CloseHandle(p); return NULL; }
  return p;
}
static DWORD WINAPI wait_for_parent(LPVOID p) { WaitForSingleObject((HANDLE)p, INFINITE); ExitProcess(0); }
static void watch_parent(void) { HANDLE p = parent_process(); if (p) { HANDLE t = CreateThread(NULL, 64 << 10, wait_for_parent, p, 0, NULL); if (t) CloseHandle(t); } }

/* The speech engine */
#define ENGINE(X) X(SherpaOnnxCreateOfflineTts) X(SherpaOnnxDestroyOfflineTts) X(SherpaOnnxOfflineTtsGenerateWithConfig) X(SherpaOnnxDestroyOfflineTtsGeneratedAudio) X(SherpaOnnxOfflineTtsNumSpeakers) X(SherpaOnnxOfflineTtsSampleRate)
#define X(f) static __typeof__(f) *p_##f;
ENGINE(X)
#undef X
static int load_engine(void) {
  wchar_t p[2200]; DWORD n = GetModuleFileNameW(NULL, p, 2100); wchar_t *e = n && n < 2100 ? wcsrchr(p, L'\\') : NULL; if (!e) return 0;
  wcscpy(e + 1, L"sherpa-onnx-c-api.dll");
  HMODULE m = LoadLibraryExW(p, NULL, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
  if (!m) { fprintf(stderr, "sherpa-onnx-c-api.dll or onnxruntime.dll cannot be loaded, Windows error %lu\n", GetLastError()); return 0; }
#define X(f) if (!(p_##f = (__typeof__(p_##f))(void *)GetProcAddress(m, #f))) { fprintf(stderr, #f " is not in the engine\n"); return 0; }
  ENGINE(X)
#undef X
  return 1;
}
/* The onnxruntime.dll beside us, by its full name: it is the one the engine has loaded already */
struct OrtApiBase;
static const struct OrtApiBase *ph_library(void) {
  wchar_t p[2200]; DWORD n = GetModuleFileNameW(NULL, p, 2100); wchar_t *e = n && n < 2100 ? wcsrchr(p, L'\\') : NULL; if (!e) return NULL;
  wcscpy(e + 1, L"onnxruntime.dll"); HMODULE m = LoadLibraryExW(p, NULL, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
  const struct OrtApiBase *(*get)(void) = m ? (const struct OrtApiBase *(*)(void))(void *)GetProcAddress(m, "OrtGetApiBase") : NULL; return get ? get() : NULL;
}
#define SherpaOnnxCreateOfflineTts p_SherpaOnnxCreateOfflineTts
#define SherpaOnnxDestroyOfflineTts p_SherpaOnnxDestroyOfflineTts
#define SherpaOnnxOfflineTtsGenerateWithConfig p_SherpaOnnxOfflineTtsGenerateWithConfig
#define SherpaOnnxDestroyOfflineTtsGeneratedAudio p_SherpaOnnxDestroyOfflineTtsGeneratedAudio
#define SherpaOnnxOfflineTtsNumSpeakers p_SherpaOnnxOfflineTtsNumSpeakers
#define SherpaOnnxOfflineTtsSampleRate p_SherpaOnnxOfflineTtsSampleRate
#endif
