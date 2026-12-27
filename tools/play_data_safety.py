#!/usr/bin/env python3
"""POST Play Data Safety for com.roidnet.mileagetracker only (write-only API).

CSV source: roidnet-dashboard apps/data-safety/mileagetracker.csv (main).
Validates blank_ephemeral=0 and the location declaration before posting.
Evidence is the POST status (204); there is no GET/readback endpoint.
"""
import csv, io, json, os, sys
import requests
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession

PKG = "com.roidnet.mileagetracker"
CSV_URL = "https://raw.githubusercontent.com/RoidNet-Ai/roidnet-dashboard/main/apps/data-safety/mileagetracker.csv"

def main():
    r = requests.get(CSV_URL, params={"v": os.environ.get("GITHUB_RUN_ID", "0")}, timeout=60)
    print("csv_status", r.status_code)
    r.raise_for_status()
    rows = list(csv.reader(io.StringIO(r.text)))
    selected = {x[1] for x in rows[1:] if len(x) >= 3 and x[0].startswith("PSL_DATA_TYPES_") and x[2].strip().lower() == "true"}
    blank = [t for t in selected if not [x for x in rows[1:] if x[0] == f"PSL_DATA_USAGE_RESPONSES:{t}:PSL_DATA_USAGE_EPHEMERAL" and x[2].strip()]]
    print(f"rows={len(rows)-1} selected={sorted(selected)} blank_ephemeral={len(blank)} {blank}")
    assert not blank, "blank ephemeral answers"
    for typ in ("PSL_PRECISE_LOCATION", "PSL_APPROX_LOCATION"):
        assert typ in selected, f"{typ} not selected"
        def val(q, resp=""):
            m = [x[2] for x in rows[1:] if x[0] == q and x[1] == resp]
            return m[0] if m else None
        assert val(f"PSL_DATA_USAGE_RESPONSES:{typ}:PSL_DATA_USAGE_COLLECTION_AND_SHARING", "PSL_DATA_USAGE_ONLY_COLLECTED") == "true"
        assert val(f"PSL_DATA_USAGE_RESPONSES:{typ}:PSL_DATA_USAGE_COLLECTION_AND_SHARING", "PSL_DATA_USAGE_ONLY_SHARED") in ("", None)
        assert val(f"PSL_DATA_USAGE_RESPONSES:{typ}:PSL_DATA_USAGE_EPHEMERAL") == "false"
        assert val(f"PSL_DATA_USAGE_RESPONSES:{typ}:DATA_USAGE_USER_CONTROL", "PSL_DATA_USAGE_USER_CONTROL_OPTIONAL") == "true"
        assert val(f"PSL_DATA_USAGE_RESPONSES:{typ}:DATA_USAGE_COLLECTION_PURPOSE", "PSL_APP_FUNCTIONALITY") == "true"
    print("location_declaration_ok precise+approximate collected optional app_functionality not_shared ephemeral=false")
    info = json.loads(os.environ["PLAY_SA_JSON"])
    creds = service_account.Credentials.from_service_account_info(
        info, scopes=["https://www.googleapis.com/auth/androidpublisher"])
    s = AuthorizedSession(creds)
    resp = s.post(f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}/dataSafety",
                  json={"safetyLabels": r.text}, timeout=60)
    print("dataSafety_post_status", resp.status_code)
    if resp.status_code >= 400:
        print(resp.text[:500]); sys.exit(1)
    print("posted-accepted write-only API: no GET/readback exists; POST 204 acceptance is the evidence")

if __name__ == "__main__":
    main()
