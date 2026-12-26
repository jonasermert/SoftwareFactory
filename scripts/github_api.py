"""GitHub.com client for the desktop application. No secrets in command lines."""
import hashlib
import json
import os
import re
import subprocess
import time
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import build_opener, HTTPRedirectHandler, Request

LOGIN = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}", re.ASCII)
DEVICE_URL = "https://github.com/login/device"


class Problem(Exception):
    """Only these short error codes may cross the desktop bridge."""


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def fetch(url, token=None, form=None, graphql=None):
    headers = {"Accept": "application/json", "User-Agent": "SoftwareFactory-Desktop"}
    if token:
        headers["Authorization"] = "Bearer " + token
    data = urlencode(form).encode() if form else None
    if graphql:
        data = json.dumps(graphql).encode()
        headers["Content-Type"] = "application/json"
    try:
        with build_opener(NoRedirect()).open(Request(url, data=data, headers=headers), timeout=12) as res:
            return json.loads(res.read(32 * 1024 * 1024))
    except HTTPError as exc:
        if exc.code == 403 and exc.headers.get("X-RateLimit-Remaining") != "0":
            message = exc.read(2048).lower()
            if b"rate limit" not in message and not exc.headers.get("Retry after"):
                raise Problem("missing") from None
        raise Problem({401: "login", 403: "limited", 429: "limited",
                       404: "missing", 409: "empty"}.get(exc.code, "network")) from None
    except (ValueError, OSError):
        raise Problem("network") from None


class Vault:
    def __init__(self, path):
        key = hashlib.sha256(os.path.normcase(str(path.resolve())).encode()).hexdigest()
        self.target = "SoftwareFactory/GitHub/" + key

    def token(self, operation, value=None):
        try:
            import win32cred as cred
            if operation == "save":
                cred.CredWrite({"Type": cred.CRED_TYPE_GENERIC, "TargetName": self.target,
                                "UserName": "GitHub", "CredentialBlob": value.encode("utf-16-le"),
                                "Persist": cred.CRED_PERSIST_LOCAL_MACHINE}, 0)
            elif operation == "delete":
                cred.CredDelete(self.target, cred.CRED_TYPE_GENERIC, 0)
            else:
                blob = cred.CredRead(self.target, cred.CRED_TYPE_GENERIC, 0)["CredentialBlob"]
                return blob.decode("utf-16-le") if isinstance(blob, bytes) else blob
        except Exception as exc:
            if getattr(exc, "winerror", None) == 1168 and operation != "save":
                return None
            raise Problem("vault") from None


class Client:
    def __init__(self, token=None):
        self.token = token

    def api(self, path, graphql=None):
        if self.token:
            return fetch("https://api.github.com/" + path, self.token, graphql=graphql)
        args = ["gh", "api", "--hostname", "github.com", path]
        if graphql:
            args.extend(["--input", "-"])
        try:
            result = subprocess.run(args, input=json.dumps(graphql).encode() if graphql else b"",
                                    capture_output=True, timeout=12, check=True,
                                    creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                                    env={**os.environ, "GH_PROMPT_DISABLED": "1", "GH_DEBUG": ""})
            return json.loads(result.stdout)
        except subprocess.CalledProcessError as exc:
            if b"HTTP 403" in exc.stderr and b"rate limit" not in exc.stderr.lower():
                raise Problem("missing") from None
            if b"HTTP 404" in exc.stderr:
                raise Problem("missing") from None
            if b"HTTP 409" in exc.stderr:
                raise Problem("empty") from None
            raise Problem("cli" if path == "user" else "network") from None
        except (OSError, ValueError, subprocess.SubprocessError):
            raise Problem("cli") from None

    def verify(self):
        """The signed-in GitHub account decides which repositories are its own."""
        login = self.api("user").get("login")
        if not isinstance(login, str) or not LOGIN.fullmatch(login):
            raise Problem("owner")
        return login.lower()


class Device:
    def __init__(self, client_id):
        if not re.fullmatch(r"[a-zA-Z0-9._-]{8,80}", client_id):
            raise Problem("client")
        self.client_id = client_id
        response = fetch(DEVICE_URL + "/code", form={"client_id": client_id})
        if (response.get("verification_uri") != DEVICE_URL
                or not re.fullmatch("[A-Z0-9]{4}-[A-Z0-9]{4}", response.get("user_code", ""))):
            raise Problem("client")
        self.code = response["user_code"]
        self.secret = response["device_code"]
        self.interval = max(5, int(response["interval"]))
        self.due = time.monotonic() + self.interval
        self.expires = time.monotonic() + int(response["expires_in"])

    def poll(self):
        if time.monotonic() >= self.expires:
            raise Problem("expired")
        if time.monotonic() < self.due:
            return None
        result = fetch("https://github.com/login/oauth/access_token",
                       form={"client_id": self.client_id, "device_code": self.secret,
                             "grant_type": "urn:ietf:params:oauth:grant-type:device_code"})
        error = result.get("error")
        if error == "slow_down":
            self.interval = max(self.interval + 5, int(result.get("interval", 0)))
        self.due = time.monotonic() + self.interval
        if error in ("authorization_pending", "slow_down"):
            return None
        if not result.get("access_token"):
            raise Problem("expired" if error == "expired_token" else "denied")
        return result["access_token"]
