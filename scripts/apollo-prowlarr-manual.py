#!/usr/bin/env python3
"""Test Apollo's public music indexers without reading a key from disk."""

import argparse
import getpass
import json
import sys
import urllib.error
import urllib.parse
import urllib.request

HOST = "https://music.dysthesis.com"
PROFILE = {
    "name": "Apollo music - manual only",
    "enableRss": False,
    "enableAutomaticSearch": False,
    "enableInteractiveSearch": True,
    "minimumSeeders": 1,
}
QUERIES = {
    "Knaben": [
        "Ruelle Ode To Shadows",
        "EPIC Rivera Herrans",
        "Christopher Stracey The Body",
        "SATURATED in monochrome",
        "Bahari Savage bitmastr",
        "Grace Mitchell Cali God",
    ],
    "Nyaa.si": ["SATURATED in monochrome", "Co shu Nie SATURATED"],
}


class ApiError(Exception):
    pass


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def validation_fields(response):
    # Only emit known field names, never server-supplied messages or values.
    known = {"appprofileid", "baseurl", "downloadclientid", "fields", "name", "priority"}
    try:
        errors = json.load(response)
    except (ValueError, OSError):
        return []
    if not isinstance(errors, list):
        return []
    fields = {str(item.get("propertyName", "")).lower()
              for item in errors if isinstance(item, dict)}
    return sorted(fields & known)


def client(app, key):
    base = f"{HOST}/{app}/api/v1"
    opener = urllib.request.build_opener(NoRedirect())

    def call(path, payload=None):
        headers = {"X-Api-Key": key, "Accept": "application/json"}
        body = None
        if payload is not None:
            body = json.dumps(payload).encode()
            headers["Content-Type"] = "application/json"
        request = urllib.request.Request(base + path, body, headers)
        endpoint = path.split("?", 1)[0]
        try:
            with opener.open(request, timeout=65) as response:
                data = response.read()
                return json.loads(data) if data else None
        except urllib.error.HTTPError as exc:
            fields = validation_fields(exc) if exc.code == 400 else []
            details = f" (fields: {', '.join(fields)})" if fields else ""
            raise ApiError(f"{endpoint}: HTTP {exc.code}{details}") from None
        except (urllib.error.URLError, TimeoutError, ValueError) as exc:
            raise ApiError(f"{endpoint}: {type(exc).__name__}") from None

    return call


def manual_profile(call):
    for profile in call("/appprofile"):
        if profile["name"] == PROFILE["name"]:
            if any(profile.get(k) != v for k, v in PROFILE.items()):
                raise ApiError("The existing manual profile has different settings.")
            return profile["id"]
    return call("/appprofile", PROFILE)["id"]


def test_indexers(call, test_profile):
    existing = call("/indexer")
    schemas = call("/indexer/schema")
    passed = {}
    for name in QUERIES:
        matches = [row for row in schemas if row["name"].casefold() == name.casefold()]
        if len(matches) != 1:
            print(f"{name}: definition absent or ambiguous; skipped.")
            continue
        schema = matches[0]
        identity = ("implementation", "definitionName")
        if any(all(row.get(k) == schema.get(k) for k in identity) for row in existing):
            print(f"{name}: already configured; left unchanged.")
            continue
        # Prowlarr validates the profile ID even for an unsaved test.
        schema = dict(schema, enable=True, appProfileId=test_profile)
        try:
            call("/indexer/test", schema)
        except ApiError as exc:
            print(f"{name}: test failed ({exc}); not saved.")
            continue
        print(f"{name}: connection test passed.")
        passed[name] = schema
    return passed


def search(call, name, indexer_id):
    for query in QUERIES[name]:
        params = urllib.parse.urlencode(
            {"query": query, "type": "search", "indexerIds": indexer_id, "limit": 20}
        )
        try:
            rows = call("/search?" + params)
        except ApiError as exc:
            print(f"{name} / {query}: search failed ({exc}).")
            continue
        print(f"{name} / {query}: {len(rows)} result(s)")
        for row in rows[:5]:
            title = ascii(row.get("title", ""))[:220]
            seeds = row.get("seeders")
            label = f"{seeds} seeds" if isinstance(seeds, int) else "seeds unknown"
            print(f"  {title} ({label})")


def run(call, apply):
    profiles = call("/appprofile")
    if not profiles:
        raise ApiError("Prowlarr has no app profile to use for connection tests.")
    passed = test_indexers(call, profiles[0]["id"])
    if not apply or not passed:
        print("No indexers saved; nothing queued.")
        return 0 if passed else 1

    profile = manual_profile(call)
    for name, schema in passed.items():
        indexer_id = call("/indexer", dict(schema, appProfileId=profile))["id"]
        saved = call(f"/indexer/{indexer_id}")
        if not saved["enable"] or saved["appProfileId"] != profile:
            raise ApiError(f"{name}: recheck the saved indexer and its profile.")
        print(f"{name}: saved with the manual-only profile.")
        search(call, name, indexer_id)
    print("No downloads queued.")
    return 0


def check_lidarr(call):
    rows = call("/indexer")
    expected = {"Knaben": "torznab", "Nyaa.si": "torznab", "Slskd": "slskdindexer"}
    ok = True
    for name, implementation in expected.items():
        matches = [
            row for row in rows
            if row.get("implementation", "").casefold() == implementation
            and (row.get("name", "").casefold().split(" (prowlarr)")[0] == name.casefold())
        ]
        if len(matches) != 1:
            print(f"{name}: missing or ambiguous in Lidarr.")
            ok = False
            continue
        row = matches[0]
        manual = row.get("enableInteractiveSearch") is True
        auto = row.get("enableAutomaticSearch") is True
        rss = row.get("enableRss") is True
        print(f"{name}: interactive={'on' if manual else 'off'}, "
              f"automatic={'on' if auto else 'off'}, RSS={'on' if rss else 'off'}")
        ok &= manual and (implementation != "torznab" or not (auto or rss))
    return 0 if ok else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--apply", action="store_true", help="save passing indexers and search")
    mode.add_argument("--check-lidarr", action="store_true", help="read saved Lidarr indexers only")
    args = parser.parse_args()
    if not sys.stdin.isatty():
        parser.error("Run in a terminal; do not pipe or paste the key into the command.")
    app = "lidarr" if args.check_lidarr else "prowlarr"
    key = getpass.getpass(f"Apollo {app.capitalize()} API key (hidden): ").strip()
    if not key or not key.isascii() or not key.isalnum():
        parser.error("Expected an alphanumeric API key.")
    try:
        call = client(app, key)
        return check_lidarr(call) if args.check_lidarr else run(call, args.apply)
    except ApiError as exc:
        print(f"Stopped: {exc}", file=sys.stderr)
        if args.apply:
            print("Check the UI for any settings already saved.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
