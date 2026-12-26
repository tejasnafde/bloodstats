"""Compares lib/winapi with the real Windows headers, using a C++ compiler on any machine.

Blood trusts what we declare about C. A wrong field offset or parameter size would compile here and
corrupt memory on Windows. This turns the declarations into `static_assert`s against mingw-w64's
headers and compiles them for Windows.

    python3 tools/check-win32.py [path to mingw-w64-headers] [clang++]
"""
import pathlib
import re
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
HEADERS = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "reference/mingw-w64/mingw-w64-headers")
CLANG = sys.argv[2] if len(sys.argv) > 2 else "/opt/homebrew/opt/llvm/bin/clang++"

SIZES = {"u8": 1, "i8": 1, "u16": 2, "i16": 2, "u32": 4, "i32": 4, "f32": 4, "u64": 8, "i64": 8, "f64": 8}

# Blood struct -> (Windows struct, its fields in the same order)
STRUCTS = {
    "Point": ("POINT", "x y"),
    "Rect": ("RECT", "left top right bottom"),
    "Msg": ("MSG", "hwnd message wParam lParam time pt.x pt.y pt.y+4"),
    "WndClass": ("WNDCLASSEXW", "cbSize style lpfnWndProc cbClsExtra cbWndExtra hInstance hIcon hCursor hbrBackground lpszMenuName lpszClassName hIconSm"),
    "NotifyIcon": ("NOTIFYICONDATAW", "cbSize hWnd uID uFlags uCallbackMessage hIcon szTip dwState dwStateMask szInfo uVersion szInfoTitle dwInfoFlags guidItem hBalloonIcon"),
    "IconInfo": ("ICONINFO", "fIcon xHotspot yHotspot hbmMask hbmColor"),
    "MemoryStatus": ("MEMORYSTATUSEX", "dwLength dwMemoryLoad ullTotalPhys ullAvailPhys ullTotalPageFile ullAvailPageFile ullTotalVirtual ullAvailVirtual ullAvailExtendedVirtual"),
    "DiskPerformance": ("DISK_PERFORMANCE", "BytesRead BytesWritten ReadTime WriteTime IdleTime ReadCount WriteCount QueueDepth SplitCount QueryTime StorageDeviceNumber StorageManagerName"),
}

# Expression in the headers -> the number the Blood code uses for it. Blood constants are read by name.
CONSTANTS = {
    "offsetof(MIB_IF_TABLE2, Table)": "IF_FIRST_ROW",
    "sizeof(MIB_IF_ROW2)": "IF_ROW_BYTES",
    "offsetof(MIB_IF_ROW2, InterfaceAndOperStatusFlags)": "IF_FLAGS",
    "offsetof(MIB_IF_ROW2, OperStatus)": "IF_OPER_STATUS",
    "offsetof(MIB_IF_ROW2, InOctets)": "IF_IN_OCTETS",
    "offsetof(MIB_IF_ROW2, OutOctets)": "IF_OUT_OCTETS",
    **{name: name for name in ("WM_CLOSE WM_ACTIVATE WM_PAINT WM_SETTINGCHANGE WM_DISPLAYCHANGE WM_CONTEXTMENU "
                               "WM_TIMER WM_LBUTTONUP WM_RBUTTONUP WM_DPICHANGED NIM_ADD NIM_MODIFY NIM_DELETE").split()},
    "NIF_MESSAGE | NIF_ICON | NIF_TIP": "NIF_ALL",
    "IOCTL_DISK_PERFORMANCE": 0x00070020,
    "PDH_FMT_DOUBLE | PDH_FMT_NOCAP100": 0x8200,
    "(unsigned)PDH_MORE_DATA": 0x800007D2,
    "sizeof(PDH_FMT_COUNTERVALUE_ITEM_W)": 24,
    "offsetof(PDH_FMT_COUNTERVALUE_ITEM_W, FmtValue)": 8,
    "offsetof(PDH_FMT_COUNTERVALUE, doubleValue)": 8,
    "PDH_CSTATUS_NEW_DATA": 1,
    "SRCCOPY": 0x00CC0020,
    "DC_BRUSH": 18,
    "ETO_CLIPPED": 4,
    "TA_RIGHT": 2,
    "ANTIALIASED_QUALITY": 4,
    "TPM_RIGHTBUTTON | TPM_NONOTIFY | TPM_RETURNCMD": 0x0182,
    "WS_POPUP": "STYLE_BARE",
    "WS_EX_TOOLWINDOW | WS_EX_TOPMOST": "EX_PANEL",
    "WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_LAYERED | WS_EX_NOACTIVATE": "EX_OVERLAY",
    "SWP_NOACTIVATE | SWP_SHOWWINDOW": "SHOW_QUIETLY",
    "LWA_COLORKEY": 1,
    "MF_CHECKED": 8,
    "RRF_RT_REG_DWORD": 0x10,
    "RRF_RT_REG_SZ": 2,
    "QUNS_BUSY": 2,
    "QUNS_RUNNING_D3D_FULL_SCREEN": 3,
    "QUNS_PRESENTATION_MODE": 4,
}


