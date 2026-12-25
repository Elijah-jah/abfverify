from datetime import timedelta

from django.utils import timezone

from .models import UserDevice


def get_device_details(user_agent):
    ua = (user_agent or "").lower()

    # Operating system
    if "windows" in ua:
        operating_system = "Windows"
    elif "iphone" in ua:
        operating_system = "iOS"
    elif "ipad" in ua:
        operating_system = "iPadOS"
    elif "android" in ua:
        operating_system = "Android"
    elif "mac os" in ua or "macintosh" in ua:
        operating_system = "macOS"
    elif "linux" in ua:
        operating_system = "Linux"
    else:
        operating_system = "Unknown OS"

    # Browser
    if "edg/" in ua:
        browser = "Microsoft Edge"
    elif "opr/" in ua or "opera" in ua:
        browser = "Opera"
    elif "firefox/" in ua:
        browser = "Firefox"
    elif "chrome/" in ua and "chromium" not in ua:
        browser = "Google Chrome"
    elif "safari/" in ua and "chrome/" not in ua:
        browser = "Safari"
    else:
        browser = "Unknown Browser"

    # Device type
    if "ipad" in ua:
        device_name = "iPad"
    elif "iphone" in ua:
        device_name = "iPhone"
    elif "android" in ua:
        device_name = "Android Device"
    elif "mobile" in ua:
        device_name = "Mobile Device"
    else:
        device_name = "Desktop Computer"

    return device_name, browser, operating_system


class DeviceTrackingMiddleware:

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        response = self.get_response(request)

        if (
            request.user.is_authenticated
            and request.session.session_key
        ):
            self.track_device(request)

        return response

    def track_device(self, request):
        user_agent = request.META.get("HTTP_USER_AGENT", "")

        device_name, browser, operating_system = (
            get_device_details(user_agent)
        )

        forwarded_for = request.META.get("HTTP_X_FORWARDED_FOR")

        if forwarded_for:
            ip_address = forwarded_for.split(",")[0].strip()
        else:
            ip_address = request.META.get("REMOTE_ADDR")

        session_key = request.session.session_key

        device, created = UserDevice.objects.get_or_create(
            session_key=session_key,
            defaults={
                "user": request.user,
                "device_name": device_name,
                "browser": browser,
                "operating_system": operating_system,
                "ip_address": ip_address,
                "user_agent": user_agent,
            },
        )

        if not created and device.user_id == request.user.pk:
            # Reduce unnecessary database writes.
            if device.last_active < timezone.now() - timedelta(minutes=5):
                UserDevice.objects.filter(pk=device.pk).update(
                    device_name=device_name,
                    browser=browser,
                    operating_system=operating_system,
                    ip_address=ip_address,
                    user_agent=user_agent,
                    last_active=timezone.now(),
                )