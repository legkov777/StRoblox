# -*- coding: utf-8 -*-
"""Bake WelcomeToSerbia_v218 fridge UI from untouched v217."""
from __future__ import annotations

import hashlib
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SRC = ROOT / "WelcomeToSerbia_v217" / "WelcomeToSerbia_v217.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v218"
OUT = OUT_DIR / "WelcomeToSerbia_v218.rbxlx"
EXTRACT = OUT_DIR / "_extract"


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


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


FRIDGE_FUNCS = r'''
local function fridgeTotal(b)
	local n = 0
	for _, k in pairs(b and b.fr or {}) do n += k end
	return n
end

local function nearOwnFridge(p)
	local ch = p.Character
	local root = ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart)
	if not root then return false end
	local cott = workspace:FindFirstChild("Cottages")
	if not cott then return false end
	for _, house in ipairs(cott:GetChildren()) do
		if house:GetAttribute("FCOwner") == p.UserId then
			for _, q in ipairs(house:GetDescendants()) do
				if q.Name == "Fridge" and q:IsA("BasePart") then
					if (q.Position - root.Position).Magnitude <= 16 then
						return true
					end
				end
			end
		end
	end
	return false
end

local function fridgeSnapshot(p)
	local b = bags[p]
	local fr, bag = {}, {}
	if b and b.ready then
		for id, n in pairs(b.fr or {}) do
			if n > 0 and Catalog.get(id) then fr[id] = n end
		end
		for id, n in pairs(b.c or {}) do
			local it = Catalog.get(id)
			if it and it.kind == "consumable" and n > 0 then bag[id] = n end
		end
	end
	return { fr = fr, bag = bag, total = fridgeTotal(b), max = LIFE.FRIDGE_MAX }
end

function Shop.fridgePush(p)
	if p and p.Parent then
		event:FireClient(p, "fridge", fridgeSnapshot(p))
	end
end

function Shop.fridgeOpen(p)
	local b = bags[p]
	if not b or not b.ready then toast(p, "Сумка ещё загружается, попробуй через пару секунд") return end
	if not nearOwnFridge(p) then toast(p, "Подойди к своему холодильнику") return end
	Shop.fridgePush(p)
	push(p)
end

function Shop.fridgeMove(p, dir, id, count)
	local b = bags[p]
	if not b or not b.ready then return end
	if not nearOwnFridge(p) then toast(p, "Подойди к своему холодильнику") return end
	local it = type(id) == "string" and Catalog.get(id)
	if not it or it.kind ~= "consumable" then return end
	count = math.floor(tonumber(count) or 1)
	if count < 1 then count = 1 end
	if dir == "put" then
		local have = b.c[id] or 0
		local room = LIFE.FRIDGE_MAX - fridgeTotal(b)
		local k = math.min(count, have, math.max(room, 0))
		if k <= 0 then
			toast(p, have <= 0 and "Этой еды нет в сумке" or "Холодильник полон")
			Shop.fridgePush(p)
			return
		end
		b.c[id] = have - k > 0 and have - k or nil
		b.fr[id] = (b.fr[id] or 0) + k
		markDirty(p)
		push(p)
		Shop.fridgePush(p)
		return
	end
	if dir == "take" then
		local have = b.fr[id] or 0
		local room = Catalog.maxOf(id) - (b.c[id] or 0)
		local k = math.min(count, have, math.max(room, 0))
		if k <= 0 then
			toast(p, have <= 0 and "Этой еды нет в холодильнике" or "В сумке нет места для этой еды")
			Shop.fridgePush(p)
			return
		end
		b.fr[id] = have - k > 0 and have - k or nil
		b.c[id] = (b.c[id] or 0) + k
		markDirty(p)
		push(p)
		Shop.fridgePush(p)
	end
end

'''

