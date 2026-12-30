#include <assert.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#include "windows.h"
#include "HashFleetWindowsFileDialog.h"

enum Failure {
    NONE, NO_ACTIVE, OTHER_FOREGROUND, REGISTER, ALLOC_MARKER, LOCK_MARKER, UNLOCK_MARKER,
    ALLOC_TEXT, LOCK_TEXT, UNLOCK_TEXT, FOCUS_BEFORE_OPEN, OPEN, FOCUS_AFTER_OPEN,
    EMPTY, MARKER, FOCUS_AFTER_MARKER, TEXT, CLOSE
};

struct TestClipboardBuffer {
    size_t size;
    bool locked;
    bool transferred;
    unsigned char bytes[];
};

static int window, otherWindow;
static enum Failure failure;
enum { EXCLUSION_FORMAT = 0xC001 };
static DWORD lastError;
static const uint16_t *expected;
static size_t expectedCount;
static int allocated, freed, opens, closes, textAttempts, registrationAttempts;
static bool emptied;
static HGLOBAL marker, text;

HWND GetActiveWindow(void) { return failure == NO_ACTIVE ? NULL : &window; }

HWND GetForegroundWindow(void) {
    bool lost = failure == OTHER_FOREGROUND || (failure == FOCUS_BEFORE_OPEN && allocated != 0)
        || (failure == FOCUS_AFTER_OPEN && opens != 0) || (failure == FOCUS_AFTER_MARKER && marker);
    return lost ? &otherWindow : &window;
}

UINT RegisterClipboardFormatW(const wchar_t *name) {
    assert(wcscmp(name, L"ExcludeClipboardContentFromMonitorProcessing") == 0);
    ++registrationAttempts;
    return failure == REGISTER ? 0 : EXCLUSION_FORMAT;
}

HGLOBAL GlobalAlloc(UINT flags, size_t size) {
    assert(flags == (GMEM_MOVEABLE | GMEM_ZEROINIT) && opens == 0);
    if (failure == (allocated == 0 ? ALLOC_MARKER : ALLOC_TEXT)) return NULL;
    HGLOBAL buffer = calloc(1, sizeof(*buffer) + size);
    assert(buffer);
    buffer->size = size;
    ++allocated;
    return buffer;
}

void *GlobalLock(HGLOBAL buffer) {
    assert(buffer && !buffer->locked && !buffer->transferred);
    if (failure == (allocated == 1 ? LOCK_MARKER : LOCK_TEXT)) return NULL;
    buffer->locked = true;
    return buffer->bytes;
}

BOOL GlobalUnlock(HGLOBAL buffer) {
    assert(buffer->locked && !buffer->transferred && lastError == NO_ERROR);
    buffer->locked = false;
    if (failure == (allocated == 1 ? UNLOCK_MARKER : UNLOCK_TEXT)) lastError = 158;
    return 0;
}

HGLOBAL GlobalFree(HGLOBAL buffer) {
    assert(buffer && !buffer->locked && !buffer->transferred);
    free(buffer);
    ++freed;
    return NULL;
}

void SetLastError(DWORD error) { lastError = error; }
DWORD GetLastError(void) { return lastError; }

BOOL OpenClipboard(HWND owner) {
    assert(owner == &window && allocated == 2 && opens == 0);
    if (failure == OPEN) return 0;
    ++opens;
    return 1;
}

BOOL EmptyClipboard(void) {
    assert(opens == 1 && closes == 0 && !emptied);
    return emptied = failure != EMPTY;
}

HANDLE SetClipboardData(UINT type, HANDLE argument) {
    HGLOBAL buffer = argument;
    assert(opens == 1 && closes == 0 && emptied);
    assert(buffer && !buffer->locked && !buffer->transferred);
    if (type == EXCLUSION_FORMAT) {
        assert(!marker && !text && buffer->size == 1 && buffer->bytes[0] != 0);
        if (failure == MARKER) return NULL;
        marker = buffer;
    } else {
        assert(type == CF_UNICODETEXT && marker && !text);
        ++textAttempts;
        assert(buffer->size == (expectedCount + 1) * sizeof(uint16_t));
        assert(memcmp(buffer->bytes, expected, expectedCount * sizeof(uint16_t)) == 0);
        assert(buffer->bytes[buffer->size - 1] == 0 && buffer->bytes[buffer->size - 2] == 0);
        if (failure == TEXT) return NULL;
        text = buffer;
    }
    buffer->transferred = true;
    return argument;
}

BOOL CloseClipboard(void) {
    assert(opens == 1 && closes == 0);
    ++closes;
    return failure != CLOSE;
}

static void check(enum Failure fault, const uint16_t *value, size_t count, bool valid, bool copied) {
    failure = fault;
    expected = value;
    expectedCount = count;
    assert(HFDesktopCopyPrivateText(value, count) == (int32_t)copied);
    assert(opens == closes);
    assert(registrationAttempts == (valid && fault != NO_ACTIVE && fault != OTHER_FOREGROUND));
    assert(textAttempts == (valid && (fault == NONE || fault == TEXT || fault == CLOSE)));
    assert((text != NULL) == (valid && (fault == NONE || fault == CLOSE)));
    assert((marker != NULL) == (valid && (fault == NONE || fault >= FOCUS_AFTER_MARKER)));
    assert(allocated == freed + (marker != NULL) + (text != NULL));
    free(marker); // The mock operating system owns any successfully transferred buffer.
    free(text);
    allocated = freed = opens = closes = textAttempts = registrationAttempts = 0;
    emptied = false;
    marker = text = NULL;
}

int main(void) {
    const uint16_t payload[] = { 'f', 0x00E9, 0xD83D, 0xDE80 };
    const uint16_t embeddedNUL[] = { 'f', 0, 'x' };
    uint16_t boundary[1025];
    for (size_t index = 0; index < 1025; ++index) boundary[index] = 'a';
    check(NONE, payload, 4, true, true);
    check(NONE, payload, 1, true, true);
    check(NONE, boundary, 1024, true, true);
    check(NONE, boundary, 1025, false, false);
    check(NONE, NULL, 4, false, false);
    check(NONE, payload, 0, false, false);
    check(NONE, embeddedNUL, 3, false, false);
    for (enum Failure fault = NO_ACTIVE; fault <= CLOSE; ++fault) {
        check(fault, payload, 4, true, false);
    }
    puts("24 synthetic Win32 clipboard cases passed. No system clipboard used.");
    return 0;
}
