#!/bin/sh
# Downloads what tools/check-win32.py and tools/link-on-mac.sh need into reference/, which is not
# committed: the Win32 import library that Microsoft publishes on crates.io (MIT or Apache-2.0), and
# the mingw-w64 Windows headers (Zope Public License and public domain).
set -eu
version=0.53.1
sum=d6bbff5f0aada427a1e5a6da5f1f98158182f26556f345ac9e04d36d0ebed650
headers=8960fd4f07d16fce0c1217a1da701b74c1b39998
dir=$(cd "$(dirname "$0")/.." && pwd)/reference
mkdir -p "$dir/winlib" "$dir/mingw-w64"

cd "$dir/winlib"
curl -fsSL -A 'bloodstats build check' "https://static.crates.io/crates/windows_x86_64_msvc/windows_x86_64_msvc-$version.crate" -o c.tgz
# Linux and Git for Windows have sha256sum; a Mac has shasum.
if command -v sha256sum >/dev/null; then check=sha256sum; else check='shasum -a 256'; fi
echo "$sum  c.tgz" | $check -c -
tar -xzf c.tgz

cd "$dir/mingw-w64"
git init -q
git sparse-checkout set mingw-w64-headers
git fetch -q --depth 1 --filter=blob:none https://github.com/mingw-w64/mingw-w64.git "$headers"
git -c advice.detachedHead=false checkout -q FETCH_HEAD
