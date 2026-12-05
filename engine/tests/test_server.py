"""HTTP ucu: iki aşamalı sözleşme ve hata davranışı. Model sahtedir."""

import pytest
from fastapi.testclient import TestClient

from kalkan import fake_models as ex
from kalkan.graph import OFF_TOPIC_REPLY, analyze, build_graph
from kalkan.models import ModelConfigError
from kalkan.server import create_app


class FakeEngine:
    def __init__(self):
        self.graph = build_graph(ex.FakeModels())

    def analyze(self, request):
        return analyze(self.graph, request)


class BrokenEngine:
    def analyze(self, request):
        raise ModelConfigError("anahtar hatalı")


@pytest.fixture
def client():
    with TestClient(create_app(FakeEngine())) as c:
        yield c


def post(client, text, **extra):
    return client.post("/analyze", json={"message": {"content": text}, **extra})


def test_health(client):
    assert client.get("/health").json() == {"status": "ok"}


def test_two_step_contract(client):
    first = post(client, ex.ACIL_PARA)
    assert first.status_code == 200
    body = first.json()
    assert body["status"] == "needs_sender"
    assert body["extraction"]["fields"]["ibanlar"] == [ex.FAKE_IBAN]

    second = post(client, ex.ACIL_PARA, extraction=body["extraction"], sender_claim="known")
    done = second.json()
    assert done["status"] == "done"
    assert done["level"] == "high_risk"
    assert done["rule_ids"] == ["R03"]
    assert done["explanation"]


def test_no_question_returns_done_on_first_call(client):
    body = post(client, ex.YEMEK).json()
    assert body["status"] == "done"
    assert body["level"] == "no_known_threat"


def test_off_topic(client):
    body = post(client, ex.CORBA).json()
    assert (body["status"], body["reply"]) == ("off_topic", OFF_TOPIC_REPLY)


def test_never_says_safe(client):
    for text in (ex.YEMEK, ex.KURYE, ex.PTT):
        body = post(client, text, sender_claim="unknown").json()
        assert body["status"] == "done"
        assert "güvenli" not in (body["explanation"] or "").lower().replace("güvenlik", "")


def test_invalid_request_is_422(client):
    assert client.post("/analyze", json={}).status_code == 422
    assert post(client, "x", sender_claim="belki").status_code == 422


def test_config_error_is_503_not_a_verdict():
    with TestClient(create_app(BrokenEngine())) as c:
        response = post(c, "merhaba")
    assert response.status_code == 503
    assert response.json()["error"] == "model_config"
