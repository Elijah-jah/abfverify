from django.contrib.auth.decorators import login_required
from django.core.exceptions import PermissionDenied
from django.http import JsonResponse
from django.shortcuts import render, redirect, get_object_or_404
from django.utils import timezone
from django.views.decorators.http import require_POST

from .models import SupportChat, SupportMessage


def _messages_json(chat, viewer):
    return [{
        "id": m.id,
        "mine": m.sender_id == viewer.id,
        "body": m.body,
        "time": timezone.localtime(m.created_at).strftime("%d %b %Y, %H:%M"),
    } for m in chat.messages.all()]


# =========================
# USER SIDE
# =========================

@login_required
def chat_page(request):
    chat = SupportChat.objects.filter(user=request.user).first()
    return render(request, "panel/chat.html", {"chat": chat})


@login_required
@require_POST
def chat_send(request):
    body = (request.POST.get("body") or "").strip()
    is_ajax = request.headers.get("X-Requested-With") == "XMLHttpRequest"

    if not body or len(body) > 2000:
        if is_ajax:
            return JsonResponse(
                {"error": "Message must be between 1 and 2000 characters."},
                status=400)
        return redirect("support_chat")

    chat, _ = SupportChat.objects.get_or_create(user=request.user)
    SupportMessage.objects.create(
        chat=chat, sender=request.user, body=body, is_read_by_admin=False)

    if is_ajax:
        return JsonResponse({"ok": True})
    return redirect("support_chat")


@login_required
def chat_fetch(request):
    chat = SupportChat.objects.filter(user=request.user).first()
    if not chat:
        return JsonResponse({"messages": []})
    return JsonResponse({"messages": _messages_json(chat, request.user)})


# =========================
# ADMIN SIDE (staff only)
# =========================

def _staff_only(user):
    if not user.is_staff:
        raise PermissionDenied


def _chat_rows():
    rows = []
    for c in SupportChat.objects.select_related("user").order_by("-updated_at"):
        last = c.messages.last()
        unread = c.messages.filter(
            is_read_by_admin=False).exclude(sender__is_staff=True).count()
        rows.append({
            "chat": c,
            "username": c.user.username,
            "last": last,
            "unread": unread,
        })
    return rows


@login_required
def admin_chat_list(request):
    _staff_only(request.user)
    return render(request, "panel/admin_chat.html", {
        "rows": _chat_rows(),
        "active": None,
        "messages": [],
    })


@login_required
def admin_chat_detail(request, pk):
    _staff_only(request.user)
    chat = get_object_or_404(SupportChat, pk=pk)
    # opening a thread marks the user's messages as read
    chat.messages.filter(is_read_by_admin=False).update(is_read_by_admin=True)
    return render(request, "panel/admin_chat.html", {
        "rows": _chat_rows(),
        "active": chat,
        "messages": chat.messages.all(),
    })


@login_required
@require_POST
def admin_chat_reply(request, pk):
    _staff_only(request.user)
    chat = get_object_or_404(SupportChat, pk=pk)
    body = (request.POST.get("body") or "").strip()
    if body and len(body) <= 2000:
        SupportMessage.objects.create(
            chat=chat, sender=request.user, body=body, is_read_by_admin=True)
    return redirect("admin_support_chat", pk=chat.pk)


@login_required
def admin_chat_badge(request):
    if not request.user.is_staff:
        return JsonResponse({"count": 0})
    count = SupportMessage.objects.filter(
        is_read_by_admin=False).exclude(sender__is_staff=True).count()
    return JsonResponse({"count": count})