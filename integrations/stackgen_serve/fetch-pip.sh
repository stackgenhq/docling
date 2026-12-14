#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
python3 - "$root/wheels" <<'PY'
import hashlib
import sys
import urllib.request
from pathlib import Path

root = Path(sys.argv[1])
name = "pip-26.2.2-py3-none-any.whl"
url = (
    "https://files.pythonhosted.org/packages/3f/06/"
    "3e4420302363fbb71be3c7f35ce042f54bfca330e3e66b3a2e3c4cca579f/" + name
)
sha = "fd7f4dfa8190e014013b9f08f3e973f4e4c26ffd179a204895533a7254813a70"
root.mkdir(parents=True, exist_ok=True)
path = root / name
if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != sha:
    with urllib.request.urlopen(url, timeout=180) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != sha:
        raise SystemExit(f"{name} checksum mismatch")
    path.write_bytes(data)
PY
