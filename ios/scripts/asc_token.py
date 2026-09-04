#!/usr/bin/env python3
"""Prints an App Store Connect API JWT (ES256). Never prints the key."""
import base64, json, subprocess, sys, time, os, tempfile
KEY_ID = os.environ.get("ASC_KEY_ID", "D8MBA6J23R")
KEY_PATH = os.path.expanduser(f"~/.appstoreconnect/private_keys/AuthKey_{KEY_ID}.p8")
ISSUER = open(os.path.expanduser("~/.appstoreconnect/issuer_id")).read().strip()
def b64(b): return base64.urlsafe_b64encode(b).rstrip(b"=").decode()
now = int(time.time())
header = b64(json.dumps({"alg": "ES256", "kid": KEY_ID, "typ": "JWT"}).encode())
payload = b64(json.dumps({"iss": ISSUER, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"}).encode())
signing_input = f"{header}.{payload}".encode()
try:
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature
    key = serialization.load_pem_private_key(open(KEY_PATH, "rb").read(), password=None)
    der = key.sign(signing_input, ec.ECDSA(hashes.SHA256()))
    r, s = decode_dss_signature(der)
    sig = r.to_bytes(32, "big") + s.to_bytes(32, "big")
except ImportError:
    with tempfile.NamedTemporaryFile(delete=False) as f:
        f.write(signing_input); tmp = f.name
    der = subprocess.check_output(["openssl", "dgst", "-sha256", "-sign", KEY_PATH, tmp]); os.unlink(tmp)
    # DER SEQUENCE { INTEGER r, INTEGER s } -> raw r||s
    i = 2; assert der[0] == 0x30
    assert der[i] == 0x02; lr = der[i+1]; r = der[i+2:i+2+lr]; i += 2 + lr
    assert der[i] == 0x02; ls = der[i+1]; s = der[i+2:i+2+ls]
    r = r.lstrip(b"\x00").rjust(32, b"\x00"); s = s.lstrip(b"\x00").rjust(32, b"\x00")
    sig = r + s
print(f"{header}.{payload}.{b64(sig)}")
