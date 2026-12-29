#ifndef HASHFLEET_WINDOWS_FILE_DIALOG_H
#define HASHFLEET_WINDOWS_FILE_DIALOG_H

#include <stdint.h>
#include "HashFleetWindowsPrivateClipboard.h"

/* Call on the workspace UI thread. Success with a null path means cancel. */
int32_t HFDesktopPickFile(int32_t save, const uint16_t *extension, const uint16_t *typeName,
                          const uint16_t *pattern, const uint16_t *suggestedName,
                          uint16_t **selectedPath);
void HFDesktopFreeFilePath(uint16_t *path);

/* Lab picker paths only. The caller checks the exact root and simple leaf name. */
int32_t HFDesktopFixtureDirectoryIsPlain(const uint16_t *directory);
int32_t HFDesktopFixtureFileIsPlain(const uint16_t *path, int32_t allowMissing);

#endif
