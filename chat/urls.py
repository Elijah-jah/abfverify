from django.urls import path
from . import views

urlpatterns = [
    path("support-chat/", views.chat_page, name="support_chat"),
    path("support-chat/send/", views.chat_send, name="support_chat_send"),
    path("support-chat/fetch/", views.chat_fetch, name="support_chat_fetch"),
    path("support-chat/badge/", views.user_chat_badge, name="user_support_badge"),
    path("admin-support/", views.admin_chat_list, name="admin_support_chats"),
    path("admin-support/<int:pk>/", views.admin_chat_detail, name="admin_support_chat"),
    path("admin-support/<int:pk>/reply/", views.admin_chat_reply, name="admin_support_reply"),
    path("admin-support/<int:pk>/fetch/", views.admin_chat_fetch, name="admin_support_fetch"),
    path("admin-support/badge/", views.admin_chat_badge, name="admin_support_badge"),
]