"""Exercise the installed Foundry operator in an isolated Blender profile."""

from hashlib import sha256
import json
import os
from pathlib import Path
import sys
from zipfile import ZipFile

import addon_utils
import bpy

if bpy.app.version[:2] != (5, 3):
    raise RuntimeError(f"Foundry requires Blender 5.3, got {bpy.app.version_string}")
if not __debug__:
    raise RuntimeError("Foundry fixture checks require Python assertions")

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "validation"))

from foundry_glb import file_sha256
from foundry_selection import operation, select
from installed_cases import CASES
from installed_cases.fixtures import Fixtures


# These digests bind the two package documents through the already pinned driver.
_PACKAGE_DOCUMENTS = {
    "LICENSE.txt": "bf34376e3bc7d1822342573c39317784667c3712faf5d70ba9f55c8def22ea72",
    "README.md": "e2e438ce1b53c95283bb8368c07d3495fb91fc8af5559d7963e56b458e9a3dce",
}


def check_package_documents(directory, installed):
    source = Path(__file__).resolve().parents[1]
    archives = list(directory.glob("wreckshop_foundry*.zip"))
    if len(archives) != 1:
        raise RuntimeError("Expected exactly one Foundry archive in the run directory")
    with ZipFile(archives[0]) as archive:
        members = archive.namelist()
        for name, digest in _PACKAGE_DOCUMENTS.items():
            checkout_file = source.parents[2] / "LICENSES" / "MIT.txt" if name == "LICENSE.txt" else source / name
            if file_sha256(checkout_file) != digest:
                raise RuntimeError(f"Foundry package document pin differs: {name}")
            if members.count(name) != 1 or sha256(archive.read(name)).hexdigest() != digest:
                raise RuntimeError(f"Foundry archive document differs: {name}")
            if file_sha256(installed / name) != digest:
                raise RuntimeError(f"Installed Foundry package document differs: {name}")


def retain_glb_receipt(directory, fixtures):
    digests = {}
    for path, digest in fixtures.glb_digests.items():
        if file_sha256(path) != digest:
            raise RuntimeError(f"Installed Foundry GLB changed during validation: {path.name}")
        digests[path.name] = digest
    with (directory / "installed-glbs.sha256.json").open("x", encoding="ascii") as stream:
        json.dump(digests, stream, sort_keys=True)
        stream.write("\n")


def main():
    directory, cases = select(__doc__, CASES, sys.argv[sys.argv.index("--") + 1:])
    if not directory.is_dir():
        raise FileNotFoundError(directory)
    # The standalone command puts the profile directly in the output directory.
    root = Path(os.environ["BLENDER_USER_EXTENSIONS"]).resolve(strict=True)
    if root not in (directory / "blender-user" / "extensions", directory / "extensions"):
        raise RuntimeError(f"Foundry extensions directory is outside the run profile: {root}")
    expected = root / "user_default" / "wreckshop_foundry" / "__init__.py"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    candidates = [m for m in addon_utils.modules() if m.__name__.endswith(".wreckshop_foundry")]
    if len(candidates) != 1:
        raise RuntimeError(
            f"Expected one installed Foundry at {expected}, discovered {len(candidates)}"
        )
    module, = candidates
    source = Path(module.__file__).resolve(strict=True)
    if source != expected:
        raise RuntimeError(f"Expected installed Foundry at {expected}, discovered {source}")
    check_package_documents(directory, expected.parent)
    enable_errors = []
    extension = addon_utils.enable(module.__name__, handle_error=enable_errors.append)
    if extension is None:
        cause = enable_errors[0] if enable_errors else None
        raise RuntimeError(f"Could not enable installed Foundry at {expected}") from cause
    primary_error = None
    try:
        if enable_errors:
            raise RuntimeError(f"Installed Foundry reported an enable error at {expected}") from enable_errors[0]
        source = Path(extension.__file__).resolve(strict=True)
        if source != expected:
            raise RuntimeError(f"Expected installed Foundry at {expected}, loaded {source}")
        fixtures = Fixtures(directory, extension)
        for name, case in cases.items():
            with operation("PASS", name, case):
                case.check(fixtures)
    except BaseException as error:
        primary_error = error
        raise
    finally:
        disable_errors = []
        try:
            addon_utils.disable(module.__name__, handle_error=disable_errors.append)
        except Exception as error:
            disable_errors.append(error)
        if disable_errors:
            if primary_error is None:
                raise RuntimeError(f"Could not disable installed Foundry at {expected}") from disable_errors[0]
            for error in disable_errors:
                primary_error.add_note(f"Foundry disable also failed: {error}")
    check_package_documents(directory, expected.parent)
    for name, digest in _PACKAGE_DOCUMENTS.items():
        print(f"FOUNDRY PACKAGE-DOC {name} {digest}", flush=True)
    retain_glb_receipt(directory, fixtures)
    if len(cases) == len(CASES):
        print("FOUNDRY HEADLESS PASS", flush=True)


if __name__ == "__main__":
    main()
