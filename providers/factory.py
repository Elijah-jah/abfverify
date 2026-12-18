
from providers.darasms import DaraSMSProvider
from providers.smsbower import SMSBowerProvider

# Accept both server names and provider names.
# Existing orders may still contain the old provider name.
ALIASES = {
    "server1": "server1",
    "smsbower": "server1",
    "server2": "server2",
    "darasms": "server2",
    "dara": "server2",

    # Backward compatibility with existing orders/configuration
    "daisysms": "server2",
    "daisy": "server2",
}


def get_provider(server="server2"):
    """
    Servers:
    - server1 / smsbower: SMSBower
    - server2 / darasms: DaraSMS

    Old DaisySMS names are retained as aliases for compatibility.
    """

    key = ALIASES.get(str(server or "server2").strip().lower())

    if key is None:
        raise ValueError(f"Unsupported server/provider: {server}")

    if key == "server1":
        # SMSBower reads SMSBOWER_API_KEY from settings itself.
        return SMSBowerProvider()

    from django.conf import settings

    api_key = getattr(settings, "DARASMS_API_KEY", "")

    if not api_key:
        raise ValueError(
            "DARASMS_API_KEY is missing from Django settings."
        )

    return DaraSMSProvider(api_key=api_key)
