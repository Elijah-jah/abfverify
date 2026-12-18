
from django.core.management.base import BaseCommand

from countries.models import Country
from services.models import Service
from pricing.services import PricingService
from providers.factory import get_provider


class Command(BaseCommand):
    help = "Update prices from DaraSMS and save them to the database"

    USA_COUNTRY_ID = 187

    def add_arguments(self, parser):
        parser.add_argument(
            "--dry-run",
            action="store_true",
            help="Show what would be updated without writing",
        )

    def handle(self, *args, **options):
        self.dry_run = options["dry_run"]

        self._update_darasms()

        self.stdout.write(
            self.style.SUCCESS("DaraSMS price update complete!")
        )

    # ==================== DaraSMS ====================

    def _update_darasms(self):
        server = "server2"

        try:
            provider = get_provider(server=server)
        except (ValueError, Exception) as e:
            self.stdout.write(
                self.style.ERROR(f"Could not initialize DaraSMS provider: {e}")
            )
            return

        try:
            rates = provider.get_all_prices(self.USA_COUNTRY_ID)

        except PermissionError as e:
            self.stdout.write(
                self.style.ERROR(f"DaraSMS authentication failed: {e}")
            )
            return

        except Exception as e:
            self.stdout.write(
                self.style.ERROR(f"DaraSMS price fetch failed: {e}")
            )
            return

        if not rates:
            self.stdout.write(
                self.style.WARNING("DaraSMS returned no prices.")
            )
            return

        rates_by_code = {
            code.strip().lower(): info.get("cost", 0)
            for code, info in rates.items()
            if info.get("cost")
        }

        active_services = {
            service.code.strip().lower(): service
            for service in Service.objects.filter(
                status="active",
                server=server,
            )
            if service.code
        }

        countries = Country.objects.filter(
            status="active",
            server=server,
        )

        if not countries.exists():
            self.stdout.write(
                self.style.WARNING("No active DaraSMS countries found.")
            )
            return

        for country in countries:
            matched = 0
            unmatched = []

            for code_lower, service in active_services.items():
                if code_lower in rates_by_code:
                    if not self.dry_run:
                        PricingService.update_price_from_rate(
                            country=country,
                            service=service,
                            price_usd=str(rates_by_code[code_lower]),
                            server=server,
                        )

                    matched += 1
                else:
                    unmatched.append(service.code)

            self.stdout.write(
                f"{country.name}: {matched}/{len(active_services)} services priced"
            )

            if unmatched:
                self.stdout.write(
                    self.style.WARNING(
                        f"  Not found in DaraSMS rates: "
                        f"{', '.join(unmatched[:10])}"
                        + (" ..." if len(unmatched) > 10 else "")
                    )
                )

        if self.dry_run:
            self.stdout.write(
                self.style.WARNING(
                    "Dry run: no database prices were changed."
                )
            )
