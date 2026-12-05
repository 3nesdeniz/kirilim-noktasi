import pytest

from sorgu import normalize

IBAN = "TR360000000000000000000101"


def test_iban_spellings_become_one_form():
    assert normalize.canonical("iban", "tr36 0000 0000 0000 0000 0001 01") == IBAN
    assert normalize.canonical("iban", "TR36-0000-0000-0000-0000-0001-01") == IBAN


@pytest.mark.parametrize("value", ["", "TR11 1111", "TR370000000000000000000101", "DE89370400440532013000", "abc"])
def test_invalid_iban_is_rejected(value):
    assert normalize.canonical("iban", value) is None


def test_mask_never_shows_the_middle():
    masked = normalize.mask_iban("tr36 0000 0000 0000 0000 0001 01")
    assert masked == "TR36 •••• 01"
    assert "0000" not in masked


@pytest.mark.parametrize(
    "value",
    ["0555 000 00 07", "+90 555 000 00 07", "905550000007", "0090 555 000 0007", "(0555) 000-00-07"],
)
def test_phone_spellings_become_one_form(value):
    assert normalize.canonical("phone", value) == "+905550000007"


@pytest.mark.parametrize("value", ["", "123", "0555 000", "abc"])
def test_invalid_phone_is_rejected(value):
    assert normalize.canonical("phone", value) is None


@pytest.mark.parametrize(
    "value",
    ["https://www.sgk-ikramiye.example/giris?x=1", "WWW.SGK-IKRAMIYE.EXAMPLE", "sgk-ikramiye.example/a", "http://sgk-ikramiye.example:8080"],
)
def test_domain_spellings_become_one_form(value):
    assert normalize.canonical("domain", value) == "sgk-ikramiye.example"


@pytest.mark.parametrize("value", ["", "   ", "localhost", "merhaba"])
def test_invalid_domain_is_rejected(value):
    assert normalize.canonical("domain", value) is None


def test_unknown_kind_is_rejected():
    assert normalize.canonical("kart", "4111") is None
