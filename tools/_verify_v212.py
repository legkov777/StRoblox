# -*- coding: utf-8 -*-
from pathlib import Path

raw = Path(r"C:\stROBLOX\WelcomeToSerbia_v212\WelcomeToSerbia_v212.rbxlx").read_text(encoding="utf-8", errors="ignore")
checks = [
    "v212",
    "isTouchIcon",
    "msgAt < 2.5",
    "BackgroundTransparency = 0.55",
    "QueueSpot",
    "ClerkSpot3",
    "BackgroundTransparency = 0.92",
    "Охрана МУП",
]
for c in checks:
    print(("OK" if c in raw else "MISSING"), c)

r211 = Path(r"C:\stROBLOX\WelcomeToSerbia_v211\WelcomeToSerbia_v211.rbxlx").read_text(encoding="utf-8", errors="ignore")
print("v211 has v212?", 'vl.Text = "v212"' in r211)
print("v211 has v211?", 'vl.Text = "v211"' in r211)
