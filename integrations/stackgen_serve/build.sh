#!/bin/sh
set -eu
# Run from the repository root. Keep wheel inputs explicit and remove stale wheels.
rm -f integrations/stackgen_serve/dist/*.whl
uv build --wheel --build-constraints integrations/stackgen_serve/build-constraints.txt --out-dir integrations/stackgen_serve/dist
uv build --wheel --build-constraints integrations/stackgen_serve/build-constraints.txt integrations/stackgen_serve --out-dir integrations/stackgen_serve/dist
sh integrations/stackgen_serve/fetch-pip.sh
case $(uname -m) in
  x86_64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
  *) echo 'Unsupported architecture' >&2; exit 1 ;;
esac
if [ ! -f "integrations/stackgen_serve/pillow-wheels/$arch/SHA256SUMS" ]; then
  sh integrations/stackgen_serve/build-pillow.sh
fi
docker build --network=none -f integrations/stackgen_serve/Dockerfile -t stackgen-docling:fork-review .
