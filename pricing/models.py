
from django.db import models
from django.core.exceptions import ValidationError
from countries.models import Country
from services.models import Service
from decimal import Decimal


class Pricing(models.Model):
    STATUS_CHOICES = (
        ("active", "Active"),
        ("inactive", "Inactive"),
    )

    country = models.ForeignKey(
        Country,
        on_delete=models.CASCADE,
        related_name="pricing"
    )

    service = models.ForeignKey(
        Service,
        on_delete=models.CASCADE,
        related_name="pricing"
    )

    selling_price = models.DecimalField(
        max_digits=14,
        decimal_places=6
    )

    provider_cost = models.DecimalField(
        max_digits=14,
        decimal_places=6,
        default=0
    )

    estimated_delivery_time = models.PositiveIntegerField(
        default=30,
        help_text="Estimated OTP delivery time in seconds"
    )

    is_available = models.BooleanField(default=True)

    status = models.CharField(
        max_length=10,
        choices=STATUS_CHOICES,
        default="active"
    )

    provider_meta = models.JSONField(
        default=dict,
        blank=True,
        help_text="Provider partner info: provider_id to pin purchases to, cost_usd for maxPrice cap",
    )

    # Alternative purchase routing
    use_alternative_source = models.BooleanField(
        default=False,
        help_text="When enabled, purchase numbers using another Server 1 country/service configuration."
    )

    source_country = models.ForeignKey(
        Country,
        on_delete=models.PROTECT,
        null=True,
        blank=True,
        related_name="alternative_source_pricings",
        help_text="Country whose provider configuration will be used."
    )

    source_service = models.ForeignKey(
        Service,
        on_delete=models.PROTECT,
        null=True,
        blank=True,
        related_name="alternative_source_pricings",
        help_text="Service whose provider configuration will be used."
    )

    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        unique_together = ("country", "service")
        ordering = ["country", "service"]

    def clean(self):
        super().clean()

        if self.use_alternative_source:
            if not self.country_id or self.country.server != "server1":
                raise ValidationError({
                    "use_alternative_source":
                    "Alternative routing is only available for Server 1 pricing."
                })

            if not self.source_country or not self.source_service:
                raise ValidationError(
                    "Select both a source country and source service."
                )

            if self.source_country.server != "server1":
                raise ValidationError({
                    "source_country":
                    "The source country must belong to Server 1."
                })

            if self.source_service.server != "server1":
                raise ValidationError({
                    "source_service":
                    "The source service must belong to Server 1."
                })

    def __str__(self):
        return f"{self.country.name} - {self.service.name}"


class PricingConfiguration(models.Model):
    exchange_rate = models.DecimalField(
        max_digits=10,
        decimal_places=2,
        default=Decimal("1600.00"),
        help_text="NGN equivalent of 1 USD",
    )

    fixed_profit = models.DecimalField(
        max_digits=10,
        decimal_places=2,
        default=Decimal("250.00"),
        help_text="Fixed profit added to each number",
    )

    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = "Pricing Configuration"
        verbose_name_plural = "Pricing Configuration"

    def __str__(self):
        return "Global Pricing Configuration"