FRIDGE_UI = r'''
---------------------------------------------------------------- ХОЛОДИЛЬНИК: список еды дома и в сумке
task.spawn(function()
	local ev = Net:WaitForChild("Inventory", 300)
	local CatalogMod = ReplicatedStorage:WaitForChild("ShopCatalog", 60)
	if not ev or not CatalogMod then return end
	local Catalog = require(CatalogMod)
	local open = false
	local snap = { fr = {}, bag = {}, total = 0, max = 80 }

	local over = Instance.new("ScreenGui")
	over.Name, over.ResetOnSpawn, over.IgnoreGuiInset, over.DisplayOrder = "HomeFridge", false, true, 199
	over.Parent = player:WaitForChild("PlayerGui")
	local win = box("Frame", UDim2.fromOffset(640, 430), UDim2.fromScale(0.5, 0.5))
	win.AnchorPoint, win.BackgroundTransparency, win.Visible = Vector2.new(0.5, 0.5), 0, false
	win.Parent = over
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency, title.Position, title.Size = 1, UDim2.fromOffset(16, 8), UDim2.new(1, -160, 0, 32)
	title.Font, title.TextSize, title.TextColor3, title.TextXAlignment = Enum.Font.GothamBlack, 22, YELLOW, Enum.TextXAlignment.Left
	title.Text = "ХОЛОДИЛЬНИК"
	title.Parent = win
	local shut = Instance.new("TextButton")
	shut.AnchorPoint, shut.Position, shut.Size = Vector2.new(1, 0), UDim2.new(1, -10, 0, 8), UDim2.fromOffset(120, 32)
	shut.BackgroundColor3, shut.BorderSizePixel, shut.Font, shut.TextSize, shut.TextColor3, shut.Text = Color3.fromRGB(70, 40, 40), 0, Enum.Font.GothamBold, 15, TEXT, "ЗАКРЫТЬ"
	Instance.new("UICorner").Parent = shut
	shut.Parent = win
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency, hint.Position, hint.Size = 1, UDim2.fromOffset(16, 42), UDim2.new(1, -32, 0, 22)
	hint.Font, hint.TextSize, hint.TextColor3, hint.TextXAlignment = Enum.Font.GothamBold, 14, TEXT, Enum.TextXAlignment.Left
	hint.Parent = win

	local function column(x, caption)
		local head = Instance.new("TextLabel")
		head.BackgroundTransparency, head.Position, head.Size = 1, UDim2.fromOffset(x, 68), UDim2.fromOffset(292, 24)
		head.Font, head.TextSize, head.TextColor3, head.TextXAlignment = Enum.Font.GothamBlack, 16, YELLOW, Enum.TextXAlignment.Left
		head.Text = caption
		head.Parent = win
		local list = Instance.new("ScrollingFrame")
		list.Position, list.Size = UDim2.fromOffset(x, 96), UDim2.fromOffset(292, 310)
		list.BackgroundColor3, list.BackgroundTransparency, list.BorderSizePixel = Color3.fromRGB(18, 28, 46), 0.15, 0
		list.ScrollBarThickness, list.AutomaticCanvasSize, list.CanvasSize = 6, Enum.AutomaticSize.Y, UDim2.new()
		list.Parent = win
		Instance.new("UICorner").Parent = list
		local lay = Instance.new("UIListLayout")
		lay.Padding, lay.SortOrder = UDim.new(0, 6), Enum.SortOrder.LayoutOrder
		lay.Parent = list
		local pad = Instance.new("UIPadding")
		pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 8)
		pad.Parent = list
		return list
	end
	local fridgeList = column(16, "В холодильнике")
	local bagList = column(332, "В сумке — можно положить")

	local function clear(list)
		for _, ch in ipairs(list:GetChildren()) do
			if ch:IsA("Frame") or ch:IsA("TextLabel") then ch:Destroy() end
		end
	end
	local function sortedIds(map)
		local ids = {}
		for id, n in pairs(map or {}) do
			if n and n > 0 and Catalog.get(id) then table.insert(ids, id) end
		end
		table.sort(ids, function(a, b)
			return (Catalog.get(a).name or a) < (Catalog.get(b).name or b)
		end)
		return ids
	end
	local function row(list, order, id, n, action, dir)
		local it = Catalog.get(id)
		local r = Instance.new("Frame")
		r.Size, r.BackgroundColor3, r.BorderSizePixel, r.LayoutOrder = UDim2.new(1, -8, 0, 44), Color3.fromRGB(24, 36, 58), 0, order
		r.Parent = list
		Instance.new("UICorner").Parent = r
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency, name.Position, name.Size = 1, UDim2.fromOffset(10, 0), UDim2.new(1, -118, 1, 0)
		name.Font, name.TextSize, name.TextColor3, name.TextXAlignment = Enum.Font.GothamBold, 15, TEXT, Enum.TextXAlignment.Left
		name.Text = (it and it.name or id) .. "  ×" .. n
		name.Parent = r
		local btn = Instance.new("TextButton")
		btn.AnchorPoint, btn.Position, btn.Size = Vector2.new(1, 0.5), UDim2.new(1, -8, 0.5, 0), UDim2.fromOffset(96, 32)
		btn.BackgroundColor3, btn.BorderSizePixel = dir == "take" and GREEN or Color3.fromRGB(215, 140, 40), 0
		btn.Font, btn.TextSize, btn.TextColor3, btn.Text = Enum.Font.GothamBlack, 14, Color3.fromRGB(16, 24, 18), action
		Instance.new("UICorner").Parent = btn
		btn.Parent = r
		btn.Activated:Connect(function()
			ev:FireServer(dir == "take" and "fridgeTake" or "fridgePut", id, 1)
		end)
	end
	local function paint()
		clear(fridgeList)
		clear(bagList)
		hint.Text = ("В холодильнике %d из %d. Еда не пропадает: положи из сумки или забери в сумку."):format(snap.total or 0, snap.max or 80)
		local fridgeIds = sortedIds(snap.fr)
		if #fridgeIds == 0 then
			local empty = Instance.new("TextLabel")
			empty.BackgroundTransparency, empty.Size = 1, UDim2.new(1, -8, 0, 60)
			empty.Font, empty.TextSize, empty.TextColor3, empty.TextWrapped = Enum.Font.GothamBold, 14, TEXT, true
			empty.Text = "Пусто. Купи еду и положи сюда из сумки."
			empty.Parent = fridgeList
		else
			for i, id in ipairs(fridgeIds) do
				row(fridgeList, i, id, snap.fr[id], "ВЗЯТЬ", "take")
			end
		end
		local bagIds = sortedIds(snap.bag)
		if #bagIds == 0 then
			local empty = Instance.new("TextLabel")
			empty.BackgroundTransparency, empty.Size = 1, UDim2.new(1, -8, 0, 60)
			empty.Font, empty.TextSize, empty.TextColor3, empty.TextWrapped = Enum.Font.GothamBold, 14, TEXT, true
			empty.Text = "В сумке нет еды."
			empty.Parent = bagList
		else
			for i, id in ipairs(bagIds) do
				row(bagList, i, id, snap.bag[id], "ПОЛОЖИТЬ", "put")
			end
		end
	end
	local function close()
		open = false
		win.Visible = false
	end
	local function show()
		open = true
		win.Visible = true
		paint()
	end
	shut.Activated:Connect(close)
	ev.OnClientEvent:Connect(function(what, data)
		if what == "fridge" and type(data) == "table" then
			snap = {
				fr = type(data.fr) == "table" and data.fr or {},
				bag = type(data.bag) == "table" and data.bag or {},
				total = tonumber(data.total) or 0,
				max = tonumber(data.max) or 80,
			}
			show()
		elseif what == "state" and open then
			ev:FireServer("fridge")
		end
	end)
	player:GetAttributeChangedSignal("FCInLobby"):Connect(function()
		if player:GetAttribute("FCInLobby") == true then close() end
	end)
end)
'''


