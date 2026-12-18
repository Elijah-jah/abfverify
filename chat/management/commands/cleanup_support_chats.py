
from django.core.management.base import BaseCommand
from chat.models import SupportChat


class Command(BaseCommand):
    help = "Delete support conversations inactive for at least 3 days."

    def handle(self, *args, **options):
        deleted_count, details = SupportChat.cleanup_old(days=3)

        self.stdout.write(
            self.style.SUCCESS(
                f"Support chat cleanup completed. "
                f"Deleted {deleted_count} database record(s)."
            )
        )
