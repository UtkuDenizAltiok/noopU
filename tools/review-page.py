"""Render the private review offline. No scripts, external assets or third-party fonts."""

from datetime import datetime, timezone
from html import escape
import re

LABEL = {
    "charge": "Charge / 100",
    "rest": "Rest / 100",
    "stress": "Stress / 3",
    "effort": "Effort · stored scale",
    "hrvMs": "HRV · ms",
    "restingBpm": "Resting HR · bpm",
    "sdnnIndexMs": "SDNN index · ms",
    "sleepMinutes": "Asleep · min",
    "lightMinutes": "Light · min",
    "remMinutes": "REM · min",
    "deepMinutes": "Deep · min",
    "efficiency": "Sleep efficiency",
    "disturbances": "Disturbances",
    "heartOnlySleep": "HR-only sleep · flag",
    "steps": "Steps",
    "activeKcalEstimate": "Est. active kcal",
    "exerciseCount": "Exercises",
    "respirationBpm": "Breaths / min",
    "skinTemperatureC": "Skin · °C",
    "temperatureChangeC": "Skin change · °C",
    "storedOxygenPercent": "Stored oxygen · %",
}
METRICS = {"charge": "Charge / rested", "rest": "Rest / slept well", "stress": "Stress / relaxed"}


def fmt(x):
    if x is None:
        return "—"
    if isinstance(x, bool):
        return "Yes" if x else "No"
    if isinstance(x, float):
        return f"{x:,.2f}".rstrip("0").rstrip(".")
    if isinstance(x, int):
        return f"{x:,}"
    return escape(str(x))


def utc(ts):
    try:
        return datetime.fromtimestamp(ts, timezone.utc).strftime("%Y-%m-%d %H:%M")
    except (TypeError, OSError, ValueError, OverflowError):
        return None


def title(key):
    return re.sub(r"([a-z])([A-Z])", r"\1 \2", key).replace("_", " ").capitalize()


def table(headings, rows):
    body = "".join("<tr>" + "".join(f"<td>{fmt(v)}</td>" for v in row) + "</tr>" for row in rows)
    if not body:
        return '<p class="empty">No observations in this export.</p>'
    return (
        '<div class="scroll" tabindex="0"><table><thead><tr>'
        + "".join(f'<th scope="col">{escape(x)}</th>' for x in headings.split("|"))
        + "</tr></thead><tbody>"
        + body
        + "</tbody></table></div>"
    )


def details(text, content):
    return f"<details><summary>{escape(text)}</summary>{content}</details>"


def spark(values):
    actual = [v for v in values if v is not None]
    if not actual:
        return "—"
    low, spread = min(actual), max(actual) - min(actual)
    bars = []
    for v in values:
        h = (10 + 80 * (v - low) / spread if spread else 50) if v is not None else 4
        bars.append(f'<i class="{"gap" if v is None else "obs"}" style="height:{h:.1f}%" title="{fmt(v)}"></i>')
    return '<span class="spark" aria-hidden="true">' + "".join(bars) + "</span>"


