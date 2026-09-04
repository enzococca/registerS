#!/usr/bin/env python3
"""Creates/refreshes development and App Store provisioning profiles for RegisterS via the
App Store Connect API (manual signing, no Xcode account needed) and installs them locally.
Usage: provision.py [dev|store|mac|all]   (default: all)"""
import base64, json, os, re, subprocess, sys, urllib.request, plistlib
API = "https://api.appstoreconnect.apple.com/v1"
TEAM = "668967U5LQ"
BUNDLES = ["com.enzo.registers", "com.enzo.registers.broadcast"]
HERE = os.path.dirname(os.path.abspath(__file__))
TOKEN = subprocess.check_output([sys.executable, os.path.join(HERE, "asc_token.py")]).decode().strip()

def api(method, path, body=None):
    cmd = ["curl", "-sSg", "--max-time", "180", "-X", method, "-H", f"Authorization: Bearer {TOKEN}",
           "-H", "Content-Type: application/json", "-w", "\n%{http_code}", API + path]
    if body is not None: cmd += ["-d", json.dumps(body)]
    last = None
    for attempt in range(3):
        try:
            out = subprocess.check_output(cmd, stderr=subprocess.DEVNULL).decode()
            text, code = out.rsplit("\n", 1)
            if code.startswith("2"):
                return json.loads(text) if text.strip() else {}
            if code.startswith("5") or code == "429":
                last = f"{code}: {text[:300]}"; continue
            raise SystemExit(f"API {method} {path} -> {code}: {text[:400]}")
        except subprocess.CalledProcessError as e:
            last = f"curl exit {e.returncode}"
    raise SystemExit(f"API {method} {path} failed after retries: {last}")

def local_serials(name):
    pem = subprocess.check_output(["security", "find-certificate", "-a", "-c", name, "-p"]).decode()
    out = set()
    for block in re.findall(r"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----", pem, re.S):
        s = subprocess.check_output(["openssl", "x509", "-noout", "-serial"], input=block.encode()).decode()
        out.add(s.split("=")[1].strip().upper())
    return out

def cert_ids(cert_type, local):
    certs = api("GET", f"/certificates?limit=50&filter[certificateType]={cert_type}")["data"]
    ids = [c["id"] for c in certs if c["attributes"]["serialNumber"].upper() in local]
    if not ids: raise SystemExit(f"No {cert_type} certificate in the API matches a local identity")
    return ids

def bundle_id(identifier):
    d = api("GET", f"/bundleIds?filter[identifier]={identifier}")["data"]
    d = [x for x in d if x["attributes"]["identifier"] == identifier]
    if not d: raise SystemExit(f"bundle id {identifier} not registered")
    return d[0]["id"]

def all_profiles():
    out, path = [], "/profiles?limit=200&fields[profiles]=name"
    while path:
        d = api("GET", path)
        out += d["data"]
        nxt = d.get("links", {}).get("next")
        path = nxt.replace(API, "") if nxt else None
    return out

def ensure_profile(name, ptype, bid, certs, devices):
    for p in all_profiles():
        if p["attributes"]["name"] == name:
            api("DELETE", f"/profiles/{p['id']}")
    rel = {"bundleId": {"data": {"type": "bundleIds", "id": bid}},
           "certificates": {"data": [{"type": "certificates", "id": c} for c in certs]}}
    if devices is not None:
        rel["devices"] = {"data": [{"type": "devices", "id": d} for d in devices]}
    p = api("POST", "/profiles", {"data": {"type": "profiles", "attributes": {"name": name, "profileType": ptype}, "relationships": rel}})["data"]
    content = base64.b64decode(p["attributes"]["profileContent"])
    uuid = p["attributes"]["uuid"]
    dest = os.path.expanduser(f"~/Library/MobileDevice/Provisioning Profiles/{uuid}.mobileprovision")
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    open(dest, "wb").write(content)
    # report entitlements so we can see whether the App Group is included
    plist = plistlib.loads(subprocess.check_output(["security", "cms", "-D", "-i", dest]))
    groups = plist.get("Entitlements", {}).get("com.apple.security.application-groups", [])
    print(f"{name}: uuid={uuid} app-groups={groups or 'NONE'}")
    return uuid

import urllib.parse
what = sys.argv[1] if len(sys.argv) > 1 else "all"
dev_certs = cert_ids("DEVELOPMENT", local_serials("Apple Development")) if what in ("dev", "all") else []
dist_certs = cert_ids("DISTRIBUTION", local_serials("Apple Distribution")) if what in ("store", "all") else []
devices = [d["id"] for d in api("GET", "/devices?limit=100&filter[platform]=IOS&filter[status]=ENABLED")["data"]]
mac_devices = [d["id"] for d in api("GET", "/devices?limit=100&filter[platform]=MAC_OS&filter[status]=ENABLED")["data"]]
if what in ("mac", "all"):
    mac_bid = bundle_id("com.enzo.registers")
    mac_dev = cert_ids("DEVELOPMENT", local_serials("Apple Development"))
    mac_dist = cert_ids("DISTRIBUTION", local_serials("Apple Distribution"))
    ensure_profile("RegisterS Mac Dev", "MAC_APP_DEVELOPMENT", mac_bid, mac_dev, mac_devices)
    ensure_profile("RegisterS Mac Store", "MAC_APP_STORE", mac_bid, mac_dist, None)
if what == "mac":
    sys.exit(0)
for b in BUNDLES:
    bid = bundle_id(b)
    short = "app" if b == "com.enzo.registers" else "broadcast"
    if what in ("dev", "all"):
        ensure_profile(f"RegisterS Dev {short}", "IOS_APP_DEVELOPMENT", bid, dev_certs, devices)
    if what in ("store", "all"):
        ensure_profile(f"RegisterS Store {short}", "IOS_APP_STORE", bid, dist_certs, None)
