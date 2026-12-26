#!/bin/sh
# Builds a Windows x64 .exe on a Mac: tools/link-on-mac.sh monitor.main out/bloodstats.exe [gui|console]
# Needs Homebrew's llvm, a Rust toolchain (for rust-lld) and tools/fetch-reference.sh run once.
# The result is for checking that a program links. Windows CI makes the builds that get used.
set -eu
entry=$1
out=$2
subsystem=${3:-gui}
root=$(cd "$(dirname "$0")/.." && pwd)
llvm=${LLVM_BIN:-/opt/homebrew/opt/llvm/bin}
lld=${RUST_LLD:-$(ls "$HOME"/.rustup/toolchains/*/lib/rustlib/*/bin/rust-lld | head -n 1)}
winlib=$(ls "$root"/reference/winlib/windows_x86_64_msvc-*/lib/*.lib | head -n 1)
target=x86_64-pc-windows-msvc
work=$(mktemp -d "${TMPDIR:-/tmp}/bloodstats-link.XXXXXX")
trap 'rm -rf "$work"' EXIT

(cd "$root" && blood build "$entry" --emit-ir --target "$target" -o "$work/ir")
if grep -q '^native-src:' "$work/ir/MANIFEST.txt"; then
    echo "link-on-mac: this program has C sources, which need the Windows SDK headers" >&2
    exit 1
fi
flags=$(sed -n 's/^cflags: //p' "$work/ir/MANIFEST.txt")
export flags llvm work
find "$work/ir" -name '*.ll' | xargs -P 2 -I {} sh -c '"$llvm/clang" -c $flags "$1" -o "$work/$(basename "$1").obj"' _ {}
"$llvm/clang" -c -O2 -ffreestanding -fno-builtin -Wall --target="$target" "$root/tools/maclink/crt.c" -o "$work/crt.obj"
"$llvm/llvm-dlltool" -m i386:x86-64 -d "$root/tools/maclink/ucrtbase.def" -l "$work/ucrtbase.lib"

case $subsystem in gui) sub=WINDOWS ;; *) sub=CONSOLE ;; esac
mkdir -p "$(dirname "$out")"
"$lld" -flavor link /NOLOGO /Brepro /MACHINE:X64 "/SUBSYSTEM:$sub" /ENTRY:mainCRTStartup /NODEFAULTLIB \
    /STACK:8388608 /OPT:REF /OPT:SAFEICF /MANIFEST:NO "/OUT:$out" "$work"/*.obj "$work"/ir/*.res "$work/ucrtbase.lib" "$winlib"
ls -l "$out"
