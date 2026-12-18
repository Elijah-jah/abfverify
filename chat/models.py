
from datetime import timedelta

from django.conf import settings
from django.db import models
from django.utils import timezone


class SupportChat(models.Model):
    """One support conversation per user. Deleted after 3 days idle."""

    user = models.OneToOneField(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="support_chat",
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-updated_at"]

    def __str__(self):
        return f"Support chat - {self.user.username}"

    @classmethod
    def cleanup_old(cls, days=3):
        cutoff = timezone.now() - timedelta(days=days)

        return cls.objects.filter(
            updated_at__lt=cutoff
        ).delete()


class SupportMessage(models.Model):
    chat = models.ForeignKey(
        SupportChat,
        on_delete=models.CASCADE,
        related_name="messages",
    )
    sender = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
    )
    body = models.TextField(max_length=2000)
    is_read_by_admin = models.BooleanField(default=False)
    is_read_by_user = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["created_at"]

    def __str__(self):
        return f"{self.sender.username}: {self.body[:40]}"

    def save(self, *args, **kwargs):
        super().save(*args, **kwargs)

        # Refresh conversation activity whenever a message is saved.
        SupportChat.objects.filter(
            pk=self.chat_id
        ).update(updated_at=timezone.now())
