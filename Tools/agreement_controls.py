# /// script
# requires-python = ">=3.12"
# dependencies = ["numpy==2.4.2", "scipy==1.17.1"]
# ///
"""Generate the non-personal comparison cases used by Swift and Kotlin tests.

Run with `uv run Tools/agreement_controls.py`. Reads no device or research data.
NumPy supplies sample statistics, SciPy supplies Lomb–Scargle and the logistic CDF.
These check the implementation of the formulas, not physiological accuracy.
"""
import json
from pathlib import Path

import numpy as np
from scipy.signal import lombscargle
from scipy.special import expit

OUTPUT = (Path(__file__).resolve().parents[1] / "android/app/src/test/resources"
          / "agreement_controls.json")


def window(index):
    i = np.arange(400)
    mean = 780 + 15 * (index % 9)
    # Slowly varying component plus a smaller, faster wave. The final two cases
    # deliberately cross the strict >50 ms pNN50 boundary.
    fast = 46 if index >= 12 else 5 + index % 4
    nn = np.rint(mean + (24 + index % 7) * np.sin(2 * np.pi * i / 10 + index)
                 + fast * np.cos(2 * np.pi * i / 5 + index / 7)).astype(int)
    delta = np.diff(nn)
    time = np.cumsum(nn) / 1000 - nn / 1000
    freq = np.arange(8, 81) / 200
    power = lombscargle(time, nn - nn.mean(), 2 * np.pi * freq)
    lf = np.trapezoid(power[:23], freq[:23])
    hf = np.trapezoid(power[22:], freq[22:])
    return dict(nn=nn.tolist(), refRmssd=round(float(np.sqrt(np.mean(delta**2))), 9),
                refSdnn=round(float(nn.std(ddof=1)), 9),
                refPnn50=round(float(100 * np.mean(abs(delta) > 50)), 9),
                refLfHf=round(float(lf / hf), 8))


def recovery(mask, shift):
    # Choose known standardized offsets and derive raw inputs in reverse.
    # Bits activate optional drivers so every subset and weight sum is checked.
    case = dict(hrv=52 + shift * 1.253 * 8, rhr=61 + shift * 1.253 * 4,
                hrvBaselineMean=52, hrvBaselineSpread=8, hrvBaselineUsable=True)
    terms = [(shift, 55)]
    if mask & 1:
        case.update(rhrBaselineMean=61, rhrBaselineSpread=4)
        terms.append((-shift, 20))
    if mask & 2:
        case.update(resp=15.0 - shift * 1.253, respBaselineMean=15.0, respBaselineSpread=1)
        terms.append((shift, 5))
    if mask & 4:
        case.update(sleepPerf=0.85 + 0.12 * shift / 2)
        terms.append((shift / 2, 15))
    if mask & 8:
        case.update(skinTempDev=shift / 2)
        terms.append((-abs(shift / 2), 5))
    values, weights = zip(*terms)
    z = np.average(values, weights=weights)
    case["expectedRecovery"] = round(float(100 * expit(1.6 * (z + 0.20))), 9)
    return case


def main():
    windows = [window(i) for i in range(14)]
    cases = [recovery(i, offset) for i in range(16) for offset in (-2, 0, 1)]
    cases.extend([dict(cases[0], hrvBaselineUsable=False, expectedRecovery=None),
                  dict(cases[-1], hrvBaselineMean=None, hrvBaselineSpread=None, expectedRecovery=None)])
    content = dict(source="synthetic", windows=windows, recovery=cases)
    # Keep one interval series per line so reference changes are easy to review.
    text = json.dumps(content, indent=2, allow_nan=False).replace("\n        ", " ")
    OUTPUT.write_text(text + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
