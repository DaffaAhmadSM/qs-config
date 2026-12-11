#!/usr/bin/env python3
"""Prayer time cache for the Quickshell island.

Fetches the Kemenag SIHAT monthly prayer schedule into a small SQLite cache and
prints today's row as one JSON line. Standard library only.

Pass --prov / --kabko (or update DEFAULT_PROVINSI / DEFAULT_KABKO) to select
your province and kabupaten/kota by name.
"""

import argparse
import hashlib
import json
import os
import sqlite3
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, timedelta

DEFAULT_PROVINSI = "D.I. YOGYAKARTA"
DEFAULT_KABKO = "KAB. SLEMAN"

API_BASE = "https://bimasislam.kemenag.go.id/api/sihat"
PROVINSI_URL = f"{API_BASE}/provinsi"
KABKO_URL = f"{API_BASE}/kabko"
JADWAL_URL = f"{API_BASE}/jadwal"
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


def normalize_name(text):
    """Collapse whitespace and lowercase text for case-insensitive matching."""
    return " ".join((text or "").strip().casefold().split())


def fetch_json(url, params=None):
    """Perform a GET request and return the decoded JSON object."""
    if params:
        url = f"{url}?{urllib.parse.urlencode(params)}"
    request = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
            raw = response.read().decode("utf-8")
    except urllib.error.HTTPError as exc:
        err_raw = exc.read().decode("utf-8", errors="replace")
        msg = exc.reason
        try:
            err_body = json.loads(err_raw)
        except Exception:  # noqa: BLE001 - fall back to HTTP reason
            err_body = None
        if isinstance(err_body, dict):
            msg = err_body.get("error") or err_body.get("message") or msg
        raise RuntimeError(f"HTTP {exc.code}: {msg}") from exc
    body = json.loads(raw)
    if not isinstance(body, dict):
        raise RuntimeError("unexpected API response")
    return body


def match_region(items, query, kind):
    """Find a region entry by exact case-insensitive name, or unambiguous substring."""
    if not isinstance(items, list):
        raise RuntimeError(f"unexpected {kind} list")
    valid = [
        item
        for item in items
        if isinstance(item, dict)
        and isinstance(item.get("id"), str)
        and item["id"]
        and isinstance(item.get("name"), str)
        and item["name"]
    ]
    q = normalize_name(query)
    if not q:
        raise RuntimeError(f"{kind} not set")

    exact = [item for item in valid if normalize_name(item["name"]) == q]
    if len(exact) == 1:
        return exact[0]

    partial = [item for item in valid if q in normalize_name(item["name"])]
    if len(partial) == 1:
        return partial[0]
    if len(partial) > 1:
        candidates = ", ".join(item["name"] for item in partial[:5])
        suffix = ", ..." if len(partial) > 5 else ""
        raise RuntimeError(f"ambiguous {kind} '{query}': matches {candidates}{suffix}")
    raise RuntimeError(f"{kind} '{query}' not found")


def resolve_region(provinsi, kabko, fetcher=fetch_json):
    """Resolve province and kabupaten/kota names to fresh API IDs."""
    prov_body = fetcher(PROVINSI_URL)
    if not isinstance(prov_body, dict) or not isinstance(prov_body.get("data"), list):
        msg = (
            (prov_body.get("error") or prov_body.get("message"))
            if isinstance(prov_body, dict)
            else None
        )
        raise RuntimeError(msg or "unexpected provinsi response")
    prov = match_region(prov_body["data"], provinsi, "provinsi")

    kabko_body = fetcher(KABKO_URL, {"prov": prov["id"]})
    if not isinstance(kabko_body, dict) or not isinstance(kabko_body.get("data"), list):
        msg = (
            (kabko_body.get("error") or kabko_body.get("message"))
            if isinstance(kabko_body, dict)
            else None
        )
        raise RuntimeError(msg or "unexpected kabko response")
    kab = match_region(kabko_body["data"], kabko, "kabko")
    return prov["id"], kab["id"]


def fetch_month(prov_id, kabko_id, year, month, fetcher=fetch_json):
    """Fetch one month's prayer schedule from /api/sihat/jadwal."""
    body = fetcher(
        JADWAL_URL,
        {
            "prov": prov_id,
            "kabko": kabko_id,
            "thn": f"{year:04d}",
            "bln": f"{month:02d}",
        },
    )
    if (
        not isinstance(body, dict)
        or str(body.get("status")) != "1"
        or not isinstance(body.get("data"), dict)
    ):
        msg = (
            (body.get("error") or body.get("message"))
            if isinstance(body, dict)
            else None
        )
        raise RuntimeError(msg or "unexpected API response")
    return f"{body.get('kabko', '')}, {body.get('prov', '')}".strip(", "), body["data"]


