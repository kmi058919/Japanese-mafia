#!/usr/bin/env python3
"""Write uploaded Roblox audio IDs into Config.AudioIds (src/ReplicatedStorage/MafiaConfig.lua).

    python3 dev-tools/audio/set_ids.py sfx_sheet=1234567890 bgm_city=2345678901 ...
    python3 dev-tools/audio/set_ids.py ids.txt      # lines like "bgm_war 3456789012" or "bgm_war=3456789012"

The ID is the number in the asset's URL / "Copy Asset ID" (rbxassetid://<this>).
Then rebuild the place: python3 dev-tools/build_mafia_rbxlx.py . JapaneseMafia_Prototype.rbxlx
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CONFIG = os.path.join(ROOT, "src", "ReplicatedStorage", "MafiaConfig.lua")


def parse(args):
    pairs = []
    for a in args:
        if os.path.isfile(a):
            for line in open(a):
                line = line.strip()
                if line and not line.startswith("#"):
                    pairs += parse([line.replace(" ", "=", 1) if "=" not in line else line])
            continue
        name, _, value = a.partition("=")
        digits = re.sub(r"\D", "", value)
        if not name or not digits:
            sys.exit(f"bad entry: {a!r} (want name=1234567890)")
        pairs.append((name.strip(), int(digits)))
    return pairs


def main():
    pairs = parse(sys.argv[1:])
    if not pairs:
        sys.exit(__doc__)
    src = open(CONFIG, encoding="utf-8").read()
    block = re.search(r"^Config\.AudioIds = \{\n(.*?)^\}", src, re.S | re.M)
    body = block.group(1)
    for name, value in pairs:
        body, n = re.subn(rf"^(\t{re.escape(name)} = )\d+(,)", rf"\g<1>{value}\2", body, flags=re.M)
        if n != 1:
            sys.exit(f"unknown sound name: {name}")
        print(f"{name} = {value}")
    src = src[: block.start(1)] + body + src[block.end(1):]
    open(CONFIG, "w", encoding="utf-8").write(src)


if __name__ == "__main__":
    main()
