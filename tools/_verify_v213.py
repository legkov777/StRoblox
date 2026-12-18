# -*- coding: utf-8 -*-
from pathlib import Path

SCR = Path(r"C:\stROBLOX\_tmp_v210_scripts")
checks = [
    (SCR / "FlyCrashClient.lua", ["vl.Text = \"v213\"", "styleExitIcon", "BackgroundTransparency = 0.88"]),
    (SCR / "BotRace.lua", ["styleExitIcon", "BackgroundTransparency = BG, 1"]),
    (SCR / "MapFeatures.lua", ["MupDoorL", "cityParking", "Parking_Mup"]),
    (SCR / "OutbreakServer.lua", ["MupQueue", "MupGuests"]),
    (SCR / "FlyCrashServer.lua", ["math.rad(45)"]),
]
for path, needles in checks:
    t = path.read_text(encoding="utf-8")
    for n in needles:
        print(f"{'OK' if n in t else 'MISS'} {path.name}: {n[:40]}")

# order: standOn before MUP queue
out = (SCR / "OutbreakServer.lua").read_text(encoding="utf-8")
print("standOn before MupQueue", out.find("local function standOn") < out.find("MupQueue"))
place = Path(r"C:\stROBLOX\WelcomeToSerbia_v213\WelcomeToSerbia_v213.rbxlx")
print("place MB", place.stat().st_size // 1_000_000)
print("v212 exists", Path(r"C:\stROBLOX\WelcomeToSerbia_v212\WelcomeToSerbia_v212.rbxlx").exists())
# baked markers
pt = place.read_text(encoding="utf-8", errors="ignore")
for n in ["vl.Text = \"v213\"", "MupDoorL", "MupQueue", "styleExitIcon", "cityParking"]:
    print(f"place {n[:30]}: {pt.count(n)}")