CSS = """
:root{color-scheme:light;--bg:#eff3f2;--card:#fff;--ink:#142e31;--dim:#4d696a;--line:#dce7e5;--accent:#006e62;--soft:#e0f5ed;--tag:#8b4a13;--note:#fff4e3}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.55 system-ui,sans-serif;font-variant-numeric:tabular-nums}
main{width:min(1180px,94%);margin:28px auto}header{background:#102e31;color:#f4fffc;padding:clamp(20px,4vw,52px);border-radius:22px}
h1,h2,h3,p{margin:0}h1{font-size:clamp(30px,4vw,52px);line-height:1.13;letter-spacing:-.04em;margin:22px 0 10px}h2{font-size:24px;letter-spacing:-.03em}h3{font-size:17px;margin:20px 0 8px}
p{max-width:85ch;color:var(--dim);margin:8px 0 14px}header p{color:#c4dedd}strong{font-weight:650}
.brand{display:flex;flex-wrap:wrap;align-items:center;gap:6px;letter-spacing:.14em;text-transform:uppercase;font-size:12px;font-weight:650;color:#8ae4c8}.brand b{letter-spacing:-.04em;text-transform:none;font-size:23px;margin-right:18px;color:white}
nav{display:flex;gap:10px;flex-wrap:wrap;padding:18px 0}a{font-weight:620;color:var(--accent);text-decoration:none}nav a{background:var(--card);border:1px solid var(--line);padding:6px 13px;border-radius:40px;font-size:14px}
a:hover,summary:hover{text-decoration:underline}.stats{display:grid;grid-template-columns:repeat(4,1fr);gap:12px;margin-top:28px}.stats div{border-top:1px solid #467674;padding-top:8px;font-size:13px;color:#c4dedd}
.stats strong{display:block;font-size:clamp(24px,3vw,34px);color:#fafefd;letter-spacing:-.03em}.badge{display:inline-block;background:var(--soft);color:var(--accent);padding:5px 10px;font-weight:650;font-size:13px;border-radius:8px;margin:4px 6px 6px 0}
section{padding:clamp(16px,2.8vw,34px);background:var(--card);border-radius:20px;border:1px solid var(--line);margin-bottom:16px;scroll-margin-top:10px}
ul{padding:16px 22px 16px 35px;border-radius:12px;color:var(--tag);background:var(--note)}li+li{margin-top:6px}
details{border-top:1px solid var(--line);margin-top:14px}summary{font-weight:650;padding:14px 0 6px;cursor:pointer;color:var(--accent)}
.scroll{overflow:auto;max-height:510px;margin:8px 0 10px}table{width:100%;border-spacing:0;font-size:13px;white-space:nowrap}th,td{padding:10px 12px;border-bottom:1px solid var(--line);text-align:right}
th{position:sticky;top:0;z-index:2;background:var(--bg);color:var(--dim);font-weight:650}th:first-child,td:first-child{text-align:left;position:sticky;left:0}th:first-child{z-index:3}td:first-child{background:var(--card);font-weight:620}tr:hover td{background:var(--soft)}.scroll:focus-visible{outline:2px solid var(--accent)}
.spark{height:26px;display:flex;gap:2px;align-items:end;justify-content:flex-end}.spark i{width:4px;border-radius:1px;background:var(--accent)}.spark i.gap{background:var(--dim)}.empty{font-style:italic}
footer{padding:8px;color:var(--dim)}@media(max-width:680px){.stats{grid-template-columns:1fr 1fr}main{margin:10px auto}body{font-size:14px}td,th{padding:8px}nav{gap:6px}}
@media(prefers-color-scheme:dark){:root{color-scheme:dark;--bg:#0b171a;--card:#132529;--ink:#f4fbfa;--dim:#b4cdcd;--line:#30484b;--accent:#82e2c4;--soft:#183e39;--tag:#ffdaa5;--note:#382e22}}
@media print{.scroll{overflow:visible;max-height:none}nav,details:not([open]){display:none}body{background:white}main{width:100%}header{background:none;color:black}header *,.stats strong,.stats div{color:black!important}table{font-size:9px}th,td{padding:3px}tr{break-inside:avoid}}
"""


