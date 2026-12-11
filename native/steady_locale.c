/* Godot's official Windows builds compile shaders on several threads, and each of them briefly changes the language setting
   of the old Windows C library (msvcrt.dll). That is not safe: now and then it frees the same memory twice and the game is
   gone without a word (0xC0000374). When that setting is plain "C" there is nothing to change back, and nothing to free.
   This sets it to "C" once, as the game starts (scripts/steady.gd). See github.com/godotengine/godot/issues/125036.
   Build: build.bat (Visual Studio Build Tools). */
#include <windows.h>

typedef char *(__cdecl *SetLocale)(int, const char *);
typedef struct { int level; void *userdata; void (*begin)(void *, int); void (*end)(void *, int); } GodotInit;

static void nothing(void *userdata, int level) { (void)userdata; (void)level; }

__declspec(dllexport) unsigned char steady_locale(void *get_proc, void *library, GodotInit *init) {
	HMODULE c = GetModuleHandleA("msvcrt.dll");
	SetLocale set = c ? (SetLocale)(void *)GetProcAddress(c, "setlocale") : 0;
	(void)get_proc; (void)library;
	if (set) set(0 /* LC_ALL */, "C");
	init->level = 2; /* scene: it may be loaded while the game runs */
	init->userdata = 0;
	init->begin = nothing;
	init->end = nothing;
	return 1;
}

BOOL WINAPI DllMain(HINSTANCE dll, DWORD why, LPVOID reserved) { (void)dll; (void)why; (void)reserved; return TRUE; }
