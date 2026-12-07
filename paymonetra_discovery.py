"""
PayMonetra discovery script — ABFverify integration (step 1)

Run this with your TEST secret key. It calls the endpoints we need and
prints the exact JSON shapes, so we can build the real integration with
the correct field names (their docs site is JS-rendered, so we confirm
against the live API).

Usage (Windows PowerShell):
    $env:PAYMONETRA_SECRET_KEY="your_test_secret_key"
    python paymonetra_discovery.py

Usage (Linux/Mac):
    PAYMONETRA_SECRET_KEY=your_test_secret_key python paymonetra_discovery.py

DO NOT paste your secret key anywhere else. The outputs contain no secrets.
"""

import os
import json
import requests

BASE = "https://api.paymonetra.com/v1"
KEY = os.environ.get("PAYMONETRA_SECRET_KEY", "")

if not KEY:
    raise SystemExit("Set PAYMONETRA_SECRET_KEY first (see docstring above).")

REF = "abf-discovery-test-001"


def show(title, r):
    print("
" + "=" * 10 + " " + title + " " + "=" * 10)
    print("status:", r.status_code)
    try:
        print(json.dumps(r.json(), indent=2))
    except Exception:
        print(r.text[:1500])


def authed(method, path, **kwargs):
    """Try the common auth styles; report which one the API accepts."""
    url = BASE + path
    attempts = [
        ("Bearer header", {"Authorization": f"Bearer {KEY}", "Content-Type": "application/json"}),
        ("X-API-Key header", {"X-API-Key": KEY, "Content-Type": "application/json"}),
        ("api_key query", {"Content-Type": "application/json"}),
    ]
    for name, headers in attempts:
        params = {"api_key": KEY} if name == "api_key query" else {}
        r = requests.request(method, url, headers=headers, params=params, timeout=30, **kwargs)
        if r.status_code != 401:
            print(f"[auth style that worked: {name}]")
            return r
    return r  # return the last 401 so the user sees the auth error message


# 1. Balance (confirms the key works and shows the two balances)
show("GET /balance", authed("GET", "/balance"))

# 2. Webhook config (shows current webhook URL + signing secret)
show("GET /webhook", authed("GET", "/webhook"))

# 3. Create a test customer account (the dedicated-account flow)
payload = {
    "customer_reference": REF,
    "name": "Discovery Test",
}
show("POST /customer_accounts", authed("POST", "/customer_accounts", json=payload))

# 4. Read it back (see exactly what fields an account carries —
#    especially whether a crypto address is included yet)
show(f"GET /customer_accounts/{REF}", authed("GET", f"/customer_accounts/{REF}"))

# 5. If the account has a crypto address, simulate a USDT arrival.
#    Uncomment after seeing step 3/4 output:
# show("POST simulate_crypto", authed("POST", f"/customer_accounts/{REF}/simulate_crypto", json={}))

print("\nDone. Copy ALL output above and send it back.")