def sync(db, provinsi=DEFAULT_PROVINSI, kabko=DEFAULT_KABKO, fetcher=fetch_json, today=None):
    """Fetch the months the cache is missing. Returns (fetched, errors)."""
    prov_norm = normalize_name(provinsi)
    kabko_norm = normalize_name(kabko)
    if not prov_norm or not kabko_norm:
        if get_meta(db, "source") or db.execute("SELECT COUNT(*) FROM times").fetchone()[0] > 0:
            db.execute("DELETE FROM times")
            set_meta(db, "source", "")
            set_meta(db, "location", "")
            db.commit()
        return [], ["prayerProvince and prayerKabko must be set"]

    # Different location names mean cached rows belong to the wrong city.
    source = hashlib.md5(f"sihat:{prov_norm}:{kabko_norm}".encode()).hexdigest()
    known = get_meta(db, "source")
    if known != source:
        if known:
            db.execute("DELETE FROM times")
            set_meta(db, "location", "")
        set_meta(db, "source", source)
        db.commit()

    today = today or date.today()
    current = (today.year, today.month)
    upcoming = next_month(*current)
    total = db.execute("SELECT COUNT(*) FROM times").fetchone()[0]
    has_today = today_row(db, today) is not None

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

    try:
        prov_id, kabko_id = resolve_region(provinsi, kabko, fetcher=fetcher)
    except Exception as exc:  # noqa: BLE001 - surfaced to the widget
        return fetched, [f"region: {exc}"]

    for year, month in jobs:
        try:
            location, days = fetch_month(prov_id, kabko_id, year, month, fetcher=fetcher)
            store_month(db, days, location)
            fetched.append(f"{year:04d}-{month:02d}")
        except Exception as exc:  # noqa: BLE001 - surfaced to the widget
            errors.append(f"{year:04d}-{month:02d}: {exc}")
    db.commit()
    return fetched, errors


def payload(
    provinsi=DEFAULT_PROVINSI,
    kabko=DEFAULT_KABKO,
    db_file=None,
    fetcher=fetch_json,
    today=None,
):
    today = today or date.today()
    db = connect(db_file)
    try:
        fetched, errors = sync(db, provinsi, kabko, fetcher=fetcher, today=today)
        row = today_row(db, today)
        if row is None:
            return {
                "ok": False,
                "error": "; ".join(errors) or "no prayer data for today",
                "fetched": fetched,
            }
        tomorrow = today + timedelta(days=1)
        tomorrow_row = today_row(db, tomorrow)
        out = {
            "ok": True,
            "date": today.isoformat(),
            "location": get_meta(db, "location"),
            "today": row,
            "tomorrowSubuh": tomorrow_row["subuh"] if tomorrow_row else "",
            "fetched": fetched,
        }
        if errors:
            out["warning"] = "; ".join(errors)
        return out
    finally:
        db.close()