def layout(fields):
    """The offset of each field and the struct's size, by the C rules that `@repr(C)` follows."""
    at, widest, offsets = 0, 1, []
    for kind in fields:
        array = re.fullmatch(r"\[(\w+); (\d+)\]", kind)
        align = SIZES[array[1] if array else kind]
        at = -(-at // align) * align
        offsets.append(at)
        at += align * (int(array[2]) if array else 1)
        widest = max(widest, align)
    return offsets, -(-at // widest) * widest


def struct_checks():
    source = (ROOT / "lib/winapi/types.blood").read_text(encoding="utf-8")
    found = dict(re.findall(r"pub struct (\w+) \{(.*?)\n?\}", source, flags=re.S))
    assert found.keys() == STRUCTS.keys(), f"structs without a check: {found.keys() ^ STRUCTS.keys()}"
    for name, (win, win_fields) in STRUCTS.items():
        kinds = re.findall(r"pub \w+: (\[\w+; \d+\]|\w+)", found[name])
        offsets, size = layout(kinds)
        names = win_fields.split()
        assert len(names) == len(offsets), f"{name}: {len(offsets)} fields, expected {len(names)}"
        yield f'static_assert(sizeof({win}) == {size}, "{name} size");'
        for field, offset in zip(names, offsets):
            field, _, extra = field.partition("+")
            yield f'static_assert(offsetof({win}, {field}) + {extra or 0} == {offset}, "{name}.{field}");'


def constant_checks():
    source = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "lib/winapi").glob("*.blood"))
    named = {k: int(v.replace("_", ""), 0) for k, v in re.findall(r"const (\w+): u\d+ = (\w+)", source)}
    for expression, value in CONSTANTS.items():
        value = named[value] if isinstance(value, str) else value
        yield f'static_assert((unsigned long long)({expression}) == {value}ULL, "{expression}");'


def function_checks():
    source = (ROOT / "lib/winapi/sys.blood").read_text(encoding="utf-8")
    for params, result, symbol in re.findall(r"^    fn \w+\((.*?)\)(?: -> (\w+))? = \"(\w+)\";", source, flags=re.M):
        sizes = [SIZES[result] if result else 0]
        for param in filter(None, re.split(r", (?=@ptr|mut |\w+:)", params)):
            by_address = param.startswith(("@ptr", "mut ")) or param.split(": ")[1] not in SIZES
            sizes.append(8 if by_address else SIZES[param.split(": ")[1]])
        yield f'static_assert(same(&{symbol}, {{{", ".join(map(str, sizes))}}}), "{symbol} parameters");'


PRELUDE = """
#define WINVER 0x0A00
#define _WIN32_WINNT 0x0A00
#define NTDDI_VERSION 0x0A000006
#include <winsock2.h>
#include <windows.h>
#include <cstddef>
#include <initializer_list>
#include <winioctl.h>
#include <ws2ipdef.h>
#include <iphlpapi.h>
#include <netioapi.h>
#include <pdh.h>
#include <pdhmsg.h>
#include <shellapi.h>
#include <dwmapi.h>
template <class T> constexpr int width() { if constexpr (__is_same(T, void)) return 0; else return sizeof(T); }
template <class R, class... A> constexpr bool same(R (*)(A...), std::initializer_list<int> want) {
    int have[] = {width<R>(), width<A>()...};
    if (want.size() != sizeof...(A) + 1) return false;
    int i = 0;
    for (int w : want) if (have[i++] != w) return false;
    return true;
}
"""


def main():
    checks = [*struct_checks(), *constant_checks(), *function_checks()]
    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)
        # The only generated headers. The C runtime version is the one Windows 10 and 11 ship (UCRT).
        for template in [HEADERS / "crt/_mingw.h.in", *(HEADERS / "include").glob("*.in"), *(HEADERS / "crt/sdks").glob("*.in")]:
            text = template.read_text(encoding="utf-8").replace("@DEFAULT_MSVCRT_VERSION@", "0xE00")
            text = re.sub(r"@\w+@", "", text)
            (tmp / template.name.removesuffix(".in")).write_text(text, encoding="utf-8")
        # Two C++ library headers, so no C++ library is needed.
        (tmp / "cstddef").write_text("#include <stddef.h>\n")
        (tmp / "initializer_list").write_text(
            "#pragma once\nnamespace std { template <class E> class initializer_list { const E *b; size_t n;"
            " constexpr initializer_list(const E *p, size_t c) : b(p), n(c) {} public:"
            " constexpr size_t size() const { return n; } constexpr const E *begin() const { return b; }"
            " constexpr const E *end() const { return b + n; } }; }\n")
        (tmp / "check.cpp").write_text(PRELUDE + "\n".join(checks) + "\n")
        result = subprocess.run([CLANG, "--target=x86_64-w64-windows-gnu", "-std=c++17", "-fsyntax-only", "-w", "-ferror-limit=0",
                                 "-nostdinc++", "-I", tmp, "-isystem", HEADERS / "crt", "-isystem", HEADERS / "include", tmp / "check.cpp"])
    if result.returncode:
        sys.exit("check-win32: the declarations above do not match the Windows headers")
    print(f"ok: {len(checks)} layouts, constants and signatures match the Windows headers")


main()
