"""Compare installed fork modules with the checkout manifest, without source mounts."""

import hashlib
import json
import shutil
import subprocess
import sys
from importlib.metadata import distribution, distributions
from importlib.util import find_spec
from pathlib import Path
from zipfile import ZipFile

from PIL import ImageFont


def check_xray_blockers() -> None:
    """Fail if the image ships rsync or the transformers testing_utils module."""
    assert shutil.which("rsync") is None, "rsync is installed"
    spec = find_spec("transformers")
    assert spec is not None and spec.submodule_search_locations
    leaked: list[Path] = []
    for location in spec.submodule_search_locations:
        root = Path(location)
        leaked.extend(root.glob("testing_utils.py"))
        leaked.extend(root.glob("__pycache__/testing_utils*.pyc"))
    assert not leaked, leaked


FIXED_PYTHON_RPMS = {
    "python3.14": "3.14.10-1.el10",
    "python3.14-libs": "3.14.10-1.el10",
}
FIXED_PIP = "26.2.2"
OLD_PIP_WHEELS = ("pip-24.2-*.whl", "pip-26.0.1-*.whl")


def check_system_python() -> None:
    """Require the Python RPMs that fix CVE-2026-115557."""
    for package, evr in FIXED_PYTHON_RPMS.items():
        completed = subprocess.run(
            ["rpm", "-q", "--qf", "%{VERSION}-%{RELEASE}", package],
            capture_output=True,
            text=True,
            check=False,
        )
        assert completed.returncode == 0, completed.stderr.strip()
        assert completed.stdout == evr, (package, completed.stdout, evr)


def check_pip() -> None:
    """Require pip 26.2.2 or later and no pip wheel with CVE-2026-133949."""
    version = distribution("pip").version
    assert tuple(int(part) for part in version.split(".")[:3]) >= (26, 2, 2), version
    leaked: list[Path] = []
    for root in (Path("/opt"), Path("/src"), Path("/usr/share")):
        for pattern in OLD_PIP_WHEELS:
            leaked.extend(root.rglob(pattern))
    assert not leaked, leaked
    [seed] = Path("/usr/share/python3.14-wheels").glob("pip-*.whl")
    with ZipFile(seed) as wheel:
        assert not any(name.endswith("/cacert.pem") for name in wheel.namelist()), seed


def check_brotli_fix() -> None:
    """Check the decoder Pillow loads and reject old copies in the base."""
    installed = {
        (dist.metadata["Name"].lower(), dist.version) for dist in distributions()
    }
    assert {version for name, version in installed if name == "pyarrow"} == {"26.0.1"}
    assert not ({name for name, _ in installed} & {"brotli", "brotlicffi"})
    packages = subprocess.check_output(["rpm", "-qa", "--qf", "%{NAME}\n"], text=True)
    assert not any(
        name.startswith(("nodejs", "brotli", "libbrotli"))
        for name in packages.splitlines()
    ), "Unexpected Node.js or Brotli RPM in the minimal image"
    assert shutil.which("node") is None, "Node.js is installed"
    libs = Path(distribution("pillow").locate_file("pillow.libs"))
    for library in ("libbrotlicommon", "libbrotlidec"):
        [bundled] = libs.glob(f"{library}*.so.*")
        assert bundled.name.endswith(".so.1.2.1"), bundled
    assert ImageFont.load_default(size=12).getmask("Brotli smoke").getbbox()
    loaded = Path("/proc/self/maps").read_text(encoding="utf-8").splitlines()
    paths = {line.split()[-1] for line in loaded if "/libbrotli" in line}
    assert len(paths) == 2 and all(path.endswith(".so.1.2.1") for path in paths), paths


def main() -> None:
    manifest = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    installed = distribution(manifest["distribution"])
    assert installed.version == manifest["version"]
    for relative, expected in manifest["files"].items():
        actual = hashlib.sha256(
            Path(installed.locate_file(relative)).read_bytes()
        ).hexdigest()
        assert actual == expected, relative
    check_xray_blockers()
    check_system_python()
    check_pip()
    check_brotli_fix()
    print(
        json.dumps(
            {
                "distribution": manifest["distribution"],
                "version": installed.version,
                "verified_files": len(manifest["files"]),
            }
        )
    )


if __name__ == "__main__":
    main()
