from datetime import timedelta
from pathlib import Path

from cachelib import SimpleCache
from flask import Flask, abort, g, render_template_string, session
from flask_oidc import OpenIDConnect
from flask_session import Session

app = Flask(__name__)
app.config.update(
    SECRET_KEY=Path("/lab/session.key").read_text().strip(),
    TRUSTED_HOSTS=["rp.pooo.test"],
    SESSION_TYPE="cachelib",
    SESSION_CACHELIB=SimpleCache(default_timeout=900),
    SESSION_COOKIE_NAME="__Host-ch21-rp",
    SESSION_COOKIE_SECURE=True,
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",
    PERMANENT_SESSION_LIFETIME=timedelta(minutes=15),
    OIDC_CLIENT_SECRETS={
        "web": {
            "issuer": "https://proxy.pooo.test:18443/OIDC",
            "client_id": "ch21-flask",
            "client_secret": Path("/lab/client.secret").read_text().strip(),
        }
    },
    OIDC_INTROSPECTION_AUTH_METHOD="client_secret_basic",
    OIDC_SCOPES="openid email",
)
# A single worker owns the in-memory sessions. Tokens never enter the browser cookie.
Session(app)
OpenIDConnect(app)


@app.get("/")
def index():
    if g.oidc_user.logged_in:
        return '<a href="/account">My account</a> <a href="/logout">Sign out</a>'
    return '<a href="/login?next=https://rp.pooo.test:18445/account">Sign in</a>'


@app.get("/account")
def account():
    if not g.oidc_user.logged_in:
        abort(401)
    profile = g.oidc_user.profile
    # Bind UserInfo to the subject Authlib verified in the ID token.
    claims = session["oidc_auth_token"].get("userinfo", {})
    if not claims.get("sub") or claims["sub"] != profile.get("sub"):
        session.clear()
        abort(401)
    return render_template_string(
        "<h1>Signed in</h1><p>Email: {{ email }}</p><p>Subject: {{ sub }}</p>"
        '<a href="/logout">Sign out</a>',
        email=profile["email"],
        sub=profile["sub"],
    )
