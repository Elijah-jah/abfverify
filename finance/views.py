
from decimal import Decimal, InvalidOperation

from django.contrib import messages
from django.contrib.admin.views.decorators import staff_member_required
from django.db import transaction
from django.shortcuts import get_object_or_404, redirect, render
from django.views.decorators.cache import never_cache
from django.views.decorators.http import require_POST

from marketplace.models import LogProduct

from .models import (
    BoostFunding,
    LogBatch,
    LogRestockEvent,
    SMSRecharge,
)
from .services import (
    get_analytics_context,
    get_dashboard_stats,
    get_rewards_context,
    get_sales_inventory,
)


def _clean_amount(raw):
    """Parse a positive Decimal from form input, or return None."""
    try:
        amount = Decimal(str(raw).strip())
    except (InvalidOperation, TypeError, ValueError, AttributeError):
        return None
    return amount if amount > 0 else None


@staff_member_required
@never_cache
def dashboard(request):
    stats = get_dashboard_stats()
    products = LogProduct.objects.all().order_by("title")

    pending_events = list(
        LogRestockEvent.objects
        .filter(status="pending")
        .select_related("product")
        .order_by("created_at", "id")
    )

    # Combine pending restock events belonging to the same product.
    grouped = {}

    for event in pending_events:
        product_id = event.product_id

        if product_id not in grouped:
            grouped[product_id] = {
                "product": event.product,
                "quantity": 0,
                "events": [],
                "created_at": event.created_at,
                "event_types": set(),
            }

        group = grouped[product_id]
        group["quantity"] += event.quantity
        group["events"].append(event)
        group["event_types"].add(event.get_event_type_display())

    pending_restock_groups = []

    for group in grouped.values():
        event_types = sorted(group["event_types"])

        pending_restock_groups.append({
            "product": group["product"],
            "quantity": group["quantity"],
            "events": group["events"],
            "event_count": len(group["events"]),
            "created_at": group["created_at"],
            "event_label": " + ".join(event_types),
        })

    return render(
        request,
        "finance/dashboard.html",
        {
            "stats": stats,
            "products": products,
            "pending_restock_groups": pending_restock_groups,
        },
    )


@staff_member_required
@never_cache
def analytics(request):
    """All-time or date-ranged sales analytics with no stale browser cache."""
    context = get_analytics_context(request.GET.get("range", "all"))
    return render(request, "finance/analytics.html", context)


@staff_member_required
@never_cache
def inventory(request):
    """Product-level log, SMS, and boost sales for a selected period."""
    context = get_sales_inventory(request.GET.get("range", "today"))
    return render(request, "finance/inventory.html", context)


@staff_member_required
@require_POST
def record_restock_event(request):
    """Record the combined cost of all pending restocks for one product."""

    product_id = request.POST.get("product_id")
    cost = _clean_amount(request.POST.get("cost"))

    if not product_id:
        messages.error(request, "The restock product could not be identified.")
        return redirect("finance_dashboard")

    if cost is None:
        messages.error(request, "Enter a valid cost greater than zero.")
        return redirect("finance_dashboard")

    with transaction.atomic():

        # Lock all pending events for this product.
        events = list(
            LogRestockEvent.objects
            .select_for_update()
            .select_related("product")
            .filter(
                product_id=product_id,
                status="pending",
            )
            .order_by("created_at", "id")
        )

        if not events:
            messages.info(
                request,
                "There are no pending restocks for this product."
            )
            return redirect("finance_dashboard")

        product = events[0].product
        total_quantity = sum(event.quantity for event in events)

        # Create ONE confirmed LogBatch for the combined restock.
        LogBatch.objects.create(
            product=product,
            quantity=total_quantity,
            cost=cost,
            note=(
                f"Combined restock record - "
                f"{len(events)} event(s)"
            ),
        )

        # Distribute the total cost proportionally across the original
        # events so their individual recorded costs add up to the total.
        remaining_cost = cost

        for index, event in enumerate(events):

            if index == len(events) - 1:
                event_cost = remaining_cost
            else:
                event_cost = (
                    cost * Decimal(event.quantity) / Decimal(total_quantity)
                ).quantize(Decimal("0.01"))

                remaining_cost -= event_cost

            event.cost = event_cost
            event.save(
                update_fields=[
                    "cost",
                    "status",
                    "confirmed_at",
                ]
            )

    messages.success(
        request,
        f"Restock recorded successfully - {product.title}: "
        f"x{total_quantity} units at ₦{cost:,.2f}.",
    )

    return redirect("finance_dashboard")


