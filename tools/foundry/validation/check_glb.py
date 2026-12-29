"""Check selected Foundry fixtures directly from GLB JSON and binary data."""

from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from foundry_glb import Glb
from foundry_selection import operation, select
from source_cases import GLB_CASES


def main():
    directory, cases = select(__doc__, GLB_CASES, sys.argv[1:])
    for name, case in cases.items():
        with operation("PASS", name, case):
            path = directory / (case.NAME + ".glb")
            case.check(Glb(path))
            print(f"PASS {path.name}", flush=True)


if __name__ == "__main__":
    main()
