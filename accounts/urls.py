from django.urls import path, include
from . import views

urlpatterns = [
    path("devices/", include("devices.urls")),
    path("login/", views.login_view, name="login"),
    path("register/", views.register_view, name="register"),
    path("logout/", views.logout_view, name="logout"),
    path("dashboard/", views.dashboard, name="dashboard"),
    path("wallet/", views.wallet_view, name="wallet"),
    path("orders/", views.orders_view, name="orders"),
    path("sms/", views.sms_view, name="sms"),
    path("settings/", views.settings_view, name="settings"),
    path("transactions/", views.transactions_page, name="transactions"),
    path("forgot-password/", views.forgot_password_view, name="forgot_password"),
    path("change-password/", views.change_password_view, name="change_password"),
    path("cancel-order/", views.cancel_order_view, name="cancel_order"),
    path("privacy-policy/", views.privacy_policy, name="privacy_policy"),
    path("terms-of-service/", views.terms_of_service, name="terms_of_service"),
    path('dismiss-notice/', views.dismiss_notice, name='dismiss_notice'),
    path('dismiss-sms-notice/', views.dismiss_sms_notice, name='dismiss_sms_notice'),
    path('429/', views.ratelimited_error, name='ratelimit_error'),
    path('password-reset/', views.forgot_password_view, name='password_reset'),
    path('password-reset/done/', views.reset_email_sent_view, name='password_reset_done'),
    path('password-reset-confirm/<uidb64>/<token>/', views.reset_password_confirm_view, name='password_reset_confirm'),
    path('password-reset-complete/', views.reset_password_complete_view, name='password_reset_complete'),
]