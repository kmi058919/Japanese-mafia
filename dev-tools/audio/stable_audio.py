#!/usr/bin/env python3
"""Generate the game's music with the Stability AI Stable Audio API.

Usage:
    STABILITY_API_KEY=sk-... python3 dev-tools/audio/stable_audio.py [id ...]

Reads dev-tools/audio/music.json and writes raw tracks to assets/audio/raw/<id>.wav
(the repo keeps them as Ogg q8 to stay small). Tracks that already exist (.wav or .ogg)
are skipped, so a re-run only spends credits on new ones. Then run process.py.
Each generation costs 8 credits (stable-audio-3 / stable-audio-2.5).
"""
import json
import os
import sys
import time
import urllib.request
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
API = "https://api.stability.ai"
KEY = os.environ.get("STABILITY_API_KEY", "proxy-injected")


def multipart(fields):
    boundary = uuid.uuid4().hex
    out = []
    for k, v in fields.items():
        out.append(f"--{boundary}\r\nContent-Disposition: form-data; name=\"{k}\"\r\n\r\n{v}\r\n")
    out.append(f"--{boundary}--\r\n")
    return "".join(out).encode(), f"multipart/form-data; boundary={boundary}"


def request(method, path, body=None, ctype=None, accept="application/json"):
    req = urllib.request.Request(API + path, data=body, method=method)
    req.add_header("authorization", f"Bearer {KEY}")
    req.add_header("accept", accept)
    if ctype:
        req.add_header("content-type", ctype)
    try:
        with urllib.request.urlopen(req, timeout=300) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()


def generate(track):
    model = track.get("model", "stable-audio-3")
    fields = {
        "prompt": track["prompt"],
        "duration": str(track["duration"]),
        "output_format": "wav",
        "model": model,
    }
    if "seed" in track:
        fields["seed"] = str(track["seed"])
    body, ctype = multipart(fields)
    if model == "stable-audio-3":
        status, data = request("POST", "/v2beta/audio/stable-audio/text-to-audio", body, ctype)
        if status not in (200, 202):
            raise RuntimeError(f"{status} {data[:400]!r}")
        gen_id = json.loads(data)["id"]
        print(f"  queued {gen_id}", flush=True)
        while True:
            time.sleep(5)
            status, data = request("GET", f"/v2beta/audio/results/{gen_id}", accept="audio/*")
            if status == 202:
                continue
            if status != 200:
                raise RuntimeError(f"{status} {data[:400]!r}")
            return data
    status, data = request("POST", "/v2beta/audio/stable-audio-2/text-to-audio", body, ctype, accept="audio/*")
    if status != 200:
        raise RuntimeError(f"{status} {data[:400]!r}")
    return data


def main():
    tracks = json.load(open(os.path.join(HERE, "music.json")))
    want = set(sys.argv[1:])
    outdir = os.path.join(ROOT, "assets", "audio", "raw")
    os.makedirs(outdir, exist_ok=True)
    for t in tracks:
        if want and t["id"] not in want:
            continue
        path = os.path.join(outdir, t["id"] + ".wav")
        if any(os.path.exists(os.path.join(outdir, t["id"] + ext)) for ext in (".wav", ".ogg")):
            print(f"skip {t['id']} (exists)")
            continue
        print(f"generate {t['id']} ({t['duration']}s)", flush=True)
        data = generate(t)
        with open(path, "wb") as f:
            f.write(data)
        print(f"  wrote {path} ({len(data)} bytes)")


if __name__ == "__main__":
    main()
