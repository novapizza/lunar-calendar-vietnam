"""Gets the App Store provisioning profiles of the iOS app for one distribution certificate.

Used by .github/workflows/ios-release.yml before scripts/release.sh signs manually. For each bundle id it
reuses the active App Store profile named "CI <bundle id> <serial tail>" or, when there is none (first
run, a new certificate, or a profile Apple invalidated after a capability change), creates it with the
App Store Connect API. Each profile is installed where Xcode looks for profiles, its name is written to
GITHUB_ENV, and it must carry the App Group: a profile without it would sign an app whose widget cannot
read the app's data.

The bundle ids and the App Group must already be registered (developer.apple.com → Identifiers, App
Groups capability set to group.com.coding4pizza.lunar); the API key needs access to certificates and
profiles (role Admin or App Manager).

Env: ASC_KEY_PATH (.p8), ASC_KEY_ID, ASC_ISSUER_ID, CERT_SERIAL (hex, from openssl x509 -serial),
     GITHUB_ENV (optional), PROFILES_DRY_RUN=1 to look without creating.
"""

import base64
import os
import plistlib
import sys
import time
from pathlib import Path

API = "https://api.appstoreconnect.apple.com/v1"
APP_GROUP = "group.com.coding4pizza.lunar"
# bundle id -> the env variable scripts/release.sh reads the profile name from
BUNDLES = {"com.coding4pizza.lunar": "PROFILE_APP", "com.coding4pizza.lunar.widget": "PROFILE_WIDGET"}
PROFILE_DIRS = [Path.home() / "Library/MobileDevice/Provisioning Profiles",
                Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles"]


class Stop(Exception):
    """Something the account holder has to fix: nothing is signed."""


def profile_name(bundle: str, serial: str) -> str:
    return f"CI {bundle} {serial[-8:].upper()}"


def same_serial(a: str, b: str) -> bool:
    return int(a, 16) == int(b, 16)


def profile_plist(content_b64: str) -> dict:
    """The plist inside a .mobileprovision (CMS-signed): the XML between <?xml and </plist>."""
    raw = base64.b64decode(content_b64)
    start, end = raw.find(b"<?xml"), raw.find(b"</plist>")
    if start < 0 or end < 0:
        raise Stop("a profile from App Store Connect holds no plist")
    return plistlib.loads(raw[start:end + len(b"</plist>")])


def check_profile(bundle: str, info: dict, team: str | None) -> None:
    ent = info.get("Entitlements", {})
    groups = ent.get("com.apple.security.application-groups", [])
    if APP_GROUP not in groups:
        raise Stop(f"the profile of {bundle} has no App Group {APP_GROUP} (it has {groups or 'none'}). "
                   f"In developer.apple.com → Identifiers → {bundle} → App Groups → Configure, select "
                   f"{APP_GROUP}, save, then run again: Apple invalidates the old profile and this run makes a new one.")
    app_id = ent.get("application-identifier", "")
    if not app_id.endswith("." + bundle):
        raise Stop(f"the profile made for {bundle} is for {app_id}")
    if team and team not in info.get("TeamIdentifier", []):
        raise Stop(f"the profile of {bundle} belongs to team {info.get('TeamIdentifier')}, not {team}")


def main() -> int:
    import jwt
    import requests

    key = Path(os.environ["ASC_KEY_PATH"]).read_text()
    key_id, issuer = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"]
    serial = os.environ["CERT_SERIAL"].strip().removeprefix("serial=")
    team = os.environ.get("TEAM_ID")
    dry = os.environ.get("PROFILES_DRY_RUN") == "1"

    now = int(time.time())
    token = jwt.encode({"iss": issuer, "iat": now, "exp": now + 15 * 60, "aud": "appstoreconnect-v1"},
                       key, algorithm="ES256", headers={"kid": key_id, "typ": "JWT"})
    s = requests.Session()
    s.headers["Authorization"] = f"Bearer {token}"

    def call(method, path, **kw):
        r = s.request(method, API + path, timeout=60, **kw)
        if r.status_code >= 300:
            try:
                msg = "; ".join(e.get("detail") or e.get("title", "") for e in r.json()["errors"])
            except Exception:
                msg = r.text[:500]
            raise Stop(f"{method} {path.split('?')[0]}: HTTP {r.status_code}: {msg}")
        return r.json() if r.content else {}

    try:
        certs = call("GET", "/certificates", params={"filter[certificateType]": "DISTRIBUTION,IOS_DISTRIBUTION",
                                                      "limit": 200})["data"]
        cert = next((c for c in certs if same_serial(c["attributes"]["serialNumber"], serial)), None)
        if not cert:
            raise Stop(f"no Apple Distribution certificate with serial {serial} in the team: the .p12 in "
                       f"IOS_DIST_P12_BASE64 is not the team's, or its certificate was revoked")
        print(f"certificate: {cert['attributes'].get('name')} {cert['attributes'].get('certificateType')}, "
              f"expires {cert['attributes'].get('expirationDate')}")

        lines = []
        for bundle, var in BUNDLES.items():
            found = call("GET", "/bundleIds", params={"filter[identifier]": bundle, "limit": 200})["data"]
            bid = next((b for b in found if b["attributes"]["identifier"] == bundle), None)
            if not bid:
                raise Stop(f"bundle id {bundle} is not registered: add it in developer.apple.com → Identifiers")

            name = profile_name(bundle, serial)
            old = call("GET", "/profiles", params={"filter[name]": name, "filter[profileType]": "IOS_APP_STORE"})["data"]
            active = [p for p in old if p["attributes"]["profileState"] == "ACTIVE"]
            if active:
                prof, how = active[0], "reused"
            elif dry:
                print(f"PROFILES_DRY_RUN: would create '{name}' for {bundle}")
                continue
            else:
                for p in old:  # invalid or expired profiles of the same name
                    call("DELETE", f"/profiles/{p['id']}")
                    print(f"deleted {p['attributes']['profileState'].lower()} profile '{name}'")
                prof = call("POST", "/profiles", json={"data": {
                    "type": "profiles",
                    "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
                    "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid["id"]}},
                                      "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]}}}})["data"]
                how = "created"

            content = prof["attributes"]["profileContent"]
            info = profile_plist(content)
            check_profile(bundle, info, team)
            uuid = prof["attributes"]["uuid"]
            for d in PROFILE_DIRS:
                d.mkdir(parents=True, exist_ok=True)
                (d / f"{uuid}.mobileprovision").write_bytes(base64.b64decode(content))
            print(f"{bundle}: {how} '{name}' {uuid}, expires {prof['attributes'].get('expirationDate')}")
            lines.append(f"{var}={name}")

        env = os.environ.get("GITHUB_ENV")
        if env and lines:
            with open(env, "a", encoding="utf-8") as f:
                f.write("\n".join(lines) + "\n")
        return 0
    except Stop as e:
        print(f"::error::{e}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
