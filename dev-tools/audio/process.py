#!/usr/bin/env python3
"""Turn the raw generations in assets/audio/raw into game-ready .ogg files.

    python3 dev-tools/audio/process.py

Sound effects (sfx.json): cut to the "edit" window, optional whoosh envelope,
short fades, peak-normalised, mono 44.1 kHz Ogg Vorbis -> assets/audio/sfx/<id>.ogg

Music (music.json): the intro is kept and the tail is crossfaded into the bar
where the loop restarts, so the file loops without a click. The loop start and
end (seconds) are written to assets/audio/music_loops.json; the game sets
Sound.LoopRegion to them. -> assets/audio/music/<id>.ogg

Needs ffmpeg and numpy.
"""
import json
import os
import subprocess

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
RAW = os.path.join(ROOT, "assets", "audio", "raw")
SR = 44100


def raw_path(name):
    for ext in (".wav", ".flac", ".ogg", ".mp3"):
        p = os.path.join(RAW, name + ext)
        if os.path.exists(p):
            return p
    raise FileNotFoundError(name)


def load(path, channels):
    out = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", str(channels), "-ar", str(SR), "-"],
        capture_output=True,
        check=True,
    ).stdout
    return np.frombuffer(out, dtype=np.float32).reshape(-1, channels).copy()


def save_ogg(x, path, quality):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.clip(x, -1, 1).astype(np.float32)
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", str(x.shape[1]), "-ar", str(SR), "-i", "-",
         "-c:a", "libvorbis", "-q:a", str(quality), path],
        input=x.tobytes(),
        check=True,
    )


def fade(n, kind):
    t = np.linspace(0, 1, n, dtype=np.float32)
    return t if kind == "in" else 1 - t


