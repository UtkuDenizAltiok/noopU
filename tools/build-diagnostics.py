"""Read Swift, Xcode and Android verification logs. Never upload files or print raw compiler lines."""
import argparse
from pathlib import Path
import re

SWIFT = re.compile(r"([\w.+@-]+\.swift):(\d+):(\d+):\s*warning:")
JVM = re.compile(r"(?:^| )w: .*/([\w.+-]+\.(?:kt|java)):(\d+):(\d+)\b")
XCT = re.compile(r"Test Case '-\[([\w.]+) (\w+)\]' skipped \(")
SKIPPED = re.compile(r"^Skipped ([\w.]+)$")
TASK = re.compile(r"^> Task :app:(compileFullDebug(?:UnitTest)?Kotlin)(?: (.+))?$")
PREFIX = re.compile(r"^.*?\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?Z ")


def read(lines):
    locations, skips, tasks = set(), set(), {}
    linker = compiler = 0
    for line in lines:
        if not any(k in line for k in ("warning:", "w: ", " skipped (", "Skipped ", "Kotlin")):
            continue
        text = PREFIX.sub("", line.strip())
        if m := (SWIFT.search(text) or JVM.search(text)):
            locations.add(":".join(m.groups()))
        elif "ld: warning:" in text:
            linker += 1
        elif re.match(r"^(?:(?:clang|swiftc): )?warning: ", text):
            compiler += 1
        elif m := (XCT.search(text) or SKIPPED.fullmatch(text)):
            skips.add(".".join(m.groups()))
        elif m := TASK.fullmatch(text):
            task, status = m.groups()
            if status in (None, "FROM-CACHE", "UP-TO-DATE", "NO-SOURCE"):
                tasks.setdefault(task, status or "compiled")
    return sorted(locations), linker, compiler, sorted(skips), tasks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", type=Path, nargs="+")
    for path in parser.parse_args().logs:
        with path.open(errors="replace") as stream:
            locations, linker, other, skips, tasks = read(stream)
        print(path.name, len(locations), "source locations,", linker, "linker warnings,",
              other, "other warning lines,", len(skips), "named skips")
        for name, status in tasks.items():
            print(" ", name, status)
        for location in locations:
            print("  Check", location)
        for case in skips:
            print("  Skipped", case)


if __name__ == "__main__":
    main()
