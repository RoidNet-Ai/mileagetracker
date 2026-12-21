#!/usr/bin/env python3
"""Apple ops for mileagetracker (com.roidnet.mileagetracker, app 6850192155).

Modes:
  inspect  read-only full live state (metadata, images, products, builds)
  fix      verify/fix metadata via ASC API, then independent read-back
  submit   preflight (VALID build attached, AFTER_APPROVAL, 175/175, complete
           images placed, products READY_TO_SUBMIT) then ONE combined
           review submission (version + both IAP versions), read-back.
           Refuses to submit when images are incomplete. Apple manual
           gates (App Privacy publish / China / medical) surface as
           verbatim 409 errors; nothing is claimed submitted then.
Auth: ASC_KEY_P8 / ASC_KEY_ID / ASC_ISSUER_ID env. Never certificates.
"""
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.roidnet.mileagetracker"
APP_ID = "6850192155"
VERSION = "1.0.0"
BUILD_NUMBER = os.environ.get("ASC_BUILD_NUMBER", "4")
LOCALES = ("en-US", "ar-SA", "tr", "de-DE")
PRIVACY = "https://roidnet.com/links/app-privacy.html"
TERMS = "https://roidnet.com/links/app-terms.html"
FOOTER = ("\n\nFor support and inquiries: info@roidnet.com"
          "\nTerms of Use (EULA): " + TERMS +
          "\nPrivacy Policy: " + PRIVACY)
NAMES = {"en-US": "Mileage Log & Trip Tracker",
         "ar-SA": "مسافة: سجل الرحلات",
         "tr": "Mesafe: Yol Defteri",
         "de-DE": "Kilometerbuch: Fahrten"}
SUBTITLES = {"en-US": "Trip log & mileage rates",
             "ar-SA": "سجل رحلات وأسعار مسافات",
             "tr": "Yol defteri ve oranlar",
             "de-DE": "Fahrtenbuch und Sätze"}
KEYWORDS = {
    "en-US": "logbook,odometer,business miles,tax deduction,irs,vehicle,"
             "csv,pdf,report,drive,expense,work,client",
    "ar-SA": "عداد,كيلومترات,ضرائب,مركبة,تقرير,قيادة,عمل,مصاريف,سيارة,"
             "أميال,خصم,مصلحة,تنقل,عميل,وقود,سائق,شركة",
    "tr": "kilometre,sayaç,vergi,araç,rapor,sürüş,iş,gider,araba,"
          "seyahat,kayıt,masraf,yakıt,müşteri,şoför",
    "de-DE": "tacho,steuer,fahrzeug,bericht,geschäft,ausgaben,auto,"
             "reise,protokoll,abrechnung,beruf,kunde,fahrer",
}
IAP_PRICES = {BUNDLE + ".pro_lifetime": 29.99,
              BUNDLE + ".pro_lifetime_offer": 19.99}
REVIEW_NOTES = """Mileage Log & Trip Tracker is a mileage and trip logbook for drivers who claim business mileage (employees, freelancers, and small business owners). It records trips, prices each trip with the official per-country mileage rate traced to its tax authority, and exports CSV and PDF reports.

Access: no account, no login, no demo credentials. Everything works offline and all data stays on the device. The free tier is unlimited manual trip logging, every country rate, one vehicle, and CSV/PDF reports. Start a trip from the home screen, stop it when parked, or add a trip by hand; edit and merge trips from the trips list.

Paid content: one non-consumable lifetime unlock removes all ads and allows more than one vehicle, forever. Products: com.roidnet.mileagetracker.pro_lifetime (USD 29.99) and com.roidnet.mileagetracker.pro_lifetime_offer (USD 19.99, the same unlock at a lower price, shown once when the first paywall is closed; closing that returns home). RevenueCat validates purchases and restore. No subscription.

Ads: Google AdMob banner above the bottom bar, interstitial at natural breaks, app-open on return from background, native ads in the trips list labelled Ad, and a rewarded entry visible in Settings. Ads are non-personalized only; the app never requests App Tracking Transparency and does not track users. The Pro unlock removes every ad format.

External services: RevenueCat (purchase validation) and Google Mobile Ads / UMP consent only. No other backend, no account system, no analytics account; trip data never leaves the device.

Regional differences: the same features in every territory. Country mileage rates are shown with their official source (for example IRS, HMRC, CRA, ATO, BMF, GIB) and the dates they apply; where a country publishes no per-kilometre business rate, the app says so instead of inventing a number. Interface languages: English, Arabic, Turkish, German.

Location and camera: manual logging needs no permission. Automatic drive detection is off by default and only runs if the user turns it on in Settings, on the device. The camera/photo permission only attaches an odometer photo the user chooses.

The app does not file tax returns and does not give tax advice; it keeps the record and shows each rate with its official source. It is not affiliated with any tax authority."""
AGE_ENUM_NONE = (
    "alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated",
    "horrorOrFearThemes", "matureOrSuggestiveThemes",
    "medicalOrTreatmentInformation", "profanityOrCrudeHumor",
    "sexualContentGraphicAndNudity", "sexualContentOrNudity",
    "violenceCartoonOrFantasy", "violenceRealistic",
    "violenceRealisticProlongedGraphicOrSadistic", "gunsOrOtherWeapons")
