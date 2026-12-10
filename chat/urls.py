from django.urls import path
from . import views

urlpatterns = [
    # user side
    path("support-chat/", views.chat_page, name="support_chat"),
    path("support-chat/send/", views.chat_send, name="support_chat_send"),
    path("support-chat/fetch/", views.chat_fetch, name="support_chat_fetch"),
    # admin side
    path("admin-support/", views.admin_chat_list, name="admin_support_chats"),
    path("admin-support/<int:pk>/", views.admin_chat_detail, name="admin_support_chat"),
    path("admin-support/<int:pk>/reply/", views.admin_chat_reply, name="admin_support_reply"),
    path("admin-support/<int:pk>/fetch/", views.admin_chat_fetch, name="admin_support_fetch"),
    path("admin-support/badge/", views.admin_chat_badge, name="admin_support_badge"),
]