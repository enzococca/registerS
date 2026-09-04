#!/bin/bash
# Prints the App Store Connect app id for the bundle id, or MISSING.
set -euo pipefail
cd "$(dirname "$0")"
BUNDLE_ID="${1:-com.enzo.registers}"
TOKEN="$(python3 asc_token.py)"
RESP="$(curl -s -H "Authorization: Bearer $TOKEN" "https://api.appstoreconnect.apple.com/v1/apps?filter%5BbundleId%5D=$BUNDLE_ID&fields%5Bapps%5D=name,bundleId,sku")"
python3 - "$RESP" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
if "errors" in d:
    print("ERROR", d["errors"][0].get("title"), d["errors"][0].get("detail")); sys.exit(2)
apps = d.get("data", [])
if not apps: print("MISSING"); sys.exit(1)
a = apps[0]; print(a["id"], a["attributes"]["name"], a["attributes"]["bundleId"])
PY
