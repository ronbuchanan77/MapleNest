#!/usr/bin/env python3
"""Compare an independent calculator's balances with MapleNest's balances.csv.

    python3 crosscheck/compare.py <maplenest balances.csv> <independent balances.csv> [--abs 1] [--rel 0.005]

Both files need the columns year, account and balance (balance_today_dollars is compared too when
both have it). Rows are matched on year and account, TOTAL rows included. Every gap over --abs
dollars (default $1) is flagged; one that is also over --rel of MapleNest's balance (default 0.5%)
is marked MAJOR. A cent or two of rounding on an empty account is not flagged. A row only one file
has is flagged as missing (MAJOR). Exits 1 if anything is flagged, else 0.
Standard library only.
"""

import argparse
import csv
import sys


def read(path):
    with open(path, newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        missing = {"year", "account", "balance"} - set(reader.fieldnames or [])
        if missing:
            sys.exit(f"{path}: missing column(s) {', '.join(sorted(missing))}")
        rows = {}
        for row in reader:
            key = (int(row["year"]), row["account"].strip())
            rows[key] = row
        return rows


def number(text):
    return float(str(text).replace("$", "").replace(",", "").strip())


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("maplenest")
    parser.add_argument("independent")
    parser.add_argument("--abs", type=float, default=1.0, help="dollar gap to flag (default 1)")
    parser.add_argument("--rel", type=float, default=0.005, help="relative gap marked MAJOR (default 0.005 = 0.5%%)")
    args = parser.parse_args()

    ours, theirs = read(args.maplenest), read(args.independent)
    columns = ["balance"]
    if all("balance_today_dollars" in r for r in list(ours.values())[:1] + list(theirs.values())[:1]):
        columns.append("balance_today_dollars")

    flagged, compared, worst = [], 0, 0.0
    first_gap = {}
    for key in sorted(set(ours) | set(theirs)):
        year, account = key
        if key not in theirs:
            flagged.append((year, account, "missing in independent file", "", "", "", "", "MAJOR"))
            continue
        if key not in ours:
            flagged.append((year, account, "missing in MapleNest file", "", "", "", "", "MAJOR"))
            continue
        for column in columns:
            a, b = number(ours[key][column]), number(theirs[key][column])
            gap = b - a
            relative = abs(gap) / abs(a) if a else (0.0 if gap == 0 else float("inf"))
            compared += 1
            worst = max(worst, abs(gap))
            if abs(gap) > args.abs:
                severity = "MAJOR" if relative > args.rel else "minor"
                flagged.append((year, account, column, f"{a:,.2f}", f"{b:,.2f}", f"{gap:+,.2f}",
                                f"{relative:.3%}" if a else "", severity))
                first_gap.setdefault(account, year)

    print(f"Compared {compared} values in {len(set(ours) & set(theirs))} rows; largest gap ${worst:,.2f}.")
    if not flagged:
        print(f"OK: no gap over ${args.abs:,.2f}.")
        return 0

    major = sum(1 for row in flagged if row[-1] == "MAJOR")
    print(f"FLAGGED: {len(flagged)} gap(s) over ${args.abs:,.2f}, {major} of them MAJOR (over {args.rel:.2%} "
          f"or a missing row).\n")
    if first_gap:
        print("First year each account drifts (look at that year's transactions first):")
        for account, year in sorted(first_gap.items(), key=lambda item: (item[1], item[0])):
            print(f"  {year}  {account}")
        print()
    header = ("year", "account", "column", "MapleNest", "independent", "gap", "gap %", "severity")
    widths = [max(len(str(row[i])) for row in flagged + [header]) for i in range(len(header))]
    for row in [header] + flagged:
        print("  ".join(str(value).rjust(width) if i >= 3 else str(value).ljust(width)
                        for i, (value, width) in enumerate(zip(row, widths))))
    return 1


if __name__ == "__main__":
    sys.exit(main())