def render(r):
    diary, checks = r["diary"], r["checks"]
    rows = list(reversed(diary["rows"]))
    summary = diary["summary"] or {}
    demo = r["demonstration"]
    heading = "Sample review" if demo else "Your private review"
    if not demo and r["origin"]["captureKind"] == "simulator":
        heading = "Simulator capture"
    banner = (
        "Generated records only · No personal readings"
        if demo
        else "Personal health information · Keep these files private"
    )
    body = [
        f'<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
        f"<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'\">"
        f'<title>noopU · {heading}</title><style>{CSS}</style></head><body><main id="top">'
        f'<header><div class="brand"><b>noopU</b><span>{banner}</span></div><h1>{heading}</h1>'
        f'<p>Through {fmt(r["through"])} · Build {escape(str(r["build"] or "unknown"))} · {r["days"]} calendar days of coverage</p><div class="stats">'
    ]
    for value, name in (
        (len(r["daily"]), "Days in full history"),
        (len(r["nights"]), "Sleep periods ≥ 3 h"),
        (summary.get("pairedMornings"), "Paired mornings · 90 d"),
        (summary.get("comparedMornings"), "Tested mornings · 90 d"),
    ):
        body.append(f"<div><strong>{fmt(value)}</strong>{name}</div>")
    sections = {
        "checks": "File checks",
        **({"follow": "Since last review"} if "followUp" in r else {}),
        "diary": "Morning feedback",
        "days": "Daily readings",
        "patterns": "Trends",
        "sleep": "Sleep signals",
        "motion": "Activity",
        "sync": "Sync & battery",
        "source": "Data sources",
    }
    body.append(
        "</div></header><nav>"
        + "".join(f'<a href="#{key}">{escape(label)}</a>' for key, label in sections.items())
        + "</nav>"
    )

    def section(key, lead):
        body.append(f'<section id="{key}"><h2>{escape(sections[key])}</h2><p>{escape(lead)}</p>')

    section(
        "checks",
        "The full history is preserved separately from the recent comparison. A dash means unavailable. A recorded zero stays visible.",
    )
    for label in (
        "File hashes verified" if checks["indexVerified"] else "Legacy file",
        "Database checked",
        "Diary cross-check · " + checks["comparison"],
    ):
        body.append('<span class="badge">' + fmt(label) + "</span>")
    if r["cautions"]:
        body.append("<ul>" + "".join("<li>" + fmt(w) + "</li>" for w in r["cautions"]) + "</ul>")
    body += [
        details(
            "File sizes and checks",
            table("File|Bytes", r["fileSizes"].items())
            + table(
                "Check|Result",
                ((title(k), ", ".join(v) or "None" if isinstance(v, list) else v) for k, v in checks.items()),
            ),
        ),
        "</section>",
    ]
    if follow := r.get("followUp"):
        section(
            "follow",
            "Only dates after "
            + follow["after"]
            + " count as new. The current day is left out of full-day coverage. A completed morning can count immediately. Check for changes in device, routine and settings before interpreting differences.",
        )
        body.append(
            table(
                "New mornings|Late entries|Revised answers|No longer present|New full days",
                [
                    [
                        follow[k]
                        for k in (
                            "freshMornings",
                            "lateMornings",
                            "correctedMornings",
                            "missingMornings",
                            "completedDays",
                        )
                    ]
                ],
            )
        )
        if follow["verifiedTotals"]:
            body.append("<h3>New eligible mornings in the current comparison</h3>")
            body.append(
                table(
                    "Build|Score|Stable|Paired|Tested|Usual error|Similar error|Better|Tied|Worse",
                    (
                        [
                            build,
                            METRICS[key],
                            s["stable"],
                            s["paired"],
                            s["tested"],
                            s["usual"].get("mean"),
                            s["similar"].get("mean"),
                            s["better"],
                            s["tied"],
                            s["worse"],
                        ]
                        for build, metrics in follow["byBuild"].items()
                        for key, s in metrics.items()
                    ),
                )
            )
        else:
            body.append(
                "<p>New rating comparisons and revisions require two stable exports with verified totals. Check the transfer details.</p>"
            )
        body.append(
            details(
                "Revisions to earlier readings and new full days",
                table(
                    "Measure|Added later|Revised|Now missing|New days with readings",
                    (
                        [LABEL[key], s["added"], s["changed"], s["absent"], s["newDays"]]
                        for key, s in follow["revisedReadings"].items()
                    ),
                ),
            )
        )
        body.append("</section>")
    section(
        "diary",
        "Each automatic rating is checked against earlier answers from the same build. Lower mean error means a closer match to your rating on a 1–5 scale. Agreement with an answer cannot establish physiological accuracy.",
    )
    if summary:

        def errors(s):
            n = s["evaluated"]
            return [s[k] / n if n else None for k in ("usualErrorTotal", "similarErrorTotal")]

        body.append(
            table(
                "Rating|Paired|Tested|Usual error|Similar error|Better|Tied|Worse|Unsure|No score",
                (
                    [
                        name,
                        s["paired"],
                        s["evaluated"],
                        *errors(s),
                        s["better"],
                        s["tied"],
                        s["worse"],
                        s["unsure"],
                        s["missingScore"],
                    ]
                    for k, name in METRICS.items()
                    for s in [summary[k]]
                ),
            )
        )
        body.append(
            "<p>Of "
            + fmt(summary["answered"])
            + " completed mornings in 90 days, "
            + fmt(summary["otherBuild"])
            + " had a different or unknown build, "
            + fmt(summary["manual"])
            + " were manual, "
            + fmt(summary["updating"])
            + " were unsettled and "
            + fmt(summary["stable"])
            + " were eligible. The diary cutoff is "
            + fmt(r["throughCheckIn"])
            + ".</p>"
        )
        body.append(
            table(
                "Sleep times|Right|Wrong|Unsure|Not asked or unavailable",
                [
                    [
                        "Eligible mornings",
                        *(summary["timing"][k] for k in ("right", "wrong", "unsure", "absent")),
                    ]
                ],
            )
        )
        body.append(
            details(
                "Comparison method and later changes",
                "<p>For each score, use the previous 28 calendar days with at least seven usable pairs. Compare the usual median rating with the median of the five nearest scores, including ties at the fifth. The current answer and future days are excluded. Rank agreement reverses the Stress direction. Changes compare the same day at save and export. Baselines, devices and settings can change.</p>"
                + table(
                    "Score|Rank agreement|Later values|Changed|Median absolute change|Largest",
                    (
                        [name, x["rankAgreement"], y["count"], x["changed"], y.get("median"), y.get("maximum")]
                        for k, name in METRICS.items()
                        for x in [diary["agreement"][k]]
                        for y in [x["absoluteChanges"]]
                    ),
                ),
            )
        )
    body.append(
        details(
            "Every morning and reasons for exclusions",
            table(
                "Day|Build|State|Reasons|Sleep times|Bed estimate|Wake estimate|Offset min",
                (
                    [
                        x["day"],
                        str(x["build"] or "—"),
                        x["status"],
                        ", ".join(map(title, x["reasons"])) or None,
                        x.get("timing"),
                        *[
                            f"{x[k] // 60:02d}:{x[k] % 60:02d}" if k in x else None
                            for k in ("bedEstimate", "upEstimate")
                        ],
                        x.get("utcOffsetMinutes"),
                    ]
                    for x in rows
                ),
            ),
        )
    )
    for k, name in METRICS.items():
        body.append(
            details(
                name + " · every answer",
                table(
                    "Day|Rating|Saved|At export|Change|Earlier|Usual|Similar|Usual error|Similar error",
                    (
                        [
                            x["day"],
                            *[
                                v.get(f)
                                for f in (
                                    "rating",
                                    "saved",
                                    "atExport",
                                    "change",
                                    "earlier",
                                    "usual",
                                    "similar",
                                    "usualError",
                                    "similarError",
                                )
                            ],
                        ]
                        for x in rows
                        for v in [x["measures"].get(k, {})]
                    ),
                ),
            )
        )
    body.append("</section>")
    section(
        "days",
        "Each strip spans up to 28 days, earliest on the left. Each row uses its own scale. A short grey mark is a missing day. Scroll tables sideways for all columns. Stored oxygen may be an estimate. Temperature levels and changes are kept separate.",
    )
    metrics = r["coverage"]
    body.append(
        '<div class="scroll" tabindex="0"><table><thead><tr>'
        + "".join(
            "<th>" + v + "</th>"
            for v in (
                "Measure",
                "Up to 28 days",
                "Days",
                "Missing",
                "Longest gap",
                "Median",
                "Min",
                "Max",
                "Previous 14 · median",
                "Last 14 · median",
            )
        )
        + "</tr></thead><tbody>"
    )
    for k, v in metrics.items():
        body.append(
            "<tr><td>"
            + fmt(LABEL[k])
            + "</td><td>"
            + spark(v["valuesLast28"])
            + "</td>"
            + "".join(
                "<td>" + fmt(cell) + "</td>"
                for cell in (
                    v["count"],
                    v["absent"],
                    v["longestMissingRun"],
                    v.get("median"),
                    v.get("minimum"),
                    v.get("maximum"),
                    v["previous14"].get("median"),
                    v["recent14"].get("median"),
                )
            )
            + "</tr>"
        )
    body.append("</tbody></table></div>")
    for label, fields in (
        ("Scores and movement", list(LABEL)[:4] + ["steps", "activeKcalEstimate", "exerciseCount"]),
        ("Heart and overnight readings", list(LABEL)[4:7] + list(LABEL)[-4:]),
        ("Sleep duration and stages", list(LABEL)[7:14]),
    ):
        body.append(
            details(
                label + " · full history",
                table(
                    "Day|" + "|".join(LABEL[k] for k in fields),
                    ([day, *[v.get(k) for k in fields]] for day, v in reversed(list(r["daily"].items()))),
                ),
            )
        )
    body.append("</section>")
    section(
        "patterns",
        "Chart ranges follow the app. A fallback can shorten a requested window. Rest and Charge use the app’s resolved values. Morning Stress is retrospective and can change when its baseline changes.",
    )
    body.append(
        table(
            "Last 90 days|Below 1|1 to below 2|2 to 3|Missing",
            [["Stress", *[r["stressBands90"][k] for k in ("low", "middle", "high", "missing")]]],
        )
    )
    body.append(
        details(
            "Simple Trends at export",
            table(
                "Chart|Requested days|Shown days|Points|Direction|Amount|Mean|Min|Max",
                (
                    [
                        x["chart"],
                        x.get("range") or "All",
                        x.get("shownRange") or "All",
                        x.get("n"),
                        title(x["direction"]),
                        *[x.get(k) for k in ("amount", "mean", "min", "max")],
                    ]
                    for x in r["trends"]
                ),
            ),
        )
    )
    body.append(
        details("Weekly comparison", table("Week|Value", ((title(k), v) for k, v in r["week"].items())))
    )
    body.append("</section>")
    section(
        "sleep",
        "Heart coverage counts minutes with a measured reading or an optical estimate. Measured readings take priority in the same second. The gap includes the ends of the session. Diagnostic RMSSD uses adjacent beat intervals across the whole session. Stored HRV may use a different time window.",
    )
    body.append(
        table(
            "Wake · UTC|Source|Minutes|Heart %|Longest gap · s|Intervals|Rejected|Pairs|RMSSD · ms|Stored HRV · ms",
            (
                [
                    utc(n["end"]),
                    n["source"],
                    *[
                        n.get(k)
                        for k in (
                            "durationMinutes",
                            "heartCoverage",
                            "maxHeartGapSec",
                            "beatCount",
                            "rejected",
                            "adjacent",
                            "diagnosticRMSSD",
                            "storedHRV",
                        )
                    ],
                ]
                for n in r["nights"]
            ),
        )
    )
    body.append(
        details(
            "Sleep edits and sensor counts",
            table(
                "Wake · UTC|Start · UTC|Start shift · min|Resting HR|Oxygen|Respiration|Skin",
                (
                    [
                        utc(n["end"]),
                        utc(n["start"]),
                        *[
                            n.get(k)
                            for k in (
                                "onsetShiftMinutes",
                                "restingHr",
                                "spo2Samples",
                                "respirationSamples",
                                "temperatureSamples",
                            )
                        ],
                    ]
                    for n in r["nights"]
                ),
            ),
        )
    )
    body.append(
        table(
            "Nap feedback|Yes|No|Unsure",
            [["All recorded", *[r["napFeedback"].get(k, 0) for k in ("yes", "no", "unsure")]]],
        )
    )
    body.append("</section>")
    section(
        "motion",
        "Activity totals come from the app at export time. The time windows below compare phone steps with strap ticks. A phone can miss movement when it is set down.",
    )
    body.append(table("Workout summary|Value", ((title(k), v) for k, v in r["exercise"].items())))
    body.append("<h3>Step calibration</h3><p>" + fmt(r["calibration"]["explanation"]) + "</p>")
    body.append(
        details(
            "Calibration windows",
            table(
                "Start · UTC|Phone steps|Strap ticks|Ticks per step",
                ([utc(t), p, k, k / p if p else None] for t, p, k in r["calibration"]["windows"]),
            ),
        )
    )
    body.append(
        details(
            "Workout history",
            table(
                "Start · UTC|Source|Seconds|Avg HR|Max HR|Stored strain|kcal|Distance · m|Steps",
                (
                    [
                        utc(w.get("startTs")),
                        w["source"],
                        *[
                            w.get(k)
                            for k in (
                                "durationS",
                                "avgHr",
                                "maxHr",
                                "strain",
                                "energyKcal",
                                "distanceM",
                                "steps",
                            )
                        ],
                    ]
                    for w in r["workouts"]
                ),
            ),
        )
    )
    body.append("</section>")
    section(
        "sync",
        "These are observations at the beginning and end of data collection. Counters can restart on reconnect. Battery samples depend on when the strap was connected.",
    )
    first, last = (r["capture"][k] for k in ("start", "end"))
    times = {
        "unix",
        "lastHistoryCompletion",
        "strapOldestUnix",
        "strapNewestUnix",
        "firstRecordedBeat",
        "firstScorableBeat",
    }
    body.append(
        table(
            "State|Start|End",
            (
                [
                    title(k) + (" · UTC" if k in times else ""),
                    *[utc(v.get(k)) if k in times else v.get(k) for v in (first, last)],
                ]
                for k in dict.fromkeys([*first, *last])
            ),
        )
    )
    body.append(
        table(
            "During export|Changed",
            ((title(k), v) for k, v in r["capture"].items() if k not in ("start", "end")),
        )
    )
    body.append(
        details(
            "Recorded battery samples",
            table(
                "Time · UTC|Charge %", ([utc(row["unix"]), row["percent"]] for row in reversed(r["battery"]))
            ),
        )
    )
    body.append(
        details(
            "Diagnostic coverage",
            table(
                "Area|Status|Matching lines",
                ([s["domain"], s["status"], s["count"]] for s in r["captureChecks"]),
            )
            + table("Storage|Bytes", ((title(k), v) for k, v in r["storage"].items())),
        )
    )
    body.append(
        details(
            "Events in the retained log", table("Marker|Lines", ((title(k), v) for k, v in r["log"].items()))
        )
    )
    body.append("</section>")
    section(
        "source",
        "Source labels apply within this report only. Overlapping devices and channels are kept separate. Sample tables count raw records before scoring. A high count alone cannot establish signal quality.",
    )
    body.append(
        table(
            "Stream|Source|Rows|First · UTC|Last · UTC",
            ([s["stream"], s["source"], s["count"], utc(s["first"]), utc(s["last"])] for s in r["streams"]),
        )
    )
    body.append(
        details(
            "Beat channels",
            table(
                "Source|Channel|Rows|Suspect time|Outside 300–2000 ms",
                ([s[k] for k in ("source", "code", "count", "suspect", "outsideRange")] for s in r["channels"]),
            ),
        )
    )
    body.append(
        details(
            "Stored values by source",
            "<p>Compare each stored reading with the value displayed on the same day. "
            "A match alone cannot identify which source the app used. "
            "A missing value stays blank. Source numbers apply only within this report. "
            "See storedSources in the JSON for each source’s daily values.</p>"
            + table(
                "Source|Reading|Matches display|Differs|No display value",
                (
                    [alias, LABEL[key], counts["same"], counts["different"], counts["noDisplayValue"]]
                    for alias, entry in r["storedSources"].items()
                    for key, counts in entry["comparison"].items()
                ),
            ),
        )
    )
    body.append(
        details(
            "Score inputs",
            table("Source|Measure|Days", ([s["source"], s["metric"], s["days"]] for s in r["provenance"])),
        )
    )
    body.append(
        details(
            "Configuration used by the app",
            table("Profile input|Value", ((title(k), v) for k, v in r["profileInputs"].items())),
        )
    )
    body.append(details("Database inventory", table("Table|Rows", r["tables"].items())))
    body.append(
        '</section><footer><a href="#top">Back to top</a> · Offline report · Store both files privately</footer></main></body></html>'
    )
    return "".join(body)