@staff_member_required
@require_POST
def add_sms_recharge(request):
    server = request.POST.get("server", "").strip()
    amount = _clean_amount(request.POST.get("amount"))
    note = request.POST.get("note", "").strip()

    if server not in ("server1", "server2"):
        messages.error(request, "Pick a provider: Server 1 (InstantNums) or Server 2 (DaisySMS).")
        return redirect("finance_dashboard")
    if amount is None:
        messages.error(request, "Enter a valid amount greater than zero.")
        return redirect("finance_dashboard")

    SMSRecharge.objects.create(server=server, amount=amount, note=note)
    label = "InstantNums" if server == "server1" else "DaisySMS"
    messages.success(request, f"Recharge recorded - {label}: ₦{amount:,.2f}")
    return redirect("finance_dashboard")


@staff_member_required
@require_POST
def add_boost_funding(request):
    amount = _clean_amount(request.POST.get("amount"))
    note = request.POST.get("note", "").strip()

    if amount is None:
        messages.error(request, "Enter a valid amount greater than zero.")
        return redirect("finance_dashboard")

    BoostFunding.objects.create(amount=amount, note=note)
    messages.success(request, f"Boost funding recorded - ₦{amount:,.2f}")
    return redirect("finance_dashboard")


@staff_member_required
@require_POST
def add_log_batch(request):
    product_id = request.POST.get("product")
    quantity_raw = request.POST.get("quantity", "").strip()
    cost_raw = request.POST.get("cost", "").strip()
    note = request.POST.get("note", "").strip()

    product = LogProduct.objects.filter(id=product_id).first()
    if product is None:
        messages.error(request, "Pick the log product you restocked.")
        return redirect("finance_dashboard")

    try:
        quantity = int(quantity_raw)
        if quantity <= 0:
            raise ValueError
    except (TypeError, ValueError):
        messages.error(request, "Enter a valid quantity.")
        return redirect("finance_dashboard")

    cost = None
    if cost_raw:
        cost = _clean_amount(cost_raw)
        if cost is None:
            messages.error(
                request,
                "Cost must be a valid amount or leave it empty to keep the batch PENDING.",
            )
            return redirect("finance_dashboard")

    batch = LogBatch.objects.create(
        product=product, quantity=quantity, cost=cost, note=note
    )
    if batch.status == "confirmed":
        messages.success(
            request,
            f"Restock confirmed - {product.title}: "
            f"{quantity} units at ₦{cost:,.2f}",
        )
    else:
        messages.warning(
            request,
            f"Restock added as PENDING - {product.title}: {quantity} units. "
            "Enter the cost later to confirm it.",
        )
    return redirect("finance_dashboard")


@staff_member_required
@never_cache
def rewards(request):
    """Referral & redeem-code payout tracking (money given to users)."""
    return render(request, "finance/rewards.html", get_rewards_context())


# ---------------------------------------------------------------------------
# Gift orders (gifts app) — staff management pages
# ---------------------------------------------------------------------------

@staff_member_required
@never_cache
def gift_orders(request):
    """List every customer gift order, filterable by status."""
    from gifts.models import GiftOrder

    status_filter = request.GET.get("status", "")
    orders = (
        GiftOrder.objects
        .select_related("user")
        .prefetch_related("images", "receipts")
    )
    if status_filter in {"pending", "processing", "completed"}:
        orders = orders.filter(status=status_filter)
    else:
        status_filter = ""

    counts = {
        "all": GiftOrder.objects.count(),
        "pending": GiftOrder.objects.filter(status="pending").count(),
        "processing": GiftOrder.objects.filter(status="processing").count(),
        "completed": GiftOrder.objects.filter(status="completed").count(),
    }

    try:
        open_order = int(request.GET.get("open", "0"))
    except (TypeError, ValueError):
        open_order = 0

    return render(request, "finance/gift_orders.html", {
        "orders": orders,
        "counts": counts,
        "status_filter": status_filter,
        "open_order": open_order,
    })


