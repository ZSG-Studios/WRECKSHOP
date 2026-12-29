"""Exercise the installed Foundry operator in an isolated Blender profile."""

import os
from pathlib import Path
import sys

import addon_utils
import bpy

if bpy.app.version[:2] != (5, 3):
    raise RuntimeError(f"Foundry requires Blender 5.3, got {bpy.app.version_string}")
if not __debug__:
    raise RuntimeError("Foundry fixture checks require Python assertions")

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "validation"))

from foundry_selection import operation, select
from installed_cases import CASES
from installed_cases.fixtures import Fixtures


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
    module, = (m for m in addon_utils.modules() if m.__name__.endswith(".wreckshop_foundry"))
    source = Path(module.__file__).resolve(strict=True)
    if source != expected:
        raise RuntimeError(f"Expected installed Foundry at {expected}, discovered {source}")
    extension = addon_utils.enable(module.__name__)
    if extension is None:
        raise RuntimeError(f"Could not enable installed Foundry at {expected}")
    try:
        source = Path(extension.__file__).resolve(strict=True)
        if source != expected:
            raise RuntimeError(f"Expected installed Foundry at {expected}, loaded {source}")
        fixtures = Fixtures(directory, extension)
        for name, case in cases.items():
            with operation("PASS", name, case):
                case.check(fixtures)
    finally:
        addon_utils.disable(module.__name__)
    if len(cases) == len(CASES):
        print("FOUNDRY HEADLESS PASS", flush=True)


if __name__ == "__main__":
    main()
