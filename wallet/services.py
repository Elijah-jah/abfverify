import requests
from django.conf import settings
from django.core.exceptions import ValidationError

from .models import Wallet
from .paymonetra import PayMonetraClient, PayMonetraError


def ensure_virtual_account(user):
    """
    Create a PocketFi virtual account for this user if they don't have one.

    Returns the wallet. If the user hasn't provided their name and phone
    yet, returns the wallet WITHOUT an account so the view can prompt them.
    """
    wallet = Wallet.objects.get_or_create(user=user)[0]

    if wallet.virtual_account_number:
        return wallet  # already has one

    # Never create an account with fake identity data
    if not (user.first_name and user.last_name and user.phone):
        return wallet

    url = f"{settings.POCKETFI_BASE_URL}/api/v1/virtual-accounts/create"

    headers = {
        "Authorization": f"Bearer {settings.POCKETFI_SECRET_KEY}",
        "Content-Type": "application/json",
    }

    data = {
        "first_name": user.first_name,
        "last_name": user.last_name,
        "phone": user.phone,
        "email": user.email,
        "businessId": settings.POCKETFI_BUSINESS_ID,
        "bank": "kuda",
    }

    response = requests.post(url, json=data, headers=headers, timeout=30)
    result = response.json()

    if result.get("status") is True and result.get("banks"):
        bank = result["banks"][0]
        wallet.virtual_account_number = bank["accountNumber"]
        wallet.virtual_bank_name = bank["bankName"]
        wallet.virtual_account_name = bank["accountName"]
        wallet.save()

    return wallet


# ------------------------------------------------------------------
# PayMonetra (dedicated crypto deposit address)
# ------------------------------------------------------------------

REFERENCE_PREFIX = "abf-user-"


def paymonetra_reference_for(user):
    return f"{REFERENCE_PREFIX}{user.id}"


def ensure_crypto_address(user, phone=""):
    """Create (or fetch) the user's PayMonetra customer account and store the
    USDT (TRC20) deposit address on the wallet. Safe to call repeatedly.
    Raises ValidationError if user details are missing/invalid."""
    wallet, _ = Wallet.objects.get_or_create(user=user)
    if wallet.crypto_address:
        return wallet

    first = (user.first_name or "").strip()
    last = (user.last_name or "").strip()
    if not (first and last):
        raise ValidationError(
            "We need your first and last name before generating an address.")
    if not (first.isalpha() and last.isalpha()):
        raise ValidationError(
            "Names must contain letters only (no numbers or symbols).")
    if not user.email:
        raise ValidationError(
            "We need your email address before generating an address.")

    reference = wallet.paymonetra_reference or paymonetra_reference_for(user)
    client = PayMonetraClient()

    try:
        account = client.create_customer_account(
            reference=reference,
            name=f"{first} {last}",
            email=user.email,
            phone=phone or getattr(user, "phone", "") or "",
        )
    except PayMonetraError as e:
        # 409 = reference already exists under another business -> fetch it
        if e.status == 409:
            account = client.get_customer_account(reference)
        else:
            raise

    crypto_addresses = account.get("crypto_addresses") or []
    chosen = None
    for entry in crypto_addresses:
        if entry.get("network", "").upper() == "TRC20":
            chosen = entry
            break
    if not chosen and crypto_addresses:
        chosen = crypto_addresses[0]
    if not chosen:
        raise PayMonetraError(
            "PayMonetra did not return a crypto address. "
            "Is the feature enabled for your business?")

    wallet.paymonetra_reference = reference
    wallet.crypto_address = chosen["address"]
    wallet.crypto_network = chosen["network"]

    # Same customer account carries the bank leg — backfill if missing
    if not wallet.virtual_account_number and account.get("account_number"):
        wallet.virtual_account_number = account["account_number"]
        wallet.virtual_bank_name = account.get("bank_name", "")
        wallet.virtual_account_name = account.get("account_name", "")

    wallet.save()
    return wallet