from django.contrib.auth.decorators import login_required
from django.core.exceptions import PermissionDenied
from django.db import models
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


def _mark_read_by_user(chat):
    # the user is looking at the chat -> admin replies count as seen
    chat.messages.filter(is_read_by_user=False).exclude(
        sender_id=chat.user_id).update(is_read_by_user=True)


def _touch_chat(chat):
    """Keep updated_at = time of latest activity (auto_now fires only when
    the chat row itself is saved, not when a message is added). Drives both
    inbox ordering and the 3-day cleanup."""
    SupportChat.objects.filter(pk=chat.pk).update(updated_at=timezone.now())


# =========================
# USER SIDE
# =========================

@login_required
def chat_page(request):
    chat = SupportChat.objects.filter(user=request.user).first()
    if chat:
        _mark_read_by_user(chat)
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
        chat=chat,
        sender=request.user,
        body=body,
        is_read_by_admin=False,
        is_read_by_user=True,
    )
    _touch_chat(chat)

    if is_ajax:
        return JsonResponse({"ok": True})
    return redirect("support_chat")


@login_required
def chat_fetch(request):
    chat = SupportChat.objects.filter(user=request.user).first()
    if not chat:
        return JsonResponse({"messages": []})
    _mark_read_by_user(chat)
    return JsonResponse({"messages": _messages_json(chat, request.user)})


@login_required
def user_chat_badge(request):
    """Unread admin replies - feeds the FAB badge."""
    chat = SupportChat.objects.filter(user=request.user).first()
    if not chat:
        return JsonResponse({"count": 0})
    count = chat.messages.filter(
        is_read_by_user=False).exclude(sender_id=request.user.id).count()
    return JsonResponse({"count": count})


# =========================
# ADMIN SIDE (staff only)
# =========================

def _staff_only(user):
    if not user.is_staff:
        raise PermissionDenied


def _customer_unread(chat):
    return chat.messages.filter(
        is_read_by_admin=False, sender_id=chat.user_id).count()


def _chat_rows():
    rows = []
    for c in SupportChat.objects.select_related("user").order_by("-updated_at"):
        rows.append({
            "chat": c,
            "username": c.user.username,
            "last": c.messages.last(),
            "unread": _customer_unread(c),
        })
    return rows


@login_required
def admin_chat_list(request):
    _staff_only(request.user)
    return render(request, "panel/admin_chat.html", {
        "rows": _chat_rows(),
        "active": None,
        "messages": [],
        "show_today": False,
    })


@login_required
def admin_chat_detail(request, pk):
    _staff_only(request.user)
    chat = get_object_or_404(SupportChat, pk=pk)
    chat.messages.filter(
        is_read_by_admin=False, sender_id=chat.user_id).update(is_read_by_admin=True)
    msgs = list(chat.messages.all())
    show_today = bool(msgs) and \
        timezone.localtime(msgs[0].created_at).date() == timezone.localtime().date()
    return render(request, "panel/admin_chat.html", {
        "rows": _chat_rows(),
        "active": chat,
        "messages": msgs,
        "show_today": show_today,
    })


@login_required
@require_POST
def admin_chat_reply(request, pk):
    _staff_only(request.user)
    chat = get_object_or_404(SupportChat, pk=pk)
    body = (request.POST.get("body") or "").strip()
    if body and len(body) <= 2000:
        SupportMessage.objects.create(
            chat=chat,
            sender=request.user,
            body=body,
            is_read_by_admin=True,
            is_read_by_user=False,
        )
        _touch_chat(chat)
    return redirect("admin_support_chat", pk=chat.pk)


@login_required
def admin_chat_fetch(request, pk):
    _staff_only(request.user)
    chat = get_object_or_404(SupportChat, pk=pk)
    return JsonResponse({"messages": _messages_json(chat, request.user)})


@login_required
def admin_chat_badge(request):
    if not request.user.is_staff:
        return JsonResponse({"count": 0})
    count = SupportMessage.objects.filter(
        is_read_by_admin=False,
        sender=models.F("chat__user"),
    ).count()
    return JsonResponse({"count": count})