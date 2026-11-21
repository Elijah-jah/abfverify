import django.db.models.deletion
from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("gifts", "0004_giftgroup_sizes"),
    ]

    operations = [
        migrations.CreateModel(
            name="GiftOrderReceipt",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("image", models.ImageField(max_length=255, upload_to="gifts/receipts/%Y/%m/")),
                ("uploaded_at", models.DateTimeField(auto_now_add=True)),
                ("order", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="receipts", to="gifts.giftorder")),
            ],
            options={
                "verbose_name": "Order receipt",
                "verbose_name_plural": "Order receipts",
                "ordering": ["id"],
            },
        ),
    ]
