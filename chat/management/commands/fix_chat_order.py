from django.core.management.base import BaseCommand
from django.db.models import Max

from chat.models import SupportChat


class Command(BaseCommand):
    help = "Backfill SupportChat.updated_at from each chat's last message time"

    def handle(self, *args, **options):
        for c in SupportChat.objects.annotate(lm=Max("messages__created_at")):
            if c.lm:
                SupportChat.objects.filter(pk=c.pk).update(updated_at=c.lm)
        self.stdout.write(self.style.SUCCESS("Chat order fixed"))