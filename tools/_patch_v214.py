# -*- coding: utf-8 -*-
"""Patch v213 → v214: LoadingGui, lobby hangar rebuild, compact lobby UI,
hide evac on exit, classic Roblox human walk/run. Keeps v213 untouched."""
from __future__ import annotations

import shutil
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SCRIPTS = ROOT / "_tmp_v210_scripts"
SRC213 = ROOT / "WelcomeToSerbia_v213" / "WelcomeToSerbia_v213.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v214"
OUT_FILE = OUT_DIR / "WelcomeToSerbia_v214.rbxlx"
TITLE_ART = "rbxassetid://124224968215092"  # Loading.png cinematic escape


def must_replace(text: str, old: str, new: str, label: str) -> str:
    if old not in text:
        raise SystemExit(f"missing block: {label}")
    return text.replace(old, new, 1)


def replace_all(text: str, old: str, new: str, label: str, expect: int | None = None) -> str:
    n = text.count(old)
    if n == 0:
        raise SystemExit(f"missing block: {label}")
    if expect is not None and n != expect:
        raise SystemExit(f"{label}: expected {expect} hits, got {n}")
    return text.replace(old, new)


def uid() -> str:
    return uuid.uuid4().hex


def ref() -> str:
    return "RBX" + uuid.uuid4().hex.upper()


