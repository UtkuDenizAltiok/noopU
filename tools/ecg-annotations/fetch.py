"""Fetch only public beat annotations and timing headers from pinned PhysioNet releases.
Open Data Commons Attribution License 1.0. See the study notes for citations.
No ECG waveforms, owner records, network uploads or patient identifiers.
"""
from concurrent.futures import ThreadPoolExecutor
import hashlib
from pathlib import Path
import re
import subprocess
import sys

SOURCES = {
    "wrist": ("3d187a65462656a830072f536363f44c7e48c05fc251fbf3025c23c3f11e732e", 38,
              r"s[0-9]+_(?:high_resistance_bike|low_resistance_bike|run|walk)\.(?:atr|hea)"),
    "nsr2db": ("8c4a45bc0cfcee86ac3427425d3e82d0194242de289d9efa7df99d823d50b4f9", 54, r"nsr[0-9]{3}\.ecg"),
    "nsrdb": ("69d41157fa37a69238772ae737bb1777ebfcaf3b2bdb8ade039d8f88ccaf58f7", 18, r"[0-9]{5}\.atr"),
    "mitdb": ("b61158a96d5f2ca80edfb354a9a66a6324836c390a84e1966dcee2b907d6be43", 48, r"[0-9]{3}\.atr"),
}


def checked(dataset, directory, name, expected):
    path = directory / name
    if path.is_file():
        data = path.read_bytes()
    else:
        data = subprocess.check_output([
            "curl", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
            "--max-filesize", "1048576", "--retry-all-errors", "--retry", "4", "--max-time", "60", f"https://physionet.org/files/{dataset}/1.0.0/{name}",
        ])
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError(f"Unexpected content for {name}")
    if not path.exists():
        with path.open("xb") as f:
            f.write(data)
    return data


def main(root, dataset):
    digest, count, pattern = SOURCES[dataset]
    directory = root / f"{dataset}-1.0.0-ann"
    directory.mkdir(parents=True, exist_ok=True)
    lines = checked(dataset, directory, "SHA256SUMS.txt", digest).decode("ascii").splitlines()
    hashes = {name: digest for digest, name in map(str.split, lines)}
    names = sorted(name for name in hashes if re.fullmatch(pattern, name))
    if len(names) != count:
        raise ValueError("Unexpected release manifest")
    with ThreadPoolExecutor(max_workers=3) as pool:
        size = sum(len(b) for b in pool.map(lambda name: checked(dataset, directory, name, hashes[name]), names))
    print(f"Checked {len(names)} {dataset} 1.0.0 reference files, {size} bytes")


if __name__ == "__main__":
    for dataset in sys.argv[2:] or SOURCES:
        main(Path(sys.argv[1]), dataset)
