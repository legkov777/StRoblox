# -*- coding: utf-8 -*-
"""Patch v214 → v215: military hangar jet clear + visible runway,
hunger HUD/warn/guide, much longer hunger timer. Keeps v214 untouched."""
from __future__ import annotations

import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SCRIPTS = ROOT / "_tmp_v210_scripts"
SRC214 = ROOT / "WelcomeToSerbia_v214" / "WelcomeToSerbia_v214.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v215"
OUT_FILE = OUT_DIR / "WelcomeToSerbia_v215.rbxlx"


def must_replace(text: str, old: str, new: str, label: str) -> str:
    if old not in text:
        raise SystemExit(f"missing block: {label}")
    return text.replace(old, new, 1)


def item_name(it: ET.Element) -> str | None:
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None


def set_source(it: ET.Element, source: str) -> bool:
    props = it.find("Properties")
    if props is None:
        return False
    for ps in props.findall("ProtectedString"):
        if ps.get("name") == "Source":
            ps.text = source
            return True
    return False


# ---------------------------------------------------------------------------
# WorldBuilder: runway above grass + neon marks; hangars clear of apron jets
# ---------------------------------------------------------------------------
def patch_worldbuilder() -> None:
    path = SCRIPTS / "WorldBuilder.lua"
    text = path.read_text(encoding="utf-8")

    text = must_replace(
        text,
        """\t-- главная ВПП как у аэропорта: вдоль Z, ширина ~100, длина ~1000
\tlocal RW_W, RW_L = 100, 1000
\tlocal RW_X, RW_Z = -120, -40
\t-- забор дальше торцов полосы: север z=-540, юг z=+460
\tlocal fenceN, fenceS = -860, 800
\tbox("MilRunway", Vector3.new(RW_W, 1.3, RW_L), CFrame.new(BX + RW_X, RY + 1.1, BZ + RW_Z), ASPH, Enum.Material.Asphalt)
\t-- осевая и кромки
\tfor z = -RW_L / 2 + 20, RW_L / 2 - 20, 55 do
\t\tdeco("CenterDash", Vector3.new(1.6, 0.08, 28), CFrame.new(BX + RW_X, RY + 1.78, BZ + RW_Z + z), WHITE)
\tend
\tdeco("EdgeL", Vector3.new(1.2, 0.08, RW_L - 10), CFrame.new(BX + RW_X - RW_W / 2 + 3, RY + 1.76, BZ + RW_Z), WHITE)
\tdeco("EdgeR", Vector3.new(1.2, 0.08, RW_L - 10), CFrame.new(BX + RW_X + RW_W / 2 - 3, RY + 1.76, BZ + RW_Z), WHITE)
\tfor i = 0, 5 do
\t\tdeco("ThreshN", Vector3.new(8, 0.08, 3), CFrame.new(BX + RW_X - 25 + i * 10, RY + 1.78, BZ + RW_Z - RW_L / 2 + 18), WHITE)
\t\tdeco("ThreshS", Vector3.new(8, 0.08, 3), CFrame.new(BX + RW_X - 25 + i * 10, RY + 1.78, BZ + RW_Z + RW_L / 2 - 18), WHITE)
\tend
\t-- рулёжка к перрону/ангарам справа от полосы
\troad(60, 420, -40, -120) -- вплотную к полосе, под стоянкой самолётов (раньше шла сквозь казармы)
\t-- перрон самолётов у ангаров
\troad(380, 120, 130, -185)""",
        """\t-- главная ВПП как у аэропорта: вдоль Z, ширина ~100, длина ~1000
\tlocal RW_W, RW_L = 100, 1000
\tlocal RW_X, RW_Z = -120, -40
\t-- забор дальше торцов полосы: север z=-540, юг z=+460
\tlocal fenceN, fenceS = -860, 800
\t-- трава базы до y≈3.9 — полосу поднимаем выше и вырезаем воздух, иначе ВПП тонет в газоне
\tlocal RW_Y = RY + 2.35
\tTerrain:FillBlock(CFrame.new(BX + RW_X, 10, BZ + RW_Z), Vector3.new(RW_W + 48, 20, RW_L + 48), Enum.Material.Air)
\tTerrain:FillBlock(CFrame.new(BX + RW_X, 2.2, BZ + RW_Z), Vector3.new(RW_W + 24, 4.4, RW_L + 24), Enum.Material.Asphalt)
\tlocal RW_COL = Color3.fromRGB(32, 34, 34)
\tbox("MilRunway", Vector3.new(RW_W, 2.0, RW_L), CFrame.new(BX + RW_X, RW_Y, BZ + RW_Z), RW_COL, Enum.Material.Asphalt)
\tlocal function mark(name, size, cf)
\t\tlocal p = part(base, name, size, cf, WHITE, {
\t\t\tMaterial = Enum.Material.Neon, CanCollide = false, CanQuery = false,
\t\t})
\t\treturn p
\tend
\t-- осевая, кромки и пороги — Neon, чтобы полоса читалась издалека
\tfor z = -RW_L / 2 + 20, RW_L / 2 - 20, 48 do
\t\tmark("CenterDash", Vector3.new(2.2, 0.12, 30), CFrame.new(BX + RW_X, RW_Y + 1.08, BZ + RW_Z + z))
\tend
\tmark("EdgeL", Vector3.new(1.6, 0.1, RW_L - 8), CFrame.new(BX + RW_X - RW_W / 2 + 3, RW_Y + 1.05, BZ + RW_Z))
\tmark("EdgeR", Vector3.new(1.6, 0.1, RW_L - 8), CFrame.new(BX + RW_X + RW_W / 2 - 3, RW_Y + 1.05, BZ + RW_Z))
\tfor i = 0, 6 do
\t\tmark("ThreshN", Vector3.new(9, 0.1, 3.4), CFrame.new(BX + RW_X - 30 + i * 10, RW_Y + 1.08, BZ + RW_Z - RW_L / 2 + 22))
\t\tmark("ThreshS", Vector3.new(9, 0.1, 3.4), CFrame.new(BX + RW_X - 30 + i * 10, RW_Y + 1.08, BZ + RW_Z + RW_L / 2 - 22))
\tend
\tfor z = -RW_L / 2 + 40, RW_L / 2 - 40, 90 do
\t\tfor _, s in ipairs({ -1, 1 }) do
\t\t\tlamp(BX + RW_X + s * (RW_W / 2 - 2), BZ + RW_Z + z)
\t\tend
\tend
\t-- рулёжка к перрону/ангарам справа от полосы
\troad(60, 420, -40, -120) -- вплотную к полосе, под стоянкой самолётов (раньше шла сквозь казармы)
\t-- перрон самолётов у ангаров (ангары сдвинуты севернее, чтобы не клипать джеты)
\troad(380, 120, 130, -185)
\t-- площадки стоянки у полосы, не у ворот ангара
\tfor i = 0, 3 do
\t\tdeco("JetPad", Vector3.new(44, 0.1, 30), CFrame.new(BX + RW_X + 58, RY + 1.72, BZ + RW_Z - 200 + i * 78), Color3.fromRGB(58, 60, 56))
\tend""",
        "military runway raise + neon",
    )

    text = must_replace(
        text,
        """\tlocal hang = block("Hangar", 62, 16, 36, 200, -215, Color3.fromRGB(150, 154, 158))
\tblock("Hangar", 62, 16, 36, 280, -215, Color3.fromRGB(140, 144, 148))
\tbox("HangarMouth", Vector3.new(40, 10, 2), CFrame.new(BX + 200, RY + 6, BZ - 196), Color3.fromRGB(30, 32, 30), Enum.Material.SmoothPlastic)
\tbox("HangarMouth", Vector3.new(40, 10, 2), CFrame.new(BX + 280, RY + 6, BZ - 196), Color3.fromRGB(30, 32, 30), Enum.Material.SmoothPlastic)
\tlabelBillboard(hang, "ВОЕННАЯ БАЗА", Color3.fromRGB(220, 60, 50))
\tpart(base, "Helipad", Vector3.new(1.2, 36, 36), CFrame.new(BX + 340, RY + 1.52, BZ - 200) * CFrame.Angles(0, 0, math.rad(90)),
\t\tColor3.fromRGB(54, 56, 52), { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Asphalt, CanCollide = false, CanQuery = false })
\tdeco("HeliH", Vector3.new(2.2, 0.1, 14), CFrame.new(BX + 340, RY + 2.05, BZ - 200), WHITE)""",
        """\t-- ангары севернее перрона: джеты на JetPad у полосы больше не лезут в ворота
\tlocal hang = block("Hangar", 62, 16, 36, 220, -290, Color3.fromRGB(150, 154, 158))
\tblock("Hangar", 62, 16, 36, 300, -290, Color3.fromRGB(140, 144, 148))
\tbox("HangarMouth", Vector3.new(40, 10, 2), CFrame.new(BX + 220, RY + 6, BZ - 271), Color3.fromRGB(30, 32, 30), Enum.Material.SmoothPlastic)
\tbox("HangarMouth", Vector3.new(40, 10, 2), CFrame.new(BX + 300, RY + 6, BZ - 271), Color3.fromRGB(30, 32, 30), Enum.Material.SmoothPlastic)
\tlabelBillboard(hang, "ВОЕННАЯ БАЗА", Color3.fromRGB(220, 60, 50))
\tpart(base, "Helipad", Vector3.new(1.2, 36, 36), CFrame.new(BX + 360, RY + 1.52, BZ - 250) * CFrame.Angles(0, 0, math.rad(90)),
\t\tColor3.fromRGB(54, 56, 52), { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Asphalt, CanCollide = false, CanQuery = false })
\tdeco("HeliH", Vector3.new(2.2, 0.1, 14), CFrame.new(BX + 360, RY + 2.05, BZ - 250), WHITE)""",
        "hangars clear of apron",
    )

    path.write_text(text, encoding="utf-8")
    print("patched WorldBuilder")


