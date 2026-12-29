"""Exercise the Swift deep-buffer reader with two published records. No personal files needed."""
import json
import os
from pathlib import Path
import subprocess
import tempfile


def main():
    root = Path.cwd()
    path = Path("src/test/resources/r20_optical_oracle.json")
    android = (root / "android/app" / path).read_bytes()
    package = root / "Packages/WhoopProtocol"
    original = package / "Tests/WhoopProtocolTests/Resources/r20_optical_oracle.json"
    if android != original.read_bytes():
        raise SystemExit("The Apple and Android optical controls differ")
    cases = []
    for r in json.loads(android)["records"]:
        size = len(bytes.fromhex(r["hex"]))
        if size != 2140:
            raise SystemExit("Expected the published 2,140-byte layout")
        cases.append(dict(size=size, strap_ts=r["expect"]["base_ts"], hex=r["hex"]))
    if len(cases) != 2:
        raise SystemExit("Check the scope of the published optical controls")
    with tempfile.TemporaryDirectory() as tmp:
        corpus = Path(tmp) / "published-vectors.jsonl"
        corpus.write_text("".join(json.dumps(r) + "\n" for r in cases))
        check = subprocess.run(
            ["swift", "test", "-j", "4", "--filter",
             "Whoop5RawOpticalTests.testFullCorpusDecodesWithPublishedInvariants"],
            cwd=package, text=True, env=dict(os.environ, WHOOP_R20_CORPUS=str(corpus)),
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        )
        if check.returncode or "R20 corpus: 2/2 decoded, 0 invariant mismatches" not in check.stdout:
            print(check.stdout)
            raise SystemExit("Check the optical replay")
        print("WHOOP 5 optical file replay passed for two public records. Full capture unavailable.")


if __name__ == "__main__":
    main()
