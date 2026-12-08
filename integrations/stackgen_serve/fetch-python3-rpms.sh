#!/bin/sh
set -eu
# Download the pinned system Python RPMs and the pinned Python wheels.
# Pass amd64, arm64, or both. With no arguments, use this machine's architecture.
# The Docker build runs with no network, so it needs these files first.
root=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
if [ "$#" -eq 0 ]; then
  case $(uname -m) in
    x86_64) set -- amd64 ;;
    aarch64 | arm64) set -- arm64 ;;
    *)
      echo "Unsupported architecture: $(uname -m). Pass amd64 or arm64." >&2
      exit 1
      ;;
  esac
fi
for arch in "$@"; do
  case $arch in
    amd64 | arm64) ;;
    *)
      echo "Unsupported architecture: $arch. Pass amd64 or arm64." >&2
      exit 1
      ;;
  esac
done
python3 - "$root/python3-rpms.txt" "$root/rpms" "$root/python-wheels.txt" "$root/wheels" "$@" <<'PY'
import hashlib
import pathlib
import sys
import urllib.request

RPMS_PER_ARCH = 5
WHEEL_COUNT = 2

rpm_manifest, rpm_root, wheel_manifest, wheel_root, *arches = sys.argv[1:]
wanted = set(arches)


def fetch(url: str, sha: str, dest: pathlib.Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.is_file() and hashlib.sha256(dest.read_bytes()).hexdigest() == sha:
        return
    partial = dest.with_suffix(dest.suffix + ".partial")
    with urllib.request.urlopen(url, timeout=180) as response:
        partial.write_bytes(response.read())
    digest = hashlib.sha256(partial.read_bytes()).hexdigest()
    if digest != sha:
        partial.unlink()
        raise SystemExit(f"{dest.name} sha256 {digest} != {sha}")
    partial.replace(dest)


def lines(path: str) -> list[str]:
    return [
        stripped
        for stripped in (
            line.strip()
            for line in pathlib.Path(path).read_text(encoding="utf-8").splitlines()
        )
        if stripped and not stripped.startswith("#")
    ]


rpm_rows: list[tuple[str, str, str, str]] = []
for row in lines(rpm_manifest):
    arch, filename, sha, url = row.split()
    if arch in wanted:
        rpm_rows.append((arch, filename, sha, url))
missing = sorted(wanted - {arch for arch, _filename, _sha, _url in rpm_rows})
if missing:
    raise SystemExit(f"No RPMs listed for {', '.join(missing)}.")
rpm_counts = {arch: 0 for arch in wanted}
for arch, filename, sha, url in rpm_rows:
    fetch(url, sha, pathlib.Path(rpm_root) / arch / filename)
    rpm_counts[arch] += 1
bad = [
    f"{arch}={count}"
    for arch, count in sorted(rpm_counts.items())
    if count != RPMS_PER_ARCH
]
if bad:
    raise SystemExit(
        f"Expected {RPMS_PER_ARCH} RPMs per architecture, got {', '.join(bad)}."
    )

wheel_rows = [tuple(row.split()) for row in lines(wheel_manifest)]
if len(wheel_rows) != WHEEL_COUNT:
    raise SystemExit(f"Expected {WHEEL_COUNT} wheels, got {len(wheel_rows)}.")
for filename, sha, url in wheel_rows:
    fetch(url, sha, pathlib.Path(wheel_root) / filename)

for arch, count in sorted(rpm_counts.items()):
    print(f"{arch}: {count} RPMs")
print(f"{len(wheel_rows)} wheels")
PY