AGE_BOOL_FALSE = (
    "gambling", "unrestrictedWebAccess", "lootBox",
    "userGeneratedContent", "messagingAndChat", "ageAssurance",
    "parentalControls", "socialMedia", "socialMediaAgeRestricted",
    "datingAndRelationships", "sharedLocation", "healthOrWellnessTopics")
FAIL = []


def fail(msg):
    print("FAIL", msg, flush=True)
    FAIL.append(msg)


class Client:
    def __init__(self):
        self.key = os.environ["ASC_KEY_P8"]
        self.kid = os.environ.get("ASC_KEY_ID", "XNCL6YSP92")
        self.iss = os.environ.get(
            "ASC_ISSUER_ID", "b2ce6a35-e81a-49bf-8d70-71266b8ae739")
        self._tok, self._exp = None, 0

    def token(self):
        now = int(time.time())
        if self._tok and now < self._exp - 60:
            return self._tok
        self._exp = now + 780
        self._tok = jwt.encode(
            {"iss": self.iss, "iat": now, "exp": self._exp,
             "aud": "appstoreconnect-v1"}, self.key, algorithm="ES256",
            headers={"kid": self.kid, "typ": "JWT"})
        return self._tok

    def call(self, method, path, body=None, **params):
        headers = {"Authorization": "Bearer " + self.token()}
        if body is not None:
            headers["Content-Type"] = "application/json"
        r = requests.request(method, API + path, headers=headers,
                             params=params or None,
                             data=None if body is None else json.dumps(body),
                             timeout=120)
        if r.status_code >= 300:
            print(method, path, "->", r.status_code, r.text[:900],
                  flush=True)
        return r.status_code, (r.json() if r.content else {})

    def all(self, path, **params):
        out, url, first = [], path, True
        params.setdefault("limit", 200)
        while url:
            if first:
                st, body = self.call("GET", url, **params)
                first = False
            else:
                r = requests.get(
                    url, headers={"Authorization": "Bearer " + self.token()},
                    timeout=120)
                st, body = r.status_code, (r.json() if r.content else {})
            if st >= 300:
                break
            out += body.get("data", [])
            url = (body.get("links") or {}).get("next")
        return out


