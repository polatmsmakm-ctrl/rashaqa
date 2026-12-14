#!/usr/bin/env python3
"""Checks that every exercise, stretch and Pilates video in workouts.json still exists on YouTube.

Writes one line per video (status and the video's title) to the file given as
the first argument and prints a GitHub warning for every broken link.
"""
import json
import pathlib
import sys
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
data = json.loads((ROOT / "Rashaqa/Resources/workouts.json").read_text(encoding="utf-8"))
out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "video-check.txt")

seen = {}
for ex in data["library"]:
    seen.setdefault(ex["video"], ex)
for w in data["workouts"]:
    for ex in w["exercises"]:
        seen.setdefault(ex["video"], ex)
for st in data.get("stretches", []) + data.get("pilates", []):
    seen.setdefault(st["video"], st)

lines, bad = [], 0
for url, ex in seen.items():
    q = urllib.parse.urlencode({"url": url, "format": "json"})
    req = urllib.request.Request("https://www.youtube.com/oembed?" + q, headers={"User-Agent": "Mozilla/5.0"})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            info = json.load(r)
        status, title = "OK", f'{info.get("title", "")} | {info.get("author_name", "")}'
    except urllib.error.HTTPError as e:
        # 401/403: the video exists but its owner turned off embedding; it still opens in YouTube.
        status, title = ("OK-noembed", "") if e.code in (401, 403) else (f"BROKEN {e.code}", "")
    except Exception as e:  # network trouble: report, do not fail the build
        status, title = "ERROR", str(e)
    if status.startswith("BROKEN"):
        bad += 1
        print(f"::warning::Video for {ex['en']} looks broken ({status}): {url}")
    lines.append(f"{status:12} {ex['id']:26} {url}  {title}")

out.write_text("\n".join(lines) + "\n", encoding="utf-8")
print("\n".join(lines))
print(f"{len(seen)} videos, {bad} broken")
