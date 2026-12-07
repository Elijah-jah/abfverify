import time
import requests
from django.conf import settings

BASE_URL = "https://api.paymonetra.com/v1"


class PayMonetraError(Exception):
    def __init__(self, message="PayMonetra request failed", status=None):
        super().__init__(message)
        self.status = status


class PayMonetraClient:
    """Thin client for the PayMonetra Merchant API (dedicated accounts)."""

    def __init__(self):
        key = getattr(settings, "PAYMONETRA_SECRET_KEY", "")
        if not key:
            raise PayMonetraError("PAYMONETRA_SECRET_KEY is not set")
        self.headers = {
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
        }

    def _request(self, method, path, json=None, retries=2, **kwargs):
        url = BASE_URL + path
        for attempt in range(retries + 1):
            try:
                r = requests.request(
                    method, url, headers=self.headers,
                    json=json, timeout=30, **kwargs,
                )
            except requests.RequestException as e:
                raise PayMonetraError(f"Network error: {e}")

            # 502 provider_error and 409 conflict are retryable per docs
            if r.status_code in (502, 409) and attempt < retries:
                time.sleep(1.5 * (attempt + 1))
                continue

            try:
                data = r.json()
            except ValueError:
                data = {}
            if r.status_code >= 400:
                raise PayMonetraError(
                    data.get("message") or f"HTTP {r.status_code}",
                    status=r.status_code,
                )
            return data

        raise PayMonetraError("Retry limit reached")

    def create_customer_account(self, reference, name, email,
                                phone="", crypto_networks=("usdt_trc20",),
                                with_bank=True):
        """Idempotent: same reference returns the existing account (200)."""
        payload = {
            "customer_reference": reference,
            "customer_name": name,
            "customer_email": email,
        }
        if phone:
            payload["customer_phone"] = phone
        if crypto_networks:
            payload["crypto"] = list(crypto_networks)
            if not with_bank:
                payload["bank"] = False
        return self._request("POST", "/customer_accounts", json=payload)

    def get_customer_account(self, reference):
        return self._request("GET", f"/customer_accounts/{reference}")