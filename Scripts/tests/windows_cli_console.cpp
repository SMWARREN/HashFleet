// Build with cl /nologo /EHsc /W4 /std:c++17 windows_cli_console.cpp in a VS Developer shell.
// Invoke with the absolute path to hashfleet.exe. The PowerShell smoke runner
// additionally passes a loopback fixture's port for the settings workflow.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <algorithm>
#include <cstdio>
#include <cwchar>
#include <iterator>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
struct Handle {
    HANDLE value = nullptr;
    ~Handle() { close(); }
    void close() { if (value != nullptr) CloseHandle(value); value = nullptr; }
    Handle() = default;
    Handle(const Handle&) = delete;
    Handle& operator=(const Handle&) = delete;
};

struct PseudoConsole {
    HPCON value = nullptr;
    ~PseudoConsole() { if (value != nullptr) ClosePseudoConsole(value); }
};

struct Attributes {
    std::vector<unsigned char> storage;
    PPROC_THREAD_ATTRIBUTE_LIST value = nullptr;
    explicit Attributes(HPCON console) {
        SIZE_T bytes = 0;
        InitializeProcThreadAttributeList(nullptr, 1, 0, &bytes);
        storage.resize(bytes);
        auto list = reinterpret_cast<PPROC_THREAD_ATTRIBUTE_LIST>(storage.data());
        if (!InitializeProcThreadAttributeList(list, 1, 0, &bytes)) throw std::runtime_error("initialize attributes");
        if (!UpdateProcThreadAttribute(list, 0, PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE,
                                       console, sizeof(console), nullptr, nullptr)) {
            DeleteProcThreadAttributeList(list);
            throw std::runtime_error("set pseudoconsole process attribute");
        }
        value = list;
    }
    ~Attributes() { DeleteProcThreadAttributeList(value); }
};

void require(bool condition, const char* what) {
    if (!condition) throw std::runtime_error(what);
}

void launch(const wchar_t* program, std::wstring arguments, STARTUPINFOW& startup, DWORD flags, Handle& child) {
    PROCESS_INFORMATION process{};
    require(CreateProcessW(program, arguments.data(), nullptr, nullptr, FALSE, flags,
                           nullptr, nullptr, &startup, &process) != FALSE, "CreateProcessW");
    child.value = process.hProcess;
    CloseHandle(process.hThread);
}

void requireSuccessfulExit(HANDLE process, DWORD timeout) {
    if (WaitForSingleObject(process, timeout) != WAIT_OBJECT_0) {
        TerminateProcess(process, 99);
        throw std::runtime_error("console child did not exit");
    }
    DWORD status = 0;
    require(GetExitCodeProcess(process, &status) && status == 0, "console child exited with failure");
}

void runAttached(const wchar_t* executable, const std::wstring& arguments) {
    // Run the real executable inside the same console and inspect its mode from the parent.
    const auto input = GetStdHandle(STD_INPUT_HANDLE);
    const auto output = GetStdHandle(STD_OUTPUT_HANDLE);
    DWORD inBefore = 0, outBefore = 0, inAfter = 0, outAfter = 0;
    require(GetConsoleMode(input, &inBefore) && GetConsoleMode(output, &outBefore), "read original console mode");
    STARTUPINFOW startup{};
    startup.cb = sizeof(startup);
    Handle child;
    launch(executable, std::wstring(L"\"") + executable + L"\" " + arguments, startup, 0, child);
    requireSuccessfulExit(child.value, 30000);
    require(GetConsoleMode(input, &inAfter) && GetConsoleMode(output, &outAfter), "read restored console mode");
    require(inAfter == inBefore && outAfter == outBefore, "HashFleet did not restore the console modes");
    const wchar_t marker[] = L"HASHFLEET_CONSOLE_MODE_RESTORED\r\n";
    DWORD written = 0;
    require(WriteConsoleW(output, marker, static_cast<DWORD>(std::size(marker) - 1), &written, nullptr) != FALSE,
            "write cleanup marker");
}

class Transcript {
    HANDLE output;
    std::string pending;

public:
    explicit Transcript(HANDLE pipe) : output(pipe) {}

