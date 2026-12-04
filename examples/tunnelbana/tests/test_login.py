import json
import os
import re
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from xml.etree import ElementTree

import pytest
from playwright.sync_api import expect, sync_playwright

RP = "https://rp.pooo.test:18445"
PROXY = "https://proxy.pooo.test:18443"
IDP = "https://idp.pooo.test:18444"


@pytest.fixture(scope="session")
def browser():
    home = Path(os.environ["CH21_TEST_HOME"])
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            executable_path=os.environ.get("CH21_CHROMIUM"),
            env={**os.environ, "HOME": str(home)},
            args=["--host-resolver-rules=MAP *.pooo.test 127.0.0.1", "--no-proxy-server"],
        )
        yield browser
        browser.close()


@pytest.fixture
def page(browser):
    with browser.new_context() as context:
        yield context.new_page()


def test_federation_metadata(page):
    def fetch(url):
        # SAML metadata may be served as a browser download. Fetch it in origin.
        origin = urlsplit(url)
        page.goto(f"{origin.scheme}://{origin.netloc}/")
        status, body = page.evaluate(
            "async url => { const r = await fetch(url); return [r.status, await r.text()] }", url
        )
        assert status == 200
        return body

    discovery = json.loads(fetch(f"{PROXY}/OIDC/.well-known/openid-configuration"))
    assert discovery["issuer"] == f"{PROXY}/OIDC"
    assert discovery["jwks_uri"] == f"{PROXY}/OIDC/jwks"
    keys = json.loads(fetch(discovery["jwks_uri"]))["keys"]
    assert any(key["kid"] == "ch21-oidc" and key["kty"] == "EC" for key in keys)
    assert all("d" not in key for key in keys)
    metadata = ElementTree.fromstring(fetch(f"{IDP}/idp/metadata"))
    assert metadata.attrib["entityID"] == f"{IDP}/idp/metadata"
    assert any(e.get("Location") == f"{IDP}/idp/sso/"
               for e in metadata.findall(".//{*}SingleSignOnService"))
    sp = ElementTree.fromstring(fetch(f"{PROXY}/Saml2/metadata"))
    assert sp.attrib["entityID"] == f"{PROXY}/Saml2"
    assert any(e.get("Location") == f"{PROXY}/Saml2/acs"
               for e in sp.findall(".//{*}AssertionConsumerService"))


def start_login(page):
    page.goto(RP)
    page.get_by_role("link", name="Sign in").click()
    expect(page).to_have_url(re.compile(r"^https://idp\.pooo\.test:18444/"))
    page.get_by_label("Username or email").fill("learner")


def test_login_and_rp_logout(page):
    # Record boundary crossings, never assertion bodies, tokens or callback URLs.
    hops = []

    def record(request):
        url = urlsplit(request.url)
        if request.is_navigation_request():
            hops.append((url.hostname, url.path, request.method, set(parse_qs(url.query))))

    page.on("request", record)
    start_login(page)
    password = (Path(os.environ["CH21_TEST_HOME"]) / "password").read_text().strip()
    page.get_by_label("Password", exact=True).fill(password)
    page.get_by_role("button", name="Sign in").click()
    expect(page).to_have_url(f"{RP}/account")
    expect(page.get_by_role("heading", name="Signed in")).to_be_visible()
    expect(page.get_by_text("Email: learner@pooo.test", exact=True)).to_be_visible()
    expect(page.get_by_text(re.compile(r"^Subject: .+"))).to_be_visible()
    assert any(host == "idp.pooo.test" and "SAMLRequest" in keys for host, _, _, keys in hops)
    assert any((host, path, method) == ("proxy.pooo.test", "/Saml2/acs", "POST")
               for host, path, method, _ in hops)
    assert any(host == "rp.pooo.test" and path == "/authorize" and {"state", "code"} <= keys
               for host, path, _, keys in hops)
    page.get_by_role("link", name="Sign out").click()
    expect(page.get_by_role("link", name="Sign in")).to_be_visible()
    assert page.goto(f"{RP}/account").status == 401


def test_wrong_password(page):
    start_login(page)
    page.get_by_label("Password", exact=True).fill("deliberately-wrong-lab-password")
    page.get_by_role("button", name="Sign in").click()
    expect(page.get_by_text("Invalid username or password.")).to_be_visible()
    assert page.goto(f"{RP}/account").status == 401


def test_unsolicited_callback(page):
    assert page.goto(f"{RP}/account").status == 401
    assert page.goto(f"{RP}/authorize?code=unissued&state=unrelated").status == 401
    assert page.goto(f"{RP}/account").status == 401