def patch() -> None:
    client = (EXTRACT / "FlyCrashClient.lua").read_text(encoding="utf-8")
    client = must_replace(client, 'vl.Text = "v217"', 'vl.Text = "v218"', "stamp")
    (EXTRACT / "FlyCrashClient.lua").write_text(client, encoding="utf-8")

    shop = (EXTRACT / "ShopService.lua").read_text(encoding="utf-8")
    shop = must_replace(
        shop,
        "---------------------------------------------------------------- холодильник: еда из сумки хранится дома (общий на все твои дома)\n",
        FRIDGE_FUNCS + "---------------------------------------------------------------- холодильник: еда из сумки хранится дома (общий на все твои дома)\n",
        "fridge helpers",
    )
    shop = must_replace(
        shop,
        '''	elseif action == "hide" then -- убрать вещь из руки
		setHolding(p, nil)
		push(p)
	end
''',
        '''	elseif action == "hide" then -- убрать вещь из руки
		setHolding(p, nil)
		push(p)
	elseif action == "fridge" then
		Shop.fridgeOpen(p)
	elseif action == "fridgePut" and type(id) == "string" then
		Shop.fridgeMove(p, "put", id, 1)
	elseif action == "fridgeTake" and type(id) == "string" then
		Shop.fridgeMove(p, "take", id, 1)
	end
''',
        "fridge remote",
    )
    (EXTRACT / "ShopService.lua").write_text(shop, encoding="utf-8")

    mp = (EXTRACT / "MapFeatures.lua").read_text(encoding="utf-8")
    mp = must_replace(
        mp,
        '''		-- холодильник: E — положить еду из сумки, F / Y — забрать в сумку. Только хозяин дома
		local function mine(p)
			if model:GetAttribute("FCOwner") == p.UserId then return true end
			local svc = shopSvc()
			if svc then svc.say(p, "Это чужой холодильник") end
			return false
		end
		local put = prompt(fridge, "Холодильник", "Положить еду из сумки", 7)
		put.KeyboardKeyCode, put.GamepadKeyCode = Enum.KeyCode.E, Enum.KeyCode.ButtonX
		put.Triggered:Connect(function(p)
			local svc = mine(p) and shopSvc()
			if svc then svc.fridgePut(p) end
		end)
		local take = prompt(fridge, "Холодильник", "Взять еду в сумку", 7)
		take.KeyboardKeyCode, take.GamepadKeyCode = Enum.KeyCode.F, Enum.KeyCode.ButtonY
		take.Triggered:Connect(function(p)
			local svc = mine(p) and shopSvc()
			if not svc then return end
			if svc.fridgeCount(p) == 0 and food and p:GetAttribute("FCHold") == nil then -- пусто: хотя бы кола
				food:Fire(p, "cola")
				svc.say(p, "В холодильнике только кола. Купи еду в продуктовом и положи сюда — E")
				return
			end
			svc.fridgeTake(p)
		end)
''',
        '''		-- холодильник: открыть список еды. Только хозяин дома
		local function mine(p)
			if model:GetAttribute("FCOwner") == p.UserId then return true end
			local svc = shopSvc()
			if svc then svc.say(p, "Это чужой холодильник") end
			return false
		end
		local openFridge = prompt(fridge, "Холодильник", "Открыть холодильник", 8)
		openFridge.KeyboardKeyCode, openFridge.GamepadKeyCode = Enum.KeyCode.E, Enum.KeyCode.ButtonX
		openFridge.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
		openFridge.Triggered:Connect(function(p)
			local svc = mine(p) and shopSvc()
			if svc then svc.fridgeOpen(p) end
		end)
''',
        "fridge prompt",
    )
    (EXTRACT / "MapFeatures.lua").write_text(mp, encoding="utf-8")

    br = (EXTRACT / "BotRace.lua").read_text(encoding="utf-8")
    if "ХОЛОДИЛЬНИК: список еды" in br:
        raise SystemExit("BotRace already patched")
    br = br.rstrip() + "\n" + FRIDGE_UI
    (EXTRACT / "BotRace.lua").write_text(br, encoding="utf-8")
    print("patched scripts")


