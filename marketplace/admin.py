
from django.contrib import admin

from .models import (
    LogCategory,
    LogSubCategory,
    LogProduct,
    LogItem,
    LogPurchase,
    LogOrderCounter,
)

from finance.models import LogRestockEvent


@admin.register(LogCategory)
class LogCategoryAdmin(admin.ModelAdmin):
    list_display = ("name", "display_order", "description")
    search_fields = ("name",)
    ordering = ("display_order", "name")


@admin.register(LogSubCategory)
class LogSubCategoryAdmin(admin.ModelAdmin):
    list_display = ("name", "category")
    list_filter = ("category",)
    search_fields = ("name", "category__name")


@admin.register(LogProduct)
class LogProductAdmin(admin.ModelAdmin):
    list_display = (
        "title", "category", "sub_category", "price", "stock_display",
        "allow_bulk", "max_per_order"
    )
    list_filter = ("category", "sub_category", "allow_bulk")
    search_fields = ("title", "description")
    ordering = ("-created_at",)
    list_editable = ("price", "allow_bulk", "max_per_order")

    @admin.display(description="Stock")
    def stock_display(self, obj):
        return obj.in_stock


@admin.register(LogItem)
class LogItemAdmin(admin.ModelAdmin):
    list_display = ("uid", "product", "status", "created_at")
    list_filter = ("status", "product__category")
    search_fields = ("uid", "product__title")
    ordering = ("-created_at",)

    def save_model(self, request, obj, form, change):
        old_status = None

        if change and obj.pk:
            old_status = (
                LogItem.objects
                .filter(pk=obj.pk)
                .values_list("status", flat=True)
                .first()
            )

        is_new = not change

        super().save_model(request, obj, form, change)

        if is_new:
            LogRestockEvent.objects.create(
                product=obj.product,
                event_type="upload",
                quantity=1,
            )

        elif old_status == "sold" and obj.status == "available":
            LogRestockEvent.objects.create(
                product=obj.product,
                event_type="restored",
                quantity=1,
            )


@admin.register(LogPurchase)
class LogPurchaseAdmin(admin.ModelAdmin):
    list_display = (
        "order_id", "user", "product_title", "uid", "price",
        "quantity", "created_at"
    )
    search_fields = ("order_id", "product_title", "uid", "user__email")
    ordering = ("-created_at",)
    readonly_fields = ("order_id",)


@admin.register(LogOrderCounter)
class LogOrderCounterAdmin(admin.ModelAdmin):
    list_display = ("last_number",)
