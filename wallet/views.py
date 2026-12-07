
import uuid
import requests
from decimal import Decimal
from django.utils import timezone
from datetime import timedelta
from django.shortcuts import render, redirect
from django.contrib.auth.decorators import login_required
from django.http import JsonResponse
from django.conf import settings
from django.db import models
from .models import Wallet, Transaction
from orders.models import Order
from .services import ensure_virtual_account
from django.views.decorators.csrf import csrf_exempt
from django.http import HttpResponse


def update_pending_transactions(user):

    expired_time = timezone.now() - timedelta(minutes=1)

    pending_transactions = Transaction.objects.filter(
        user=user,
        status="pending",
        created_at__lte=expired_time
    )

    for transaction in pending_transactions:
        transaction.status = "failed"
        transaction.save()


@login_required
def fund_wallet(request):

    # Mark expired pending transactions as failed
    update_pending_transactions(request.user)

    if request.method == "POST":

        amount = request.POST.get("amount")

        if not amount:
            return JsonResponse({
                "error": "Amount is required"
            })

        # PocketFi takes NAIRA directly - no kobo conversion needed
        reference = uuid.uuid4().hex[:20]

        url = f"{settings.POCKETFI_BASE_URL}/api/v1/checkout/request"

        headers = {
            "Authorization": f"Bearer {settings.POCKETFI_SECRET_KEY}",
            "Content-Type": "application/json",
        }

        data = {
            "first_name": getattr(request.user, "first_name", "") or "Customer",
            "last_name": getattr(request.user, "last_name", "") or "Customer",
            "phone": request.POST.get("phone", "0000000000"),  # required by PocketFi
            "business_id": settings.POCKETFI_BUSINESS_ID,
            "email": request.user.email,
            # carry our own reference through the redirect
            "redirect_link": f"{settings.POCKETFI_CALLBACK_URL}?reference={reference}",
            "amount": str(amount),
        }

        response = requests.post(
            url,
            json=data,
            headers=headers,
        )

        result = response.json()

        if result.get("status") == "success" and result.get("payment_link"):

            Transaction.objects.create(
                user=request.user,
                amount=Decimal(amount),
                transaction_type="deposit",
                reference=reference,
                payment_id=result["payment_id"],
                status="pending",
                description="Wallet funding via PocketFi",
            )

            return JsonResponse({
                "payment_url": result["payment_link"]
            })

        return JsonResponse({
            "error": result.get("message") or "Could not initialize payment"
        })

    return JsonResponse({
        "error": "Invalid request"
    })


@login_required
def verify_payment(request):

    reference = request.GET.get("reference")

    if not reference:
        return redirect("wallet")

    # PocketFi appends "?payment_id=..." to our redirect_link using a
    # second "?", so the reference arrives polluted - strip it
    reference = reference.split("?")[0]

    transaction = Transaction.objects.filter(
        reference=reference,
        user=request.user
    ).first()

    if not transaction:
        return redirect("wallet")

    # prevents double-crediting if user refreshes the callback page
    if transaction.status == "successful":
        return redirect("wallet")

    url = f"{settings.POCKETFI_BASE_URL}/api/v1/checkout/confirm"

    headers = {
        "Authorization": f"Bearer {settings.POCKETFI_SECRET_KEY}",
        "Content-Type": "application/json",
    }

    response = requests.post(
        url,
        json={"payment_id": transaction.payment_id},
        headers=headers,
    )

    result = response.json()

    if result.get("status") == "success":

        # PocketFi returns amount in naira (e.g. "100.00") - no /100 needed
        amount = Decimal(result["amount"])

        wallet, created = Wallet.objects.get_or_create(
            user=request.user
        )

        wallet.balance += amount
        wallet.save()

        transaction.status = "successful"

    else:

        transaction.status = "failed"

    transaction.save()

    return redirect("wallet")


@login_required
def transactions_page(request):

    update_pending_transactions(request.user)

    transactions = Transaction.objects.filter(
        user=request.user
    ).order_by("-created_at")  # Changed to descending (newest first)

    user_wallet, created = Wallet.objects.get_or_create(
        user=request.user
    )

    # Calculate total spent from payment transactions (new way) and orders (old way)
    total_spent_transactions = Transaction.objects.filter(
        user=request.user,
        transaction_type="payment",
        status="successful",
    ).aggregate(total=models.Sum("amount"))["total"] or 0

    total_spent_orders = Order.objects.filter(
        user=request.user,
        status__in=["completed", "received"],
    ).aggregate(total=models.Sum("price"))["total"] or 0

    # Use the higher value to catch all deductions
    total_spent = max(total_spent_transactions, total_spent_orders)

    return render(
        request,
        "panel/transactions.html",
        {
            "transactions": transactions,
            "user_wallet": user_wallet,
            "total_spent": total_spent,
        }
    )