def self_test():
    assert next_month(2026, 12) == (2027, 1)
    assert next_month(2026, 2) == (2026, 3)

    # Region matching tests
    provs = [
        {"id": "p-diy", "name": "D.I. YOGYAKARTA"},
        {"id": "p-papua", "name": "PAPUA"},
        {"id": "p-pabar", "name": "PAPUA BARAT"},
    ]
    kabs = [
        {"id": "k-sleman", "name": "KAB. SLEMAN"},
        {"id": "k-yogya", "name": "KOTA YOGYAKARTA"},
        {"id": "k-bdg", "name": "KAB. BANDUNG"},
        {"id": "k-bb", "name": "KAB. BANDUNG BARAT"},
        {"id": "k-kota-bdg", "name": "KOTA BANDUNG"},
    ]
    assert match_region(provs, "  d.i.   yogyakarta ", "provinsi")["id"] == "p-diy"
    assert match_region(provs, "papua", "provinsi")["id"] == "p-papua"
    assert match_region(kabs, "kab. bandung", "kabko")["id"] == "k-bdg"
    assert match_region(kabs, "sleman", "kabko")["id"] == "k-sleman"

    try:
        match_region(kabs, "bandung", "kabko")
        raise AssertionError("expected ambiguous error")
    except RuntimeError as exc:
        msg = str(exc)
        assert "ambiguous" in msg and "KAB. BANDUNG" in msg and "KOTA BANDUNG" in msg, msg

    try:
        match_region(provs, "wakanda", "provinsi")
        raise AssertionError("expected not found error")
    except RuntimeError as exc:
        assert "not found" in str(exc), exc

    feb_row = {
        "imsak": "04:10",
        "subuh": "04:20",
        "terbit": "05:35",
        "dhuha": "06:00",
        "dzuhur": "11:50",
        "ashar": "15:05",
        "maghrib": "18:00",
        "isya": "19:12",
    }
    mar_row = {**feb_row, "subuh": "04:22"}

    calls = []

    def mock_fetcher(url, params=None):
        calls.append((url, params))
        if url == PROVINSI_URL:
            return {"data": provs}
        if url == KABKO_URL:
            assert params == {"prov": "p-diy"}, params
            return {"data": kabs[:2]}
        if url == JADWAL_URL:
            assert params["prov"] == "p-diy", params
            assert params["kabko"] == "k-sleman", params
            assert "kab" not in params, params
            assert params["thn"] == "2026", params
            assert params["bln"] in ("02", "03"), params
            day_key = "2026-02-01" if params["bln"] == "02" else "2026-03-01"
            row = feb_row if params["bln"] == "02" else mar_row
            return {
                "status": 1,
                "prov": "D.I. YOGYAKARTA",
                "kabko": "KAB. SLEMAN",
                "data": {day_key: row},
            }
        raise AssertionError(f"unexpected URL: {url}")

    with tempfile.TemporaryDirectory() as tmp:
        db_file = os.path.join(tmp, "prayer.db")
        db = connect(db_file)
        try:
            fetched, errors = sync(
                db,
                "D.I. YOGYAKARTA",
                "KAB. SLEMAN",
                fetcher=mock_fetcher,
                today=date(2026, 2, 1),
            )
            assert fetched == ["2026-02", "2026-03"], fetched
            assert errors == [], errors
            assert [c[0] for c in calls] == [
                PROVINSI_URL,
                KABKO_URL,
                JADWAL_URL,
                JADWAL_URL,
            ], calls
            assert calls[2][1]["bln"] == "02" and calls[3][1]["bln"] == "03", calls
            row = today_row(db, date(2026, 2, 1))
            assert row["subuh"] == "04:20" and row["isya"] == "19:12", row
            assert today_row(db, date(2026, 2, 2)) is None
            assert month_count(db, 2026, 2) == 1
            assert month_count(db, 2026, 3) == 1
            assert get_meta(db, "location") == "KAB. SLEMAN, D.I. YOGYAKARTA"

            # Warm cache must make zero network calls
            calls.clear()
            fetched, errors = sync(
                db,
                "D.I. YOGYAKARTA",
                "KAB. SLEMAN",
                fetcher=mock_fetcher,
                today=date(2026, 2, 1),
            )
            assert calls == [] and fetched == [] and errors == [], (calls, fetched, errors)
        finally:
            db.close()

        # Legacy meta.source migration
        legacy_db = os.path.join(tmp, "legacy.db")
        db = connect(legacy_db)
        try:
            set_meta(db, "source", hashlib.md5(b"legacy_x:legacy_y").hexdigest())
            store_month(db, {"2026-02-01": {**feb_row, "subuh": "00:00"}}, "OLD, LOC")
            db.commit()
            calls.clear()
            fetched, errors = sync(
                db,
                "D.I. YOGYAKARTA",
                "KAB. SLEMAN",
                fetcher=mock_fetcher,
                today=date(2026, 2, 1),
            )
            assert fetched == ["2026-02", "2026-03"] and errors == [], (fetched, errors)
            assert today_row(db, date(2026, 2, 1))["subuh"] == "04:20"
            assert get_meta(db, "location") == "KAB. SLEMAN, D.I. YOGYAKARTA"
        finally:
            db.close()

        # Changing location while offline clears old rows immediately
        def failing_fetcher(_url, _params=None):
            raise RuntimeError("offline")

        res = payload(
            "JAWA BARAT",
            "KOTA BANDUNG",
            db_file=db_file,
            fetcher=failing_fetcher,
            today=date(2026, 2, 1),
        )
        assert res["ok"] is False and "region:" in res["error"], res
        db = connect(db_file)
        try:
            assert today_row(db, date(2026, 2, 1)) is None
            assert get_meta(db, "location") == ""
        finally:
            db.close()

    print("self-test ok")


def parse_args(argv=None):
    parser = argparse.ArgumentParser(
        description="Fetch and cache Kemenag SIHAT prayer times."
    )
    parser.add_argument("--prov", default=DEFAULT_PROVINSI, help="Province name")
    parser.add_argument("--kabko", default=DEFAULT_KABKO, help="Kabupaten/Kota name")
    parser.add_argument(
        "--self-test", action="store_true", help="Run offline unit tests"
    )
    return parser.parse_args(argv)


if __name__ == "__main__":
    args = parse_args()
    if args.self_test:
        self_test()
    else:
        print(json.dumps(payload(args.prov, args.kabko), ensure_ascii=False))
