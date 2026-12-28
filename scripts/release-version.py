"""Map calendar versions to stable, monotonic macOS/Sparkle build numbers."""
from datetime import date
import re
import sys

EPOCH = date(2026, 1, 1)

def build_number(version: str) -> int:
    match = re.fullmatch(r"([0-9]{4})\.([1-9][0-9]{2,3})\.([1-9][0-9]?)", version)
    if not match:
        raise ValueError("expected YYYY.MDD.N (numeric month and two-digit day, daily release 1–99)")
    year, month_day, sequence = map(int, match.groups())
    month, day = divmod(month_day, 100)
    release_date = date(year, month, day)
    if release_date < EPOCH:
        raise ValueError("calendar versions must be dated 2026 or later")
    return 1_000_000 + (release_date - EPOCH).days * 100 + sequence

if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python3 scripts/release-version.py YYYY.MDD.N")
    try:
        print(build_number(sys.argv[1]))
    except ValueError as exc:
        sys.exit(f"Invalid release version: {exc}")