# ---------------------------------------------------------------------------
# Client: version, splash, mission hide, classic walk/run
# ---------------------------------------------------------------------------
def patch_client() -> None:
    path = SCRIPTS / "FlyCrashClient.lua"
    text = path.read_text(encoding="utf-8")
    text = text.replace('vl.Text = "v213"', 'vl.Text = "v214"', 1)
    if 'vl.Text = "v214"' not in text:
        text = must_replace(text, 'vl.Text = "v212"', 'vl.Text = "v214"', "version bump fallback")

    # Ensure splash uses Loading.png asset
    text = must_replace(
        text,
        'local TITLE_ART = "rbxassetid://124224968215092" -- Loading.png: самолёт летит из грозы к Сербии',
        f'local TITLE_ART = "{TITLE_ART}" -- Loading.png: cinematic zombie-airport escape',
        "title art id",
    )

    # Hide Эвакуация / passenger plate immediately when not seated in plane/heli
    # (myPlane still finds Flights/<player> after exit — that must not keep the plate up)
    # Move seatedInPlane above hud.Visible (declaration before use)
    if "hud.Visible = seatedInPlane\n" in text and text.find("hud.Visible = seatedInPlane") < text.find(
        "local seatedInPlane = seat"
    ):
        text = must_replace(
            text,
            "\tlocal pl = myPlane(seat)\n"
            "\tlocal isPilot = seat ~= nil and seat:IsA(\"VehicleSeat\") and seat:GetAttribute(\"FCPilot\") == true\n"
            "\n"
            "\thud.Visible = seatedInPlane\n"
            "\tlocal engN = 0\n"
            "\tif pl then\n"
            "\t\tengN = pl:GetAttribute(\"FCEngineCount\") or 1\n"
            "\telse\n"
            "\t\tfor _, other in ipairs(flightsFolder:GetChildren()) do\n"
            "\t\t\tengN = math.max(engN, other:GetAttribute(\"FCEngineCount\") or 0)\n"
            "\t\tend\n"
            "\tend\n"
            "\tshowEngines(engN)\n"
            "\tlocal carChaos = pl ~= nil and pl:GetAttribute(\"FCCar\") == true\n"
            "\tif Wg.chaosIsCar ~= carChaos then\n"
            "\t\tWg.chaosIsCar = carChaos\n"
            "\t\tif Wg.setChaosCar then Wg.setChaosCar(carChaos) end\n"
            "\tend\n"
            "\tlocal seatedInPlane = seat ~= nil and seat:IsDescendantOf(flightsFolder) and pl ~= nil\n"
            "\tWg.everRideNow = seatedInPlane\n",
            "\tlocal pl = myPlane(seat)\n"
            "\tlocal isPilot = seat ~= nil and seat:IsA(\"VehicleSeat\") and seat:GetAttribute(\"FCPilot\") == true\n"
            "\tlocal seatedInPlane = seat ~= nil and seat:IsDescendantOf(flightsFolder) and pl ~= nil\n"
            "\n"
            "\thud.Visible = seatedInPlane\n"
            "\tlocal engN = 0\n"
            "\tif pl then\n"
            "\t\tengN = pl:GetAttribute(\"FCEngineCount\") or 1\n"
            "\telse\n"
            "\t\tfor _, other in ipairs(flightsFolder:GetChildren()) do\n"
            "\t\t\tengN = math.max(engN, other:GetAttribute(\"FCEngineCount\") or 0)\n"
            "\t\tend\n"
            "\tend\n"
            "\tshowEngines(engN)\n"
            "\tlocal carChaos = pl ~= nil and pl:GetAttribute(\"FCCar\") == true\n"
            "\tif Wg.chaosIsCar ~= carChaos then\n"
            "\t\tWg.chaosIsCar = carChaos\n"
            "\t\tif Wg.setChaosCar then Wg.setChaosCar(carChaos) end\n"
            "\tend\n"
            "\tWg.everRideNow = seatedInPlane\n",
            "fix seatedInPlane order",
        )
    elif "\thud.Visible = pl ~= nil\n" in text:
        text = must_replace(
            text,
            "\tlocal pl = myPlane(seat)\n"
            "\tlocal isPilot = seat ~= nil and seat:IsA(\"VehicleSeat\") and seat:GetAttribute(\"FCPilot\") == true\n"
            "\n"
            "\thud.Visible = pl ~= nil\n"
            "\tlocal engN = 0\n"
            "\tif pl then\n"
            "\t\tengN = pl:GetAttribute(\"FCEngineCount\") or 1\n"
            "\telse\n"
            "\t\tfor _, other in ipairs(flightsFolder:GetChildren()) do\n"
            "\t\t\tengN = math.max(engN, other:GetAttribute(\"FCEngineCount\") or 0)\n"
            "\t\tend\n"
            "\tend\n"
            "\tshowEngines(engN)\n"
            "\tlocal carChaos = pl ~= nil and pl:GetAttribute(\"FCCar\") == true\n"
            "\tif Wg.chaosIsCar ~= carChaos then\n"
            "\t\tWg.chaosIsCar = carChaos\n"
            "\t\tif Wg.setChaosCar then Wg.setChaosCar(carChaos) end\n"
            "\tend\n"
            "\tlocal seatedInPlane = seat ~= nil and seat:IsDescendantOf(flightsFolder) and pl ~= nil\n"
            "\tWg.everRideNow = seatedInPlane\n",
            "\tlocal pl = myPlane(seat)\n"
            "\tlocal isPilot = seat ~= nil and seat:IsA(\"VehicleSeat\") and seat:GetAttribute(\"FCPilot\") == true\n"
            "\tlocal seatedInPlane = seat ~= nil and seat:IsDescendantOf(flightsFolder) and pl ~= nil\n"
            "\n"
            "\thud.Visible = seatedInPlane\n"
            "\tlocal engN = 0\n"
            "\tif pl then\n"
            "\t\tengN = pl:GetAttribute(\"FCEngineCount\") or 1\n"
            "\telse\n"
            "\t\tfor _, other in ipairs(flightsFolder:GetChildren()) do\n"
            "\t\t\tengN = math.max(engN, other:GetAttribute(\"FCEngineCount\") or 0)\n"
            "\t\tend\n"
            "\tend\n"
            "\tshowEngines(engN)\n"
            "\tlocal carChaos = pl ~= nil and pl:GetAttribute(\"FCCar\") == true\n"
            "\tif Wg.chaosIsCar ~= carChaos then\n"
            "\t\tWg.chaosIsCar = carChaos\n"
            "\t\tif Wg.setChaosCar then Wg.setChaosCar(carChaos) end\n"
            "\tend\n"
            "\tWg.everRideNow = seatedInPlane\n",
            "hud only when seated",
        )
    text = must_replace(
        text,
        "\tif pl then\n"
        "\t\tlocal spd = pl:GetAttribute(\"Speed\") or 0\n",
        "\tif seatedInPlane and pl then\n"
        "\t\tlocal spd = pl:GetAttribute(\"Speed\") or 0\n",
        "telemetry only when seated",
    )
    text = must_replace(
        text,
        "\telse\n"
        "\t\tWg.hullBox.Visible = false\n"
        "\t\tif Wg.navMap then Wg.navMap.Visible = false end\n"
        "\t\tif mission.Visible then\n"
        "\t\t\tmission.Visible = false\n"
        "\t\t\ttask.defer(layoutFlightPanels)\n"
        "\t\tend\n"
        "\tend\n",
        "\telse\n"
        "\t\tWg.hullBox.Visible = false\n"
        "\t\tif Wg.navMap then Wg.navMap.Visible = false end\n"
        "\t\tif mission.Visible then\n"
        "\t\t\tmission.Visible = false\n"
        "\t\t\ttask.defer(layoutFlightPanels)\n"
        "\t\tend\n"
        "\t\tif Wg.landPanel then Wg.landPanel.Visible = false end\n"
        "\tend\n",
        "hide mission+land on exit",
    )

    # Classic Roblox human walk/run (refs): walk 16 / run 24, not skate-speed 26/46
    text = must_replace(
        text,
        "\tlocal sprint = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)\n"
        "\t\tor mag > 0.72\n"
        "\thum.WalkSpeed = sprint and 46 or 26\n"
        "end)",
        "\tlocal sprint = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)\n"
        "\t\tor mag > 0.72\n"
        "\t-- классический Roblox human: ходьба 16 / бег 24 (как на рисунках заставки)\n"
        "\thum.WalkSpeed = sprint and 24 or 16\n"
        "\tensureClassicHumanAnims(hum)\n"
        "end)",
        "classic walk speeds",
    )

    # Inject helper once near other locals before the Heartbeat that uses it
    if "function ensureClassicHumanAnims" not in text:
        helper = r'''
-- Классические R15 walk/run, как у «нарисованных» человечков на обложке.
local CLASSIC_HUMAN_ANIMS = {
	walk = "rbxassetid://507777826",
	run = "rbxassetid://507767714",
	jump = "rbxassetid://507765000",
	idle = "rbxassetid://507766666",
}
local classicAnimDone = setmetatable({}, { __mode = "k" })
local function ensureClassicHumanAnims(hum)
	if not hum or classicAnimDone[hum] then return end
	local char = hum.Parent
	if not char or not char:IsA("Model") then return end
	-- только обычный человек (R15/R6), не техника и не кастомные пакеты без Animate
	local animate = char:FindFirstChild("Animate")
	if not animate then
		classicAnimDone[hum] = true
		return
	end
	for name, id in pairs(CLASSIC_HUMAN_ANIMS) do
		local folder = animate:FindFirstChild(name)
		if folder then
			for _, ch in ipairs(folder:GetChildren()) do
				if ch:IsA("Animation") then
					ch.AnimationId = id
				elseif ch:IsA("StringValue") and string.find(string.lower(ch.Name), "anim", 1, true) then
					ch.Value = id
				end
			end
			local anim = folder:FindFirstChildOfClass("Animation")
			if anim then anim.AnimationId = id end
		end
	end
	classicAnimDone[hum] = true
end
'''
        text = must_replace(
            text,
            "-- пешком: левый стик снова двигает персонажа; полный стик / Shift — бег (нажатие стика — камера)\n"
            "RunService.Heartbeat:Connect(function()",
            helper
            + "\n-- пешком: левый стик снова двигает персонажа; полный стик / Shift — бег (нажатие стика — камера)\n"
            "RunService.Heartbeat:Connect(function()",
            "classic anim helper",
        )

    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashClient")


