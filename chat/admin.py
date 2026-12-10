from django.contrib import admin
from .models import SupportChat, SupportMessage


class SupportMessageInline(admin.TabularInline):
    model = SupportMessage
    extra = 0
    readonly_fields = ("sender", "body", "is_read_by_admin", "created_at")
    can_delete = False


@admin.register(SupportChat)
class SupportChatAdmin(admin.ModelAdmin):
    list_display = ("user", "updated_at")
    search_fields = ("user__username", "user__email")
    inlines = [SupportMessageInline]