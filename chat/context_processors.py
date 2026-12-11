from .models import SupportChat


def support_badge(request):
    """Unread admin replies - available in every template as
    {{ support_badge_count }} (drives the FAB badge server-side)."""
    if not request.user.is_authenticated:
        return {"support_badge_count": 0}
    chat = SupportChat.objects.filter(user=request.user).first()
    if not chat:
        return {"support_badge_count": 0}
    count = chat.messages.filter(
        is_read_by_user=False).exclude(sender_id=request.user.id).count()
    return {"support_badge_count": count}