# ---------------------------------------------------------------------------
# BotRace: lobby UI — tip, Быстрый вход, compact Враги, no black bars
# ---------------------------------------------------------------------------
def patch_botrace() -> None:
    path = SCRIPTS / "BotRace.lua"
    text = path.read_text(encoding="utf-8")

    # Race bar + list: never in lobby (only pads + tip + quick entry)
    text = must_replace(
        text,
        "\tlocal menu = player:GetAttribute(\"FCInLobby\") == true or player:GetAttribute(\"FCMenuOpen\") == true\n"
        "\tbar.Visible = menu -- место в гонке, враги, рация и список — в лобби и по кнопке «ЕЩЁ»\n"
        "\tlocal auto = player:GetAttribute(\"FCInLobby\") == true or (onFoot and menu)\n",
        "\tlocal inLobby = player:GetAttribute(\"FCInLobby\") == true\n"
        "\tlocal menu = inLobby or player:GetAttribute(\"FCMenuOpen\") == true\n"
        "\tbar.Visible = (not inLobby) and menu -- в лобби без чёрных плашек «спасено»\n"
        "\tlocal auto = (not inLobby) and onFoot and menu\n",
        "lobby hide race bar",
    )

    # Compact enemies button: small, clear plate, «Враги: выкл»
    text = must_replace(
        text,
        "local MODE = {\n"
        "\tzombies = { \"ЗОМБИ\", RED, \"guards\" },\n"
        "\tguards = { \"ОХРАНА\", YELLOW, \"off\" },\n"
        "\toff = { \"НЕТ\", GREEN, \"zombies\" },\n"
        "}\n",
        "local MODE = {\n"
        "\tzombies = { \"зомби\", RED, \"guards\" },\n"
        "\tguards = { \"охрана\", YELLOW, \"off\" },\n"
        "\toff = { \"выкл\", GREEN, \"zombies\" },\n"
        "}\n",
        "enemy mode short labels",
    )
    text = must_replace(
        text,
        "local function paintZombieBtn()\n"
        "\tzBtn.Visible = player:GetAttribute(\"FCInLobby\") == true or player:GetAttribute(\"FCMenuOpen\") == true\n"
        "\tlocal m = MODE[Net:GetAttribute(\"EnemyMode\") or \"zombies\"] or MODE.zombies\n"
        "\tlocal stroke = zBtn:FindFirstChildOfClass(\"UIStroke\")\n"
        "\tif stroke then stroke.Color = m[2] end\n"
        "\tif player:GetAttribute(\"FCInLobby\") == true then -- в лобби крупно и с подсказкой\n"
        "\t\tlocal pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == \"Gamepad\"\n"
        "\t\tlocal vp = workspace.CurrentCamera.ViewportSize\n"
        "\t\tif touch and vp.Y < 520 then -- телефон: левее центра, чтобы не лезть под список игроков справа\n"
        "\t\t\tzBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(300, 34), UDim2.new(0.5, -210, 0, 100), 14\n"
        "\t\telse\n"
        "\t\t\tzBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(330, 40), UDim2.new(0.5, -165, 0, 96), 15\n"
        "\t\tend\n"
        "\t\tzBtn.Text = \"ВРАГИ: \" .. m[1] .. (pad and \"  (крестовина вправо)\" or (touch and \"  (нажми)\" or \"  (клавиша K)\"))\n"
        "\telse\n"
        "\t\tzBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(132, 28), UDim2.new(0.5, 50, 0, 4), 12\n"
        "\t\tzBtn.Text = \"Враги: \" .. m[1]\n"
        "\tend\n"
        "end\n",
        "local function paintZombieBtn()\n"
        "\tlocal inLobby = player:GetAttribute(\"FCInLobby\") == true\n"
        "\tzBtn.Visible = inLobby or player:GetAttribute(\"FCMenuOpen\") == true\n"
        "\tlocal m = MODE[Net:GetAttribute(\"EnemyMode\") or \"zombies\"] or MODE.zombies\n"
        "\tlocal stroke = zBtn:FindFirstChildOfClass(\"UIStroke\")\n"
        "\tif stroke then stroke.Color = m[2] end\n"
        "\t-- компактно: без огромной чёрной плашки\n"
        "\tzBtn.BackgroundTransparency = 0.55\n"
        "\tlocal corner = zBtn:FindFirstChildOfClass(\"UICorner\")\n"
        "\tif corner then corner.CornerRadius = UDim.new(1, 0) end\n"
        "\tif inLobby then\n"
        "\t\tlocal vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1000, 700)\n"
        "\t\tif touch and vp.Y < 520 then\n"
        "\t\t\tzBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(128, 30), UDim2.new(0.5, -64, 0, 88), 13\n"
        "\t\telse\n"
        "\t\t\tzBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(132, 30), UDim2.new(0, 16, 0, 44), 13\n"
        "\t\tend\n"
        "\t\tzBtn.Text = \"Враги: \" .. m[1]\n"
        "\telse\n"
        "\t\tzBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(120, 28), UDim2.new(0.5, 50, 0, 4), 12\n"
        "\t\tzBtn.Text = \"Враги: \" .. m[1]\n"
        "\tend\n"
        "end\n",
        "compact enemy btn",
    )

    # Tip clear + «Быстрый вход» instead of «В ИГРУ»
    text = must_replace(
        text,
        "go.Font, go.TextSize, go.Text = Enum.Font.GothamBlack, 16, \"В ИГРУ\"\n",
        "go.Font, go.TextSize, go.Text = Enum.Font.GothamBlack, 14, \"Быстрый вход\"\n",
        "quick entry label",
    )
    # Wider go button for longer label
    text = must_replace(
        text,
        "go.AnchorPoint, go.Position, go.Size = Vector2.new(1, 0), UDim2.new(1, -16, 0, 40), UDim2.fromOffset(108, 40)\n",
        "go.AnchorPoint, go.Position, go.Size = Vector2.new(1, 0), UDim2.new(1, -16, 0, 40), UDim2.fromOffset(148, 40)\n",
        "quick entry size",
    )
    # Tip default text stays «Встань на площадку»; ensure clear plate (already BG,1 from v213)
    if "Встань на площадку" not in text:
        raise SystemExit("missing tip default text")

    # Soften race bar / notice plates when shown outside lobby
    text = must_replace(
        text,
        "\to.BackgroundColor3, o.BackgroundTransparency, o.BorderSizePixel = BG, 0.2, 0\n",
        "\to.BackgroundColor3, o.BackgroundTransparency, o.BorderSizePixel = BG, 0.55, 0\n",
        "softer botRace plates",
    )

    path.write_text(text, encoding="utf-8")
    print("patched BotRace")


