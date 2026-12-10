"""Compare installed fork modules with the checkout manifest, without source mounts."""

import hashlib
import json
import shutil
import subprocess
import sys
from importlib.metadata import distribution, distributions
from importlib.util import find_spec
from pathlib import Path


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
    "python3": "3.9.25-16.el9_9",
    "python3-libs": "3.9.25-16.el9_9",
    "python3.12": "3.12.16-2.el9_9",
    "python3.12-libs": "3.12.16-2.el9_9",
    "python3.12-devel": "3.12.16-2.el9_9",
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


def check_brotli_fix() -> None:
    """Require the patched decoder builds from the pinned base image."""
    installed = {
        (dist.metadata["Name"].lower(), dist.version) for dist in distributions()
    }
    assert {version for name, version in installed if name == "pyarrow"} == {"26.0.1"}
    assert not ({name for name, _ in installed} & {"brotli", "brotlicffi"})
    packages = subprocess.check_output(
        [
            "rpm",
            "-q",
            "--qf",
            "%{VERSION}-%{RELEASE}\\n",
            "brotli",
            "libbrotli",
            "brotli-devel",
        ],
        text=True,
    ).splitlines()
    assert packages == ["1.0.9-11.el9"] * 3, packages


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
