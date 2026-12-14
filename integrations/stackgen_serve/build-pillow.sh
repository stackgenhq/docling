#!/bin/sh
set -eu
# Temporary backport of https://github.com/python-pillow/Pillow/pull/10340.
# Run on a native runner for the target architecture. Remove this after the
# pinned Serve base ships an official Pillow wheel with patched Brotli.
root=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
case $(uname -m) in
  x86_64) arch=amd64; cibw_arch=x86_64 ;;
  arm64|aarch64) arch=arm64; cibw_arch=aarch64 ;;
  *) echo 'Unsupported Pillow wheel architecture' >&2; exit 1 ;;
esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pillow=293218ad059d994baf1777d882911bed6a49704a
git init -q "$work/pillow"
git -C "$work/pillow" fetch --depth 1 https://github.com/python-pillow/Pillow.git "$pillow"
git -C "$work/pillow" checkout -q --detach "$pillow"
git -C "$work/pillow" submodule update --init --depth 1
cd "$work/pillow"
python3 - <<'PY'
from pathlib import Path
p = Path('.github/dependencies.json')
s = p.read_text()
old = '"brotli": "1.2.0"'
if s.count(old) != 1:
    raise SystemExit('Unexpected upstream Pillow Brotli pin')
p.write_text(s.replace(old, '"brotli": "1.2.1"'))
PY
CIBW_ARCHS="$cibw_arch" CIBW_BUILD='cp314-manylinux_*' \
  uvx --from cibuildwheel==4.3.1 cibuildwheel --platform linux --output-dir "$work/wheels"
set -- "$work"/wheels/pillow-13.0.0-*.whl
[ "$#" -eq 1 ] && [ -f "$1" ]
python3 - "$1" <<'PY'
import sys
from zipfile import ZipFile
with ZipFile(sys.argv[1]) as wheel:
    libs = [name for name in wheel.namelist() if name.startswith('pillow.libs/libbrotli')]
    if len(libs) != 2 or not all(name.endswith('.so.1.2.1') for name in libs):
        raise SystemExit(f'Expected two patched Pillow Brotli libraries, got {libs}')
PY
out="$root/pillow-wheels/$arch"
mkdir -p "$out"
rm -f "$out"/*.whl
cp "$1" "$out/"
(cd "$out"; shasum -a 256 ./*.whl > SHA256SUMS)
