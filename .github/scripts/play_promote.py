"""Promotes the internal release of one version code to production on Google Play.

Used by .github/workflows/android-release.yml for a tag android-vX.Y.Z (no rc): the bundle built for
android-vX.Y.Z-rc is already on the internal track, so it is not rebuilt. In one edit:

1. internal must hold exactly one release with VERSION_CODE, completed, named RELEASE_NAME;
2. production gets that release (name, version code, release notes), status completed;
3. the edit is committed, which sends the change for review.

If production already has that version code completed, nothing changes (a re-run is harmless). Any
failure deletes the edit, so nothing changes on Play. Credentials come from Application Default
Credentials (GOOGLE_APPLICATION_CREDENTIALS: Workload Identity or a service account key file).

Env: VERSION_CODE, RELEASE_NAME, PACKAGE_NAME (default com.coding4pizza.lunar),
     DRY_RUN=1 to check without committing, GITHUB_STEP_SUMMARY (optional).
"""

import os
import sys

SCOPE = "https://www.googleapis.com/auth/androidpublisher"


class Stop(Exception):
    """A check failed: nothing goes to production."""


def plan(internal: dict, production: dict, code: str, name: str):
    """Decides from the two tracks (androidpublisher Track resources) what to do.

    Returns ("done", release) when production already has [code] completed, or ("promote", release)
    with the production release to write. Raises Stop when internal does not hold the build."""
    held = [r for r in internal.get("releases", []) if code in [str(c) for c in r.get("versionCodes", [])]]
    if not held:
        names = ", ".join(f"'{r.get('name')}' {r.get('status')}" for r in internal.get("releases", [])) or "none"
        raise Stop(f"internal has no release with version code {code} (internal now: {names}). "
                   f"Tag android-v{name.split(' ')[0]}-rc first and let it finish.")
    if len(held) > 1:
        raise Stop(f"internal has {len(held)} releases with version code {code}; expected one")
    src = held[0]
    if src.get("status") != "completed":
        raise Stop(f"the internal release '{src.get('name')}' is {src.get('status')}, not completed")
    if src.get("name") != name:
        raise Stop(f"the internal release with version code {code} is named '{src.get('name')}', expected '{name}'")
    if [str(c) for c in src.get("versionCodes", [])] != [code]:
        raise Stop(f"the internal release '{name}' holds version codes {src.get('versionCodes')}, expected only {code}")

    for r in production.get("releases", []):
        if r.get("status") == "completed" and [str(c) for c in r.get("versionCodes", [])] == [code]:
            return "done", r

    release = {"name": name, "versionCodes": [code], "status": "completed"}
    notes = [{"language": n["language"], "text": n["text"]} for n in src.get("releaseNotes", [])]
    if notes:
        release["releaseNotes"] = notes
    return "promote", release


def summary(lines):
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    text = "\n".join(lines) + "\n"
    print(text, end="")
    if path:
        with open(path, "a", encoding="utf-8") as f:
            f.write(text)


def main() -> int:
    import google.auth
    from google.auth.transport.requests import AuthorizedSession

    code = str(int(os.environ["VERSION_CODE"]))
    name = os.environ["RELEASE_NAME"]
    pkg = os.environ.get("PACKAGE_NAME", "com.coding4pizza.lunar")
    dry = os.environ.get("DRY_RUN") == "1"
    api = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}"

    creds, _ = google.auth.default(scopes=[SCOPE])
    s = AuthorizedSession(creds)

    def call(method, path, body=None):
        r = s.request(method, api + path, json=body, timeout=60)
        if r.status_code >= 300:
            try:
                msg = r.json()["error"]["message"]
            except Exception:
                msg = r.text[:500]
            raise Stop(f"{method} {path.split('?')[0]}: HTTP {r.status_code}: {msg}")
        return r.json() if r.content else {}

    edit = None
    committed = False
    try:
        edit = call("POST", "/edits", {})["id"]
        internal = call("GET", f"/edits/{edit}/tracks/internal")
        production = call("GET", f"/edits/{edit}/tracks/production")
        for track, t in (("internal", internal), ("production", production)):
            for r in t.get("releases", []):
                print(f"{track} before: '{r.get('name')}' {r.get('status')} versionCodes {r.get('versionCodes')}")

        action, release = plan(internal, production, code, name)
        if action == "done":
            summary([f"Production already has '{release.get('name')}' ({code}) completed: nothing changed."])
            return 0
        langs = ",".join(n["language"] for n in release.get("releaseNotes", [])) or "none"
        if dry:
            summary([f"DRY_RUN: would promote '{name}' ({code}) from internal to production, notes [{langs}]."])
            return 0

        call("PUT", f"/edits/{edit}/tracks/production", {"track": "production", "releases": [release]})
        call("POST", f"/edits/{edit}:commit", {})
        committed = True
        summary([f"Promoted '{name}' ({code}) from internal to production, completed, release notes [{langs}].",
                 "Play sends it for review; it reaches users once approved."])
        return 0
    except Stop as e:
        print(f"::error::{e}")
        return 1
    finally:
        if edit and not committed:
            try:
                s.request("DELETE", f"{api}/edits/{edit}", timeout=60)
                print("Edit deleted: nothing changed on Play")
            except Exception:
                print("Could not delete the edit (it expires on its own)")


if __name__ == "__main__":
    sys.exit(main())
