
from django.contrib import messages
from django.contrib.auth.decorators import login_required
from django.contrib.sessions.models import Session
from django.db import transaction
from django.shortcuts import get_object_or_404, redirect
from django.utils import timezone
from django.views.decorators.http import require_POST

from .models import UserDevice


def get_user_session_keys(user):
    """Find all valid Django sessions belonging to this user."""
    active_keys = set()

    sessions = Session.objects.filter(
        expire_date__gt=timezone.now()
    )

    for session in sessions:
        try:
            data = session.get_decoded()

            if str(data.get("_auth_user_id")) == str(user.pk):
                active_keys.add(session.session_key)

        except Exception:
            continue

    return active_keys


def get_active_devices(user):
    """Return recorded devices that still have valid login sessions."""
    active_keys = get_user_session_keys(user)

    UserDevice.objects.filter(
        user=user
    ).exclude(
        session_key__in=active_keys
    ).delete()

    return UserDevice.objects.filter(
        user=user,
        session_key__in=active_keys,
    ).order_by("-last_active")


@login_required
@require_POST
def remove_device(request, device_id):
    """Log out one selected device."""
    device = get_object_or_404(
        UserDevice,
        id=device_id,
        user=request.user,
    )

    if device.session_key == request.session.session_key:
        messages.error(
            request,
            "You cannot remove the device you're currently using."
        )
        return redirect("settings")

    with transaction.atomic():
        Session.objects.filter(
            session_key=device.session_key
        ).delete()

        device.delete()

    messages.success(
        request,
        "Device logged out successfully."
    )

    return redirect("settings")


@login_required
@require_POST
def logout_other_devices(request):
    """Log out every other valid session belonging to this user."""
    current_session_key = request.session.session_key

    active_keys = get_user_session_keys(request.user)

    other_session_keys = active_keys - {current_session_key}

    with transaction.atomic():
        Session.objects.filter(
            session_key__in=other_session_keys
        ).delete()

        UserDevice.objects.filter(
            user=request.user
        ).exclude(
            session_key=current_session_key
        ).delete()

    messages.success(
        request,
        "All other devices have been logged out."
    )

    return redirect("settings")
