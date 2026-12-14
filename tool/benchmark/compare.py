#!/usr/bin/env python3
"""Compares two cpu_benchmark_test.dart result files.

usage: compare.py BASE.json HEAD.json [--threshold 0.25]

Prints a Markdown table (to stdout, and to $GITHUB_STEP_SUMMARY when set)
and exits 1 if any backend got slower than the threshold allows.
"""
import argparse
import json
import os
import sys


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("base")
    parser.add_argument("head")
    parser.add_argument("--threshold", type=float, default=0.25)
    args = parser.parse_args()

    with open(args.base, encoding="utf-8") as handle:
        base = json.load(handle)
    with open(args.head, encoding="utf-8") as handle:
        head = json.load(handle)

    lines = [
        "### CPU frame cost (µs per frame, median)",
        "",
        "| backend | base | head | change |",
        "| --- | ---: | ---: | ---: |",
    ]
    regressed = []
    for name in sorted(head):
        after = head[name]
        before = base.get(name)
        if before is None or before <= 0:
            lines.append(f"| {name} | n/a | {after:.0f} | n/a |")
            continue
        change = (after - before) / before
        flag = ""
        if change > args.threshold:
            flag = " ⚠️"
            regressed.append(name)
        lines.append(f"| {name} | {before:.0f} | {after:.0f} | {change:+.1%}{flag} |")

    lines.append("")
    if regressed:
        lines.append(
            f"Slower than the {args.threshold:.0%} threshold: {', '.join(regressed)}."
        )
    else:
        lines.append(f"No backend is more than {args.threshold:.0%} slower.")

    report = "\n".join(lines)
    print(report)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as handle:
            handle.write(report + "\n")
    return 1 if regressed else 0


if __name__ == "__main__":
    sys.exit(main())
