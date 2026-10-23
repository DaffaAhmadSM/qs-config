#!/usr/bin/env python3
"""Prayer time cache for the Quickshell island.

Fetches the Kemenag monthly prayer schedule into a small SQLite cache and
prints today's row as one JSON line. Standard library only.

Set API_X / API_Y below to your own province/kabko keys.
"""

import http.cookiejar
import hashlib
import json
import os
import sqlite3
import sys
import tempfile
import urllib.parse
import urllib.request
from datetime import date, timedelta

# TODO: your Kemenag keys (the x and y payload values).
API_X = "9bf31c7ff062936a96d3c8bd1f8f2ff3"
API_Y = "289dff07669d7a23de0ef88d2f7129e7"

HOME_URL = "https://bimasislam.kemenag.go.id/jadwalshalat"
API_URL = "https://bimasislam.kemenag.go.id/ajax/getShalatbln"
USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)
TIMEOUT = 20
FIELDS = ("imsak", "subuh", "terbit", "dhuha", "dzuhur", "ashar", "maghrib", "isya")


def db_path():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(base, "quickshell", "prayer.db")


def connect(path=None):
    path = path or db_path()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    db = sqlite3.connect(path)
    db.execute(
        "CREATE TABLE IF NOT EXISTS times (date TEXT PRIMARY KEY, "
        + ", ".join(f"{field} TEXT" for field in FIELDS)
        + ")"
    )
    db.execute("CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v TEXT)")
    return db


def next_month(year, month):
    return (year + 1, 1) if month == 12 else (year, month + 1)


def month_count(db, year, month):
    row = db.execute(
        "SELECT COUNT(*) FROM times WHERE date LIKE ?", (f"{year:04d}-{month:02d}-%",)
    ).fetchone()
    return row[0]


def today_row(db, day=None):
    day = day or date.today()
    row = db.execute(
        "SELECT " + ", ".join(FIELDS) + " FROM times WHERE date = ?",
        (day.isoformat(),),
    ).fetchone()
    return dict(zip(FIELDS, row)) if row else None


def get_meta(db, key, default=""):
    row = db.execute("SELECT v FROM meta WHERE k = ?", (key,)).fetchone()
    return row[0] if row else default


def set_meta(db, key, value):
    db.execute("INSERT OR REPLACE INTO meta (k, v) VALUES (?, ?)", (key, value))


def store_month(db, days, location):
    rows = []
    for day_key, day in days.items():
        values = [day.get(field) for field in FIELDS]
        if all(values):
            rows.append([day_key, *values])
    db.executemany(
        "INSERT OR REPLACE INTO times (date, " + ", ".join(FIELDS) + ") VALUES ("
        + ", ".join("?" for _ in range(len(FIELDS) + 1)) + ")",
        rows,
    )
    set_meta(db, "location", location)


def fetch_month(opener, year, month):
    if not API_X or not API_Y:
        raise RuntimeError("API_X/API_Y not set")
    payload = urllib.parse.urlencode(
        {"x": API_X, "y": API_Y, "bln": month, "thn": year}
    ).encode()
    request = urllib.request.Request(
        API_URL,
        data=payload,
        headers={
            "User-Agent": USER_AGENT,
            "X-Requested-With": "XMLHttpRequest",
            "Referer": HOME_URL,
            "Origin": "https://bimasislam.kemenag.go.id",
        },
    )
    with opener.open(request, timeout=TIMEOUT) as response:
        body = json.loads(response.read())
    if str(body.get("status")) != "1" or not isinstance(body.get("data"), dict):
        raise RuntimeError(body.get("message") or "unexpected API response")
    return f"{body.get('kabko', '')}, {body.get('prov', '')}".strip(", "), body["data"]


def sync(db):
    """Fetch the months the cache is missing. Returns (fetched, errors)."""
    # Different keys mean a different location: cached rows are then wrong.
    if API_X and API_Y:
        source = hashlib.md5(f"{API_X}:{API_Y}".encode()).hexdigest()
        known = get_meta(db, "source")
        if known and known != source:
            db.execute("DELETE FROM times")
            db.commit()
        set_meta(db, "source", source)

    today = date.today()
    current = (today.year, today.month)
    upcoming = next_month(*current)
    total = db.execute("SELECT COUNT(*) FROM times").fetchone()[0]
    has_today = today_row(db) is not None

    jobs = []
    if total == 0:
        jobs = [current, upcoming]
    else:
        if not has_today:
            jobs.append(current)
        if today.day >= 15 and month_count(db, *upcoming) == 0:
            jobs.append(upcoming)
    jobs = list(dict.fromkeys(jobs))

    fetched, errors = [], []
    if not jobs:
        return fetched, errors
    if not API_X or not API_Y:
        return fetched, ["API_X/API_Y not set"]

    cookie_jar = http.cookiejar.CookieJar()
    opener = urllib.request.build_opener(
        urllib.request.HTTPCookieProcessor(cookie_jar)
    )
    try:
        # The API rejects bare POSTs ("Illegal key"); a session cookie from the
        # schedule page is required.
        opener.open(
            urllib.request.Request(HOME_URL, headers={"User-Agent": USER_AGENT}),
            timeout=TIMEOUT,
        ).read()
    except Exception as exc:  # noqa: BLE001 - surfaced to the widget
        return fetched, [f"session: {exc}"]

    for year, month in jobs:
        try:
            location, days = fetch_month(opener, year, month)
            store_month(db, days, location)
            fetched.append(f"{year:04d}-{month:02d}")
        except Exception as exc:  # noqa: BLE001 - surfaced to the widget
            errors.append(f"{year:04d}-{month:02d}: {exc}")
    db.commit()
    return fetched, errors


def payload():
    db = connect()
    fetched, errors = sync(db)
    row = today_row(db)
    if row is None:
        return {
            "ok": False,
            "error": "; ".join(errors) or "no prayer data for today",
            "fetched": fetched,
        }
    tomorrow = date.today() + timedelta(days=1)
    tomorrow_row = today_row(db, tomorrow)
    out = {
        "ok": True,
        "date": date.today().isoformat(),
        "location": get_meta(db, "location"),
        "today": row,
        "tomorrowSubuh": tomorrow_row["subuh"] if tomorrow_row else "",
        "fetched": fetched,
    }
    if errors:
        out["warning"] = "; ".join(errors)
    return out


def self_test():
    assert next_month(2026, 12) == (2027, 1)
    assert next_month(2026, 2) == (2026, 3)
    with tempfile.TemporaryDirectory() as tmp:
        db = connect(os.path.join(tmp, "prayer.db"))
        days = {
            "2026-02-01": {
                "imsak": "05:19",
                "subuh": "05:29",
                "terbit": "06:44",
                "dhuha": "07:12",
                "dzuhur": "12:50",
                "ashar": "16:11",
                "maghrib": "18:48",
                "isya": "19:59",
            }
        }
        store_month(db, days, "KAB. TEST, ACEH")
        db.commit()
        row = today_row(db, date(2026, 2, 1))
        assert row["subuh"] == "05:29" and row["isya"] == "19:59", row
        assert today_row(db, date(2026, 2, 2)) is None
        assert month_count(db, 2026, 2) == 1
        assert get_meta(db, "location") == "KAB. TEST, ACEH"
    print("self-test ok")


if __name__ == "__main__":
    if "--self-test" in sys.argv[1:]:
        self_test()
    else:
        print(json.dumps(payload(), ensure_ascii=False))