# ---------------------------------------------------------------------------
# BotPilots: force rebuild lobby = mint hangar + yellow stripe + pads
# ---------------------------------------------------------------------------
def patch_botpilots() -> None:
    path = SCRIPTS / "BotPilots.lua"
    text = path.read_text(encoding="utf-8")

    # Always rebuild hall from script (place copy can be stale / wrong palette)
    text = must_replace(
        text,
        "\t-- зал уже лежит в файле места (Workspace/LobbyHall) — берём его как есть\n"
        "\tlocal old = workspace:FindFirstChild(\"LobbyHall\")\n"
        "\tif old then\n"
        "\t\tlocal pads = {}\n"
        "\t\tfor i, spec in ipairs(PADS) do\n"
        "\t\t\tlocal board = old:FindFirstChild(\"PadSign\" .. i, true)\n"
        "\t\t\tlocal label = board and board:FindFirstChildWhichIsA(\"TextLabel\", true)\n"
        "\t\t\tif label then\n"
        "\t\t\t\tpads[i] = { cap = spec.cap, idle = spec.idle, center = HALL + Vector3.new(spec.x, 0, PAD_Z), label = label }\n"
        "\t\t\tend\n"
        "\t\tend\n"
        "\t\tif #pads == #PADS then\n"
        "\t\t\tprint(\"BotPilots: зал-лобби взят из места\")\n"
        "\t\t\treturn pads, lobbyBots\n"
        "\t\tend\n"
        "\t\told:Destroy()\n"
        "\tend\n"
        "\twarn(\"BotPilots: зала нет в месте, строю его скриптом\")\n",
        "\t-- v214: всегда пересобираем зал (мятные стены, жёлтая полоса, площадки 2/4/6)\n"
        "\tlocal old = workspace:FindFirstChild(\"LobbyHall\")\n"
        "\tif old then old:Destroy() end\n"
        "\tprint(\"BotPilots: строю зал-лобби как новый ангар\")\n",
        "force rebuild lobby hall",
    )

    # Mint walls + yellow stripe (hangar ref)
    text = must_replace(
        text,
        "\tlocal BLUE, STEEL, ORANGE, CREAM = rgb(52, 78, 122), rgb(70, 78, 98), rgb(240, 120, 40), rgb(236, 222, 196)\n"
        "\tlocal WALL, FLOOR, DARK = rgb(104, 136, 134), rgb(112, 112, 120), rgb(34, 38, 48)\n",
        "\tlocal BLUE, STEEL, ORANGE, CREAM = rgb(52, 78, 122), rgb(70, 78, 98), rgb(255, 210, 60), rgb(236, 222, 196)\n"
        "\tlocal WALL, FLOOR, DARK = rgb(154, 188, 176), rgb(118, 120, 128), rgb(34, 38, 48) -- мята + серый пол\n"
        "\tlocal YELLOW = rgb(255, 210, 60)\n",
        "mint + yellow palette",
    )
    # Use YELLOW for the horizontal stripe bands (were ORANGE)
    text = must_replace(
        text,
        "\t\tbox(v(0.4, 1.6, 100), v(s * 65.8, 12.2, 0), CREAM)\n"
        "\t\tbox(v(0.4, 1.6, 100), v(s * 65.8, 10.4, 0), ORANGE)\n",
        "\t\tbox(v(0.4, 1.6, 100), v(s * 65.8, 12.2, 0), CREAM)\n"
        "\t\tbox(v(0.4, 1.6, 100), v(s * 65.8, 10.4, 0), YELLOW) -- жёлтая полоса как в ангаре\n",
        "side yellow stripe",
    )
    text = must_replace(
        text,
        "\tbox(v(136, 1.6, 0.4), v(0, 12.2, -43.8), CREAM)\n"
        "\tbox(v(136, 1.6, 0.4), v(0, 10.4, -43.8), ORANGE)\n",
        "\tbox(v(136, 1.6, 0.4), v(0, 12.2, -43.8), CREAM)\n"
        "\tbox(v(136, 1.6, 0.4), v(0, 10.4, -43.8), YELLOW)\n",
        "front yellow stripe",
    )

    # Pad signs start as 0/cap (live counters update later); keep colored pads
    text = must_replace(
        text,
        "\t\tpads[i] = { cap = spec.cap, idle = spec.idle, center = HALL + c, label = sign(board, \"0/\" .. spec.cap, rgb(255, 255, 255)) }\n",
        "\t\tpads[i] = { cap = spec.cap, idle = spec.idle, center = HALL + c, label = sign(board, \"0/\" .. spec.cap, YELLOW) }\n",
        "pad sign yellow text",
    )

    # Tag hall version
    text = must_replace(
        text,
        "\tmarkPersistent(hall)\n"
        "\tholder.Parent = workspace\n"
        "\treturn pads, lobbyBots\n"
        "end\n",
        "\tmarkPersistent(hall)\n"
        "\tholder:SetAttribute(\"FCLobbyVer\", 214)\n"
        "\tholder.Parent = workspace\n"
        "\treturn pads, lobbyBots\n"
        "end\n",
        "lobby ver attr",
    )

    path.write_text(text, encoding="utf-8")
    print("patched BotPilots")