@login_required
def wallet_page(request):
    wallet = ensure_virtual_account(request.user)  # creates VA when details exist
    return render(request, "panel/wallet.html", {"wallet": wallet})

@login_required
def add_account_details(request):
    user = request.user
    error = ""

    if request.method == "POST":
        first_name = request.POST.get("first_name", "").strip()
        last_name = request.POST.get("last_name", "").strip()
        phone = request.POST.get("phone", "").strip()

        if not (first_name and last_name and phone):
            error = "All fields are required."
        elif not phone.isdigit() or len(phone) != 11:
            error = "Enter a valid 11-digit phone number (e.g. 08012345678)."
        else:
            user.first_name = first_name
            user.last_name = last_name
            user.phone = phone
            user.save()
            ensure_virtual_account(user)  # creates the VA now that we have details
            return redirect("wallet")

    return render(
        request,
        "panel/add_account_details.html",
        {"error": error},
    )

import json
import hmac
import hashlib
from decimal import Decimal
from django.views.decorators.csrf import csrf_exempt
from django.http import HttpResponse, JsonResponse
from django.conf import settings
from django.db import models, transaction as db_transaction
from .models import Wallet, Transaction

@csrf_exempt
def pocketfi_webhook(request):
    raw_body = request.body

    # --- Verify the webhook signature (HMAC-SHA512 with your Secret Key) ---
    signature = request.headers.get("X-PocketFi-Signature", "")
    expected = hmac.new(
        settings.POCKETFI_WEBHOOK_SECRET.encode("utf-8"),
        raw_body,
        hashlib.sha512,
    ).hexdigest()

    if not hmac.compare_digest(expected, signature):
        print("POCKETFI WEBHOOK: invalid signature")
        return JsonResponse({"error": "invalid signature"}, status=401)

    payload = json.loads(raw_body)

    account_number = payload.get("account_number")
    amount = payload.get("order", {}).get("amount")
    reference = payload.get("transaction", {}).get("reference")

    if not (account_number and amount and reference):
        return JsonResponse({"error": "incomplete payload"}, status=400)

    # Find the wallet that owns this virtual account
    wallet = Wallet.objects.filter(
        virtual_account_number=account_number
    ).first()

    if not wallet:
        print("POCKETFI WEBHOOK: unknown account", account_number)
        return HttpResponse(status=200)  # acknowledge so they stop retrying

    # Idempotency: already processed this exact event? Skip it
    if Transaction.objects.filter(reference=reference).exists():
        return JsonResponse({"status": "already processed"}, status=200)

    amount = Decimal(str(amount))

    with db_transaction.atomic():
        # F() expression = safe against double-crediting even if two
        # identical webhooks arrive at the exact same moment
        Wallet.objects.filter(pk=wallet.pk).update(
            balance=models.F("balance") + amount
        )
        Transaction.objects.create(
            user=wallet.user,
            amount=amount,
            transaction_type="deposit",
            reference=reference,
            status="successful",
            description="Wallet funding via bank transfer",
        )

    # Referral: a FIRST successful deposit qualifies this user and
    # pays any due tier rewards to whoever referred them.
    try:
        from referrals.services import process_first_deposit
        process_first_deposit(wallet.user, amount)
    except Exception:
        import traceback
        traceback.print_exc()

    print(f"POCKETFI WEBHOOK: credited {wallet.user.email} ₦{amount}")
    return JsonResponse({"status": "success"}, status=200)

@login_required
def generate_crypto_address(request):
    """
    Placeholder until the PayMonetra integration goes live.
    For now: bounce the user back with a 'coming soon' notice so the
    wallet page stops 500-ing. Replace the body with the real
    PayMonetra call once your account is verified and they enable
    the dedicated-address feature.
    """
    wallet = Wallet.objects.filter(user=request.user).first()

    if wallet and wallet.crypto_address:
        return redirect("wallet")

    messages.info(
        request,
        "Crypto deposits are being set up — please check back soon."
    )
    return redirect("wallet")