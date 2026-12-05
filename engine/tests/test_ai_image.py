"""Yapay zeka görseli tahmini: her durumda taşınır, seviyeyi ve gerekçeleri değiştirmez."""

import pytest

from kalkan import fake_models as ex
from kalkan.graph import analyze, build_graph
from kalkan.schema import AnalyzeRequest, Message, Transcript


class Vision(ex.FakeModels):
    """Görsel adımı sahtedir: içerik, görüntüde okunan yazı sayılır."""

    def __init__(self, fake_picture: bool, hidden_address: bool = False):
        self.fake_picture, self.hidden_address = fake_picture, hidden_address

    def to_text(self, message: Message) -> Transcript:
        return Transcript(
            text="" if message.content == "yazisiz" else message.content,
            yapay_gorsel=self.fake_picture,
            adres_gorunmuyor=self.hidden_address,
        )


def run(content, kind="image", models=None, **extra):
    models = models or Vision(fake_picture=True)
    request = AnalyzeRequest(message=Message(type=kind, content=content), **extra)
    return analyze(build_graph(models), request)


@pytest.mark.parametrize(
    "content, status",
    [("yazisiz", "unreadable"), (ex.CORBA, "off_topic"), (ex.YEMEK, "done"), (ex.ACIL_PARA, "needs_sender")],
)
def test_guess_is_returned_on_every_status(content, status):
    response = run(content)
    assert (response.status, response.ai_image_guess) == (status, True)
    assert run(content, models=Vision(fake_picture=False)).ai_image_guess is False


def test_guess_is_returned_when_the_address_is_hidden():
    response = run(ex.YEMEK, models=Vision(fake_picture=True, hidden_address=True))
    assert (response.status, response.ai_image_guess) == ("needs_address", True)


def test_guess_survives_the_second_call():
    first = run(ex.ACIL_PARA)
    assert first.extraction.ai_image_guess is True

    # 2. çağrı görsel adımını atlar: model burada "hayır" dese de ilk tahmin korunur.
    second = run(ex.ACIL_PARA, models=Vision(fake_picture=False), extraction=first.extraction, sender_claim="known")

    assert (second.status, second.ai_image_guess) == ("done", True)


@pytest.mark.parametrize("content, claim", [(ex.ACIL_PARA, "known"), (ex.PTT, "unknown"), (ex.YEMEK, "unsure")])
def test_guess_changes_nothing_else(content, claim):
    ignored = {"ai_image_guess", "extraction"}
    with_guess = run(content, sender_claim=claim)
    without = run(content, models=Vision(fake_picture=False), sender_claim=claim)

    assert with_guess.model_dump(exclude=ignored) == without.model_dump(exclude=ignored)


def test_models_note_is_asked_before_the_decision_and_never_leaves_the_engine():
    fields = list(Transcript.model_fields)
    assert fields.index("gorsel_ipuclari") < fields.index("yapay_gorsel")

    class Noting(ex.FakeModels):
        def to_text(self, message):
            return Transcript(text=message.content, yapay_gorsel=True, gorsel_ipuclari="IPUCU-NOTU")

    for content, extra in ((ex.ACIL_PARA, {}), (ex.YEMEK, {}), (ex.ACIL_PARA, {"sender_claim": "known"})):
        assert "IPUCU" not in run(content, models=Noting(), **extra).model_dump_json()


def test_only_pictures_can_be_flagged():
    assert run(ex.YEMEK, kind="voice").ai_image_guess is False
    assert run(ex.YEMEK, kind="text").ai_image_guess is False
    bundle = run(ex.ACIL_PARA).extraction
    assert run(ex.ACIL_PARA, kind="text", extraction=bundle, sender_claim="known").ai_image_guess is False


@pytest.mark.parametrize("kind", ["image", "voice"])
def test_failed_read_is_marked_as_failed_not_as_checked(kind):
    class Broken(ex.FakeModels):
        def to_text(self, message):
            raise RuntimeError("model yok")

    response = run(ex.YEMEK, kind=kind, models=Broken())

    assert (response.status, response.ai_image_guess, response.model_failed) == ("unreadable", False, True)


def test_picture_that_was_read_but_has_no_text_is_not_a_failure():
    response = run("yazisiz", models=Vision(fake_picture=False))

    assert (response.status, response.model_failed) == ("unreadable", False)