def bake() -> None:
    if OUT.exists() and OUT.resolve() == SRC.resolve():
        raise SystemExit("refusing to overwrite v217")
    before = sha256(SRC)
    print("v217 sha", before)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(SRC, OUT)
    sources = {
        "FlyCrashClient": (EXTRACT / "FlyCrashClient.lua").read_text(encoding="utf-8"),
        "BotRace": (EXTRACT / "BotRace.lua").read_text(encoding="utf-8"),
        "ShopService": (EXTRACT / "ShopService.lua").read_text(encoding="utf-8"),
        "MapFeatures": (EXTRACT / "MapFeatures.lua").read_text(encoding="utf-8"),
    }
    assert 'vl.Text = "v218"' in sources["FlyCrashClient"]
    assert "Открыть холодильник" in sources["MapFeatures"]
    assert "Взять еду в сумку" not in sources["MapFeatures"]
    assert "Shop.fridgeOpen" in sources["ShopService"]
    assert "ХОЛОДИЛЬНИК" in sources["BotRace"]
    print("parse rbxlx")
    tree = ET.parse(OUT)
    updated = {k: 0 for k in sources}
    for it in tree.getroot().iter("Item"):
        n = item_name(it)
        if it.get("class") in ("Script", "LocalScript", "ModuleScript") and n in sources:
            if set_source(it, sources[n]):
                updated[n] += 1
                print("updated", n)
    missing = [k for k, v in updated.items() if v < 1]
    if missing:
        raise SystemExit("not updated: " + ", ".join(missing))
    tree.write(OUT, encoding="utf-8", xml_declaration=True)
    if sha256(SRC) != before:
        raise SystemExit("v217 changed")
    print("v217 untouched")
    print("wrote", OUT, OUT.stat().st_size)


