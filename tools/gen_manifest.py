#!/usr/bin/env python3
"""Манифест аудио: категории музыки и ключи озвучки (в экспорте папки не перечисляются надёжно)."""
import json, os
G = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "assets")
music = {}
for f in sorted(os.listdir(os.path.join(G, "music"))):
    if f.endswith(".ogg"):
        music.setdefault(f.split("__")[0], []).append("res://assets/music/" + f)
voice = sorted(f[:-4] for f in os.listdir(os.path.join(G, "voice")) if f.endswith(".ogg"))
json.dump({"music": music, "voice": voice}, open(os.path.join(G, "audio_manifest.json"), "w"), indent=0)
print(len(music), "категорий,", len(voice), "реплик")
