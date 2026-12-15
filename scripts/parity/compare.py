"""Compare native implementations with a strict tolerance for floating point math."""
import csv
import math
import pathlib
import sys


def load(path):
    rows = list(csv.reader(path.open(encoding="utf-8-sig")))
    result = {row[0]: [float(value) for value in row[1:]] for row in rows}
    if len(result) != len(rows) or not rows:
        raise ValueError(f"Empty or duplicate samples in {path}")
    return result


directory = pathlib.Path(sys.argv[1])
files = [directory / "windows.csv", directory / "macos.csv"]
if not all(file.is_file() for file in files):
    raise SystemExit("Need windows.csv and macos.csv from native platform jobs")
expected = load(files[0])
for file in files[1:]:
    actual = load(file)
    if expected.keys() != actual.keys():
        raise SystemExit(f"Scenario mismatch: {file}")
    for key, values in expected.items():
        if len(values) != len(actual[key]):
            raise SystemExit(f"Field mismatch: {file} {key}")
        for index, (a, b) in enumerate(zip(values, actual[key])):
            if not (math.isfinite(a) and math.isfinite(b) and math.isclose(a, b, rel_tol=1e-9, abs_tol=1e-7)):
                raise SystemExit(f"Behavior drift: {file.name} {key} field {index}: {a} != {b}")
print(f"PASS: {len(files)} native exports agree across {len(expected)} motion/input/projection samples")