# ---------------------------------------------------------------------------
# FlyCrashServer: park jets on runway pads, nose along runway (no hangar clip)
# ---------------------------------------------------------------------------
def patch_server() -> None:
    path = SCRIPTS / "FlyCrashServer.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(
        text,
        """\t-- танковый двор справа, самолёты у ВПП (ox=-50 ≈ RW_X+70), вертолёт у хелипада
\tlocal spots = {
\t\t{ tanks[1] or nthTank(1) or filler, 200, 170, math.rad(180) },
\t\t{ tanks[2] or nthTank(2) or filler, 250, 170, math.rad(180) },
\t\t{ tanks[3] or nthTank(3) or filler, 300, 170, math.rad(180) },
\t\t{ tanks[4] or nthTank(4) or filler, 200, 230, math.rad(180) },
\t\t{ tanks[5] or nthTank(5) or filler, 250, 230, math.rad(180) },
\t\t{ tanks[6] or nthTank(1) or filler, 300, 230, math.rad(180) },
\t\t{ jet or filler, -50, -180, math.rad(45) },
\t\t{ jet or filler, -10, -110, math.rad(45) },
\t\t{ jet or filler, -50, -40, math.rad(45) },
\t\t{ jet or filler, -10, 30, math.rad(45) },
\t\t{ heli or filler, 340, -200, math.rad(20) },
\t\t{ truck or filler, 40, 220, math.rad(90) },
\t\t{ police, 120, 300, math.rad(180) },
\t\t{ police, 200, 300, 0 },
\t}""",
        """\t-- танковый двор справа; самолёты на JetPad у полосы (нос вдоль ВПП, не в ангар);
\t-- вертолёт у хелипада севернее ангаров
\tlocal spots = {
\t\t{ tanks[1] or nthTank(1) or filler, 200, 170, math.rad(180) },
\t\t{ tanks[2] or nthTank(2) or filler, 250, 170, math.rad(180) },
\t\t{ tanks[3] or nthTank(3) or filler, 300, 170, math.rad(180) },
\t\t{ tanks[4] or nthTank(4) or filler, 200, 230, math.rad(180) },
\t\t{ tanks[5] or nthTank(5) or filler, 250, 230, math.rad(180) },
\t\t{ tanks[6] or nthTank(1) or filler, 300, 230, math.rad(180) },
\t\t{ jet or filler, -62, -240, 0 },
\t\t{ jet or filler, -62, -162, 0 },
\t\t{ jet or filler, -62, -84, math.rad(180) },
\t\t{ jet or filler, -62, -6, math.rad(180) },
\t\t{ heli or filler, 360, -250, math.rad(20) },
\t\t{ truck or filler, 40, 220, math.rad(90) },
\t\t{ police, 120, 300, math.rad(180) },
\t\t{ police, 200, 300, 0 },
\t}""",
        "airbase jet pads clear hangar",
    )
    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashServer")


