import logging
from django.contrib.auth.decorators import login_required
from django.db import transaction, models
from django.db.models import Count, Q
from django.http import JsonResponse
from django.shortcuts import render
from django.views.decorators.http import require_POST
from datetime import datetime, timedelta
from django.utils import timezone
from django.db import IntegrityError
from .models import (
    LogCategory, LogSubCategory, LogProduct, LogItem, LogPurchase,
)
from wallet.models import Wallet, Transaction

logger = logging.getLogger(__name__)


@login_required
def services_view(request):
    query = request.GET.get("q", "").strip()

    # ---- POPUP NOTICE LOGIC (buy logs page) ----
    # Shows on first visit / after login. Once dismissed, stays hidden
    # for 5 hours, then shows again on the next visit.
    show_notice = True
    dismissed_at = request.session.get("services_notice_dismissed_at")
    if dismissed_at:
        try:
            dismissed_time = datetime.fromisoformat(dismissed_at)
            if dismissed_time.tzinfo is None:
                dismissed_time = timezone.make_aware(
                    dismissed_time, timezone.get_current_timezone()
                )
            if timezone.now() - dismissed_time < timedelta(hours=5):
                show_notice = False
        except (ValueError, TypeError):
            show_notice = True
    # ---- END POPUP NOTICE LOGIC ----

    # All products (Log Groups) with live stock annotation
    products = (
        LogProduct.objects
        .annotate(stock=Count("items", filter=Q(items__status="available")))
        .select_related("category", "sub_category")
    )

    categories = LogCategory.objects.prefetch_related("subcategories").all()
    log_purchases = LogPurchase.objects.filter(user=request.user).select_related("log_item")

    if query:
        products = products.filter(
            models.Q(title__icontains=query)
            | models.Q(description__icontains=query)
            | models.Q(sub_category__name__icontains=query)
            | models.Q(category__name__icontains=query)
        )

    # ---- Sections keyed by SUBCATEGORY; cards = Log Groups inside ----
    # Social Media -> Facebook -> [US Facebook, Mexico Facebook, ...]
    sections = []
    seen = {}
    for p in products:
        # bulk cap for the card stepper: max_per_order, limited by stock
        p.bulk_max = min(p.max_per_order, p.stock) if p.allow_bulk else 1

        key = p.sub_category_id or f"cat-{p.category_id or 'none'}"
        if key not in seen:
            seen[key] = {
                "key": str(key),
                "name": (
                    p.sub_category.name if p.sub_category
                    else (p.category.name if p.category else "Other Logs")
                ),
                "category_id": p.category_id or "",
                "products": [],
            }
            sections.append(seen[key])
        seen[key]["products"].append(p)

    wallet, _ = Wallet.objects.get_or_create(user=request.user)

    return render(
        request,
        "panel/services.html",
        {
            "sections": sections,
            "categories": categories,
            "log_purchases": log_purchases,
            "query": query,
            "user_wallet": wallet,
            "show_notice": show_notice,
        },
    )




@login_required
@require_POST
def purchase_log(request, product_id):
    """Atomic purchase: buy 1..N available LogItems from a Log Group.

    qty is honored only when the product has bulk enabled; the server
    clamps it to max_per_order and stock, charges price * qty once, and
    delivers every cred line. Any failure rolls the whole thing back."""
    try:
        with transaction.atomic():
            wallet = Wallet.objects.select_for_update().get(user=request.user)
            product = LogProduct.objects.select_for_update().get(id=product_id)

            # ---- quantity (bulk only; anything else is forced to 1) ----
            qty = 1
            if product.allow_bulk:
                try:
                    qty = int(request.POST.get("qty") or 1)
                except (TypeError, ValueError):
                    qty = 1
                qty = max(1, min(qty, product.max_per_order))

            # Peek at up to `qty` available items, then lock + verify them.
            ids = list(
                LogItem.objects
                .filter(product_id=product_id, status="available")
                .order_by("id")
                .values_list("id", flat=True)[:qty]
            )
            if len(ids) < qty:
                return JsonResponse(
                    {"success": False, "error": f"Only {len(ids)} left in stock."},
                    status=400,
                )

            items = list(LogItem.objects.select_for_update().filter(id__in=ids))
            items = [i for i in items if i.status == "available"]
            if len(items) < qty:
                return JsonResponse(
                    {"success": False, "error": "Sorry, some items just sold out."},
                    status=400,
                )

            total = product.price * qty
            if wallet.balance < total:
                return JsonResponse(
                    {
                        "success": False,
                        "error": f"Insufficient funds. You need \u20A6{total:,.2f} but your balance is \u20A6{wallet.balance:,.2f}.",
                    },
                    status=400,
                )

            wallet.balance -= total
            wallet.save()

            for item in items:
                item.status = "sold"
                item.save()

            first = items[0]
            creds_text = "\n".join(item.creds for item in items)

            purchase = LogPurchase.objects.create(
                user=request.user,
                log_item=first,   # first cred line; all lines in credentials_text
                product_title=product.title,
                product_description=product.description or "",
                format_labels=product.format_labels,
                uid=first.uid,
                password=first.password,
                email_password=first.email_password,
                two_fa=first.two_fa,
                recovery_email=first.recovery_email,
                price=total,
                quantity=qty,
                credentials_text=creds_text,
            )

            Transaction.objects.create(
                user=request.user,
                amount=total,
                transaction_type="payment",
                status="successful",
                description=f"Purchase of {product.title} x{qty} ({purchase.order_id})",
            )

            return JsonResponse(
                {
                    "success": True,
                    "order_id": purchase.order_id,
                    "quantity": qty,
                    "creds": purchase.credentials_text,
                    "format_label": product.format_labels,
                    "price": str(purchase.price),
                    "new_balance": str(wallet.balance),
                }
            )

    except Exception:
        logger.exception("Log purchase failed for user %s, product %s", request.user.id, product_id)
        return JsonResponse(
            {"success": False, "error": "Something went wrong. Please try again."},
            status=500,
        )