#!/usr/bin/env python3
"""Upload the game's audio to Roblox with Open Cloud and write the IDs into the config.

    ROBLOX_API_KEY=... python3 dev-tools/audio/upload_roblox.py --user 123456789 [--group 987]

Uploads 4 files: assets/audio/sfx_sheet.ogg and assets/audio/music/bgm_{city,war,hq}.ogg
(add --each-sfx to also upload the 17 single effects). The key needs the Assets API with
read + write (asset:read, asset:write) for the user or group that will own the sounds.
New audio goes through Roblox moderation; an ID only works in game once it is approved.
Not yet run against the live API from this repo: check the first upload before the rest.
"""
import argparse
import json
import os
import subprocess
import sys
import time
import urllib.request
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
API = "https://apis.roblox.com/assets/v1"
KEY = os.environ.get("ROBLOX_API_KEY", "proxy-injected")


def call(method, url, body=None, ctype=None):
    req = urllib.request.Request(url, data=body, method=method)
    req.add_header("x-api-key", KEY)
    if ctype:
        req.add_header("content-type", ctype)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {url} -> {e.code} {e.read()[:500]!r}")


def upload(path, name, creator):
    meta = {
        "assetType": "Audio",
        "displayName": name,
        "description": "Life as a Japanese Mafia - " + name,
        "creationContext": {"creator": creator},
    }
    boundary = uuid.uuid4().hex
    body = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n{json.dumps(meta)}\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"{os.path.basename(path)}\"\r\n"
        f"Content-Type: audio/ogg\r\n\r\n"
    ).encode() + open(path, "rb").read() + f"\r\n--{boundary}--\r\n".encode()
    op = call("POST", f"{API}/assets", body, f"multipart/form-data; boundary={boundary}")
    op_id = op.get("operationId") or op["path"].split("/")[-1]
    for _ in range(60):
        if op.get("done"):
            break
        time.sleep(2)
        op = call("GET", f"{API}/operations/{op_id}")
    asset = op.get("response", {})
    if "assetId" not in asset:
        sys.exit(f"{name}: no assetId yet: {json.dumps(op)[:500]}")
    state = asset.get("moderationResult", {}).get("moderationState", "?")
    print(f"{name}: {asset['assetId']} ({state})", flush=True)
    return int(asset["assetId"])


def main():
    ap = argparse.ArgumentParser()
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--user", help="Roblox user ID that will own the audio")
    g.add_argument("--group", help="Roblox group ID that will own the audio")
    ap.add_argument("--each-sfx", action="store_true", help="also upload every effect on its own")
    a = ap.parse_args()
    creator = {"userId": a.user} if a.user else {"groupId": a.group}
    files = [("sfx_sheet", os.path.join(ROOT, "assets", "audio", "sfx_sheet.ogg"))]
    files += [(n, os.path.join(ROOT, "assets", "audio", "music", n + ".ogg")) for n in ("bgm_city", "bgm_war", "bgm_hq")]
    if a.each_sfx:
        for item in json.load(open(os.path.join(HERE, "sfx.json"))):
            files.append((item["id"], os.path.join(ROOT, "assets", "audio", "sfx", item["id"] + ".ogg")))
    ids = [f"{name}={upload(path, name, creator)}" for name, path in files]
    subprocess.run([sys.executable, os.path.join(HERE, "set_ids.py"), *ids], check=True)


if __name__ == "__main__":
    main()
