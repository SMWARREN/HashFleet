#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shobjidl.h>

#include "HashFleetWindowsFileDialog.h"

int32_t HFDesktopPickFile(int32_t save, const uint16_t *extension, const uint16_t *typeName,
                          const uint16_t *pattern, const uint16_t *suggestedName,
                          uint16_t **selectedPath) {
    if (!selectedPath) return E_POINTER;
    *selectedPath = NULL;
    HWND owner = GetActiveWindow();
    if (!owner) return E_UNEXPECTED;

    HRESULT result = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    if (FAILED(result)) return result;
    IFileDialog *dialog = NULL;
    IShellItem *item = NULL;
    PWSTR path = NULL;

    result = CoCreateInstance(save ? &CLSID_FileSaveDialog : &CLSID_FileOpenDialog,
                              NULL, CLSCTX_INPROC_SERVER, &IID_IFileDialog, (void **)&dialog);
    if (FAILED(result)) goto done;

    FILEOPENDIALOGOPTIONS options = 0;
    result = IFileDialog_GetOptions(dialog, &options);
    if (FAILED(result)) goto done;
    options |= FOS_FORCEFILESYSTEM | FOS_NOCHANGEDIR | FOS_DONTADDTORECENT | FOS_PATHMUSTEXIST;
    options |= save ? (FOS_OVERWRITEPROMPT | FOS_STRICTFILETYPES) : FOS_FILEMUSTEXIST;
    result = IFileDialog_SetOptions(dialog, options);
    if (FAILED(result)) goto done;
    COMDLG_FILTERSPEC filter = { (PCWSTR)typeName, (PCWSTR)pattern };
    result = IFileDialog_SetFileTypes(dialog, 1, &filter);
    if (FAILED(result)) goto done;
    result = IFileDialog_SetDefaultExtension(dialog, (PCWSTR)extension);
    if (FAILED(result)) goto done;
    if (save && suggestedName) {
        result = IFileDialog_SetFileName(dialog, (PCWSTR)suggestedName);
        if (FAILED(result)) goto done;
    }
    result = IFileDialog_Show(dialog, owner);
    if (result == HRESULT_FROM_WIN32(ERROR_CANCELLED)) {
        result = S_OK;
        goto done;
    }
    if (FAILED(result)) goto done;
    result = IFileDialog_GetResult(dialog, &item);
    if (FAILED(result)) goto done;
    result = IShellItem_GetDisplayName(item, SIGDN_FILESYSPATH, &path);
    if (SUCCEEDED(result) && path) {
        *selectedPath = (uint16_t *)path;
        path = NULL;
    }

done:
    if (path) CoTaskMemFree(path);
    if (item) IShellItem_Release(item);
    if (dialog) IFileDialog_Release(dialog);
    CoUninitialize();
    return result;
}

void HFDesktopFreeFilePath(uint16_t *path) {
    CoTaskMemFree(path);
}

int32_t HFDesktopFixtureDirectoryIsPlain(const uint16_t *directory) {
    if (!directory) return 0;
    DWORD attrs = GetFileAttributesW((PCWSTR)directory);
    return attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY) &&
           !(attrs & FILE_ATTRIBUTE_REPARSE_POINT);
}

int32_t HFDesktopFixtureFileIsPlain(const uint16_t *path, int32_t allowMissing) {
    if (!path) return 0;
    HANDLE file = CreateFileW((PCWSTR)path, FILE_READ_ATTRIBUTES,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL, OPEN_EXISTING,
        FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    if (file == INVALID_HANDLE_VALUE) return allowMissing && GetLastError() == ERROR_FILE_NOT_FOUND;
    BY_HANDLE_FILE_INFORMATION info;
    BOOL valid = GetFileInformationByHandle(file, &info) && info.nNumberOfLinks == 1 &&
                 !(info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT));
    CloseHandle(file);
    return valid != FALSE;
}
