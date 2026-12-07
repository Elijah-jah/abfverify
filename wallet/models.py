from django.db import models
from django.conf import settings


class Transaction(models.Model):

    TRANSACTION_TYPES = (
        ("deposit", "Deposit"),
        ("withdrawal", "Withdrawal"),
        ("payment", "Payment"),
        ("refund", "Refund"),
        ("referral", "Referral Bonus"),
        ("redeem", "Code Redemption"),
    )

    STATUS_CHOICES = (
        ("pending", "Pending"),
        ("successful", "Successful"),
        ("failed", "Failed"),
    )

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
    )

    amount = models.DecimalField(
        max_digits=10,
        decimal_places=2,
    )

    transaction_type = models.CharField(
        max_length=20,
        choices=TRANSACTION_TYPES,
        default="deposit",
    )

    reference = models.CharField(
        max_length=100,
        unique=True,
        null=True,
        blank=True,
    )

    payment_id = models.CharField(
        max_length=100,
        null=True,
        blank=True,
    )

    status = models.CharField(
        max_length=20,
        choices=STATUS_CHOICES,
        default="pending",
    )

    description = models.CharField(
        max_length=255,
        default="Wallet funding",
    )

    created_at = models.DateTimeField(
        auto_now_add=True,
    )

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return (
            f"{self.user.username} | "
            f"{self.transaction_type} | "
            f"₦{self.amount}"
        )


class Wallet(models.Model):

    user = models.OneToOneField(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="wallet",
    )

    balance = models.DecimalField(
        max_digits=12,
        decimal_places=2,
        default=0,
    )

    # PocketFi dedicated virtual account
    virtual_account_number = models.CharField(
        max_length=20,
        unique=True,
        null=True,
        blank=True,
    )

    virtual_bank_name = models.CharField(
        max_length=50,
        null=True,
        blank=True,
    )

    virtual_account_name = models.CharField(
        max_length=100,
        null=True,
        blank=True,
    )

    # PayMonetra dedicated crypto deposit address
    crypto_address = models.CharField(
        max_length=100,
        blank=True,
        default="",
    )

    crypto_network = models.CharField(
        max_length=20,
        blank=True,
        default="",
    )

    paymonetra_reference = models.CharField(
        max_length=80,
        blank=True,
        default="",
    )

    updated_at = models.DateTimeField(
        auto_now=True,
    )

    def __str__(self):
        return f"{self.user.username} Wallet"


class FundingSettings(models.Model):
    """Singleton — edit the USDT->NGN rate in Django admin."""

    usdt_ngn_rate = models.DecimalField(
        max_digits=12,
        decimal_places=2,
        default=1650.00,
        help_text="Naira credited to the user per 1 USDT received",
    )

    updated_at = models.DateTimeField(
        auto_now=True,
    )

    class Meta:
        verbose_name_plural = "Funding settings"

    def save(self, *args, **kwargs):
        self.pk = 1  # singleton — always row 1
        super().save(*args, **kwargs)

    @classmethod
    def get_solo(cls):
        obj, _ = cls.objects.get_or_create(pk=1)
        return obj

    def __str__(self):
        return f"1 USDT = ₦{self.usdt_ngn_rate}"