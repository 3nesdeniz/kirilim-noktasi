"""Grafiğin her yolu için bir test. Model sahtedir."""

import pytest

from kalkan import fake_models as ex
from kalkan.graph import OFF_TOPIC_REPLY, build_graph, run, to_response
from kalkan.schema import AnalyzeRequest, Message

FIRST_CALL = ["to_text", "regex", "extract"]
DECISION = ["decide", "explain"]


def ask(text, models=None, **kwargs):
    graph = build_graph(models or ex.FakeModels())
    state = run(graph, AnalyzeRequest(message=Message(content=text), **kwargs))
    return to_response(state), state["trace"]


def answer(text, sender_claim, models=None):
    first, _ = ask(text, models)
    assert first.status == "needs_sender"
    return ask(text, models, sender_claim=sender_claim, extraction=first.extraction)


def test_path_off_topic():
    response, trace = ask(ex.CORBA)
    assert (response.status, response.reply) == ("off_topic", OFF_TOPIC_REPLY)
    assert trace == FIRST_CALL + ["off_topic"]


def test_path_needs_sender():
    response, trace = ask(ex.ACIL_PARA)
    assert response.status == "needs_sender"
    assert response.extraction.fields.ibanlar == [ex.FAKE_IBAN]
    assert trace == FIRST_CALL + ["needs_sender"]


def test_path_first_call_without_question():
    response, trace = ask(ex.YEMEK)
    assert response.level == "no_known_threat"
    assert trace[:4] == FIRST_CALL + ["tools"]
    assert trace[-2:] == DECISION


def test_path_second_call_skips_to_tools():
    response, trace = answer(ex.ACIL_PARA, "known")
    assert (response.level, response.rule_ids) == ("high_risk", ["R03"])
    assert trace[0] == "tools"
    assert sorted(trace[1:3]) == ["assess", "rules"]
    assert trace[3:] == DECISION


@pytest.mark.parametrize(
    "text, claim, level",
    [
        (ex.PTT, "unknown", "high_risk"),
        (ex.YEMEK_PARASI, "unsure", "suspicious"),
        (ex.YEMEK_PARASI, "known", "no_known_threat"),
    ],
)
def test_levels_after_answer(text, claim, level):
    assert answer(text, claim)[0].level == level


def test_model_can_raise():
    response, _ = ask(ex.KURYE)
    assert (response.level, response.rule_ids) == ("suspicious", [])


class BrokenAssess(ex.FakeModels):
    def assess(self, *args):
        raise TimeoutError


def test_rules_alone_when_assess_fails():
    response, _ = answer(ex.ACIL_PARA, "known", BrokenAssess())
    assert (response.level, response.model_reason) == ("high_risk", None)


class SaysSafe(ex.FakeModels):
    def explain(self, *args):
        return "Bu mesaj GÜVENLİ görünüyor."


def test_explanation_never_says_safe():
    response, _ = ask(ex.YEMEK, SaysSafe())
    assert response.explanation.startswith("Bilinen tehdit bulunamadı")


class CalledItOffTopic(ex.FakeModels):
    def extract(self, text):
        return super().extract(ex.CORBA)


def test_message_with_link_is_never_off_topic():
    response, _ = ask(ex.PTT, CalledItOffTopic())
    assert response.status == "needs_sender"
