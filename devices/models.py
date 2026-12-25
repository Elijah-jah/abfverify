from django.conf import settings
from django.db import models


class UserDevice(models.Model):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="logged_in_devices",
    )

    session_key = models.CharField(
        max_length=40,
        unique=True,
        db_index=True,
    )

    device_name = models.CharField(max_length=100)
    browser = models.CharField(max_length=100)
    operating_system = models.CharField(max_length=100)

    ip_address = models.GenericIPAddressField(
        null=True,
        blank=True,
    )

    user_agent = models.TextField(blank=True)

    created_at = models.DateTimeField(auto_now_add=True)
    last_active = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-last_active"]
        verbose_name = "Logged-in Device"
        verbose_name_plural = "Logged-in Devices"

    def __str__(self):
        return f"{self.user.email} - {self.device_name}"