    std::string waitFor(const std::string& marker) {
        const ULONGLONG deadline = GetTickCount64() + 4500;
        while (GetTickCount64() < deadline) {
            const auto offset = pending.find(marker);
            if (offset != std::string::npos) {
                auto prefix = pending.substr(0, offset);
                pending.erase(0, offset + marker.size());
                return prefix;
            }
            DWORD available = 0;
            if (!PeekNamedPipe(output, nullptr, 0, nullptr, &available, nullptr)) break;
            if (available == 0) { Sleep(20); continue; }
            char chunk[4096];
            DWORD count = 0;
            if (!ReadFile(output, chunk, std::min(available, DWORD(sizeof(chunk))), &count, nullptr) || count == 0) break;
            pending.append(chunk, count);
            require(pending.size() < 256 * 1024, "unexpectedly large console transcript");
        }
        auto tail = pending.substr(pending.size() > 1000 ? pending.size() - 1000 : 0);
        for (auto& byte : tail) {
            if (static_cast<unsigned char>(byte) < 32 && byte != '\n') byte = '.';
        }
        throw std::runtime_error("missing console output: " + marker + "\nLast output: " + tail);
    }
};

void sendInput(HANDLE input, const std::string& bytes) {
    DWORD written = 0;
    require(WriteFile(input, bytes.data(), static_cast<DWORD>(bytes.size()), &written, nullptr)
            && written == bytes.size(), "send pseudoconsole input");
}

struct ConsoleSession {
    Handle inputRead, inputWrite, outputRead, outputWrite, child;
    PseudoConsole console;
    Transcript screen{nullptr};

    ConsoleSession(const wchar_t* helper, const wchar_t* executable, const std::wstring& args = L"") {
        require(CreatePipe(&inputRead.value, &inputWrite.value, nullptr, 0) &&
                CreatePipe(&outputRead.value, &outputWrite.value, nullptr, 0), "create pseudoconsole pipes");
        require(SUCCEEDED(CreatePseudoConsole(COORD{115, 34}, inputRead.value, outputWrite.value, 0, &console.value)),
                "create pseudoconsole");
        inputRead.close();
        outputWrite.close();
        Attributes attributes(console.value);
        STARTUPINFOEXW startup{};
        startup.StartupInfo.cb = sizeof(startup);
        // Null handles with this flag bind the child to ConPTY even when this runner has pipes.
        startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
        startup.lpAttributeList = attributes.value;
        const auto command = std::wstring(L"\"") + helper + L"\" --attached \"" + executable + L"\"" + args;
        launch(helper, command, startup.StartupInfo, EXTENDED_STARTUPINFO_PRESENT, child);
        screen = Transcript(outputRead.value);
    }

    void send(const std::string& input) { sendInput(inputWrite.value, input); }
    std::string waitFor(const std::string& text) { return screen.waitFor(text); }
    void requireRestored() {
        screen.waitFor("HASHFLEET_CONSOLE_MODE_RESTORED");
        requireSuccessfulExit(child.value, 4000);
    }
};

void checkConsole(const wchar_t* helper, const wchar_t* executable, bool resizeAndQuit) {
    ConsoleSession session(helper, executable);
    const auto header = session.waitFor("DEMO");
    session.waitFor("Gamma / studio");
    if (resizeAndQuit) {
        session.send("\x1b[Bd"); // Down, then open the selected miner's details.
        session.waitFor("DETAILS / Gamma / studio");
        require(SUCCEEDED(ResizePseudoConsole(session.console.value, COORD{40, 10})), "resize pseudoconsole");
        session.waitFor("Resize to at least 45 columns");
        session.send("q");
    } else {
        session.send("\x03"); // Raw Ctrl+C must quit and run cleanup, not kill the process.
    }
    session.requireRestored();
    const bool hasLogoBlocks = header.find("\xE2\x96\x80") != std::string::npos; // U+2580
    if (resizeAndQuit) {
        require(hasLogoBlocks && header.find("38;2;245;172;38m") != std::string::npos &&
                header.find("48;2;") != std::string::npos, "Windows Terminal hint did not select the RGB dashboard/logo");
    } else {
        require(!hasLogoBlocks && header.find("38;2;") == std::string::npos &&
                header.find("48;2;") == std::string::npos, "NO_COLOR did not suppress the RGB dashboard/logo");
    }
}

std::wstring settingsOrigin(const std::wstring& port) {
    require(!port.empty() && port.size() <= 5 && port.find_first_not_of(L"0123456789") == std::wstring::npos,
            "settings fixture needs a loopback port");
    require(std::stoul(port) >= 1024 && std::stoul(port) <= 65535, "settings fixture port is out of range");
    return L"127.0.0.1:" + port;
}

void stage(ConsoleSession& session, const std::string& fieldKeys, const std::string& value) {
    session.send(fieldKeys + "\r");
    session.waitFor("Ctrl+U clear");
    session.send("\x15" + value + "\r");
    session.waitFor("1 pending changes");
}

