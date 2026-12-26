"""Publish an explicitly approved local build to a verified GitHub repository."""
import json
import os
import re
import subprocess
from urllib.request import build_opener, Request

from scripts.github_api import NoRedirect, Problem
from scripts.github_view import github_client


def client_for(host, key):
    if host.desktop and host.catalog.data["mode"] != "off":
        return host.catalog.client()
    if not host.desktop and key not in host.store.github.targets:
        raise Problem("notEnabled")
    return github_client()


def cli(*args, body=b""):
    try:
        result = subprocess.run(["gh", *args], input=body, capture_output=True,
            check=True, timeout=180, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
            env={**os.environ, "GH_PROMPT_DISABLED":"1", "GH_DEBUG":"", "GH_HOST":"github.com"})
        return result.stdout
    except (OSError, subprocess.SubprocessError):
        raise Problem("network") from None


def write(client, url, method, content, mime):
    headers = {"Authorization": "Bearer " + client.token, "Content-Type": mime,
               "Accept": "application/vnd.github+json", "User-Agent": "SoftwareFactory"}
    request = Request(url, method=method, data=content, headers=headers)
    with build_opener(NoRedirect()).open(request, timeout=180) as response:
        return json.loads(response.read(2*1024*1024))


def publish(client, plan, artifact, notes, progress, verify):
    repo, tag, head = plan["repository"], plan["tag"], plan["head"]
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[\w.-]+", repo, re.ASCII) or not re.fullmatch(r"v\d+\.\d+\.\d+", tag):
        raise Problem("origin")
    prefix = "repos/" + repo
    if client.verify() != repo.split("/")[0].lower():
        raise Problem("owner")
    remote = client.api(prefix)
    if (remote.get("full_name", "").lower() != repo.lower() or remote.get("archived")
            or remote.get("fork") or not remote.get("permissions", {}).get("push")
            or (plan.get("repositoryId") and remote.get("id") != plan["repositoryId"])):
        raise Problem("origin")
    if client.api(prefix+"/commits/"+head).get("sha") != head:
        raise Problem("notPushed")
    ref = "refs/tags/" + tag
    refs = client.api(prefix+"/git/matching-refs/tags/"+tag)
    if any(item.get("ref") == ref for item in refs):
        raise Problem("tagExists")
    verify()
    progress("draft")
    title = tag
    body = notes + "\n\nCommit `" + head + "`\n\nSHA-256 `" + plan["sha256"] + "` · " + artifact.name
    draft = client.api(prefix+"/releases", dict(tag_name=tag, target_commitish=head, name=title,
                                               body=body, draft=True, prerelease=False))
    rid = draft["id"]
    if type(rid) is not int or draft.get("draft") is not True:
        raise Problem("draftMismatch")
    progress("upload", draftId=rid)
    path = prefix + "/releases/" + str(rid)
    if client.token:
        url = f"https://uploads.github.com/{path}/assets?name={artifact.name}"
        with artifact.open("rb") as stream:
            # Use a fixed content length for GitHub's binary upload endpoint.
            headers = {"Authorization":"Bearer "+client.token, "User-Agent":"SoftwareFactory",
                       "Content-Type":"application/octet-stream", "Content-Length":str(plan["size"])}
            with build_opener(NoRedirect()).open(Request(url, data=stream, headers=headers), timeout=180) as res:
                res.read(1024*1024)
    else:
        cli("release", "upload", tag, str(artifact), "--repo", "github.com/"+repo)
    saved = client.api(path)
    assets = saved.get("assets", [])
    if (saved.get("draft") is not True or saved.get("target_commitish") != head or
            saved.get("tag_name") != tag or saved.get("name") != title or
            saved.get("body", "").replace("\r\n","\n") != body or saved.get("prerelease") or
            len(assets) != 1 or assets[0].get("name") != artifact.name or
            assets[0].get("size") != plan["size"] or assets[0].get("state") != "uploaded" or
            assets[0].get("digest") != "sha256:"+plan["sha256"]):
        raise Problem("draftMismatch")
    verify()
    progress("tagging")
    # Creating a new ref fails on collision. Existing tags are never moved.
    created = client.api(prefix+"/git/refs", {"ref":ref, "sha":head})
    if created.get("ref") != ref or created.get("object", {}).get("sha") != head:
        raise Problem("tagMismatch")
    progress("publishing")
    if client.api(prefix+"/git/ref/tags/"+tag).get("object", {}).get("sha") != head:
        raise Problem("tagMismatch")
    verify()
    payload = b'{"draft":false}'
    if client.token:
        out = write(client, "https://api.github.com/"+path, "PATCH", payload, "application/json")
    else:
        out = json.loads(cli("api", "--hostname", "github.com", path, "--method", "PATCH",
                             "--input", "-", body=payload))
    if out.get("draft") is not False or out.get("tag_name") != tag or out.get("id") != rid:
        raise Problem("uncertain")
    return f"https://github.com/{repo}/releases/tag/{tag}"
