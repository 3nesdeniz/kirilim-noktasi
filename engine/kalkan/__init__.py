"""Dolandırıcılık Kalkanı karar motoru."""

import logging
import os

# Mesaj içeriği başka bir dış servise gitmesin: izleme her zaman kapalı.
os.environ["LANGSMITH_TRACING"] = "false"
os.environ["LANGCHAIN_TRACING_V2"] = "false"

# httpx her giden isteği adresiyle birlikte INFO olarak loglar: gezilen alan adı (web koruması), linkteki alan adı
# ve VirusTotal sorgusu loga girerdi. Kök log düzeyi ne olursa olsun yalnızca uyarı ve hata yazılır.
for _name in ("httpx", "httpcore"):
    logging.getLogger(_name).setLevel(logging.WARNING)
