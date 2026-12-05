"""Dolandırıcılık Kalkanı karar motoru."""

import os

# Mesaj içeriği başka bir dış servise gitmesin: izleme her zaman kapalı.
os.environ["LANGSMITH_TRACING"] = "false"
os.environ["LANGCHAIN_TRACING_V2"] = "false"
