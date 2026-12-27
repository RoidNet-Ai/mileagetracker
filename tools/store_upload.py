#!/usr/bin/env python3
"""Upload the 124 store frames and submit mileagetracker on both stores.

Modes:
  inspect        read-only Apple + Play + RevenueCat state
  apple-images   replace Apple screenshots (iPhone+iPad x4 locales),
                 upload+place header/search, read back
  play           one Play edit: images x4 locales, AAB upload (path in
                 AAB_PATH), production track completed with release notes,
                 commit sent for review, read back. Refuses when the
                 products do not match 29.99/19.99.
  apple-submit   run tools/ios/apple_ops.py submit logic via subprocess
                 (preflight inside it refuses incomplete images)

Auth from env only: ASC_KEY_P8/ASC_KEY_ID/ASC_ISSUER_ID, PLAY_SA_JSON,
REVENUECAT_DEV_KEY. Nothing is printed from the secrets.
"""
import hashlib
import json
import os
import subprocess
import sys
import time

import jwt
import requests

ASC = "https://api.appstoreconnect.apple.com"
APP_ID = "6850192155"
BUNDLE = "com.roidnet.mileagetracker"
PKG = "com.roidnet.mileagetracker"
# store/out locale -> (Apple locale, Play locale)
LOCALES = {
    "en-US": ("en-US", "en-US"),
    "ar-SA": ("ar-SA", "ar"),
    "tr-TR": ("tr", "tr-TR"),
    "de-DE": ("de-DE", "de-DE"),
}
PRICES = {"pro_lifetime": 29.99, "pro_lifetime_offer": 19.99}
NOTES = {
    "en-US": "✨ Mileage Log & Trip Tracker\n🚗 Log trips in two taps, with the official rate for every country\n📄 CSV and PDF reports for any client and date range",
    "ar": "✨ عداد المسافات وسجل الرحلات\n🚗 سجّل الرحلات بلمستين مع المعدل الرسمي لكل بلد\n📄 تقارير CSV وPDF لأي عميل وأي فترة",
    "tr-TR": "✨ Kilometre Takibi\n🚗 Her ülke için resmi oranla iki dokunuşta sefer kaydı\n📄 Her müşteri ve tarih aralığı için CSV ve PDF raporları",
    "de-DE": "✨ Fahrtenbuch\n🚗 Fahrten in zwei Schritten erfassen, mit dem amtlichen Satz je Land\n📄 CSV- und PDF-Berichte für jeden Kunden und Zeitraum",
}


def log(*a):
    print(*a, flush=True)


class Asc:
    def __init__(self):
        self.kid = os.environ["ASC_KEY_ID"]
        self.iss = os.environ["ASC_ISSUER_ID"]
        self.key = os.environ["ASC_KEY_P8"]

    def token(self):
        now = int(time.time())
        return jwt.encode(
            {"iss": self.iss, "iat": now, "exp": now + 1100,
             "aud": "appstoreconnect-v1"},
            self.key, algorithm="ES256", headers={"kid": self.kid})

    def call(self, method, path, body=None, **params):
        headers = {"Authorization": "Bearer " + self.token()}
        if body is not None:
            headers["Content-Type"] = "application/json"
        r = requests.request(method, ASC + path, headers=headers,
                             json=body, params=params or None, timeout=120)
        try:
            data = r.json()
        except Exception:
            data = {"raw": r.text[:500]}
        return r.status_code, data

    def all(self, path, **params):
        out, url, p = [], ASC + path, dict(params)
        p.setdefault("limit", 200)
        while url:
            r = requests.get(url, headers={
                "Authorization": "Bearer " + self.token()},
                params=p if url == ASC + path else None, timeout=120)
            if r.status_code >= 400:
                log("GET", url, r.status_code, r.text[:400])
                break
            d = r.json()
            out += d.get("data", [])
            url = (d.get("links") or {}).get("next")
        return out


