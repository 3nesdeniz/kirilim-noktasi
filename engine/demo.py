"""Karar ağacının yollarını sahte modelle gezer. PyCharm'da sağ tık → Run."""

from kalkan import fake_models as ex
from kalkan.graph import build_graph, run, to_response
from kalkan.schema import AnalyzeRequest, Message

graph = build_graph(ex.FakeModels())


def show(title: str, request: AnalyzeRequest):
    state = run(graph, request)
    response = to_response(state)
    print(f"\n=== {title}")
    print(f"mesaj : {request.message.content}")
    if request.sender_claim:
        print(f"cevap : {request.sender_claim}")
    print(f"yol   : {' → '.join(state['trace'])}")
    result = response.level or response.status
    print(f"sonuç : {result}  {response.rule_ids or ''}")
    if response.explanation or response.reply:
        print(f"metin : {response.explanation or response.reply}")
    return response


def check(title: str, text: str, sender_claim: str | None = None):
    """1. çağrı; motor gönderen sorarsa 2. çağrıyı da yapar (.NET'in yapacağı iş)."""
    request = AnalyzeRequest(message=Message(content=text))
    first = show(title, request)
    if first.status == "needs_sender" and sender_claim:
        second = request.model_copy(update={"extraction": first.extraction, "sender_claim": sender_claim})
        show(f"{title} (2. çağrı)", second)


if __name__ == "__main__":
    check("Yol 1: bota soru", ex.CORBA)
    check("Yol 3: soru gerekmiyor", ex.YEMEK)
    check("Yol 2 + 4: tanıdık, acil para", ex.ACIL_PARA, "known")
    check("Taklit link", ex.PTT, "unknown")
    check("Model yükseltir", ex.KURYE)
    check("Emin değilim", ex.YEMEK_PARASI, "unsure")
    check("Aynı mesaj, tanıdık", ex.YEMEK_PARASI, "known")