def verify() -> None:
    tree = ET.parse(OUT)
    root = tree.getroot()
    assert root.tag == "roblox"
    scripts = {}
    for it in root.iter("Item"):
        n = item_name(it)
        if n in ("FlyCrashClient", "BotRace", "ShopService", "MapFeatures"):
            for ps in it.find("Properties").findall("ProtectedString"):
                if ps.get("name") == "Source":
                    scripts[n] = ps.text or ""
    checks = {
        "stamp v218": 'vl.Text = "v218"' in scripts["FlyCrashClient"],
        "no v217 stamp": 'vl.Text = "v217"' not in scripts["FlyCrashClient"],
        "prompt open": "Открыть холодильник" in scripts["MapFeatures"],
        "old take prompt gone": "Взять еду в сумку" not in scripts["MapFeatures"],
        "fridgeOpen": "function Shop.fridgeOpen" in scripts["ShopService"],
        "fridgeMove keeps remainder": 'b.fr[id] = have - k > 0 and have - k or nil' in scripts["ShopService"],
        "client list": "В холодильнике" in scripts["BotRace"] and "ПОЛОЖИТЬ" in scripts["BotRace"],
        "dump still saves fr": "fr = fr" in scripts["ShopService"],
    }
    ok = True
    for k, v in checks.items():
        print(("OK  " if v else "FAIL"), k)
        ok = ok and v
    print("root", root.tag, "size", OUT.stat().st_size)
    if not ok:
        raise SystemExit("VERIFY_FAILED")
    print("ALL_OK")


def notes() -> None:
    (OUT_DIR / "NOTES.md").write_text(
        """# WelcomeToSerbia_v218

Файл: `WelcomeToSerbia_v218.rbxlx`
База: v217 (не перезаписана).

## Как открыть

1. Studio → File → Open → `C:\\stROBLOX\\WelcomeToSerbia_v218\\WelcomeToSerbia_v218.rbxlx`
2. Play. В углу должно быть **v218**.

## Холодильник

Подойди к белому холодильнику в своём доме. Подсказка: Холодильник / Открыть холодильник.
Откроется список: что лежит внутри и какая еда есть в сумке.
ВЗЯТЬ кладёт еду в сумку, ПОЛОЖИТЬ убирает из сумки в холодильник. Еда не пропадает.
""",
        encoding="utf-8",
    )


def main() -> None:
    patch()
    bake()
    verify()
    notes()


if __name__ == "__main__":
    main()
