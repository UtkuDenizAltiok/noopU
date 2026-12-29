# A week of new mornings

**Generated example · noopU 13.0.0 · Apple build 452**

[Download the full example](https://raw.githubusercontent.com/UtkuDenizAltiok/noopU/handbook/examples/review.html) · [View the data on GitHub](review.json) · [How the review works](../features/lab.md#full-private-review-on-the-mac)

The two example exports end on January 24 and January 31, 2026. Every reading, answer and date is invented. Save [review.html](review.html) using **Download raw file** on GitHub and open the saved copy to explore the tables. No account or upload is needed.

## What changed in the second export

| Morning status | New answers | How they are used |
|:--|--:|:--|
| Stable | **5** | Compare where the relevant earlier ratings and scores are available. |
| Still syncing | 1 | Keep the answer. Leave the missing score blank. |
| Sleep edited | 1 | Keep this answer separate from the original sleep estimate. |

The second export has **32 mornings** in all. Only seven arrived after the first cutoff. Six full days elapsed because the final day was still in progress. The overlap counts once.

## Reading a comparison

On the five eligible mornings with Charge scores, the usual rating missed by an average of **0.9** on a five-point scale. Earlier mornings with similar scores missed by **0.2**. The second method was closer four times and tied once. Only four mornings qualified for the Rest comparison.

A handful of invented answers demonstrates the calculation. It provides no evidence of real-world accuracy. The report leaves the scores unchanged.

## Finding gaps

- Heartbeat variability is available on 31 of the 32 days. Missing values stay blank. A recorded zero steps still counts as a reading.
- Two stored sources disagree on a Charge value. The combined storage table withholds it. You can inspect both entries under `storedSources` in the JSON and see the app’s displayed reading under `daily`. A match by itself cannot establish which source the app used.
- The report checks the file list, SQLite integrity and morning totals. A transfer in progress blocks comparisons between exports.

Real full reports contain a backup and journal. Keep those files private. [Read the guide](https://github.com/UtkuDenizAltiok/noopU/blob/main/docs/READINGS.md#full-private-report) or [return to the app](https://github.com/UtkuDenizAltiok/noopU).