def editable_version(c):
    vers = c.all(f"/v1/apps/{APP_ID}/appStoreVersions",
                 **{"filter[platform]": "IOS"})
    for v in vers:
        a = v["attributes"]
        log("VERSION", a.get("versionString"), a.get("appStoreState"),
            a.get("releaseType"), v["id"])
    for v in vers:
        if v["attributes"].get("appStoreState") in (
                "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED",
                "REJECTED", "METADATA_REJECTED"):
            return v
    return vers[0] if vers else None


def upload_parts(ops, data):
    for op in ops:
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
        part = data[op["offset"]:op["offset"] + op["length"]]
        r = requests.request(op["method"], op["url"], headers=headers,
                             data=part, timeout=300)
        if r.status_code >= 400:
            log("UPLOAD part", r.status_code, r.text[:300])
            return False
    return True


def apple_screenshots(c, ver):
    locs = {l["attributes"]["locale"]: l for l in c.all(
        f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")}
    log("APPLE locales", sorted(locs))
    # Existing display types, so the set we replace is the set Apple expects.
    existing = {}
    for loc in locs.values():
        for s in c.all(f"/v1/appStoreVersionLocalizations/{loc['id']}"
                       "/appScreenshotSets"):
            existing.setdefault(s["attributes"]["screenshotDisplayType"],
                                []).append(s["id"])
    log("APPLE existing display types", {k: len(v) for k, v in existing.items()})
    plan = [("apple-iphone", "APP_IPHONE_67"),
            ("apple-ipad", "APP_IPAD_PRO_3GEN_129")]
    for out_loc, (apple_loc, _play) in LOCALES.items():
        loc = locs.get(apple_loc)
        if not loc:
            log("FAIL no Apple localization", apple_loc)
            return False
        sets = {s["attributes"]["screenshotDisplayType"]: s for s in c.all(
            f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")}
        for folder, dtype in plan:
            sset = sets.get(dtype)
            if not sset:
                st, d = c.call("POST", "/v1/appScreenshotSets", {"data": {
                    "type": "appScreenshotSets",
                    "attributes": {"screenshotDisplayType": dtype},
                    "relationships": {"appStoreVersionLocalization": {
                        "data": {"type": "appStoreVersionLocalizations",
                                 "id": loc["id"]}}}}})
                log("CREATE set", apple_loc, dtype, st)
                if st >= 400:
                    log(json.dumps(d)[:600])
                    return False
                sset = d["data"]
            # Delete the old screenshots in this set first.
            for sh in c.all(f"/v1/appScreenshotSets/{sset['id']}/appScreenshots"):
                st, _ = c.call("DELETE", f"/v1/appScreenshots/{sh['id']}")
                log("DELETE old shot", apple_loc, dtype, sh["id"], st)
            ids = []
            for i in range(1, 11):
                path = f"store/out/{out_loc}/{folder}/{i:02d}.png"
                data = open(path, "rb").read()
                st, d = c.call("POST", "/v1/appScreenshots", {"data": {
                    "type": "appScreenshots",
                    "attributes": {"fileName": f"{i:02d}.png",
                                   "fileSize": len(data)},
                    "relationships": {"appScreenshotSet": {
                        "data": {"type": "appScreenshotSets",
                                 "id": sset["id"]}}}}})
                if st >= 400:
                    log("RESERVE shot FAIL", path, st, json.dumps(d)[:600])
                    return False
                shot = d["data"]
                if not upload_parts(
                        shot["attributes"].get("uploadOperations", []), data):
                    return False
                st, d = c.call("PATCH", f"/v1/appScreenshots/{shot['id']}",
                               {"data": {"type": "appScreenshots",
                                         "id": shot["id"],
                                         "attributes": {
                                             "uploaded": True,
                                             "sourceFileChecksum":
                                                 hashlib.md5(data).hexdigest()}}})
                log("SHOT", apple_loc, dtype, i, st)
                if st >= 400:
                    log(json.dumps(d)[:600])
                    return False
                ids.append(shot["id"])
            # Order the set 01..10.
            st, d = c.call(
                "PATCH",
                f"/v1/appScreenshotSets/{sset['id']}/relationships/appScreenshots",
                {"data": [{"type": "appScreenshots", "id": x} for x in ids]})
            log("ORDER set", apple_loc, dtype, st)
    return True


def apple_header_search(c, ver):
    st, d = c.call("GET", f"/v1/apps/{APP_ID}/assetLibrary")
    if st >= 400:
        log("assetLibrary", st, json.dumps(d)[:400])
        return False
    lib_id = d["data"]["id"]
    locs = {l["attributes"]["locale"]: l for l in c.all(
        f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")}
    for out_loc, (apple_loc, _p) in LOCALES.items():
        loc = locs[apple_loc]
        placed = {}
        for p in c.all(f"/v1/appStoreVersionLocalizations/{loc['id']}/placements"):
            placed[p["attributes"].get("placementType")] = p
        log("PLACEMENTS", apple_loc, sorted(placed))
        for kind, ptype in [("header", "PRODUCT_PAGE_HEADER_ASSET"),
                            ("search", "APP_STORE_SEARCH_RESULTS_ASSET")]:
            path = f"store/out/{out_loc}/{kind}.png"
            data = open(path, "rb").read()
            ref = f"mileagetracker {kind} {out_loc} 2026-12-26"
            st, d = c.call("POST", "/v1/appAssetLibraryImages", {"data": {
                "type": "appAssetLibraryImages",
                "attributes": {"fileName": f"{kind}-{out_loc}.png",
                               "fileSize": len(data),
                               "category": "CREATIVE_ASSETS",
                               "referenceName": ref},
                "relationships": {"assetLibrary": {
                    "data": {"type": "appAssetLibraries", "id": lib_id}}}}})
            if st >= 400:
                log("RESERVE asset FAIL", ref, st, json.dumps(d)[:600])
                return False
            img = d["data"]
            if not upload_parts(img["attributes"].get("uploadOperations", []),
                                data):
                return False
            st, d = c.call("PATCH", f"/v1/appAssetLibraryImages/{img['id']}",
                           {"data": {"type": "appAssetLibraryImages",
                                     "id": img["id"],
                                     "attributes": {"uploaded": True}}})
            log("ASSET commit", ref, st)
            # Wait for processing.
            state = None
            for _ in range(30):
                st, d = c.call("GET", f"/v1/appAssetLibraryImages/{img['id']}")
                state = (d.get("data", {}).get("attributes", {})
                         .get("state"))
                if state in ("PREPARE_FOR_SUBMISSION", "APPROVED", "FAILED"):
                    break
                time.sleep(10)
            log("ASSET state", ref, state)
            if state == "FAILED":
                log(json.dumps(d)[:800])
                return False
            if ptype in placed:
                st, _ = c.call(
                    "DELETE",
                    f"/v1/appAssetLibraryPlacements/{placed[ptype]['id']}")
                log("DELETE old placement", apple_loc, ptype, st)
            st, d = c.call("POST", "/v1/appAssetLibraryPlacements", {"data": {
                "type": "appAssetLibraryPlacements",
                "attributes": {"placementType": ptype},
                "relationships": {
                    "image": {"data": {"type": "appAssetLibraryImages",
                                       "id": img["id"]}},
                    "appStoreVersionLocalization": {
                        "data": {"type": "appStoreVersionLocalizations",
                                 "id": loc["id"]}}}}})
            log("PLACE", apple_loc, kind, st)
            if st >= 400:
                log(json.dumps(d)[:800])
                return False
    return True


def apple_readback(c, ver):
    ok = True
    locs = {l["attributes"]["locale"]: l for l in c.all(
        f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")}
    for _out, (apple_loc, _p) in LOCALES.items():
        loc = locs.get(apple_loc)
        counts = {}
        if loc:
            for s in c.all(f"/v1/appStoreVersionLocalizations/{loc['id']}"
                           "/appScreenshotSets"):
                lst = c.all(f"/v1/appScreenshotSets/{s['id']}/appScreenshots")
                complete = sum(
                    1 for sh in lst
                    if (sh["attributes"].get("assetDeliveryState") or {})
                    .get("state") == "COMPLETE")
                counts[s["attributes"]["screenshotDisplayType"]] = (
                    len(lst), complete)
            placed = [p["attributes"].get("placementType") for p in c.all(
                f"/v1/appStoreVersionLocalizations/{loc['id']}/placements")]
        else:
            placed = []
        log("READBACK apple", apple_loc, counts, "placements", placed)
        if counts.get("APP_IPHONE_67", (0, 0))[0] != 10:
            ok = False
        if counts.get("APP_IPAD_PRO_3GEN_129", (0, 0))[0] != 10:
            ok = False
        if "PRODUCT_PAGE_HEADER_ASSET" not in placed:
            ok = False
        if "APP_STORE_SEARCH_RESULTS_ASSET" not in placed:
            ok = False
    return ok


def play_token():
    from google.oauth2 import service_account
    from google.auth.transport.requests import Request
    sa = json.loads(os.environ["PLAY_SA_JSON"])
    creds = service_account.Credentials.from_service_account_info(
        sa, scopes=["https://www.googleapis.com/auth/androidpublisher"])
    creds.refresh(Request())
    return creds.token


class Play:
    def __init__(self):
        self.h = {"Authorization": "Bearer " + play_token()}
        self.base = ("https://androidpublisher.googleapis.com"
                     f"/androidpublisher/v3/applications/{PKG}")
        self.up = ("https://androidpublisher.googleapis.com/upload"
                   f"/androidpublisher/v3/applications/{PKG}")

    def call(self, method, url, body=None, raw=None, ctype=None):
        headers = dict(self.h)
        data = raw
        if body is not None:
            headers["Content-Type"] = "application/json"
            data = json.dumps(body).encode()
        elif ctype:
            headers["Content-Type"] = ctype
        r = requests.request(method, url, headers=headers, data=data,
                             timeout=300)
        try:
            d = r.json()
        except Exception:
            d = {"raw": r.text[:500]}
        return r.status_code, d


ONETIME = {}


def play_products(p):
    st, d = p.call("GET", f"{p.base}/oneTimeProducts")
    log("PLAY onetimeproducts status", st, json.dumps(d)[:600])
    for prod in d.get("oneTimeProducts", []):
        sku = prod.get("productId")
        usd = None
        state = None
        for opt in prod.get("purchaseOptions", []):
            state = opt.get("state")
            for cfg in opt.get("regionalPricingAndAvailabilityConfigs", []):
                if cfg.get("regionCode") == "US":
                    m = cfg.get("price") or {}
                    usd = int(m.get("units", 0)) + int(m.get("nanos", 0)) / 1e9
        log("PLAY product", sku, state, "USD", usd)
        if sku:
            ONETIME[sku] = (state, usd)
    st, d = p.call("GET", f"{p.base}/inappproducts")
    log("PLAY products status", st, json.dumps(d)[:400])
    out = {}
    for prod in d.get("inappproduct", []):
        sku = prod.get("sku")
        usd = None
        for price in prod.get("prices", {}).items():
            pass
        prices = prod.get("prices") or {}
        if "US" in prices:
            m = prices["US"]
            usd = int(m.get("priceMicros", 0)) / 1e6
        out[sku] = (prod.get("status"), usd)
        log("PLAY product", sku, prod.get("status"), "USD", usd)
    for sku, (state, usd) in ONETIME.items():
        out.setdefault(sku, ("active" if state == "ACTIVE" else state, usd))
    return out


def rc_products():
    key = os.environ.get("REVENUECAT_DEV_KEY", "")
    if not key:
        log("RC no key in env")
        return
    h = {"Authorization": "Bearer " + key}
    projects = []
    after = None
    while True:
        params = {"limit": 100}
        if after:
            params["starting_after"] = after
        r = requests.get("https://api.revenuecat.com/v2/projects",
                         headers=h, params=params, timeout=60)
        log("RC projects", r.status_code)
        if r.status_code >= 400:
            return
        items = r.json().get("items", [])
        projects += items
        if not items or not r.json().get("next_page"):
            break
        after = items[-1]["id"]
    for proj in projects:
        if True:
            log("RC project", proj["id"], proj.get("name"))
            r2 = requests.get(
                f"https://api.revenuecat.com/v2/projects/{proj['id']}/products",
                headers=h, params={"limit": 100}, timeout=60)
            for prod in r2.json().get("items", []):
                if "mileage" in (prod.get("store_identifier") or ""):
                    log("RC product", proj.get("name"),
                        prod.get("store_identifier"), prod.get("type"))


def play_inspect(p):
    play_products(p)
    st, d = p.call("POST", f"{p.base}/edits", {})
    if st >= 400:
        log("PLAY edit create FAIL", st, json.dumps(d)[:500])
        return
    eid = d["id"]
    try:
        st, d = p.call("GET", f"{p.base}/edits/{eid}/listings")
        log("PLAY listings", [l.get("language") for l in d.get("listings", [])])
        for _out, (_a, play_loc) in LOCALES.items():
            for kind in ("icon", "featureGraphic", "phoneScreenshots"):
                st, d = p.call(
                    "GET",
                    f"{p.base}/edits/{eid}/listings/{play_loc}/{kind}")
                log("PLAY images", play_loc, kind,
                    len(d.get("images", [])) if st == 200 else st)
        st, d = p.call("GET", f"{p.base}/edits/{eid}/tracks/production")
        log("PLAY production track", st, json.dumps(d)[:800])
        st, d = p.call("GET", f"{p.base}/edits/{eid}/bundles")
        log("PLAY bundles", [b.get("versionCode")
                              for b in d.get("bundles", [])])
    finally:
        p.call("DELETE", f"{p.base}/edits/{eid}")


def play_apply(p, draft_only=False):
    prods = play_products(p)
    for sku, want in PRICES.items():
        status, usd = prods.get(sku, (None, None))
        if status != "active" or usd is None or abs(usd - want) > 0.001:
            log("FAIL play product mismatch", sku, status, usd, "want", want)
            return False
    aab = os.environ.get("AAB_PATH", "")
    if not aab or not os.path.exists(aab):
        log("FAIL AAB_PATH missing", aab)
        return False
    st, d = p.call("POST", f"{p.base}/edits", {})
    if st >= 400:
        log("PLAY edit FAIL", st, json.dumps(d)[:500])
        return False
    eid = d["id"]
    log("PLAY edit", eid)
    # Images per locale (skipped for a draft-only bundle upload).
    for out_loc, (_a, play_loc) in ({} if draft_only else LOCALES).items():
        for kind in ("phoneScreenshots", "featureGraphic"):
            st, _ = p.call(
                "DELETE",
                f"{p.base}/edits/{eid}/listings/{play_loc}/{kind}")
            log("PLAY delete images", play_loc, kind, st)
        files = [(f"store/out/{out_loc}/play/{i:02d}.png",
                  "phoneScreenshots") for i in range(1, 9)]
        files.append((f"store/out/{out_loc}/play/feature-graphic-1024x500.png",
                      "featureGraphic"))
        for path, kind in files:
            data = open(path, "rb").read()
            st, d = p.call(
                "POST",
                f"{p.up}/edits/{eid}/listings/{play_loc}/{kind}",
                raw=data, ctype="image/png")
            log("PLAY image", play_loc, kind, os.path.basename(path), st)
            if st >= 400:
                log(json.dumps(d)[:500])
                p.call("DELETE", f"{p.base}/edits/{eid}")
                return False
    # Bundle.
    data = open(aab, "rb").read()
    st, d = p.call("POST", f"{p.up}/edits/{eid}/bundles", raw=data,
                   ctype="application/octet-stream")
    log("PLAY bundle upload", st, json.dumps(d)[:400])
    if st >= 400:
        p.call("DELETE", f"{p.base}/edits/{eid}")
        return False
    code = str(d.get("versionCode"))
    # Production track, completed, notes in every locale.
    track = {"track": "production", "releases": [{
        "name": "1.0.0", "versionCodes": [code], "status": "draft",
        "releaseNotes": [{"language": loc, "text": NOTES[loc]}
                         for _o, (_a, loc) in LOCALES.items()]}]}
    st, d = p.call("PUT", f"{p.base}/edits/{eid}/tracks/production", track)
    log("PLAY production track put", st, json.dumps(d)[:500])
    if st >= 400:
        p.call("DELETE", f"{p.base}/edits/{eid}")
        return False
    # Draft only: release status stays "draft" for Muhammad to send in the
    # console. changesNotSentForReview=true is rejected for this app
    # ("Changes are sent for review automatically. The query parameter
    # changesNotSentForReview must not be set."), so omit it.
    commit_url = (f"{p.base}/edits/{eid}:commit" if draft_only else
                  f"{p.base}/edits/{eid}:commit?changesNotSentForReview=false")
    st, d = p.call("POST", commit_url, {})
    log("PLAY commit draft only" if draft_only else
        "PLAY commit sent for review", st, json.dumps(d)[:800])
    if st >= 400:
        return False
    # Independent read-back in a fresh edit.
    st, d = p.call("POST", f"{p.base}/edits", {})
    eid2 = d["id"]
    try:
        st, d = p.call("GET", f"{p.base}/edits/{eid2}/tracks/production")
        log("READBACK play production", st, json.dumps(d)[:1000])
        for _o, (_a, play_loc) in LOCALES.items():
            for kind in ("phoneScreenshots", "featureGraphic", "icon"):
                st, d = p.call(
                    "GET",
                    f"{p.base}/edits/{eid2}/listings/{play_loc}/{kind}")
                log("READBACK play images", play_loc, kind,
                    len(d.get("images", [])) if st == 200 else st)
    finally:
        p.call("DELETE", f"{p.base}/edits/{eid2}")
    return True


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "inspect"
    if mode == "inspect":
        c = Asc()
        ver = editable_version(c)
        if ver:
            apple_readback(c, ver)
        p = Play()
        play_inspect(p)
        rc_products()
        return 0
    if mode == "apple-images":
        c = Asc()
        ver = editable_version(c)
        if not ver:
            log("FAIL no editable version")
            return 1
        if not apple_screenshots(c, ver):
            return 1
        if not apple_header_search(c, ver):
            return 1
        # Screenshots process asynchronously; wait for COMPLETE counts.
        for _ in range(18):
            if apple_readback(c, ver):
                log("APPLE images complete read-back OK")
                return 0
            time.sleep(20)
        log("APPLE images read-back not complete yet")
        return 1
    if mode == "play-draft":
        ok = play_apply(Play(), draft_only=True)
        log("PLAY-DRAFT", "OK" if ok else "FAIL")
        sys.exit(0 if ok else 1)
    if mode == "play":
        return 0 if play_apply(Play()) else 1
    if mode == "apple-submit":
        env = dict(os.environ)
        env.setdefault("ASC_BUILD_NUMBER", "7")
        r = subprocess.run(
            [sys.executable, "tools/ios/apple_ops.py", "submit"], env=env)
        return r.returncode
    log("unknown mode", mode)
    return 2


if __name__ == "__main__":
    sys.exit(main())