# ---------------------------------------------------------------------------
# ShopService: much slower hunger + clearer warn toast
# ---------------------------------------------------------------------------
def patch_shop() -> None:
    path = SCRIPTS / "ShopService.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(
        text,
        "local LIFE = { TICK = 30, HUNGRY = 20, STARVE_HP = 5, TRAIN_CD = 6, TRAIN_SEC = 5, TRAIN_FOOD = 3, WALK = 16, FRIDGE_MAX = 80 }",
        "local LIFE = { TICK = 120, HUNGRY = 35, STARVE_HP = 3, TRAIN_CD = 6, TRAIN_SEC = 5, TRAIN_FOOD = 3, WALK = 16, FRIDGE_MAX = 80 }",
        "LIFE hunger timing",
    )
    text = must_replace(
        text,
        '-- голод: раз в 30 секунд сытость −1 (от 100 до 0 — 50 минут)',
        '-- голод: раз в 120 секунд сытость −1 (от 100 до 0 — ~3.3 часа); предупреждение с 35%',
        "hunger comment",
    )
    text = must_replace(
        text,
        '\t\t\t\t\tif was > 0 then toast(p, "Ты очень голоден: здоровье уходит. Поешь!") end\n'
        "\t\t\t\telseif was > LIFE.HUNGRY and f.f <= LIFE.HUNGRY then\n"
        '\t\t\t\t\ttoast(p, "Проголодался. Купи еды в продуктовом или возьми из холодильника")',
        '\t\t\t\t\tif was > 0 then toast(p, "Критический голод: здоровье уходит. Беги к еде!") end\n'
        "\t\t\t\telseif was > LIFE.HUNGRY and f.f <= LIFE.HUNGRY then\n"
        '\t\t\t\t\ttoast(p, "Проголодался. Стрелка ведёт к Макдоналдсу, Бруно или продуктам")',
        "hunger toast text",
    )
    path.write_text(text, encoding="utf-8")
    print("patched ShopService")


