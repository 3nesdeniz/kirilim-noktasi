"""Web koruması: tarayıcıda açılan alan adının kontrolü (Android erişilebilirlik hizmeti).

Her gezilen adres buradan geçtiği için dar tutulur:
  - Yalnızca USOM listesi ve yerel taklit mantığı. Model, VirusTotal, web araması ve senaryo kartı yok.
  - Alan adı loglanmaz, saklanmaz ve hiçbir sinyal listesine ya da sayaca girmez; cevapta geri yazılmaz.
  - İç ağ adresleri, IP'ler ve resmî alan adları USOM'a sorulmaz.

Taklit denetimi `tools.imitates` değildir: o, "PTT'den geldi" diyen bir mesajın linki için yazıldı ve
gezilen sıradan adreslerin yarısını işaretler (gov.uk, irs.gov, concepttech.com, turkiyegazetesi.com.tr).
USOM'daki adlara benzerlik de kullanılmaz: gerçek markalar listede klon taşıdığı için yalnızca
VirusTotal'in popülerlik bilgisiyle elenebiliyor (docs/mimari.md, bölüm 6).
"""

import ipaddress
import re

from .hosts import host_of, registrable_domain
from .tools import _FOLD, is_official
from .usom import UsomClient

# Taklit edilen kurumlar: anahtar adın içinde geçen sözcük, değer cevapta yazılan kurum adı.
BRANDS = {"ptt": "PTT", "edevlet": "e-Devlet", "hgs": "HGS"}
# Marka tek başına ya da bu sözcüklerden biriyle birlikte geçerse taklit sayılır ("pttkargo", "edevletgiris").
# "hgsolutions" ya da "concepttech" gibi sıradan adlar böylece işaretlenmez.
LURE_WORDS = {
    "kargo", "takip", "gonderi", "odeme", "ceza", "borc", "giris", "bilgi", "iade", "teslimat", "paket",
    "mobil", "online", "hizmet", "sorgu", "guncelle", "dogrula", "destek", "musteri", "hesap", "yardim",
}
LOCAL_SUFFIXES = (".local", ".localhost", ".lan", ".internal", ".home.arpa", ".intranet")


class CheckUnavailable(Exception):
    """USOM yanıt vermedi ve yerel mantık da bir şey bulmadı: bu bir karar değil, arızadır."""


def is_public_name(host: str) -> bool:
    """İç ağ adı, tek etiketli ad ya da IP olmayan, dışarı sorulabilecek alan adı."""
    if "." not in host or host.endswith(LOCAL_SUFFIXES):
        return False
    try:
        ipaddress.ip_address(host.strip("[]"))
    except ValueError:
        return True
    return False


def _tokens(host: str) -> list[str]:
    """Adın kendisini oluşturan sözcükler; uzantı (.com, .com.tr, .gov) hariç."""
    labels = []
    for label in host.split("."):
        if label.startswith("xn--"):
            try:
                label = label.encode("ascii").decode("idna")
            except UnicodeError:
                pass
        labels.append(label)
    name = ".".join(labels).lower().replace("̇", "").translate(_FOLD)
    suffix = len(registrable_domain(name).split(".")) - 1
    left = name.split(".")[: -suffix or None]
    return [token for token in re.split(r"[-_.]+", ".".join(left)) if token]


def imitated_institution(host: str) -> tuple[bool, str | None]:
    """(resmî bir kurumu taklit ediyor mu, kurum adı ya da bilinmiyorsa None)."""
    tokens = _tokens(host)
    joined = tokens + [a + b for a, b in zip(tokens, tokens[1:])]  # "e-devlet" -> "edevlet"
    for word, institution in BRANDS.items():
        for part in joined:
            rest_after, rest_before = part[len(word):], part[: -len(word)]
            if part == word or (
                (part.startswith(word) and rest_after in LURE_WORDS)
                or (part.endswith(word) and rest_before in LURE_WORDS)
            ):
                return True, institution
    # turkiye.gov.tr taklidi: "gov" ile "tr" ya da "turkiye" birlikte. Tek başına gov.uk, irs.gov taklit değildir.
    if "gov" in tokens and ("tr" in tokens or "turkiye" in tokens) or {"govtr", "turkiyegov"} & set(joined):
        return True, "e-Devlet" if "turkiye" in tokens or "turkiyegov" in joined else None
    return False, None


def check_domain(domain: str, usom: UsomClient | None, demo_listed: frozenset[str] = frozenset()) -> dict:
    """{"flagged": bool, "kind": "listed" | "similar" | None, "institution": str | None}.

    Zararlı listedeyse "listed" (öncelikli), yalnızca taklit ediyorsa "similar".
    USOM'a ulaşılamadıysa ve taklit de yoksa CheckUnavailable: asla tahminle "flagged" ya da "temiz" denmez.
    demo_listed (DEMO_USOM_DOMAINS) yalnızca demo içindir: bu adlar USOM'a sorulmadan "listed" döner.
    """
    host = host_of(domain)
    clear = {"flagged": False, "kind": None, "institution": None}
    if not host or not is_public_name(host) or is_official(host):
        return clear

    imitated, institution = imitated_institution(host)
    if host in demo_listed or registrable_domain(host) in demo_listed:
        return {"flagged": True, "kind": "listed", "institution": institution}
    listed = usom.match(host)[0] if usom else None
    if listed:
        return {"flagged": True, "kind": "listed", "institution": institution}
    if imitated:
        return {"flagged": True, "kind": "similar", "institution": institution}
    if listed is None:
        raise CheckUnavailable
    return clear
