
from django.contrib import admin
from .models import Pricing, PricingConfiguration


@admin.register(Pricing)
class PricingAdmin(admin.ModelAdmin):

    list_display = (
        "country",
        "service",
        "selling_price",
        "provider_cost",
        "is_available",
        "status",
        "use_alternative_source",
    )

    list_filter = (
        "country",
        "status",
        "is_available",
        "use_alternative_source",
    )

    search_fields = (
        "country__name",
        "service__name",
    )

    def get_fieldsets(self, request, obj=None):
        general_fields = (
            "country",
            "service",
            "selling_price",
            "provider_cost",
            "estimated_delivery_time",
            "is_available",
            "status",
            "provider_meta",
        )

        fieldsets = [
            ("Pricing Information", {
                "fields": general_fields,
            })
        ]

        if obj and obj.country.server == "server1":
            fieldsets.append(
                ("Alternative Purchase Routing", {
                    "fields": (
                        "use_alternative_source",
                        "source_country",
                        "source_service",
                    ),
                    "description": (
                        "Enable this to purchase numbers using another "
                        "Server 1 country and service configuration."
                    ),
                })
            )

        return fieldsets

    def formfield_for_foreignkey(self, db_field, request, **kwargs):
        if db_field.name == "source_country":
            kwargs["queryset"] = db_field.related_model.objects.filter(
                server="server1"
            )

        elif db_field.name == "source_service":
            kwargs["queryset"] = db_field.related_model.objects.filter(
                server="server1"
            )

        return super().formfield_for_foreignkey(
            db_field, request, **kwargs
        )


@admin.register(PricingConfiguration)
class PricingConfigurationAdmin(admin.ModelAdmin):

    list_display = (
        "exchange_rate",
        "fixed_profit",
        "updated_at",
    )

    def save_model(self, request, obj, form, change):
        super().save_model(request, obj, form, change)