def process_sfx(item):
    e = item["edit"]
    x = load(raw_path(item["id"]), 1)[:, 0]
    a, b = int(e["start"] * SR), int(e["end"] * SR)
    x = x[a:b].copy()
    if "cut" in e:  # drop a silent gap in the middle, with a 10 ms crossfade
        c0, c1 = int((e["cut"][0] - e["start"]) * SR), int((e["cut"][1] - e["start"]) * SR)
        xf = int(0.01 * SR)
        head, tail = x[:c0], x[c1:]
        head[-xf:] = head[-xf:] * fade(xf, "out") + tail[:xf] * fade(xf, "in")
        x = np.concatenate([head, tail[xf:]])
    if e.get("env") == "whoosh":  # swell then fall off fast: a swing passing by
        n = len(x)
        t = np.arange(n) / n
        x = x * np.where(t < 0.35, (t / 0.35) ** 1.5, np.exp(-(t - 0.35) * 7)).astype(np.float32)
    # trim leading silence (keep 5 ms before the first sound above -40 dBFS)
    thr = np.abs(x).max() * 10 ** (-40 / 20)
    first = int(np.argmax(np.abs(x) > thr))
    x = x[max(0, first - int(0.005 * SR)):]
    fi, fo = int(0.003 * SR), min(len(x) // 3, int(e.get("fade", 0.04) * SR))
    x[:fi] *= fade(fi, "in")
    x[-fo:] *= fade(fo, "out")
    x *= 10 ** (e["peak"] / 20) / max(np.abs(x).max(), 1e-6)
    path = os.path.join(ROOT, "assets", "audio", "sfx", item["id"] + ".ogg")
    save_ogg(x[:, None], path, 6)
    return x


def onset_env(mono, hop=512):
    frames = len(mono) // hop - 1
    win = np.hanning(1024).astype(np.float32)
    prev, env = None, np.zeros(frames, dtype=np.float32)
    for i in range(frames):
        seg = mono[i * hop:i * hop + 1024]
        if len(seg) < 1024:
            break
        mag = np.abs(np.fft.rfft(seg * win))
        if prev is not None:
            env[i] = np.maximum(mag - prev, 0).sum()
        prev = mag
    env -= env.mean()
    return env / (env.std() + 1e-9), hop


def rms_db(mono, sec=1.0):
    h = int(sec * SR)
    return np.array([20 * np.log10(np.sqrt(np.mean(mono[i:i + h] ** 2)) + 1e-9) for i in range(0, len(mono) - h + 1, h)])


def process_music(track):
    x = load(raw_path(track["id"]), 2)
    mono = x.mean(axis=1)
    loud = rms_db(mono)
    body = np.median(loud)
    # body = the part within 4 dB of the median loudness; skip a quiet intro and the fade-out
    good = np.where(loud > body - 4)[0]
    intro_end = float(good[0]) + 1.0
    outro_start = float(good[-1])
    env, hop = onset_env(mono)
    fps = SR / hop
    xf = track.get("crossfade", 3.0)
    win = int(8 * fps)
    loop_start = max(intro_end + 4.0, 9.0)
    ls = int(loop_start * fps)
    ref = env[ls - win:ls]
    # search the loop end in the last 25 s of the body for the best rhythmic match
    best, best_score = None, -1e9
    lo, hi = int((outro_start - 25) * fps), int((outro_start - 1) * fps)
    for le in range(max(lo, ls + win * 2), hi):
        seg = env[le - win:le]
        s = float(np.dot(seg, ref)) / win
        if s > best_score:
            best, best_score = le, s
    loop_end = best / fps
    # refine to the sample with waveform correlation of the low end (+-15 ms)
    lp = np.convolve(mono, np.ones(32, dtype=np.float32) / 32, mode="same")
    w, r = int(0.25 * SR), int(0.015 * SR)
    a = lp[int(loop_start * SR) - w:int(loop_start * SR)]
    e0 = int(loop_end * SR)
    scores = [float(np.dot(lp[e0 + d - w:e0 + d], a)) for d in range(-r, r + 1)]
    e0 += int(np.argmax(scores)) - r
    s0 = int(loop_start * SR)
    n = int(xf * SR)
    # equal-power crossfade of the tail into the audio just before the loop start
    t = np.linspace(0, np.pi / 2, n, dtype=np.float32)[:, None]
    tail = x[e0 - n:e0] * np.cos(t) + x[s0 - n:s0] * np.sin(t)
    out = np.concatenate([x[:e0 - n], tail])
    target = 10 ** (track.get("peak", -1.0) / 20)
    out *= target / max(np.abs(out).max(), 1e-6)
    path = os.path.join(ROOT, "assets", "audio", "music", track["id"] + ".ogg")
    save_ogg(out, path, 5)
    return {"loopStart": round(s0 / SR, 3), "loopEnd": round(len(out) / SR, 3), "length": round(len(out) / SR, 3),
            "match": round(best_score, 3)}


SHEET_GAP = 0.25  # seconds of silence between sounds in the sheet


def main():
    # All effects also go into one "sheet" file, so the game needs a single upload for them.
    # The game plays each one with Sound.PlaybackRegion = its { start, end } in the sheet.
    parts, sheet, t = [], {}, SHEET_GAP
    gap = np.zeros(int(SHEET_GAP * SR), dtype=np.float32)
    parts.append(gap)
    for item in json.load(open(os.path.join(HERE, "sfx.json"))):
        x = process_sfx(item)
        sheet[item["id"]] = [round(t, 3), round(t + len(x) / SR, 3)]
        parts += [x, gap]
        t += len(x) / SR + SHEET_GAP
        print(f"sfx   {item['id']:12s} {len(x) / SR:5.2f}s")
    save_ogg(np.concatenate(parts)[:, None], os.path.join(ROOT, "assets", "audio", "sfx_sheet.ogg"), 6)
    with open(os.path.join(ROOT, "assets", "audio", "sfx_sheet.json"), "w") as f:
        json.dump(sheet, f, indent=2)
        f.write("\n")
    print(f"sheet {t:.2f}s")
    loops = {}
    for track in json.load(open(os.path.join(HERE, "music.json"))):
        info = process_music(track)
        loops[track["id"]] = info
        print(f"music {track['id']:12s} {info}")
    with open(os.path.join(ROOT, "assets", "audio", "music_loops.json"), "w") as f:
        json.dump(loops, f, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main()