def state(c):
    apps = c.all("/v1/apps", **{"filter[bundleId]": BUNDLE})
    assert apps and apps[0]["id"] == APP_ID, apps
    app = apps[0]
    print("APP", app["id"], app["attributes"].get("name"),
          "bundle", app["attributes"].get("bundleId"),
          "sku", app["attributes"].get("sku"),
          "primaryLocale", app["attributes"].get("primaryLocale"),
          "contentRights",
          app["attributes"].get("contentRightsDeclaration"), flush=True)
    versions = c.all(f"/v1/apps/{APP_ID}/appStoreVersions",
                     **{"filter[platform]": "IOS"})
    ver = None
    for v in versions:
        a = v["attributes"]
        print("VERSION", a.get("versionString"), a.get("appStoreState"),
              a.get("appVersionState"), "releaseType",
              a.get("releaseType"), "copyright", repr(a.get("copyright")),
              "usesIdfa", a.get("usesIdfa"), "id", v["id"], flush=True)
        if a.get("appStoreState") in ("PREPARE_FOR_SUBMISSION",
                                      "WAITING_FOR_REVIEW", "IN_REVIEW",
                                      "DEVELOPER_REJECTED", "REJECTED",
                                      "METADATA_REJECTED"):
            ver = ver or v
    builds = c.all("/v1/builds", **{"filter[app]": APP_ID,
                                    "sort": "-uploadedDate"})
    for b in builds[:10]:
        a = b["attributes"]
        print("BUILD", b["id"], "version", a.get("version"),
              a.get("processingState"), "uploaded", a.get("uploadedDate"),
              "expired", a.get("expired"),
              "usesNonExemptEncryption",
              a.get("usesNonExemptEncryption"), flush=True)
    build = {}
    if ver:
        st, d = c.call("GET", f"/v1/appStoreVersions/{ver['id']}/build")
        build = d.get("data") or {}
        ba = build.get("attributes") or {}
        print("ATTACHED_BUILD", build.get("id"), ba.get("version"),
              ba.get("processingState"),
              "usesNonExemptEncryption",
              ba.get("usesNonExemptEncryption"), flush=True)
    infos = c.all(f"/v1/apps/{APP_ID}/appInfos")
    info = next((i for i in infos if i["attributes"].get("state") not in
                 ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")),
                infos[0] if infos else {})
    print("APPINFO", info.get("id"), info.get("attributes"), flush=True)
    cats = {}
    if info:
        for rel in ("primaryCategory", "secondaryCategory"):
            st, d = c.call("GET", f"/v1/appInfos/{info['id']}/{rel}")
            cats[rel] = (d.get("data") or {}).get("id")
            print("CATEGORY", rel, cats[rel], flush=True)
        st, d = c.call("GET", f"/v1/appInfos/{info['id']}",
                       **{"include": "ageRatingDeclaration"})
        decl = next((x for x in d.get("included", [])
                     if x["type"] == "ageRatingDeclarations"), {})
        print("AGE_RATING", decl.get("id"), decl.get("attributes"),
              flush=True)
    else:
        decl = {}
    vlocs, ilocs = {}, {}
    if ver:
        vlocs = {l["attributes"]["locale"]: l for l in c.all(
            f"/v1/appStoreVersions/{ver['id']}"
            "/appStoreVersionLocalizations")}
    if info:
        ilocs = {l["attributes"]["locale"]: l for l in c.all(
            f"/v1/appInfos/{info['id']}/appInfoLocalizations")}
    for locale in sorted(set(vlocs) | set(ilocs) | set(LOCALES)):
        va = (vlocs.get(locale) or {}).get("attributes", {})
        ia = (ilocs.get(locale) or {}).get("attributes", {})
        desc = va.get("description") or ""
        print("LOC", locale, "name", repr(ia.get("name")),
              "subtitle", repr(ia.get("subtitle")),
              "privacy", ia.get("privacyPolicyUrl"),
              "keywords_len", len(va.get("keywords") or ""),
              "keywords", repr(va.get("keywords")),
              "promo_len", len(va.get("promotionalText") or ""),
              "desc_len", len(desc),
              "terms_link", TERMS in desc, "privacy_link", PRIVACY in desc,
              "support", va.get("supportUrl"),
              "marketing", va.get("marketingUrl"), flush=True)
    shots, placements = {}, {}
    for locale in LOCALES:
        loc = vlocs.get(locale)
        if not loc:
            print("SHOTS", locale, "no version localization", flush=True)
            continue
        for s in c.all(f"/v1/appStoreVersionLocalizations/{loc['id']}"
                       "/appScreenshotSets"):
            lst = c.all(f"/v1/appScreenshotSets/{s['id']}/appScreenshots")
            dtype = s["attributes"].get("screenshotDisplayType")
            complete = sum(1 for sh in lst if (sh["attributes"].get(
                "assetDeliveryState") or {}).get("state") == "COMPLETE")
            shots[(locale, dtype)] = (len(lst), complete)
            print("SHOTS", locale, dtype, "count", len(lst),
                  "complete", complete, flush=True)
        got = c.all(f"/v1/appStoreVersionLocalizations/{loc['id']}"
                    "/placements")
        placements[locale] = [p["attributes"].get("placementType")
                              for p in got]
        print("PLACEMENTS", locale, placements[locale] or "none",
              flush=True)
    detail = {}
    if ver:
        st, d = c.call("GET", f"/v1/appStoreVersions/{ver['id']}"
                              "/appStoreReviewDetail")
        detail = d.get("data") or {}
        a = detail.get("attributes") or {}
        print("REVIEW_DETAIL", detail.get("id"),
              {k: a.get(k) for k in ("contactFirstName", "contactLastName",
                                     "contactEmail", "contactPhone",
                                     "demoAccountRequired")},
              "notes_len", len(a.get("notes") or ""), flush=True)
    st, d = c.call("GET", f"/v2/appAvailabilities/{APP_ID}")
    av = d.get("data") or {}
    total = avail = 0
    if av.get("id"):
        tas = c.all(f"/v2/appAvailabilities/{av['id']}"
                    "/territoryAvailabilities")
        total = len(tas)
        avail = sum(1 for t in tas if t["attributes"].get("available"))
    print("TERRITORIES total", total, "available", avail,
          "availableInNewTerritories",
          (av.get("attributes") or {}).get("availableInNewTerritories"),
          flush=True)
    iaps = {}
    for iap in c.all(f"/v1/apps/{APP_ID}/inAppPurchasesV2"):
        a = iap["attributes"]
        iaps[a["productId"]] = iap
        print("IAP", iap["id"], a.get("productId"), a.get("state"),
              a.get("inAppPurchaseType"), a.get("name"), flush=True)
        st, d = c.call("GET",
                       f"/v2/inAppPurchases/{iap['id']}/iapPriceSchedule")
        sched = d.get("data") or {}
        if sched.get("id"):
            prices = c.all(f"/v1/inAppPurchasePriceSchedules/"
                           f"{sched['id']}/manualPrices",
                           **{"include": "territory,inAppPurchasePricePoint"})
            usa = []
            points = {x["id"]: x for x in prices}
            for p in prices:
                rel = p.get("relationships") or {}
                terr = ((rel.get("territory") or {}).get("data") or {})
                if terr.get("id") == "USA":
                    usa.append(p)
            print(" IAP_PRICE_SCHEDULE", sched["id"], "manualPrices",
                  len(prices), "usa_rows", len(usa), flush=True)
            for p in usa[:3]:
                print("  USA_PRICE_ROW", json.dumps(p)[:600], flush=True)
            # price point customer price via included on schedule call
            st2, d2 = c.call(
                "GET", f"/v1/inAppPurchasePriceSchedules/{sched['id']}",
                **{"include": "manualPrices,baseTerritory"})
            for inc in d2.get("included", []):
                if inc["type"] == "inAppPurchasePrices":
                    print("  PRICE", json.dumps(inc)[:500], flush=True)
        vers = c.all(f"/v2/inAppPurchases/{iap['id']}/versions")
        for iv in vers:
            print(" IAPVERSION", iv["id"], iv["attributes"], flush=True)
    subs = c.all(f"/v1/apps/{APP_ID}/reviewSubmissions",
                 **{"filter[platform]": "IOS"})
    for rs in subs:
        print("REVIEW_SUBMISSION", rs["id"], rs["attributes"], flush=True)
        for it in c.all(f"/v1/reviewSubmissions/{rs['id']}/items",
                        **{"include": "appStoreVersion,"
                                      "inAppPurchaseVersion"}):
            print(" ITEM", it["id"], it["attributes"], flush=True)
    return {"app": app, "ver": ver, "info": info, "decl": decl,
            "cats": cats, "vlocs": vlocs, "ilocs": ilocs, "build": build,
            "builds": builds, "shots": shots, "placements": placements,
            "detail": detail, "total": total, "avail": avail,
            "iaps": iaps, "subs": subs}


def patch(c, path, kind, rid, attrs, label):
    st, d = c.call("PATCH", path, {"data": {"type": kind, "id": rid,
                                           "attributes": attrs}})
    print("PATCH", label, st, flush=True)
    if st >= 300:
        fail(f"patch {label} -> {st}")
    return st


def fix(c, st):
    ver, info = st["ver"], st["info"]
    if not ver:
        fail("no editable version")
        return
    va = ver["attributes"]
    attrs = {}
    if va.get("versionString") != VERSION:
        attrs["versionString"] = VERSION
    if va.get("copyright") != "2026 RoidNet":
        attrs["copyright"] = "2026 RoidNet"
    if va.get("releaseType") != "AFTER_APPROVAL":
        attrs["releaseType"] = "AFTER_APPROVAL"
    if attrs:
        patch(c, f"/v1/appStoreVersions/{ver['id']}", "appStoreVersions",
              ver["id"], attrs, "version fields " + ",".join(attrs))
    if st["app"]["attributes"].get("contentRightsDeclaration") != \
            "DOES_NOT_USE_THIRD_PARTY_CONTENT":
        patch(c, f"/v1/apps/{APP_ID}", "apps", APP_ID,
              {"contentRightsDeclaration":
               "DOES_NOT_USE_THIRD_PARTY_CONTENT"}, "content rights")
    if info and (st["cats"].get("primaryCategory") != "BUSINESS" or
                 st["cats"].get("secondaryCategory") != "FINANCE"):
        stc, d = c.call("PATCH", f"/v1/appInfos/{info['id']}", {"data": {
            "type": "appInfos", "id": info["id"], "relationships": {
                "primaryCategory": {"data": {"type": "appCategories",
                                             "id": "BUSINESS"}},
                "secondaryCategory": {"data": {"type": "appCategories",
                                               "id": "FINANCE"}}}}})
        print("PATCH categories BUSINESS/FINANCE", stc, flush=True)
        if stc >= 300:
            fail("categories patch")
    decl = st["decl"]
    if decl.get("id"):
        cur = decl.get("attributes") or {}
        want = {k: "NONE" for k in AGE_ENUM_NONE}
        want.update({k: False for k in AGE_BOOL_FALSE})
        want["advertising"] = True
        diff = {k: v for k, v in want.items()
                if k in cur and cur.get(k) not in (None, v)}
        missing = {k: v for k, v in want.items()
                   if k in cur and cur.get(k) is None}
        send = dict(missing)
        send.update(diff)
        # keep any other live non-null answers Apple already holds
        for k, v in cur.items():
            if k not in send and v is not None and k not in (
                    "ageRatingOverride", "ageRatingOverrideV2",
                    "koreaAgeRatingOverride", "gracRatingClassificationNumber",
                    "developerAgeRatingInfoUrl", "kidsAgeBand"):
                send[k] = v
        if diff or missing:
            patch(c, f"/v1/ageRatingDeclarations/{decl['id']}",
                  "ageRatingDeclarations", decl["id"], send,
                  "age rating advertising=true diff=" + ",".join(
                      sorted(diff) + sorted(missing)))
        else:
            print("AGE_RATING already correct, advertising=true",
                  flush=True)
    for locale in LOCALES:
        loc = st["vlocs"].get(locale)
        if loc:
            a = loc["attributes"]
            desc = a.get("description") or ""
            attrs = {}
            if a.get("keywords") != KEYWORDS[locale]:
                attrs["keywords"] = KEYWORDS[locale]
            if not (a.get("promotionalText") or "").strip():
                attrs["promotionalText"] = SUBTITLES[locale]
            if TERMS not in desc or PRIVACY not in desc:
                base = desc.split("\n\nFor support and inquiries:")[0]
                attrs["description"] = (base.rstrip() + FOOTER)[:4000]
            if a.get("supportUrl") != "https://roidnet.com":
                attrs["supportUrl"] = "https://roidnet.com"
            if a.get("marketingUrl") != "https://roidnet.com":
                attrs["marketingUrl"] = "https://roidnet.com"
            if attrs:
                patch(c, f"/v1/appStoreVersionLocalizations/{loc['id']}",
                      "appStoreVersionLocalizations", loc["id"], attrs,
                      f"version loc {locale} " + ",".join(attrs))
        else:
            fail(f"{locale}: no version localization to fix")
        iloc = st["ilocs"].get(locale)
        if iloc:
            a = iloc["attributes"]
            attrs = {}
            if a.get("name") != NAMES[locale]:
                attrs["name"] = NAMES[locale]
            if a.get("subtitle") != SUBTITLES[locale]:
                attrs["subtitle"] = SUBTITLES[locale]
            if a.get("privacyPolicyUrl") != PRIVACY:
                attrs["privacyPolicyUrl"] = PRIVACY
            if attrs:
                patch(c, f"/v1/appInfoLocalizations/{iloc['id']}",
                      "appInfoLocalizations", iloc["id"], attrs,
                      f"info loc {locale} " + ",".join(attrs))
        else:
            fail(f"{locale}: no app info localization to fix")
    detail = st["detail"]
    contact = {"contactPhone": "+905510185488",
               "contactEmail": "info@roidnet.com",
               "demoAccountRequired": False, "notes": REVIEW_NOTES}
    if detail.get("id"):
        a = detail["attributes"]
        attrs = {k: v for k, v in contact.items() if a.get(k) != v}
        if not a.get("contactFirstName"):
            attrs["contactFirstName"] = "Muhammad"
        if not a.get("contactLastName"):
            attrs["contactLastName"] = "RoidNet"
        if attrs:
            patch(c, f"/v1/appStoreReviewDetails/{detail['id']}",
                  "appStoreReviewDetails", detail["id"], attrs,
                  "review detail " + ",".join(attrs))
    else:
        stc, d = c.call("POST", "/v1/appStoreReviewDetails", {"data": {
            "type": "appStoreReviewDetails",
            "attributes": {"contactFirstName": "Muhammad",
                           "contactLastName": "RoidNet", **contact},
            "relationships": {"appStoreVersion": {"data": {
                "type": "appStoreVersions", "id": ver["id"]}}}}})
        print("POST review detail", stc, flush=True)
        if stc >= 300:
            fail("create review detail")
    build = st["build"]
    if build.get("id") and (build["attributes"].get(
            "usesNonExemptEncryption") is not False):
        patch(c, f"/v1/builds/{build['id']}", "builds", build["id"],
              {"usesNonExemptEncryption": False},
              "export compliance usesNonExemptEncryption=false")


def images_complete(st):
    ok = True
    for locale in LOCALES:
        n, complete = st["shots"].get((locale, "APP_IPHONE_67"), (0, 0))
        if n < 10 or complete < 10:
            print(f"IMAGE_GAP {locale} APP_IPHONE_67 {complete}/{n} "
                  "want 10/10 COMPLETE", flush=True)
            ok = False
        ipad = [(dt, v) for (loc, dt), v in st["shots"].items()
                if loc == locale and "IPAD" in dt]
        if not ipad or max(v[1] for _, v in ipad) < 10:
            print(f"IMAGE_GAP {locale} iPad sets {ipad} want a set "
                  "10 COMPLETE (app supports iPad)", flush=True)
            ok = False
        types = st["placements"].get(locale, [])
        for want in ("PRODUCT_PAGE_HEADER_ASSET",
                     "APP_STORE_SEARCH_RESULTS_ASSET"):
            if want not in types:
                print(f"IMAGE_GAP {locale} placement {want} missing "
                      f"(have {types})", flush=True)
                ok = False
    print("IMAGES_COMPLETE", ok, flush=True)
    return ok


def submit(c, st):
    ver = st["ver"]
    if not ver:
        fail("no version")
        return 2
    va = ver["attributes"]
    if va.get("appStoreState") == "WAITING_FOR_REVIEW":
        print("ALREADY WAITING_FOR_REVIEW", flush=True)
        return 0
    ba = st["build"].get("attributes") or {}
    if ba.get("version") != BUILD_NUMBER or \
            ba.get("processingState") != "VALID":
        fail(f"attached build {ba.get('version')} "
             f"{ba.get('processingState')}, want {BUILD_NUMBER} VALID")
    if va.get("versionString") != VERSION:
        fail(f"versionString {va.get('versionString')} want {VERSION}")
    if va.get("releaseType") != "AFTER_APPROVAL":
        fail(f"releaseType {va.get('releaseType')} want AFTER_APPROVAL")
    if st["avail"] != st["total"] or st["total"] < 175:
        fail(f"territories {st['avail']}/{st['total']} want 175/175")
    notes = (st["detail"].get("attributes") or {}).get("notes") or ""
    if len(notes) < 500:
        fail("review notes missing/short")
    if not images_complete(st):
        fail("images incomplete; NOT submitting")
    items = [("appStoreVersion", "appStoreVersions", ver["id"],
              "version " + VERSION)]
    for pid in sorted(IAP_PRICES):
        iap = st["iaps"].get(pid)
        if not iap:
            fail(f"IAP {pid} missing")
            continue
        if iap["attributes"].get("state") not in (
                "READY_TO_SUBMIT", "WAITING_FOR_REVIEW"):
            fail(f"IAP {pid} state {iap['attributes'].get('state')}")
        found = False
        for iv in c.all(f"/v2/inAppPurchases/{iap['id']}/versions"):
            if iv["attributes"].get("state") in (
                    "READY_TO_SUBMIT", "PREPARE_FOR_SUBMISSION"):
                items.append(("inAppPurchaseVersion",
                              "inAppPurchaseVersions", iv["id"], pid))
                found = True
        if not found:
            fail(f"IAP {pid} has no submittable version")
    if FAIL:
        print("SUBMIT_BLOCKED", FAIL, flush=True)
        return 2
    for rs in st["subs"]:
        if rs["attributes"].get("state") == "READY_FOR_REVIEW":
            stc, _ = c.call("DELETE", f"/v1/reviewSubmissions/{rs['id']}")
            print("DELETE draft submission", rs["id"], stc, flush=True)
    stc, d = c.call("POST", "/v1/reviewSubmissions", {"data": {
        "type": "reviewSubmissions",
        "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps",
                                           "id": APP_ID}}}}})
    print("POST reviewSubmission", stc, flush=True)
    if stc >= 300:
        return 3
    sub_id = d["data"]["id"]
    print("SUBMISSION_ID", sub_id, flush=True)
    for rel, kind, rid, label in items:
        stc, d = c.call("POST", "/v1/reviewSubmissionItems", {"data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": {"data": {
                    "type": "reviewSubmissions", "id": sub_id}},
                rel: {"data": {"type": kind, "id": rid}}}}})
        print("ADD ITEM", label, stc, flush=True)
        if stc >= 300:
            return 3
    stc, d = c.call("PATCH", f"/v1/reviewSubmissions/{sub_id}", {"data": {
        "type": "reviewSubmissions", "id": sub_id,
        "attributes": {"submitted": True}}})
    print("SUBMIT PATCH submitted=true", stc, flush=True)
    if stc >= 300:
        print("APPLE_SUBMIT_ERRORS", json.dumps(d)[:3000], flush=True)
        return 3
    stc, d = c.call("GET", f"/v1/reviewSubmissions/{sub_id}")
    print("READBACK submission", d.get("data", {}).get("attributes"),
          flush=True)
    for it in c.all(f"/v1/reviewSubmissions/{sub_id}/items",
                    **{"include": "appStoreVersion,inAppPurchaseVersion"}):
        print("READBACK ITEM", it["id"], it["attributes"], flush=True)
    stc, d = c.call("GET", f"/v1/appStoreVersions/{ver['id']}")
    print("READBACK version", d.get("data", {}).get("attributes"),
          flush=True)
    return 0


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "inspect"
    assert mode in ("inspect", "fix", "submit"), mode
    for k, v in KEYWORDS.items():
        assert len(v) <= 100, (k, len(v))
        print("KEYWORDS", k, len(v), "/100", flush=True)
    c = Client()
    st = state(c)
    if mode == "inspect":
        images_complete(st)
        print("INSPECT_DONE failures=", FAIL, flush=True)
        return 0
    if mode == "fix":
        fix(c, st)
        print("===== READ-BACK =====", flush=True)
        st2 = state(c)
        images_complete(st2)
        print("FIX_DONE failures=", FAIL, flush=True)
        return 1 if FAIL else 0
    rc = submit(c, st)
    print("===== READ-BACK =====", flush=True)
    state(c)
    print("SUBMIT_RC", rc, "failures=", FAIL, flush=True)
    return rc


if __name__ == "__main__":
    sys.exit(main())