void checkSettings(const wchar_t* helper, const wchar_t* executable, const std::wstring& port,
                   const std::wstring& scenario) {
    const bool cancel = scenario == L"cancel";
    const bool save = scenario == L"save";
    require(save || cancel || scenario == L"redirect" || scenario == L"conflict", "unknown settings test case");
    ConsoleSession session(helper, executable, L" --settings-fixture " + port + (cancel ? L" watch" : L" settings"));
    if (cancel) {
        session.waitFor("1/1");
        session.send(" "); // Stop polling while we check that cancel sends no requests.
        session.waitFor("PAUSED");
        session.send("e");
    }
    session.waitFor("HASH FLEET / SETTINGS");
    if (cancel) {
        stage(session, "3j", "1151");
        session.send("r");
        session.waitFor("1150 mV");
        session.send("u");
        session.waitFor("0 pending changes");
    }
    stage(session, "1", "virtual-gamma-updated");
    session.send("r");
    session.waitFor("changes to this miner");
    session.waitFor("APPLY + Enter:");
    if (cancel) {
        // ConPTY must preserve bracketed paste so APPLY inside it cannot become command input.
        session.send("\x1b[200~APPLY\r\x1b[201~\r");
        session.waitFor("Type APPLY, then press Enter");
        session.send("\x1b");
        session.waitFor("1 pending changes");
        session.send("q");
        session.waitFor("Discard 1 pending changes");
        session.send("y");
        session.waitFor("PAUSED");
        session.send("q");
    } else {
        if (save) {
            session.send("APPLYX\r");
            session.waitFor("Type APPLY, then press Enter");
            session.send("\x15" "APPLY");
            session.waitFor("APPLY_");
            session.send("\r");
        } else {
            session.send("APPLY\r");
        }
        session.waitFor(save ? "SAVED & VERIFIED" : "CHECK RESULT");
        // The PowerShell fixture separately proves no retry or forwarding by counting requests.
        if (scenario == L"redirect") session.waitFor("The write could not be confirmed.");
        if (scenario == L"conflict") session.waitFor("changed since you opened settings");
        session.send("\x03");
    }
    session.requireRestored();
}

void setColorHint(const wchar_t* name, const wchar_t* value) {
    require(SetEnvironmentVariableW(name, value) || (!value && GetLastError() == ERROR_ENVVAR_NOT_FOUND),
            "set pseudoconsole color hints");
}
} // namespace

int wmain(int argc, wchar_t** argv) {
    try {
        if (argc >= 3 && std::wstring(argv[1]) == L"--attached") {
            if (argc == 3) {
                runAttached(argv[2], L"watch --demo");
            } else {
                require(argc == 6 && std::wstring(argv[3]) == L"--settings-fixture", "invalid attached fixture arguments");
                const std::wstring command = argv[5];
                require(command == L"settings" || command == L"watch", "invalid fixture command");
                runAttached(argv[2], command + L" --interval 3600 " + settingsOrigin(argv[4]));
            }
        } else {
            require(argc == 2 || argc == 4, "usage: windows_cli_console ABSOLUTE_HASHFLEET_EXE [FIXTURE_PORT SCENARIO]");
            wchar_t self[32768];
            const DWORD size = GetModuleFileNameW(nullptr, self, static_cast<DWORD>(std::size(self)));
            require(size > 0 && size < std::size(self), "find console test executable");
            setColorHint(L"TERM", nullptr);
            setColorHint(L"COLORTERM", nullptr);
            setColorHint(L"WT_SESSION", L"f2409255-628a-4cdd-bd23-a112a3bd9f05");
            if (argc == 4) {
                setColorHint(L"NO_COLOR", L"1");
                checkSettings(self, argv[1], argv[2], argv[3]);
                std::wprintf(L"PASS: native ConPTY settings/%ls and exact Win32 mode restoration\n", argv[3]);
                return 0;
            }
            setColorHint(L"NO_COLOR", nullptr);
            checkConsole(self, argv[1], true);
            setColorHint(L"NO_COLOR", L"1");
            checkConsole(self, argv[1], false);
            std::puts("PASS: native ConPTY RGB and NO_COLOR, demo, arrow selection, resize, q, Ctrl+C, and exact Win32 mode restoration");
        }
        return 0;
    } catch (const std::exception& error) {
        std::fprintf(stderr, "%s\n", error.what());
        return 1;
    }
}