# ---------------------------------------------------------------------------
# BotRace: hunger HUD (hangar aesthetic) + world arrow to food
# FlyCrashClient: version bump
# ---------------------------------------------------------------------------
HUNGER_UI = r'''
---------------------------------------------------------------- ГОЛОД: HUD + стрелка к еде (Мак / Бруно / продукты)
-- Стиль как у ангара: тёмная панель, голубая обводка, оранжевый акцент при низкой сытости.
task.spawn(function()
	local ORANGE = Color3.fromRGB(255, 150, 40)
	local WARN_AT = 35
	local hud = box("Frame", UDim2.fromOffset(176, 48), UDim2.new(0, 12, 0, 100))
	hud.BackgroundTransparency = 0.12
	hud.ZIndex = 40
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency, title.Size, title.Position = 1, UDim2.new(1, -12, 0, 18), UDim2.fromOffset(8, 4)
	title.Font, title.TextSize, title.TextColor3, title.TextXAlignment = Enum.Font.GothamBold, 13, TEXT, Enum.TextXAlignment.Left
	title.Text = "СЫТОСТЬ"
	title.Parent = hud
	local pct = Instance.new("TextLabel")
	pct.BackgroundTransparency, pct.AnchorPoint = 1, Vector2.new(1, 0)
	pct.Size, pct.Position = UDim2.fromOffset(56, 18), UDim2.new(1, -8, 0, 4)
	pct.Font, pct.TextSize, pct.TextColor3, pct.TextXAlignment = Enum.Font.GothamBlack, 14, YELLOW, Enum.TextXAlignment.Right
	pct.Parent = hud
	local track = Instance.new("Frame")
	track.BorderSizePixel, track.BackgroundColor3 = 0, Color3.fromRGB(20, 28, 42)
	track.Size, track.Position = UDim2.new(1, -16, 0, 12), UDim2.fromOffset(8, 28)
	Instance.new("UICorner").Parent = track
	track.Parent = hud
	local fill = Instance.new("Frame")
	fill.BorderSizePixel, fill.BackgroundColor3 = 0, GREEN
	fill.Size = UDim2.fromScale(1, 1)
	Instance.new("UICorner").Parent = fill
	fill.Parent = track
	local warn = box("TextLabel", UDim2.fromOffset(320, 36), UDim2.new(0.5, 0, 0, 148))
	warn.AnchorPoint = Vector2.new(0.5, 0)
	warn.BackgroundTransparency = 0.08
	warn.Font, warn.TextSize, warn.TextColor3 = Enum.Font.GothamBlack, 16, ORANGE
	warn.Visible = false
	warn.ZIndex = 45
	do
		local st = warn:FindFirstChildOfClass("UIStroke")
		if st then st.Color = ORANGE end
	end

	local FOOD = {
		{ "Макдоналдс", -289, 41 },
		{ "Бруно Бар", -2219, 2780 },
		{ "Продукты", -2525, 2640 },
	}
	local spot = Instance.new("Part")
	spot.Name, spot.Size, spot.Transparency = "HungerFoodArrow", Vector3.new(1, 1, 1), 1
	spot.Anchored, spot.CanCollide, spot.CanQuery, spot.CanTouch = true, false, false, false
	local bb = Instance.new("BillboardGui")
	bb.Size, bb.AlwaysOnTop, bb.MaxDistance = UDim2.fromOffset(72, 72), true, 20000
	bb.Parent = spot
	local arrow = Instance.new("TextLabel")
	arrow.Size, arrow.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	arrow.Font, arrow.TextScaled, arrow.TextColor3, arrow.TextStrokeTransparency = Enum.Font.GothamBlack, true, ORANGE, 0
	arrow.Text = "▼"
	arrow.Parent = bb
	local tag = Instance.new("TextLabel")
	tag.Size, tag.Position, tag.BackgroundTransparency = UDim2.new(1, 40, 0, 22), UDim2.new(0.5, -20, 1, 2), 1
	tag.AnchorPoint = Vector2.new(0.5, 0)
	tag.Font, tag.TextSize, tag.TextColor3, tag.TextStrokeTransparency = Enum.Font.GothamBold, 14, ORANGE, 0.2
	tag.Parent = bb

	local function nearestFood(at)
		local best, bd = nil, math.huge
		for _, f in ipairs(FOOD) do
			local d = (Vector3.new(f[2], 0, f[3]) - Vector3.new(at.X, 0, at.Z)).Magnitude
			if d < bd then best, bd = f, d end
		end
		return best, bd
	end

	while true do
		task.wait(0.2)
		local food = tonumber(player:GetAttribute("FCFood"))
		local inLobby = player:GetAttribute("FCInLobby") == true
		local hangar = player:GetAttribute("FCHangarOpen") == true
		local show = food ~= nil and not inLobby and not hangar
		hud.Visible = show == true
		if not show then
			warn.Visible = false
			if spot.Parent then spot.Parent = nil end
		else
			local f = math.clamp(food, 0, 100)
			pct.Text = ("%d%%"):format(math.floor(f))
			fill.Size = UDim2.fromScale(f / 100, 1)
			local low = f <= WARN_AT
			fill.BackgroundColor3 = f <= 0 and RED or (low and ORANGE or GREEN)
			pct.TextColor3 = low and ORANGE or YELLOW
			title.TextColor3 = low and ORANGE or TEXT
			local st = hud:FindFirstChildOfClass("UIStroke")
			if st then st.Color = low and ORANGE or LINE end

			local ch = player.Character
			local root = ch and ch:FindFirstChild("HumanoidRootPart")
			local dest, dist = root and nearestFood(root.Position)
			warn.Visible = low
			if low and dest then
				warn.Text = ("Голод! → %s"):format(dest[1])
				spot.CFrame = CFrame.new(dest[2], (root and root.Position.Y or 4) + 10, dest[3])
				tag.Text = dest[1]
				if not spot.Parent then spot.Parent = workspace end
			else
				if spot.Parent then spot.Parent = nil end
			end
		end
	end
end)
'''


