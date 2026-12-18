
from django.core.management.base import BaseCommand, CommandError

from countries.models import Country
from services.models import Service
from providers.factory import get_provider


USA_COUNTRY_ID = 187


class Command(BaseCommand):
    help = "Create USA country and synchronize DaraSMS services (server2)"

    def handle(self, *args, **options):
        server = "server2"

        self.stdout.write("=" * 50)
        self.stdout.write("Starting DaraSMS synchronization...")
        self.stdout.write("=" * 50)

        # Connect to DaraSMS and fetch available services
        try:
            provider = get_provider(server=server)
            rates = provider.get_all_prices(USA_COUNTRY_ID)

        except PermissionError as e:
            raise CommandError(f"DaraSMS authentication failed: {e}")

        except Exception as e:
            raise CommandError(f"Could not fetch DaraSMS services: {e}")

        if not rates:
            raise CommandError("DaraSMS returned no services.")

        self.stdout.write(
            self.style.SUCCESS(
                f"DaraSMS reachable. {len(rates)} services returned."
            )
        )

        # Create or retrieve USA country using its unique fields
        try:
            country, country_created = Country.objects.get_or_create(
                iso_code="US",
                server=server,
                defaults={
                    "name": "USA",
                    "status": "active",
                },
            )

        except Exception as e:
            raise CommandError(f"Could not create or retrieve USA country: {e}")

        if country_created:
            self.stdout.write(
                self.style.SUCCESS("USA country created successfully.")
            )
        else:
            self.stdout.write("USA country: already exists")

        # Synchronize services
        created = 0
        existing = 0
        updated = 0
        failed = 0

        for code in rates:
            service_code = code.strip().lower()
            service_name = code.replace("_", " ").title()

            try:
                service, was_created = Service.objects.get_or_create(
                    name=service_name,
                    server=server,
                    defaults={
                        "code": service_code,
                        "status": "active",
                    },
                )

                if was_created:
                    created += 1
                else:
                    existing += 1

                    if service.code != service_code:
                        service.code = service_code
                        service.save(update_fields=["code"])
                        updated += 1

            except Exception as e:
                failed += 1
                self.stdout.write(
                    self.style.ERROR(
                        f"Failed to synchronize {code}: {e}"
                    )
                )

        # Final report
        self.stdout.write("")
        self.stdout.write("=" * 50)
        self.stdout.write("DaraSMS SYNCHRONIZATION SUMMARY")
        self.stdout.write("=" * 50)

        self.stdout.write(f"Total services received: {len(rates)}")
        self.stdout.write(
            self.style.SUCCESS(f"New services created: {created}")
        )
        self.stdout.write(f"Existing services: {existing}")
        self.stdout.write(f"Service codes updated: {updated}")

        if failed:
            self.stdout.write(
                self.style.ERROR(f"Failed services: {failed}")
            )
        else:
            self.stdout.write(
                self.style.SUCCESS("Failed services: 0")
            )

        self.stdout.write("=" * 50)

        self.stdout.write(
            self.style.SUCCESS("DaraSMS synchronization finished.")
        )
