#ifndef HASHFLEET_WINDOWS_PRIVATE_CLIPBOARD_H
#define HASHFLEET_WINDOWS_PRIVATE_CLIPBOARD_H

#include <stddef.h>
#include <stdint.h>

/* Call on the foreground workspace UI thread. Length is in UTF-16 code units,
   without a terminating NUL. Returns 1 on success, otherwise 0. */
int32_t HFDesktopCopyPrivateText(const uint16_t *text, size_t length);

#endif