def patch_botrace() -> None:
    path = SCRIPTS / "BotRace.lua"
    text = path.read_text(encoding="utf-8")
    if "HungerFoodArrow" in text:
        print("BotRace hunger UI already present")
        return
    # insert before map section
    anchor = "---------------------------------------------------------------- КАРТА: мини-карта в углу и большая на весь экран"
    if anchor not in text:
        raise SystemExit("missing map section anchor in BotRace")
    text = text.replace(anchor, HUNGER_UI.strip() + "\n\n" + anchor, 1)
    # bag stats threshold matches new HUNGRY
    text = must_replace(
        text,
        "\t\tstats.TextColor3 = food <= 20 and Color3.fromRGB(255, 120, 100) or TEXT",
        "\t\tstats.TextColor3 = food <= 35 and Color3.fromRGB(255, 120, 100) or TEXT",
        "bag hunger tint",
    )
    path.write_text(text, encoding="utf-8")
    print("patched BotRace")


def patch_client() -> None:
    path = SCRIPTS / "FlyCrashClient.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(text, 'vl.Text = "v214"', 'vl.Text = "v215"', "version bump")
    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashClient")


def bake_place() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    print("copy place from v214…")
    shutil.copy2(SRC214, OUT_FILE)

    thumb_src = ROOT / "WelcomeToSerbia_v214" / "thumbnail_loading.png"
    if thumb_src.exists():
        shutil.copy2(thumb_src, OUT_DIR / "thumbnail_loading.png")
        print("copied thumbnail_loading.png")

    sources = {
        "FlyCrashClient": (SCRIPTS / "FlyCrashClient.lua").read_text(encoding="utf-8"),
        "BotRace": (SCRIPTS / "BotRace.lua").read_text(encoding="utf-8"),
        "FlyCrashServer": (SCRIPTS / "FlyCrashServer.lua").read_text(encoding="utf-8"),
        "WorldBuilder": (SCRIPTS / "WorldBuilder.lua").read_text(encoding="utf-8"),
        "ShopService": (SCRIPTS / "ShopService.lua").read_text(encoding="utf-8"),
    }
    assert 'vl.Text = "v215"' in sources["FlyCrashClient"]
    assert "HungerFoodArrow" in sources["BotRace"]
    assert "TICK = 120" in sources["ShopService"]
    assert "RW_Y = RY + 2.35" in sources["WorldBuilder"]
    assert "{ jet or filler, -62, -240, 0 }" in sources["FlyCrashServer"]
    assert "block(\"Hangar\", 62, 16, 36, 220, -290" in sources["WorldBuilder"]

    print("parse rbxlx…")
    tree = ET.parse(OUT_FILE)
    root = tree.getroot()
    updated = 0
    for it in root.iter("Item"):
        if it.get("class") not in ("Script", "LocalScript", "ModuleScript"):
            continue
        n = item_name(it)
        if n in sources and set_source(it, sources[n]):
            updated += 1
            print("updated", n)
    if updated < len(sources):
        raise SystemExit(f"updated only {updated}/{len(sources)}")
    print("write…")
    tree.write(OUT_FILE, encoding="utf-8", xml_declaration=True)
    print(f"готово: {updated} → {OUT_FILE} ({OUT_FILE.stat().st_size // 1_000_000} MB)")


