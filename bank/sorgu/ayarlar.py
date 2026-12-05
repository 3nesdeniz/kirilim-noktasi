"""Ortam ayarları. Anahtarlar `.env` ya da ortam değişkeninden gelir.

Aşağıdaki varsayılan anahtarlar yalnızca yerel demo içindir; gerçek bankada her banka için ayrı,
rastgele üretilmiş anahtar kullanılır.
"""

import os
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

DEMO_HASH_KEY = "demo-hash-anahtari-ornek-banka"
DEMO_SIGNING_KEY = "demo-imza-anahtari-ornek-banka"


@dataclass(frozen=True)
class Settings:
    bank_id: str = "ornek-banka"
    hash_key: bytes = DEMO_HASH_KEY.encode()
    signing_key: bytes = DEMO_SIGNING_KEY.encode()
    list_path: Path = ROOT / "data" / "liste.json"
    demo: bool = False  # demo örnekleri ve temsilî ekran yardımcıları
    demo_examples_path: Path = ROOT / "data" / "demo_ornekler.json"

    @classmethod
    def from_env(cls) -> "Settings":
        env = os.environ.get
        return cls(
            bank_id=env("BANK_ID", cls.bank_id),
            hash_key=env("BANK_HASH_KEY", DEMO_HASH_KEY).encode(),
            signing_key=env("BANK_SIGNING_KEY", DEMO_SIGNING_KEY).encode(),
            list_path=Path(env("LISTE_YOLU", str(cls.list_path))),
            demo=env("BANK_DEMO", "0") == "1",
        )