# ---------------------------------------------------------------------------
# ReplicatedFirst LoadingGui
# ---------------------------------------------------------------------------
LOADING_SCRIPT = r'''-- LoadingGui: cinematic cover instead of black default screen
local RF = game:GetService("ReplicatedFirst")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")

pcall(function()
	RF:RemoveDefaultLoadingScreen()
end)

local gui = script.Parent
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100000
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local art = gui:FindFirstChild("Art")
if art then
	pcall(function()
		ContentProvider:PreloadAsync({ art })
	end)
end

local function adopt()
	local plr = Players.LocalPlayer
	if not plr then
		Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
		plr = Players.LocalPlayer
	end
	local pg = plr:WaitForChild("PlayerGui")
	gui.Parent = pg
	return pg
end

local pg = adopt()
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local t0 = os.clock()
while os.clock() - t0 < 14 do
	if pg:FindFirstChild("FlyCrashSplash") then
		break
	end
	task.wait(0.08)
end
task.wait(0.25)
if gui.Parent then
	gui:Destroy()
end
'''


def prop(parent: ET.Element, tag: str, name: str, text: str | None = None, **attrs) -> ET.Element:
    el = ET.SubElement(parent, tag, {"name": name, **attrs})
    if text is not None:
        el.text = text
    return el


def make_loading_gui() -> ET.Element:
    """ScreenGui LoadingGui + ImageLabel Art + LocalScript."""
    gui = ET.Element("Item", {"class": "ScreenGui", "referent": ref()})
    gp = ET.SubElement(gui, "Properties")
    prop(gp, "bool", "Enabled", "true")
    prop(gp, "bool", "ResetOnSpawn", "false")
    prop(gp, "bool", "IgnoreGuiInset", "true")
    prop(gp, "int", "DisplayOrder", "100000")
    prop(gp, "token", "ZIndexBehavior", "1")
    prop(gp, "BinaryString", "AttributesSerialize")
    prop(gp, "SecurityCapabilities", "Capabilities", "0")
    prop(gp, "bool", "DefinesCapabilities", "false")
    prop(gp, "UniqueId", "HistoryId", "00000000000000000000000000000000")
    prop(gp, "string", "Name", "LoadingGui")
    prop(gp, "BinaryString", "SerializedOverrides")
    prop(gp, "int64", "SourceAssetId", "-1")
    prop(gp, "SharedString", "Tags", "yuZpQdnvvUBOTYh1jqZ2cA==")
    prop(gp, "UniqueId", "UniqueId", uid())

    # Full-bleed art
    img = ET.SubElement(gui, "Item", {"class": "ImageLabel", "referent": ref()})
    ip = ET.SubElement(img, "Properties")
    c3 = ET.SubElement(ip, "Color3", {"name": "ImageColor3"})
    ET.SubElement(c3, "R").text = "1"
    ET.SubElement(c3, "G").text = "1"
    ET.SubElement(c3, "B").text = "1"
    ic = ET.SubElement(ip, "Content", {"name": "ImageContent"})
    ET.SubElement(ic, "uri").text = TITLE_ART
    off = ET.SubElement(ip, "Vector2", {"name": "ImageRectOffset"})
    ET.SubElement(off, "X").text = "0"
    ET.SubElement(off, "Y").text = "0"
    sz = ET.SubElement(ip, "Vector2", {"name": "ImageRectSize"})
    ET.SubElement(sz, "X").text = "0"
    ET.SubElement(sz, "Y").text = "0"
    prop(ip, "float", "ImageTransparency", "0")
    prop(ip, "token", "ResampleMode", "0")
    prop(ip, "token", "ScaleType", "4")  # Crop
    sc = ET.SubElement(ip, "Rect2D", {"name": "SliceCenter"})
    mn = ET.SubElement(sc, "min")
    ET.SubElement(mn, "X").text = "0"
    ET.SubElement(mn, "Y").text = "0"
    mx = ET.SubElement(sc, "max")
    ET.SubElement(mx, "X").text = "0"
    ET.SubElement(mx, "Y").text = "0"
    prop(ip, "float", "SliceScale", "1")
    tile = ET.SubElement(ip, "UDim2", {"name": "TileSize"})
    ET.SubElement(tile, "XS").text = "1"
    ET.SubElement(tile, "XO").text = "0"
    ET.SubElement(tile, "YS").text = "1"
    ET.SubElement(tile, "YO").text = "0"
    prop(ip, "bool", "Active", "false")
    ap = ET.SubElement(ip, "Vector2", {"name": "AnchorPoint"})
    ET.SubElement(ap, "X").text = "0"
    ET.SubElement(ap, "Y").text = "0"
    prop(ip, "token", "AutomaticSize", "0")
    bg = ET.SubElement(ip, "Color3", {"name": "BackgroundColor3"})
    ET.SubElement(bg, "R").text = "0.031"
    ET.SubElement(bg, "G").text = "0.039"
    ET.SubElement(bg, "B").text = "0.063"
    prop(ip, "float", "BackgroundTransparency", "0")
    bd = ET.SubElement(ip, "Color3", {"name": "BorderColor3"})
    ET.SubElement(bd, "R").text = "0.1"
    ET.SubElement(bd, "G").text = "0.16"
    ET.SubElement(bd, "B").text = "0.2"
    prop(ip, "token", "BorderMode", "0")
    prop(ip, "int", "BorderSizePixel", "0")
    prop(ip, "bool", "ClipsDescendants", "false")
    prop(ip, "bool", "Draggable", "false")
    prop(ip, "bool", "Interactable", "false")
    prop(ip, "int", "LayoutOrder", "0")
    for n in ("NextSelectionDown", "NextSelectionLeft", "NextSelectionRight", "NextSelectionUp"):
        prop(ip, "Ref", n, "null")
    pos = ET.SubElement(ip, "UDim2", {"name": "Position"})
    for t, v in (("XS", "0"), ("XO", "0"), ("YS", "0"), ("YO", "0")):
        ET.SubElement(pos, t).text = v
    prop(ip, "float", "Rotation", "0")
    prop(ip, "bool", "Selectable", "false")
    prop(ip, "Ref", "SelectionImageObject", "null")
    prop(ip, "int", "SelectionOrder", "0")
    prop(ip, "token", "Sink", "0")
    size = ET.SubElement(ip, "UDim2", {"name": "Size"})
    for t, v in (("XS", "1"), ("XO", "0"), ("YS", "1"), ("YO", "0")):
        ET.SubElement(size, t).text = v
    prop(ip, "token", "SizeConstraint", "0")
    prop(ip, "bool", "Visible", "true")
    prop(ip, "int", "ZIndex", "1")
    prop(ip, "bool", "AutoLocalize", "true")
    prop(ip, "Ref", "RootLocalizationTable", "null")
    for n in ("SelectionBehaviorDown", "SelectionBehaviorLeft", "SelectionBehaviorRight", "SelectionBehaviorUp"):
        prop(ip, "token", n, "0")
    prop(ip, "bool", "SelectionGroup", "false")
    prop(ip, "BinaryString", "AttributesSerialize")
    prop(ip, "SecurityCapabilities", "Capabilities", "0")
    prop(ip, "bool", "DefinesCapabilities", "false")
    prop(ip, "UniqueId", "HistoryId", "00000000000000000000000000000000")
    prop(ip, "string", "Name", "Art")
    prop(ip, "BinaryString", "SerializedOverrides")
    prop(ip, "int64", "SourceAssetId", "-1")
    prop(ip, "SharedString", "Tags", "yuZpQdnvvUBOTYh1jqZ2cA==")
    prop(ip, "UniqueId", "UniqueId", uid())

    # LocalScript
    ls = ET.SubElement(gui, "Item", {"class": "LocalScript", "referent": ref()})
    lp = ET.SubElement(ls, "Properties")
    prop(lp, "bool", "Disabled", "false")
    prop(lp, "ProtectedString", "Source", LOADING_SCRIPT)
    linked = ET.SubElement(lp, "Content", {"name": "LinkedSource"})
    ET.SubElement(linked, "null")
    prop(lp, "BinaryString", "AttributesSerialize")
    prop(lp, "SecurityCapabilities", "Capabilities", "0")
    prop(lp, "bool", "DefinesCapabilities", "false")
    prop(lp, "UniqueId", "HistoryId", "00000000000000000000000000000000")
    prop(lp, "string", "Name", "LoadingScript")
    prop(lp, "BinaryString", "SerializedOverrides")
    prop(lp, "int64", "SourceAssetId", "-1")
    prop(lp, "SharedString", "Tags", "yuZpQdnvvUBOTYh1jqZ2cA==")
    prop(lp, "UniqueId", "UniqueId", uid())

    return gui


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