def write_notes() -> None:
    notes = """# WelcomeToSerbia_v215

Файл: `WelcomeToSerbia_v215.rbxlx`  
База: v214 (не перезаписана).

## Как открыть

1. Studio → File → Open → `C:\\stROBLOX\\WelcomeToSerbia_v215\\WelcomeToSerbia_v215.rbxlx`
2. Play. В углу должно быть **v215**.

## Военная база

1. Ангары сдвинуты севернее перрона — джеты больше не клипают в ворота «ВОЕННАЯ БАЗА».
2. Стоянка самолётов на JetPad у полосы, нос вдоль ВПП.
3. ВПП выше травы, под ней асфальт Terrain, разметка Neon + огни по кромке — полоса читается издалека.

## Голод

1. Сытость падает раз в **120 с** (−1), от 100 до 0 ≈ 3.3 часа (было ~50 мин).
2. Предупреждение с **35%**: toast + оранжевая плашка «Голод! → …».
3. HUD «СЫТОСТЬ» (тёмная панель, голубая/оранжевая обводка — в стиле ангара).
4. Стрелка в мире к ближайшему из: Макдоналдс / Бруно Бар / Продукты.

## Ангар-магазин

UI Авиация/Авто и оранжевый «ВЫЗВАТЬ ТРАНСПОРТ» без изменений.
"""
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / "NOTES.md").write_text(notes, encoding="utf-8")
    print("wrote NOTES.md")


def main() -> None:
    if not SRC214.exists():
        raise SystemExit(f"missing base: {SRC214}")
    patch_worldbuilder()
    patch_server()
    patch_shop()
    patch_botrace()
    patch_client()
    bake_place()
    write_notes()


if __name__ == "__main__":
    main()
