"""Exact native selection and receipts shared by the Foundry entry points."""

import argparse
from contextlib import contextmanager
import os
from pathlib import Path
import time


def select(description, cases, argv):
    parser = argparse.ArgumentParser(description=description, allow_abbrev=False)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--case", action="append", choices=cases)
    args = parser.parse_args(argv)
    selected = args.case or list(cases)
    if len(set(selected)) != len(selected):
        parser.error("duplicate Foundry case")
    return args.directory.resolve(), {name: cases[name] for name in selected}


def admit(stage, name):
    """Let the Lua coordinator admit each operation inside a shared process."""
    directory = os.environ.get("WRECKSHOP_FOUNDRY_GATE")
    if not directory:
        return
    root = Path(directory)
    marker = root / f"{stage}-{name}"
    marker.with_suffix(".request").touch(exist_ok=False)
    deadline = time.monotonic() + 60
    while True:
        if (root / "cancel").exists():
            raise RuntimeError("Foundry selection cancelled")
        if marker.with_suffix(".start").is_file():
            return
        if time.monotonic() >= deadline:
            raise RuntimeError("Foundry coordinator did not admit this operation")
        time.sleep(0.01)


@contextmanager
def operation(stage, name, case):
    source = Path(case.__file__).resolve().relative_to(Path(__file__).resolve().parents[1])
    detail = f"{name} {source.as_posix()}"
    print(f"FOUNDRY BEGIN {detail}", flush=True)
    try:
        admit(stage, name)
        yield
    except Exception as error:
        print(f"FOUNDRY FAIL {detail}", flush=True)
        raise RuntimeError(f"rendering-foundry {stage} failed for {detail}: {error}") from error
    print(f"FOUNDRY {stage} {detail}", flush=True)
