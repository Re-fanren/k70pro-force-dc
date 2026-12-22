#!/usr/bin/env python3
"""Build a clean, flashable zip for k70pro_force_dc (stdlib only)."""

from pathlib import Path
import re
import sys
import zipfile

ROOT = Path(__file__).resolve().parent
MODULE_DIR = ROOT / "module"
DIST_DIR = ROOT / "dist"

FORBIDDEN_NAMES = {
    "mi.xml",
    "mi.xml.tmp",
    ".xml_stamp",
    "dc_off",
    "last_boot.log",
}

EXEC_NAMES = {"update-binary"}
TEXT_SUFFIXES = {".sh", ".prop", ".md", ".txt"}


def read_version(module_prop: Path) -> str:
    text = module_prop.read_text(encoding="utf-8")
    m = re.search(r"^version=(.+)$", text, re.MULTILINE)
    if not m:
        raise ValueError("Missing version= in module/module.prop")
    return m.group(1).strip()


def normalize_lf(data: bytes) -> bytes:
    return data.replace(b"\r\n", b"\n").replace(b"\r", b"\n")


def main() -> int:
    if not MODULE_DIR.is_dir():
        print(f"ERROR: module dir not found: {MODULE_DIR}", file=sys.stderr)
        return 1

    files = sorted(p for p in MODULE_DIR.rglob("*") if p.is_file())
    if not files:
        print("ERROR: module dir is empty", file=sys.stderr)
        return 1

    for path in files:
        rel = path.relative_to(MODULE_DIR)
        if path.name in FORBIDDEN_NAMES or path.name.endswith(".log"):
            print(f"ERROR: forbidden runtime/proprietary file in module/: {rel}", file=sys.stderr)
            return 1

    version = read_version(MODULE_DIR / "module.prop")
    DIST_DIR.mkdir(parents=True, exist_ok=True)
    out_zip = DIST_DIR / f"k70pro-force-dc-{version}.zip"

    with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for path in files:
            rel_posix = path.relative_to(MODULE_DIR).as_posix()
            raw = path.read_bytes()
            is_text = path.suffix in TEXT_SUFFIXES or path.name in {"update-binary", "updater-script"}
            if is_text:
                raw = normalize_lf(raw)

            info = zipfile.ZipInfo(rel_posix, date_time=(2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            is_exec = (path.suffix == ".sh" and path.name != "config.sh") or path.name in EXEC_NAMES
            mode = 0o755 if is_exec else 0o644
            info.external_attr = (0o100000 | mode) << 16
            zf.writestr(info, raw)

    # Verify archive integrity and ensure zero forbidden files / zero CR bytes
    with zipfile.ZipFile(out_zip, "r") as zf:
        bad = zf.testzip()
        if bad is not None:
            print(f"ERROR: corrupt zip entry: {bad}", file=sys.stderr)
            return 1
        print(f"Built: {out_zip} ({out_zip.stat().st_size} bytes)")
        for info in zf.infolist():
            mode = (info.external_attr >> 16) & 0o777
            data = zf.read(info.filename)
            cr = data.count(b"\r")
            assert cr == 0, f"CR byte found in {info.filename}"
            assert Path(info.filename).name not in FORBIDDEN_NAMES
            print(f"  {oct(mode)}  {len(data):5d}B  cr={cr}  {info.filename}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
