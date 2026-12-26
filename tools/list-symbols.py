"""Rewrites the `ffi.symbols` list in lib/winapi/package.blood from the declarations in sys.blood."""
import pathlib
import re

root = pathlib.Path(__file__).resolve().parent.parent / "lib" / "winapi"
source = (root / "sys.blood").read_text()
names = sorted(set(re.findall(r'= "(\w+)";', source)) | {"app_wndproc"})
manifest = root / "package.blood"
listed = "symbols: [\n" + "".join(f'            "{name}",\n' for name in names) + "        ]"
manifest.write_text(re.sub(r"symbols: \[.*?\]", listed, manifest.read_text(), flags=re.S))