@staff_member_required
@require_POST
def gift_order_update(request, pk):
    """Save the tracking link or move an order Processing / Completed."""
    from django.urls import reverse

    from gifts.models import GiftOrder

    order = get_object_or_404(GiftOrder, pk=pk)
    action = request.POST.get("action", "")

    if action == "save_tracking":
        link = (request.POST.get("tracking_link") or "").strip()
        if len(link) > 500:
            messages.error(request, "That tracking entry is too long (500 characters max).")
        else:
            order.tracking_link = link
            order.save(update_fields=["tracking_link", "updated_at"])
            if link:
                messages.success(request, f"Tracking saved for order {order.order_id}.")
            else:
                messages.success(request, f"Tracking cleared for order {order.order_id}.")

    elif action == "processing":
        if order.can_mark_processing():
            order.status = "processing"
            order.save(update_fields=["status", "updated_at"])
            messages.success(request, f"Order {order.order_id} is now Processing.")
        else:
            messages.warning(
                request,
                f"Order {order.order_id} cannot move to Processing from "
                f"'{order.get_status_display()}'.",
            )

    elif action == "completed":
        if order.can_mark_completed():
            order.status = "completed"
            order.save(update_fields=["status", "updated_at"])
            messages.success(request, f"Order {order.order_id} is now Completed.")
        else:
            messages.warning(request, f"Order {order.order_id} is already Completed.")

    elif action == "add_receipts":
        from gifts.models import GiftOrderReceipt
        from gifts.services import ALLOWED_IMAGE_TYPES, MAX_GIFT_IMAGE_SIZE

        files = [f for f in request.FILES.getlist("receipt_images") if f]
        if not files:
            messages.error(request, "Choose at least one receipt image to upload.")
        elif len(files) > 5:
            messages.error(request, "You can upload at most 5 receipts at a time.")
        else:
            existing = order.receipts.count()
            if existing + len(files) > 10:
                messages.error(
                    request,
                    f"Order {order.order_id} already has {existing} receipt(s) - "
                    "10 per order is the limit.",
                )
            else:
                problems = []
                for f in files:
                    ctype = (getattr(f, "content_type", "") or "").lower()
                    if ctype and ctype not in ALLOWED_IMAGE_TYPES:
                        problems.append(f"{f.name} is not a JPG, PNG, WEBP or GIF image.")
                    elif f.size > MAX_GIFT_IMAGE_SIZE:
                        problems.append(f"{f.name} is larger than 10 MB.")
                if problems:
                    for problem in problems:
                        messages.error(request, problem)
                else:
                    for f in files:
                        GiftOrderReceipt.objects.create(order=order, image=f)
                    messages.success(
                        request,
                        f"{len(files)} receipt(s) added to order {order.order_id} - "
                        "the customer can now see them.",
                    )

    elif action == "delete_receipt":
        receipt = order.receipts.filter(pk=request.POST.get("receipt_id")).first()
        if receipt is None:
            messages.error(request, "That receipt was not found on this order.")
        else:
            try:
                receipt.image.delete(save=False)
            except Exception:
                pass
            receipt.delete()
            messages.success(request, f"Receipt removed from order {order.order_id}.")

    else:
        messages.error(request, "Unknown action.")

    base = reverse("finance_gift_orders")
    return redirect(f"{base}?open={order.pk}#order-{order.pk}")


# ---------------------------------------------------------------------------
# Gift order photos: download every customer picture of one order as a ZIP
# ---------------------------------------------------------------------------

@staff_member_required
def gift_order_images_download(request, pk):
    """Bundle all customer photos of a gift order into one ZIP download."""
    import io
    import os
    import zipfile

    import requests
    from django.http import HttpResponse
    from django.urls import reverse

    from gifts.models import GiftOrder

    order = get_object_or_404(GiftOrder, pk=pk)
    buffer = io.BytesIO()
    added = 0
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as zf:
        for img in order.images.all():
            data = None
            try:
                img.image.open("rb")
                data = img.image.read()
                img.image.close()
            except Exception:
                data = None

            if not data:
                try:
                    resp = requests.get(img.image.url, timeout=30)
                    if resp.status_code == 200:
                        data = resp.content
                except Exception:
                    data = None

            if not data:
                continue

            ext = os.path.splitext(img.image.name or "")[1] or ".jpg"
            added += 1
            zf.writestr(f"{order.order_id}_photo_{added}{ext}", data)

    if added == 0:
        messages.error(request, f"No photos could be downloaded for order {order.order_id}.")
        base = reverse("finance_gift_orders")
        return redirect(f"{base}?open={order.pk}#order-{order.pk}")

    response = HttpResponse(buffer.getvalue(), content_type="application/zip")
    response["Content-Disposition"] = f'attachment; filename="{order.order_id}-photos.zip"'
    return response


# ---------------------------------------------------------------------------
# Gift order photos: download each customer picture as an image file
# ---------------------------------------------------------------------------

@staff_member_required
def gift_order_photo_download(request, pk, index):
    """Download one customer photo of a gift order as an image file."""
    import os

    import requests
    from django.http import Http404, HttpResponse

    from gifts.models import GiftOrder

    order = get_object_or_404(GiftOrder, pk=pk)
    images = list(order.images.all())
    if index < 0 or index >= len(images):
        raise Http404("Photo not found.")
    img = images[index]

    data = None
    try:
        img.image.open("rb")
        data = img.image.read()
        img.image.close()
    except Exception:
        data = None

    if not data:
        try:
            resp = requests.get(img.image.url, timeout=30)
            if resp.status_code == 200:
                data = resp.content
        except Exception:
            data = None

    if not data:
        raise Http404("Photo could not be downloaded.")

    ext = (os.path.splitext(img.image.name or "")[1] or ".jpg").lower()
    content_types = {
        ".png": "image/png",
        ".gif": "image/gif",
        ".webp": "image/webp",
        ".bmp": "image/bmp",
    }
    content_type = content_types.get(ext, "image/jpeg")
    filename = f"{order.order_id}_photo_{index + 1}{ext}"
    response = HttpResponse(data, content_type=content_type)
    response["Content-Disposition"] = f'attachment; filename="{filename}"'
    return response