def set_string_value(it: ET.Element, value: str) -> bool:
    props = it.find("Properties")
    if props is None:
        return False
    for s in props.findall("string"):
        if s.get("name") == "Value":
            s.text = value
            return True
    return False


def bake_place() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    print("copy place from v213…")
    shutil.copy2(SRC213, OUT_FILE)

    # thumbnail copy for Studio publish
    src_img = ROOT / "!IMG" / "Loading.png"
    if src_img.exists():
        shutil.copy2(src_img, OUT_DIR / "thumbnail_loading.png")
        print("copied thumbnail_loading.png")

    sources = {
        "FlyCrashClient": (SCRIPTS / "FlyCrashClient.lua").read_text(encoding="utf-8"),
        "BotRace": (SCRIPTS / "BotRace.lua").read_text(encoding="utf-8"),
        "BotPilots": (SCRIPTS / "BotPilots.lua").read_text(encoding="utf-8"),
    }
    assert 'vl.Text = "v214"' in sources["FlyCrashClient"]
    assert "seatedInPlane and pl then" in sources["FlyCrashClient"]
    assert "ensureClassicHumanAnims" in sources["FlyCrashClient"]
    assert "Быстрый вход" in sources["BotRace"]
    assert "Враги: " in sources["BotRace"]
    assert "FCLobbyVer" in sources["BotPilots"]
    assert "rgb(154, 188, 176)" in sources["BotPilots"]

    print("parse rbxlx…")
    tree = ET.parse(OUT_FILE)
    root = tree.getroot()
    updated = 0
    for it in root.iter("Item"):
        cls = it.get("class")
        if cls in ("Script", "LocalScript", "ModuleScript"):
            n = item_name(it)
            if n in sources:
                if set_source(it, sources[n]):
                    updated += 1
                    print("updated", n)
        if cls == "StringValue" and item_name(it) == "TitleImage":
            if set_string_value(it, TITLE_ART):
                print("set TitleImage", TITLE_ART)

    # Inject LoadingGui into empty ReplicatedFirst
    for it in root.iter("Item"):
        if it.get("class") == "ReplicatedFirst":
            # remove any prior LoadingGui
            for child in list(it):
                if child.tag == "Item" and item_name(child) == "LoadingGui":
                    it.remove(child)
            it.append(make_loading_gui())
            print("injected ReplicatedFirst/LoadingGui")
            break
    else:
        raise SystemExit("ReplicatedFirst not found")

    print("write…")
    tree.write(OUT_FILE, encoding="utf-8", xml_declaration=True)
    print(f"готово: {updated} → {OUT_FILE} ({OUT_FILE.stat().st_size // 1_000_000} MB)")


