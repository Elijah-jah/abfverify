
"""Site-wide branding and admin dashboard statistics."""

from .models import SiteSettings


def site_settings(request):
    return {"site_settings": SiteSettings.load()}


def admin_home_stats(request):
    """Statistics for the staff admin dashboard."""

    if not request.user.is_authenticated or not request.user.is_staff:
        return {}

    from django.contrib.auth import get_user_model
    from wallet.models import Wallet, Transaction

    User = get_user_model()

    return {
        "admin_home_stats": {
            "users_total": User.objects.count(),

            "pocketfi_wallets_total": Wallet.objects.filter(
                virtual_account_number__isnull=False
            ).exclude(
                virtual_account_number=""
            ).count(),

            "crypto_wallets_total": Wallet.objects.filter(
                crypto_address__isnull=False
            ).exclude(
                crypto_address=""
            ).count(),

            "transactions_total": Transaction.objects.count(),
        }
    }
