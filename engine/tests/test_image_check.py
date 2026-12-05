"""Fotoğraf kontrolü (image_check): ayrı modelin yargısı. Ağ yok; gerçek model çağrılmaz."""

import json
from pathlib import Path

import httpx
import pytest

from kalkan import fake_models as ex
from kalkan import prompts
from kalkan.config import Settings
from kalkan.graph import analyze, build_graph
from kalkan.models import ModelConfigError
from kalkan.openrouter_models import OpenRouterModels
from kalkan.schema import AnalyzeRequest, Message, Transcript


class Models(ex.FakeModels):
    """Görsel okuma ve fotoğraf kontrolü sahtedir; içerik, görüntüde okunan yazı sayılır."""

    def __init__(self, verdict="ai", reader_says=False):
        self.verdict, self.reader_says, self.checks = verdict, reader_says, 0

    def to_text(self, message):
        text = "" if message.content == "yazisiz" else message.content
        return Transcript(text=text, yapay_gorsel=self.reader_says)

    def image_verdict(self, message):
        self.checks += 1
        if isinstance(self.verdict, Exception):
            raise self.verdict
        return self.verdict


def run(models, content=ex.YEMEK, kind="image", check=True, **extra):
    request = AnalyzeRequest(message=Message(type=kind, content=content), image_check=check, **extra)
    return analyze(build_graph(models), request)


@pytest.mark.parametrize("verdict, guess", [("ai", True), ("real", False), ("unsure", False)])
def test_verdict_replaces_the_readers_guess(verdict, guess):
    for reader_says in (True, False):
        response = run(Models(verdict, reader_says))
        assert (response.ai_image_guess, response.ai_image_failed) == (guess, False)


@pytest.mark.parametrize("error", [RuntimeError("zaman aşımı"), ModelConfigError("sağlayıcı yok"), KeyError("verdict")])
def test_failed_check_is_reported_and_does_not_stop_the_main_check(error):
    response = run(Models(error, reader_says=True))
    plain = run(Models("real"), check=False)

    assert (response.ai_image_guess, response.ai_image_failed) == (False, True)
    ignored = {"ai_image_guess", "ai_image_failed", "extraction"}
    assert response.model_dump(exclude=ignored) == plain.model_dump(exclude=ignored)


def test_without_image_check_nothing_changes():
    models = Models("real", reader_says=True)

    response = run(models, check=False)

    assert (models.checks, response.ai_image_guess, response.ai_image_failed) == (0, True, False)


@pytest.mark.parametrize("kind", ["text", "voice"])
def test_only_pictures_are_checked(kind):
    models = Models("ai")

    response = run(models, kind=kind)

    assert (models.checks, response.ai_image_guess, response.ai_image_failed) == (0, False, False)


@pytest.mark.parametrize(
    "content, status",
    [("yazisiz", "unreadable"), (ex.CORBA, "off_topic"), (ex.YEMEK, "done"), (ex.ACIL_PARA, "needs_sender")],
)
def test_both_fields_are_returned_on_every_status(content, status):
    flagged = run(Models("ai"), content)
    broken = run(Models(RuntimeError()), content)

    assert (flagged.status, flagged.ai_image_guess, flagged.ai_image_failed) == (status, True, False)
    assert (broken.status, broken.ai_image_guess, broken.ai_image_failed) == (status, False, True)


@pytest.mark.parametrize("verdict", ["ai", RuntimeError()])
def test_second_call_keeps_the_result_without_checking_again(verdict):
    first = run(Models(verdict), ex.ACIL_PARA)
    models = Models("real")

    second = run(models, ex.ACIL_PARA, extraction=first.extraction, sender_claim="known")

    assert models.checks == 0
    assert (second.status, second.ai_image_guess, second.ai_image_failed) == (
        "done", first.ai_image_guess, first.ai_image_failed)


# ---- gönderilen istek: denendiği biçimde kalmalı


def real_models(reply, privacy="strict", status=200):
    sent = []

    def handler(request):
        sent.append((str(request.url), json.loads(request.content)))
        return httpx.Response(status, json={"choices": [{"message": {"content": reply}}]})

    settings = Settings(
        api_key="sahte", base_url="https://openrouter.test/api/v1", local_model=False, model="okuyucu",
        stt_model="ses", privacy=privacy, provider="sabit", virustotal_api_key=None, signals_api_url=None,
        model_cap="high_risk", cache_dir=Path("."),
    )
    return OpenRouterModels(settings, httpx.Client(transport=httpx.MockTransport(handler))), sent


PICTURE = Message(type="image", content="QUJD", mime_type="image/png")


def test_request_is_sent_exactly_as_it_was_measured():
    models, sent = real_models('```json\n{"verdict":"ai","confidence":85,"reason":"bozuk yazı"}\n```')

    assert models.image_verdict(PICTURE) == "ai"

    url, body = sent[0]
    assert url == "https://openrouter.test/api/v1/chat/completions"
    assert set(body) == {"model", "messages", "max_tokens", "provider"}
    assert (body["model"], body["max_tokens"]) == ("meta/muse-wonder", 1500)
    assert body["provider"] == {"data_collection": "deny", "zdr": True}
    assert body["messages"] == [{"role": "user", "content": [
        {"type": "text", "text": prompts.IMAGE_CHECK},
        {"type": "image_url", "image_url": {"url": "data:image/png;base64,QUJD"}},
    ]}]


def test_plain_json_is_accepted_and_demo_setting_sends_no_provider():
    models, sent = real_models('{"verdict":"real","confidence":60,"reason":"x"}', privacy="off")

    assert models.image_verdict(PICTURE) == "real"
    assert "provider" not in sent[0][1]


@pytest.mark.parametrize("reply", ["", None, "yapay zeka olabilir", '{"verdict":"fake"}', '["ai"]'])
def test_unreadable_reply_is_a_failure_not_a_verdict(reply):
    models, _ = real_models(reply)

    response = run_with_reader(models)

    assert (response.ai_image_guess, response.ai_image_failed) == (False, True)


def test_rejected_provider_is_a_failure_of_this_check_only():
    models, sent = real_models("", status=404)

    response = run_with_reader(models)

    assert (response.status, response.ai_image_failed, len(sent)) == ("done", True, 2)


def run_with_reader(real):
    """Asıl kontrol sahte, yalnızca fotoğraf kontrolü gerçek istemciden geçer."""
    stub = Models()
    stub.image_verdict = real.image_verdict
    return run(stub)