def write_notes() -> None:
    notes = """# WelcomeToSerbia_v214

Файл: `WelcomeToSerbia_v214.rbxlx`  
База: v213 (не перезаписана).

## Как открыть

1. Studio → File → Open → `C:\\stROBLOX\\WelcomeToSerbia_v214\\WelcomeToSerbia_v214.rbxlx`
2. Play. В углу должно быть **v214**.
3. Для публикации: картинка загрузки/thumbnail — `thumbnail_loading.png` (тот же `!IMG/Loading.png`, asset `rbxassetid://124224968215092`).

## Загрузка

1. `ReplicatedFirst/LoadingGui` — cinematic обложка вместо чёрного экрана Roblox.
2. Заставка `FlyCrashSplash` и `TitleImage` используют тот же asset.

## Лобби (как новый ангар)

1. Зал пересобирается скриптом: мятные стены, жёлтая полоса, три цветные площадки `0/2` `0/4` `0/6`, плита самолёта под ногами.
2. UI: «Встань на площадку», «Быстрый вход», компактное «Враги: выкл» — без больших чёрных плашек «ВРАГИ» / «спасено».

## Эвакуация

При выходе из самолёта/вертолёта плашка «Эвакуация» и таблица пассажиров скрываются сразу (даже если модель `Flights/<имя>` ещё в мире).

## Ходьба

Для человека: классический Roblox walk/run (скорость 16/24 + анимации с обложки).
"""
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / "NOTES.md").write_text(notes, encoding="utf-8")
    print("wrote NOTES.md")


def main() -> None:
    if not SRC213.exists():
        raise SystemExit(f"missing base: {SRC213}")
    patch_client()
    patch_botrace()
    patch_botpilots()
    bake_place()
    write_notes()


if __name__ == "__main__":
    main()
