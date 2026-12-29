"""Exercise the production Swift read against calendar dates and a separate Python reference.

From app/ after night-lab/run.sh --demo --count 6, run python3.12 -I dist/tools/readiness-days/compare-days.py.
Uses synthetic loads only. No network, database, local dates or personal history.
"""
from datetime import date, timedelta
import math
from pathlib import Path
import statistics
import subprocess
import tempfile


def fixtures():
    # Generate keys outside NOOP's calendar code. Include leap years, a non-leap century,
    # a year boundary and the calendar dates of spring and autumn clock changes.
    for target in (date(2000, 3, 1), date(2024, 3, 12), date(2026, 1, 1),
                   date(2026, 11, 2), date(2100, 3, 1)):
        for phase in range(8):
            values = [float((age * 11 + phase * 5) % 37) for age in range(36)]
            if phase == 0:
                values = [0.] * 36
            if phase == 1:
                values[:7] = [0.] * 7
            for cut in range(32):
                for mode in ('missing', 'blank', 'negative', 'repeat', 'conflict', 'zero'):
                    rows = []
                    for age, load in enumerate(values):
                        key = str(target - timedelta(days=age))
                        if age != cut:
                            rows.append((key, load))
                        elif mode == 'blank':
                            rows.append((key, None))
                        elif mode == 'negative':
                            rows.append((key, -1.))
                        elif mode == 'zero':
                            rows.append((key, 0.))
                        elif mode in ('repeat', 'conflict'):
                            rows.extend([(key, load), (key, load + (mode == 'conflict'))])
                    # Append future observations, then vary the order. Only the chosen
                    # calendar interval is used to construct the reference answer.
                    rows += [(str(target + timedelta(days=i)), 100.) for i in range(1, 8)]
                    if (cut + phase) % 2:
                        rows.reverse()
                    span = 28 if mode in ('repeat', 'zero') else min(cut, 28)
                    reference = values[:span]
                    if mode == 'zero' and cut < span:
                        reference[cut] = 0.
                    ratio = monotony = None
                    if span >= 14 and sum(reference) > 0:
                        ratio = statistics.mean(reference[:7]) / statistics.mean(reference)
                        sd = statistics.stdev(reference[:7])
                        if sd:
                            monotony = statistics.mean(reference[:7]) / sd
                    yield str(target), rows, (span if ratio is not None else 0, ratio, monotony)


def verify(executable):
    records = []
    expected = []
    for target, rows, answer in fixtures():
        records.append(target + ' ' + ' '.join(f'{key}={value}' for key, value in rows))
        expected.append(answer)
    result = subprocess.run([executable], input='\n'.join(records) + '\n', capture_output=True,
                            text=True, check=True)
    for i, (line, answer) in enumerate(zip(result.stdout.splitlines(), expected, strict=True)):
        observed = tuple(None if v == '-' else float(v) for v in line.split())
        for actual, wanted in zip(observed, answer, strict=True):
            if actual == wanted or (actual is not None and wanted is not None and
                                    math.isclose(actual, wanted, abs_tol=1e-12, rel_tol=1e-12)):
                continue
            raise ValueError(f'fixture {i}: expected {answer}, found {observed}, input {records[i]}')
    print(f'{len(expected)} histories matched the independent date, ratio and monotony checks.')


if __name__ == '__main__':
    cache = Path.home() / 'Library/Caches/noop-handbook/night-lab/.build'
    release = cache / 'release'
    objects = [release / (name + '.o') for name in
               ('WhoopProtocol', 'StrandAnalytics', 'WhoopStore', 'OuraProtocol', 'GRDB')]
    with tempfile.TemporaryDirectory(dir=cache) as work:
        binary = Path(work) / 'compare'
        subprocess.run(['swiftc', '-O', '-I', release, '-I', cache / 'checkouts/GRDB.swift/Sources/GRDBSQLite',
                        Path(__file__).with_name('calendar.swift'), *objects, '-lsqlite3', '-o', binary], check=True)
        verify(binary)
