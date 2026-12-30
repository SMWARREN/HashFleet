#ifndef HASHFLEET_TEST_WIN32_CLIPBOARD_H
#define HASHFLEET_TEST_WIN32_CLIPBOARD_H

/* Deliberately small host-side mock, not an SDK substitute. */
#include <stddef.h>
#include <stdint.h>

typedef int BOOL;
typedef unsigned int UINT;
typedef uint32_t DWORD;
typedef void *HWND;
typedef void *HANDLE;
typedef struct TestClipboardBuffer *HGLOBAL;

#define CF_UNICODETEXT 13
#define GMEM_MOVEABLE 2
#define GMEM_ZEROINIT 64
#define NO_ERROR 0

HWND GetActiveWindow(void);
HWND GetForegroundWindow(void);
UINT RegisterClipboardFormatW(const wchar_t *name);
HGLOBAL GlobalAlloc(UINT flags, size_t size);
void *GlobalLock(HGLOBAL buffer);
BOOL GlobalUnlock(HGLOBAL buffer);
HGLOBAL GlobalFree(HGLOBAL buffer);
void SetLastError(DWORD error);
DWORD GetLastError(void);
BOOL OpenClipboard(HWND owner);
BOOL EmptyClipboard(void);
HANDLE SetClipboardData(UINT format, HANDLE buffer);
BOOL CloseClipboard(void);

#endif
