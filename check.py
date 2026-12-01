"""Validate six df readings and report which filesystem grew per operation."""
import sys
from pathlib import Path


def read_samples(path, layout):
    samples = {}
    for line in Path(path).read_text().splitlines():
        if line.startswith("SAMPLE,"):
            _, label, stage, system, data = line.split(",")
            if label != layout or stage in samples:
                raise ValueError(f"unexpected or duplicate sample: {line}")
            samples[stage] = (int(system), int(data))
    if list(samples) != ["baseline", "pull", "volume"]:
        raise ValueError(f"{path}: incomplete or unordered samples")
    return samples


def report(layout, samples):
    for before, after, minimum in [("baseline", "pull", 2048), ("pull", "volume", 65536)]:
        system, data = (end - start for start, end in zip(samples[before], samples[after]))
        print(f"DELTA,{layout},{after},{system},{data} KiB", file=sys.stderr)
        if system >= minimum and abs(data) < 1024:
            disk = "system"
        elif data >= minimum and abs(system) < 1024:
            disk = "data"
        else:
            raise ValueError(f"{layout}/{after}: ambiguous growth or too little data")
        print(f"{layout} {after} {disk}")


if __name__ == "__main__":
    try:
        for layout, path in zip(("split", "together"), sys.argv[1:], strict=True):
            report(layout, read_samples(path, layout))
    except (ValueError, OSError) as error:
        sys.exit(str(error))
