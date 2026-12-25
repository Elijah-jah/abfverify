from django.urls import path, include
from . import views

app_name = "devices"

urlpatterns = [
    path("devices/", include("devices.urls")),
    path(
        "<int:device_id>/remove/",
        views.remove_device,
        name="remove_device",
    ),
    path(
        "logout-others/",
        views.logout_other_devices,
        name="logout_other_devices",
    ),
]