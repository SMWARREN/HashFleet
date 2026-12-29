#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <string.h>

#include "HashFleetWindowsPrivateClipboard.h"

static HGLOBAL clipboard_buffer(const void *bytes, size_t length, size_t capacity) {
    HGLOBAL buffer = GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, capacity);
    if (!buffer) return NULL;
    void *contents = GlobalLock(buffer);
    if (contents) {
        memcpy(contents, bytes, length);
        SetLastError(NO_ERROR);
        // Zero is the normal return value when the lock count reaches zero.
        if (!GlobalUnlock(buffer) && GetLastError() == NO_ERROR) return buffer;
    }
    GlobalFree(buffer);
    return NULL;
}

int32_t HFDesktopCopyPrivateText(const uint16_t *text, size_t length) {
    if (!text || length == 0 || length > 1024) return 0;
    for (size_t index = 0; index < length; ++index) {
        if (text[index] == 0) return 0;
    }

    HWND owner = GetActiveWindow();
    if (!owner || owner != GetForegroundWindow()) return 0;
    // Microsoft's registered format excludes all formats in this item from
    // Windows Clipboard History and Cloud Clipboard. It is still pasteable.
    UINT exclude = RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");
    if (!exclude) return 0;

    const unsigned char markerByte = 1;
    HGLOBAL marker = clipboard_buffer(&markerByte, 1, 1);
    if (!marker) return 0;
    HGLOBAL unicode = clipboard_buffer(text, length * sizeof(*text), (length + 1) * sizeof(*text));
    int32_t copied = 0;
    if (unicode && owner == GetForegroundWindow() && OpenClipboard(owner)) {
        if (owner == GetForegroundWindow() && EmptyClipboard() && SetClipboardData(exclude, marker)) {
            marker = NULL; // The clipboard now owns this handle.
            if (owner == GetForegroundWindow() && SetClipboardData(CF_UNICODETEXT, unicode)) {
                unicode = NULL;
                copied = 1;
            }
        }
        if (!CloseClipboard()) copied = 0;
    }
    if (unicode) GlobalFree(unicode);
    if (marker) GlobalFree(marker);
    return copied;
}
