-- FlyCrash: живой мир — ландшафт с травой, лоскутные поля, горы, море, облака, атмосфера.
-- Строится при запуске (пока игроки в ангаре). Поля генерирует файл места, данные ниже.

local Lighting = game:GetService("Lighting")
local Terrain = workspace.Terrain

---------------------------------------------------------------- СВЕТ И НЕБО
Lighting.ClockTime = 14.2
Lighting.Brightness = 2.6
Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 160)
Lighting.Ambient = Color3.fromRGB(70, 70, 80)
Lighting.EnvironmentDiffuseScale = 0.6
Lighting.EnvironmentSpecularScale = 0.5
Lighting.GlobalShadows = true

local function ensure(class, parent, props)
	local o = parent:FindFirstChildOfClass(class)
	if not o then
		o = Instance.new(class)
		for k, v in pairs(props) do o[k] = v end
		o.Parent = parent
	end
	return o
end
local atmo = ensure("Atmosphere", Lighting, {})
atmo.Density = 0.3
atmo.Offset = 0.42
atmo.Color = Color3.fromRGB(186, 208, 226)
atmo.Decay = Color3.fromRGB(150, 176, 204)
atmo.Glare = 0.18
atmo.Haze = 2.7
-- дальняя дымка в цвет неба: горизонт тает, стык воды и неба не читается
Lighting.FogColor = Color3.fromRGB(176, 204, 224)
Lighting.FogStart = 2800
Lighting.FogEnd = 7400
ensure("ColorCorrectionEffect", Lighting, { Saturation = 0.15, Contrast = 0.06, Brightness = 0.02 })
ensure("SunRaysEffect", Lighting, { Intensity = 0.06, Spread = 0.6 })
ensure("BloomEffect", Lighting, { Intensity = 0.35, Size = 24, Threshold = 1.7 })
ensure("Clouds", Terrain, { Cover = 0.55, Density = 0.6, Color = Color3.new(1, 1, 1) })

---------------------------------------------------------------- ЦВЕТА МАТЕРИАЛОВ (поля)
pcall(function() Terrain.Decoration = true end) -- колышущаяся трава
-- ландшафт принимает не все материалы: одна ошибка тут роняет весь скрипт, и травы нет
local function tint(mat, color)
	local ok, err = pcall(function() Terrain:SetMaterialColor(mat, color) end)
	if not ok then warn("FlyCrash: цвет ландшафта " .. tostring(mat) .. ": " .. tostring(err)) end
end
tint(Enum.Material.Grass, Color3.fromRGB(106, 158, 66))
tint(Enum.Material.LeafyGrass, Color3.fromRGB(78, 128, 52))
tint(Enum.Material.Sandstone, Color3.fromRGB(226, 202, 58))  -- рапс
tint(Enum.Material.Slate, Color3.fromRGB(105, 110, 118))
tint(Enum.Material.Basalt, Color3.fromRGB(70, 66, 64))
tint(Enum.Material.Cobblestone, Color3.fromRGB(150, 135, 125))
tint(Enum.Material.Limestone, Color3.fromRGB(212, 186, 120)) -- пшеница
tint(Enum.Material.Ground, Color3.fromRGB(128, 94, 62))      -- пашня
tint(Enum.Material.Mud, Color3.fromRGB(100, 76, 52))
tint(Enum.Material.Sand, Color3.fromRGB(226, 210, 160))
tint(Enum.Material.Rock, Color3.fromRGB(128, 126, 122))
Terrain.WaterColor = Color3.fromRGB(30, 95, 130)
Terrain.WaterTransparency = 0.6
Terrain.WaterWaveSize = 0.15
Terrain.WaterWaveSpeed = 8
Terrain.WaterReflectance = 0.6

-- Природный рельеф: холмы, озёра, поля, рваный берег, хребты. Аэропорты остаются ровными.
require(game:GetService("ServerScriptService"):WaitForChild("NaturalTerrain")).build({ roads = "420,-1900,420,2600;-700,-1900,-700,1900;-2600,1900,420,1900;-1900,-1200,420,-1200;420,2600,1900,2600;420,1700,1900,1700;1900,1700,1900,2600;420,450,2250,450;420,-1500,2250,-1500;2250,-1500,2250,450;-700,900,-1300,900;-1300,900,-1300,1900;-700,-600,-1900,-600;-1900,-1200,-1900,-600;-450,-1200,-450,-2700;-700,-1900,420,-1900" })
workspace:SetAttribute("WorldReady", true)
print("FlyCrash: WorldReady рано — ангар открыт, карта достраивается")

local function clearNamed(...)
	for _, name in ipairs({ ... }) do
		local o = workspace:FindFirstChild(name)
		if o then o:Destroy() end
	end
end

local function part(parent, name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = true
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color or Color3.fromRGB(70, 72, 76)
	if props then
		for k, v in pairs(props) do p[k] = v end
	end
	p.Parent = parent
	return p
end

local function labelBillboard(adornee, text, color)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(240, 48)
	bb.StudsOffset = Vector3.new(0, 8, 0)
	bb.AlwaysOnTop = true
	bb.Parent = adornee
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBlack
	tl.TextSize = 20
	tl.TextColor3 = color or Color3.fromRGB(255, 230, 80)
	tl.Text = text
	tl.Parent = bb
end

---------------------------------------------------------------- ТЕРМИНАЛ ГОРОДСКОГО АЭРОПОРТА
-- Два этажа. Внизу ЗАЛ ПРИЛЁТА: вход с перрона, лента багажа, табло прилётов, выход в город и стоянка такси.
-- Наверху ЗАЛ ОЖИДАНИЯ: ряды кресел, кафе, табло вылетов, окна во всю стену на полосу.
-- Деталь CityTerminal (пол первого этажа) остаётся: по ней сервер и клиент находят городской аэропорт.
-- Оси: перрон на западе (−X), город на востоке (+X), здание вытянуто вдоль Z.
local function buildCityTerminal(ap, TX, TZ)
	local rgb = Color3.fromRGB
	local M = Enum.Material
	local X0, X1, Z0, Z1 = TX - 20, TX + 20, TZ - 92, TZ + 92 -- 40 × 184, как старая коробка
	local G, F2, TOP = 4.2, 18.8, 32 -- пол первого этажа, пол второго, крыша
	local WALL, GLASS, FLOOR, DARK = rgb(226, 228, 232), rgb(150, 200, 225), rgb(214, 210, 200), rgb(46, 50, 58)
	local BLUE, YEL, WHITE = rgb(20, 70, 140), rgb(255, 205, 60), rgb(245, 245, 245)
	local m = Instance.new("Model")
	m.Name = "CityTerminalBuilding"
	m.Parent = ap
	local function box(name, x0, x1, y0, y1, z0, z1, col, props)
		return part(m, name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), col, props)
	end
	local function glass(name, x0, x1, y0, y1, z0, z1)
		return box(name, x0, x1, y0, y1, z0, z1, GLASS, { Material = M.Glass, Transparency = 0.55 })
	end
	local function deco(name, x0, x1, y0, y1, z0, z1, col, mat)
		return box(name, x0, x1, y0, y1, z0, z1, col, { Material = mat or M.SmoothPlastic, CanCollide = false, CanQuery = false, CastShadow = false })
	end
	local function sign(p, face, text, fg, bg, big)
		local g = Instance.new("SurfaceGui")
		g.Face, g.SizingMode, g.PixelsPerStud, g.LightInfluence = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, big and 30 or 40, 0.2
		g.Parent = p
		local l = Instance.new("TextLabel")
		l.Size, l.BackgroundColor3, l.TextScaled, l.Font = UDim2.fromScale(1, 1), bg or BLUE, true, Enum.Font.GothamBlack
		l.TextColor3, l.Text = fg or WHITE, text
		l.Parent = g
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0.03, 0), UDim.new(0.03, 0), UDim.new(0.08, 0), UDim.new(0.08, 0)
		pad.Parent = l
		return l
	end
	local function lamp(x, y, z, r)
		local q = deco("Lamp", x - 1.6, x + 1.6, y - 0.4, y, z - 1.6, z + 1.6, rgb(255, 240, 210), M.Neon)
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Shadows, l.Color = r or 30, 0.9, false, rgb(255, 240, 210)
		l.Parent = q
	end
	local function seatRow(x, y, z0, n, face) -- ряд кресел вдоль Z, face: 1 — смотрят на +X
		box("SeatBeam", x - 0.4, x + 0.4, y, y + 1.4, z0 - 1, z0 + n * 3 + 1, DARK, { Material = M.Metal })
		for i = 0, n - 1 do
			local z = z0 + 1.5 + i * 3
			box("SeatBack", x - face * 1.4 - 0.25, x - face * 1.4 + 0.25, y + 1.8, y + 4.4, z - 1.2, z + 1.2, BLUE)
			local st = Instance.new("Seat")
			st.Name, st.Anchored, st.Size, st.Color, st.Material = "Seat", true, Vector3.new(2.4, 0.5, 2.4), BLUE, M.Fabric
			st.CFrame = CFrame.new(x, y + 1.8, z) * CFrame.Angles(0, face > 0 and -math.pi / 2 or math.pi / 2, 0)
			st.Parent = m
		end
	end

	-- пол первого этажа: это и есть CityTerminal
	local floor1 = part(ap, "CityTerminal", Vector3.new(X1 - X0, 1.6, Z1 - Z0), CFrame.new(TX, G - 0.8, TZ), FLOOR, { Material = M.Marble })
	deco("FloorBand", X0 + 1, X1 - 1, G, G + 0.04, TZ - 2, TZ + 2, rgb(190, 184, 172), M.Marble)
	-- колонны по углам и через каждые 46
	for _, x in ipairs({ X0, X1 }) do
		for z = Z0, Z1, 46 do
			if math.abs(z - TZ) > 1 then box("Column", x - 1, x + 1, G, TOP, z - 1, z + 1, WALL, { Material = M.Concrete }) end -- посередине вход
		end
	end

	---------------- ПЕРВЫЙ ЭТАЖ: ЗАЛ ПРИЛЁТА
	-- запад (перрон): стекло, в середине широкий вход с перрона
	local DOOR_W = 16
	for _, r in ipairs({ { Z0, TZ - DOOR_W / 2 }, { TZ + DOOR_W / 2, Z1 } }) do
		box("Wall", X0 - 0.4, X0 + 0.4, G, G + 2.5, r[1], r[2], WALL, { Material = M.Concrete })
		glass("Window", X0 - 0.3, X0 + 0.3, G + 2.5, F2 - 1.2, r[1], r[2])
	end
	box("Wall", X0 - 0.4, X0 + 0.4, G + 11, F2 - 1.2, TZ - DOOR_W / 2, TZ + DOOR_W / 2, WALL, { Material = M.Concrete })
	local gateSign = box("ArrivalSign", X0 - 0.8, X0 - 0.4, G + 11.4, G + 13.8, TZ - 10, TZ + 10, BLUE)
	sign(gateSign, Enum.NormalId.Left, "ПРИЛЁТ · DOLASCI · ARRIVALS")
	-- восток (город): стекло, выход в город напротив входа
	for _, r in ipairs({ { Z0, TZ - DOOR_W / 2 }, { TZ + DOOR_W / 2, Z1 } }) do
		box("Wall", X1 - 0.4, X1 + 0.4, G, G + 2.5, r[1], r[2], WALL, { Material = M.Concrete })
		glass("Window", X1 - 0.3, X1 + 0.3, G + 2.5, F2 - 1.2, r[1], r[2])
	end
	box("Wall", X1 - 0.4, X1 + 0.4, G + 11, F2 - 1.2, TZ - DOOR_W / 2, TZ + DOOR_W / 2, WALL, { Material = M.Concrete })
	local exitSign = box("ExitSign", X1 + 0.4, X1 + 0.8, G + 11.4, G + 13.8, TZ - 10, TZ + 10, rgb(30, 120, 60))
	sign(exitSign, Enum.NormalId.Right, "ВЫХОД В ГОРОД · IZLAZ · EXIT", WHITE, rgb(30, 120, 60))
	-- торцы глухие
	for _, z in ipairs({ Z0, Z1 }) do box("Wall", X0, X1, G, TOP, z - 0.4, z + 0.4, WALL, { Material = M.Concrete }) end
	-- надпись над залом
	local hall = box("HallSign", TX - 12, TX + 12, F2 - 4, F2 - 1.6, TZ + 30, TZ + 30.4, BLUE)
	sign(hall, Enum.NormalId.Front, "ЗАЛ ПРИЛЁТА")
	-- лента багажа: овал из бортика и ленты, на ней чемоданы
	local BZ = TZ + 52
	box("Carousel", TX - 6, TX + 6, G, G + 1.6, BZ - 14, BZ + 14, rgb(120, 124, 130), { Material = M.Metal })
	deco("CarouselBelt", TX - 7, TX + 7, G + 1.6, G + 1.75, BZ - 15, BZ + 15, rgb(36, 36, 40), M.Rubber)
	box("CarouselCore", TX - 3, TX + 3, G + 1.6, G + 3, BZ - 11, BZ + 11, rgb(150, 154, 160), { Material = M.Metal })
	local bags = { rgb(190, 50, 50), rgb(40, 90, 170), rgb(40, 40, 44), rgb(230, 160, 40), rgb(90, 140, 70) }
	for i = 0, 7 do
		local side = i % 2 == 0 and -1 or 1
		local z = BZ - 12 + i * 3.2
		deco("Suitcase", TX + side * 5 - 1, TX + side * 5 + 1, G + 1.75, G + 3.2, z - 0.8, z + 0.8, bags[i % #bags + 1])
	end
	local belt = box("CarouselSign", TX - 4, TX + 4, F2 - 5.5, F2 - 3.5, BZ - 0.2, BZ + 0.2, YEL)
	sign(belt, Enum.NormalId.Front, "БАГАЖ · PRTLJAG  1", DARK, YEL)
	-- табло прилётов на южной стене
	local board = box("ArrivalsBoard", TX - 14, TX + 14, G + 4, G + 11, Z0 + 0.4, Z0 + 0.8, rgb(12, 16, 24))
	sign(board, Enum.NormalId.Back, "ПРИЛЁТЫ\nОСТРОВ-УБЕЖИЩЕ   ПРИБЫЛ\nАЭРОДРОМ   ПРИБЫЛ\nВОЕННАЯ БАЗА   ЗАДЕРЖАН", YEL, rgb(12, 16, 24), true)
	-- справочная
	box("InfoDesk", TX, TX + 8, G, G + 3.6, TZ - 56, TZ - 44, WHITE, { Material = M.Marble }) -- левее лестницы
	local info = box("InfoSign", TX + 2, TX + 6, G + 5, G + 7, TZ - 50.2, TZ - 49.8, BLUE)
	sign(info, Enum.NormalId.Front, "i  СПРАВКИ")
	-- скамейки у выхода в город
	for _, z in ipairs({ TZ - 22, TZ + 22 }) do seatRow(TX + 10, G, z - 6, 4, 1) end
	-- лестница на второй этаж вдоль восточной стены. Низ открыт в зал (на север), поднимается на юг,
	-- наверху площадка у торца. Над всем пролётом проём в перекрытии — голова не упирается в потолок.
	-- Перила только наверху, вокруг проёма: внизу на лестницу можно зайти и сбоку
	local SX0, SX1 = X1 - 9, X1 - 1
	local STEP, RISE = 2.4, (F2 - G) / 10
	local LOW = Z0 + 42 -- низ лестницы
	local TOPZ = LOW - 10 * STEP -- край верхней ступеньки = край площадки, без щели
	for i = 1, 10 do
		box("Step", SX0, SX1, G, G + i * RISE, LOW - i * STEP, LOW - (i - 1) * STEP, rgb(170, 164, 154), { Material = M.Concrete })
	end
	local up = box("StairSign", SX0 - 1.4, SX0 - 1.2, G + 3, G + 5.4, LOW + 2, LOW + 10, BLUE)
	sign(up, Enum.NormalId.Left, "▲ ЗАЛ ОЖИДАНИЯ")
	box("StairSignPost", SX0 - 1.4, SX0 - 1, G, G + 3, LOW + 5.8, LOW + 6.2, DARK, { Material = M.Metal })
	for x = TX - 10, TX + 10, 10 do
		for z = Z0 + 20, Z1 - 20, 30 do lamp(x, F2 - 1.2, z, 32) end
	end

	---------------- ВТОРОЙ ЭТАЖ: ЗАЛ ОЖИДАНИЯ
	local holeZ0, holeZ1 = TOPZ, LOW -- проём над лестницей: x SX0..X1
	box("Slab", X0, X1, F2 - 1.2, F2, Z0, holeZ0, FLOOR, { Material = M.Marble }) -- площадка у торца, сюда выходишь с лестницы
	box("Slab", X0, SX0, F2 - 1.2, F2, holeZ0, holeZ1, FLOOR, { Material = M.Marble })
	box("Slab", X0, X1, F2 - 1.2, F2, holeZ1, Z1, FLOOR, { Material = M.Marble })
	box("HoleRail", SX0 - 0.3, SX0, F2, F2 + 3.4, holeZ0, holeZ1, DARK, { Material = M.Metal, Transparency = 0.3 })
	box("HoleRail", SX0, X1, F2, F2 + 3.4, holeZ1 - 0.3, holeZ1, DARK, { Material = M.Metal, Transparency = 0.3 })
	-- синий пояс между этажами: только полосы по наружным стенам (раньше был сплошной плитой и закрывал проём лестницы)
	box("Belt", X0 - 0.6, X0 + 0.2, F2 - 1.6, F2, Z0, Z1, BLUE)
	box("Belt", X1 - 0.2, X1 + 0.6, F2 - 1.6, F2, Z0, Z1, BLUE)
	box("Belt", X0 - 0.6, X1 + 0.6, F2 - 1.6, F2, Z0 - 0.6, Z0 + 0.2, BLUE)
	box("Belt", X0 - 0.6, X1 + 0.6, F2 - 1.6, F2, Z1 - 0.2, Z1 + 0.6, BLUE)
	-- окна во всю стену на запад (полоса) и на восток (город)
	for _, x in ipairs({ X0, X1 }) do
		box("Wall", x - 0.4, x + 0.4, F2, F2 + 1.2, Z0, Z1, WALL, { Material = M.Concrete })
		glass("Window", x - 0.3, x + 0.3, F2 + 1.2, TOP - 1, Z0, Z1)
	end
	local wait = box("WaitSign", TX - 12, TX + 12, TOP - 4.4, TOP - 2, TZ - 30, TZ - 29.6, BLUE)
	sign(wait, Enum.NormalId.Back, "ЗАЛ ОЖИДАНИЯ · ČEKAONICA")
	-- ряды кресел лицом к окнам на полосу
	for _, z in ipairs({ TZ - 26, TZ + 4, TZ + 34 }) do
		seatRow(X0 + 8, F2, z - 9, 6, -1)
		seatRow(X0 + 15, F2, z - 9, 6, 1)
	end
	-- табло вылетов на северной стене
	local dep = box("DeparturesBoard", TX - 14, TX + 14, F2 + 3, F2 + 10, Z1 - 0.8, Z1 - 0.4, rgb(12, 16, 24))
	sign(dep, Enum.NormalId.Front, "ВЫЛЕТЫ · ODLASCI\nОСТРОВ-УБЕЖИЩЕ   ПОСАДКА\nАЭРОДРОМ   ПО РАСПИСАНИЮ\nСЕРБИЯ   ДОБРО ПОЖАЛОВАТЬ!", YEL, rgb(12, 16, 24), true)
	-- кафе у южного торца: стойка, меню, столики
	local CZ0 = holeZ1 + 4 -- севернее проёма лестницы
	box("CafeCounter", X0 + 2, X0 + 16, F2, F2 + 3.6, CZ0, CZ0 + 3, rgb(150, 104, 66), { Material = M.Wood })
	box("CafeTop", X0 + 1.8, X0 + 16.2, F2 + 3.6, F2 + 4, CZ0 - 0.2, CZ0 + 3.2, DARK, { Material = M.Marble })
	local menu = box("CafeSign", X0 + 3, X0 + 15, F2 + 7, F2 + 9.4, CZ0 + 0.4, CZ0 + 0.8, rgb(150, 40, 40))
	sign(menu, Enum.NormalId.Back, "КАФЕ «ВЗЛЁТ» · KAFIĆ", WHITE, rgb(150, 40, 40))
	local stand = box("CafeStand", X0 + 8, X0 + 10, F2 + 4, F2 + 4.6, CZ0 + 1, CZ0 + 2, YEL, { CanCollide = false })
	for _, q in ipairs({ { X0 + 22, CZ0 + 6 }, { X0 + 29, CZ0 + 6 }, { X0 + 22, CZ0 + 16 }, { X0 + 29, CZ0 + 16 } }) do
		box("CafeTable", q[1] - 2, q[1] + 2, F2 + 2.8, F2 + 3.2, q[2] - 2, q[2] + 2, WHITE, { Material = M.Marble })
		box("CafeLeg", q[1] - 0.3, q[1] + 0.3, F2, F2 + 2.8, q[2] - 0.3, q[2] + 0.3, DARK, { Material = M.Metal })
	end
	-- растения в кадках
	for _, z in ipairs({ TZ - 44, TZ + 20, TZ + 70 }) do
		for _, x in ipairs({ X1 - 4 }) do
			box("Pot", x - 1.2, x + 1.2, F2, F2 + 2, z - 1.2, z + 1.2, rgb(160, 110, 70))
			local leaf = deco("Plant", x - 2.2, x + 2.2, F2 + 2, F2 + 6.4, z - 2.2, z + 2.2, rgb(70, 130, 60), M.Grass)
			leaf.Shape = Enum.PartType.Ball
		end
	end
	for x = TX - 10, TX + 10, 10 do
		for z = Z0 + 20, Z1 - 20, 30 do lamp(x, TOP - 1, z, 30) end
	end
	-- крыша и бортик, огни на крыше
	box("Roof", X0 - 1, X1 + 1, TOP, TOP + 1.4, Z0 - 1, Z1 + 1, rgb(90, 92, 98), { Material = M.Metal })
	for _, z in ipairs({ Z0 - 1, Z1 + 1 }) do box("Parapet", X0 - 1, X1 + 1, TOP + 1.4, TOP + 3, z - 0.4, z + 0.4, BLUE) end
	for _, x in ipairs({ X0 - 1, X1 + 1 }) do box("Parapet", x - 0.4, x + 0.4, TOP + 1.4, TOP + 3, Z0 - 1, Z1 + 1, BLUE) end
	local roofSign = box("RoofSign", X1 - 0.2, X1 + 0.6, TOP + 3, TOP + 9, TZ - 30, TZ + 30, BLUE)
	sign(roofSign, Enum.NormalId.Right, "АЭРОДРОМ ГРАД · AERODROM", WHITE, BLUE, true)
	local roofSignW = box("RoofSign", X0 - 0.6, X0 + 0.2, TOP + 3, TOP + 9, TZ - 30, TZ + 30, BLUE)
	sign(roofSignW, Enum.NormalId.Left, "WELCOME TO SERBIA", YEL, BLUE, true)
	-- стоянка такси у выхода в город
	box("TaxiStop", X1, X1 + 16, G - 1.6, G, TZ - 14, TZ + 14, rgb(120, 122, 128), { Material = M.Concrete }) -- площадка вровень с полом
	deco("TaxiLine", X1 + 4, X1 + 16, G, G + 0.04, TZ - 12, TZ + 12, rgb(230, 190, 40))
	box("TaxiPost", X1 + 5, X1 + 5.6, G, G + 9, TZ + 12.7, TZ + 13.3, DARK, { Material = M.Metal }) -- сбоку, не на пути из двери
	local tp = box("TaxiSignBoard", X1 + 4.6, X1 + 6, G + 7, G + 9.6, TZ + 10, TZ + 16, YEL)
	sign(tp, Enum.NormalId.Right, "TAXI", DARK, YEL)
	-- пандус со стороны города: снаружи газон ниже пола на два с лишним стада
	local ramp = Instance.new("WedgePart")
	ramp.Name, ramp.Anchored, ramp.Size = "CityRamp", true, Vector3.new(DOOR_W, G - 1.8, 10)
	-- у клина высокая сторона по +Z; поворот на −90° разворачивает её на −X, к площадке и двери
	ramp.CFrame = CFrame.new(X1 + 21, (G + 1.8) / 2, TZ) * CFrame.Angles(0, -math.pi / 2, 0)
	ramp.Color, ramp.Material = rgb(170, 164, 154), M.Concrete
	ramp.Parent = m
	return floor1, stand
end

local function buildMilitaryBase()
	local BX, BZ = -2400, -2200
	local old = workspace:FindFirstChild("MilitaryBase")
	if old then old:Destroy() end
	local base = Instance.new("Model")
	base.Name = "MilitaryBase"
	base.Parent = workspace
	-- расширенная площадка: выровнять рельеф и убрать холмы/известняк
	-- по Z шире полосы: забор не должен стоять на торце ВПП
	Terrain:FillBlock(CFrame.new(BX, 80, BZ - 40), Vector3.new(1100, 180, 1860), Enum.Material.Air)
	local ASPH = Color3.fromRGB(48, 50, 48)
	local CONC = Color3.fromRGB(118, 120, 112)
	local OLIVE = Color3.fromRGB(78, 86, 58)
	local WALL = Color3.fromRGB(96, 98, 90)
	local YELLOW = Color3.fromRGB(214, 176, 42)
	local RY = 3.2
	-- только Terrain-газон: Part Ground давал z-fighting с асфальтом/травой
	-- газон раньше был уже выемки, и вокруг базы оставался сухой ров. Теперь плита шире, края сходят ступенями
	for _, s in ipairs({ { 64, 1.2 }, { 32, 2.5 }, { 4, 3.9 } }) do
		local low = -12
		Terrain:FillBlock(CFrame.new(BX, (s[2] + low) / 2, BZ - 40), Vector3.new(1100 + s[1] * 2, s[2] - low, 1860 + s[1] * 2), Enum.Material.Grass)
	end
	local function box(name, size, cf, color, mat, query)
		return part(base, name, size, cf, color, {
			Material = mat or Enum.Material.Concrete,
			CanQuery = query ~= false,
		})
	end
	local function deco(name, size, cf, color)
		return part(base, name, size, cf, color, { CanCollide = false, CanQuery = false, Material = Enum.Material.SmoothPlastic })
	end
	local function lamp(x, z)
		box("Lamp", Vector3.new(0.7, 14, 0.7), CFrame.new(x, RY + 8, z), Color3.fromRGB(40, 42, 40), Enum.Material.Metal)
		local bulb = part(base, "LampBulb", Vector3.new(1.4, 0.5, 2.4), CFrame.new(x, RY + 15.2, z),
			Color3.fromRGB(255, 220, 160), { Material = Enum.Material.Neon, CanCollide = false, CanQuery = false })
		local light = Instance.new("PointLight")
		light.Brightness = 1.3
		light.Range = 42
		light.Color = Color3.fromRGB(255, 214, 150)
		light.Parent = bulb
	end
	local GRASS = Color3.fromRGB(78, 108, 58)
	local WHITE = Color3.fromRGB(226, 226, 220)
	-- асфальт чуть выше террейна, без общей Ground-плиты
	local function road(sx, sz, x, z)
		box("Road", Vector3.new(sx, 0.55, sz), CFrame.new(BX + x, RY + 1.15, BZ + z), ASPH, Enum.Material.Asphalt)
	end
	local function line(sx, sz, x, z)
		deco("Lane", Vector3.new(sx, 0.06, sz), CFrame.new(BX + x, RY + 1.48, BZ + z), YELLOW)
	end
	-- главная ВПП как у аэропорта: вдоль Z, ширина ~100, длина ~1000
	local RW_W, RW_L = 100, 1000
	local RW_X, RW_Z = -120, -40
	-- забор дальше торцов полосы: север z=-540, юг z=+460
	local fenceN, fenceS = -860, 800
	-- трава базы до y≈3.9 — полосу поднимаем выше и вырезаем воздух, иначе ВПП тонет в газоне
	local RW_Y = RY + 2.35
	Terrain:FillBlock(CFrame.new(BX + RW_X, 10, BZ + RW_Z), Vector3.new(RW_W + 48, 20, RW_L + 48), Enum.Material.Air)
	Terrain:FillBlock(CFrame.new(BX + RW_X, 2.2, BZ + RW_Z), Vector3.new(RW_W + 24, 4.4, RW_L + 24), Enum.Material.Asphalt)
	local RW_COL = Color3.fromRGB(32, 34, 34)
	box("MilRunway", Vector3.new(RW_W, 2.0, RW_L), CFrame.new(BX + RW_X, RW_Y, BZ + RW_Z), RW_COL, Enum.Material.Asphalt)
	local function mark(name, size, cf)
		local p = part(base, name, size, cf, WHITE, {
			Material = Enum.Material.Neon, CanCollide = false, CanQuery = false,
		})
		return p
	end
	-- осевая, кромки и пороги — Neon, чтобы полоса читалась издалека
	for z = -RW_L / 2 + 20, RW_L / 2 - 20, 48 do
		mark("CenterDash", Vector3.new(2.2, 0.12, 30), CFrame.new(BX + RW_X, RW_Y + 1.08, BZ + RW_Z + z))
	end
	mark("EdgeL", Vector3.new(1.6, 0.1, RW_L - 8), CFrame.new(BX + RW_X - RW_W / 2 + 3, RW_Y + 1.05, BZ + RW_Z))
	mark("EdgeR", Vector3.new(1.6, 0.1, RW_L - 8), CFrame.new(BX + RW_X + RW_W / 2 - 3, RW_Y + 1.05, BZ + RW_Z))
	for i = 0, 6 do
		mark("ThreshN", Vector3.new(9, 0.1, 3.4), CFrame.new(BX + RW_X - 30 + i * 10, RW_Y + 1.08, BZ + RW_Z - RW_L / 2 + 22))
		mark("ThreshS", Vector3.new(9, 0.1, 3.4), CFrame.new(BX + RW_X - 30 + i * 10, RW_Y + 1.08, BZ + RW_Z + RW_L / 2 - 22))
	end
	for z = -RW_L / 2 + 40, RW_L / 2 - 40, 90 do
		for _, s in ipairs({ -1, 1 }) do
			lamp(BX + RW_X + s * (RW_W / 2 - 2), BZ + RW_Z + z)
		end
	end
	-- рулёжка к перрону/ангарам справа от полосы
	road(60, 420, -40, -120) -- вплотную к полосе, под стоянкой самолётов (раньше шла сквозь казармы)
	-- перрон самолётов у ангаров (ангары сдвинуты севернее, чтобы не клипать джеты)
	road(380, 120, 130, -185)
	-- площадки стоянки у полосы, не у ворот ангара
	for i = 0, 3 do
		deco("JetPad", Vector3.new(44, 0.1, 30), CFrame.new(BX + RW_X + 58, RY + 1.72, BZ + RW_Z - 200 + i * 78), Color3.fromRGB(58, 60, 56))
	end
	-- главная дорога от ворот и кольцо
	road(24, 520, 160, 40)
	line(0.4, 420, 156, 85)
	line(0.4, 420, 164, 85)
	road(330, 20, 155, 95)
	part(base, "Round", Vector3.new(0.45, 48, 48), CFrame.new(BX + 160, RY + 1.15, BZ + 95) * CFrame.Angles(0, 0, math.rad(90)),
		ASPH, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Asphalt, CanCollide = true })
	-- стоянка у ворот и танковый двор справа
	road(110, 78, 40, 220)
	road(24, 502, 160, 549) -- до самых ворот: раньше асфальт обрывался посреди газона
	line(0.4, 490, 156, 540)
	line(0.4, 490, 164, 540)
	road(56, 20, 121, 220)
	road(200, 120, 250, 200)
	-- КПП у южных ворот
	local gz = BZ + fenceS
	box("Booth", Vector3.new(12, 11, 10), CFrame.new(BX + 132, RY + 6.5, gz), CONC, Enum.Material.Concrete)
	box("Booth", Vector3.new(12, 11, 10), CFrame.new(BX + 188, RY + 6.5, gz), CONC, Enum.Material.Concrete)
	deco("BoothWin", Vector3.new(8, 3, 0.4), CFrame.new(BX + 132, RY + 8, gz + 5.2), Color3.fromRGB(150, 196, 214))
	deco("BoothWin", Vector3.new(8, 3, 0.4), CFrame.new(BX + 188, RY + 8, gz - 5.2), Color3.fromRGB(150, 196, 214))
	box("GateRoof", Vector3.new(70, 1.2, 14), CFrame.new(BX + 160, RY + 13, gz), Color3.fromRGB(70, 74, 68), Enum.Material.Metal)
	part(base, "Arm", Vector3.new(16, 0.7, 1.1), CFrame.new(BX + 152, RY + 4.2, gz), Color3.fromRGB(190, 46, 40),
		{ Material = Enum.Material.Metal, CanCollide = false, CanQuery = false })
	part(base, "Arm", Vector3.new(16, 0.7, 1.1), CFrame.new(BX + 168, RY + 4.2, gz), Color3.fromRGB(230, 230, 230),
		{ Material = Enum.Material.Metal, CanCollide = false, CanQuery = false })
	local function block(name, sx, sy, sz, x, z, color)
		local b = box(name, Vector3.new(sx, sy, sz), CFrame.new(BX + x, RY + sy * 0.5 + 1, BZ + z), color, Enum.Material.Concrete)
		box(name .. "Roof", Vector3.new(sx + 4, 1.3, sz + 4), CFrame.new(BX + x, RY + sy + 1.6, BZ + z), Color3.fromRGB(168, 170, 164), Enum.Material.Slate)
		if name ~= "Hangar" then -- окна и дверь, чтобы это были дома, а не серые коробки
			for _, s in ipairs({ -1, 1 }) do
				for wx = -sx / 2 + 8, sx / 2 - 8, 10 do
					if s < 0 or math.abs(wx) > 5 then
						deco("BaseWindow", Vector3.new(5, 3.4, 0.3), CFrame.new(BX + x + wx, RY + 1 + sy * 0.62, BZ + z + s * (sz / 2 + 0.1)), Color3.fromRGB(96, 140, 168))
					end
				end
			end
			deco("BaseDoor", Vector3.new(6, 8, 0.3), CFrame.new(BX + x, RY + 5, BZ + z + sz / 2 + 0.1), Color3.fromRGB(70, 78, 58))
		end
		return b
	end
	block("Barracks", 78, 12, 32, 40, -20, Color3.fromRGB(186, 188, 180))
	block("Barracks", 88, 14, 36, 45, 55, Color3.fromRGB(176, 178, 170))
	block("Barracks", 46, 11, 26, 20, 130, Color3.fromRGB(168, 170, 162))
	block("HQ", 64, 16, 36, 115, 14, CONC) -- стоял углом внутри казармы
	box("Tower", Vector3.new(12, 42, 12), CFrame.new(BX + 200, RY + 22, BZ - 40), OLIVE, Enum.Material.Concrete)
	box("TowerCab", Vector3.new(18, 8, 18), CFrame.new(BX + 200, RY + 46, BZ - 40), Color3.fromRGB(170, 206, 214), Enum.Material.Glass)
	box("RadarMast", Vector3.new(6, 28, 6), CFrame.new(BX + 250, RY + 15, BZ - 55), Color3.fromRGB(150, 46, 40), Enum.Material.Metal)
	part(base, "Radar", Vector3.new(10, 10, 10), CFrame.new(BX + 250, RY + 32, BZ - 55), WHITE,
		{ Shape = Enum.PartType.Ball, Material = Enum.Material.SmoothPlastic })
	-- ангары севернее перрона: джеты на JetPad у полосы больше не лезут в ворота
	local hang = block("Hangar", 62, 16, 36, 220, -290, Color3.fromRGB(150, 154, 158))
	block("Hangar", 62, 16, 36, 300, -290, Color3.fromRGB(140, 144, 148))
	box("HangarMouth", Vector3.new(40, 10, 2), CFrame.new(BX + 220, RY + 6, BZ - 271), Color3.fromRGB(30, 32, 30), Enum.Material.SmoothPlastic)
	box("HangarMouth", Vector3.new(40, 10, 2), CFrame.new(BX + 300, RY + 6, BZ - 271), Color3.fromRGB(30, 32, 30), Enum.Material.SmoothPlastic)
	labelBillboard(hang, "ВОЕННАЯ БАЗА", Color3.fromRGB(220, 60, 50))
	part(base, "Helipad", Vector3.new(1.2, 36, 36), CFrame.new(BX + 360, RY + 1.52, BZ - 250) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(54, 56, 52), { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Asphalt, CanCollide = false, CanQuery = false })
	deco("HeliH", Vector3.new(2.2, 0.1, 14), CFrame.new(BX + 360, RY + 2.05, BZ - 250), WHITE)
	for _, fx in ipairs({ -22, 0, 22 }) do
		part(base, "Fuel", Vector3.new(22, 14, 14), CFrame.new(BX + 300 + fx, RY + 12, BZ + 10) * CFrame.Angles(0, 0, math.rad(90)),
			WHITE, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal })
	end
	box("FuelCanopy", Vector3.new(70, 1, 28), CFrame.new(BX + 300, RY + 10, BZ + 70), Color3.fromRGB(70, 74, 68), Enum.Material.Metal)
	box("Pump", Vector3.new(18, 6, 10), CFrame.new(BX + 300, RY + 4, BZ + 70), CONC, Enum.Material.Concrete)
	for _, x in ipairs({ -32, 32 }) do -- навес заправки висел в воздухе: ставим на столбы
		for _, z in ipairs({ -11, 11 }) do
			box("CanopyPost", Vector3.new(1.2, 6, 1.2), CFrame.new(BX + 300 + x, RY + 6.8, BZ + 70 + z), Color3.fromRGB(150, 152, 148), Enum.Material.Metal)
		end
	end
	local function wall(sx, sz, x, z)
		-- стена из секций по ~20: каждую можно проломить отдельно (FlyCrashServer, CAR.knock)
		local long = math.max(sx, sz)
		local n = math.max(1, math.floor(long / 20 + 0.5))
		local step = long / n
		for i = 1, n do
			local o = -long / 2 + (i - 0.5) * step
			local size = sx > sz and Vector3.new(step, 12, sz) or Vector3.new(sx, 12, step)
			box("BaseWall", size, CFrame.new(sx > sz and x + o or x, RY + 7, sx > sz and z or z + o), WALL, Enum.Material.Concrete)
		end
	end
	-- периметр дальше торцов ВПП, ворота у x=160
	wall(8, fenceS - fenceN, BX - 420, BZ + (fenceN + fenceS) / 2)
	wall(8, fenceS - fenceN, BX + 420, BZ + (fenceN + fenceS) / 2)
	wall(840, 8, BX, BZ + fenceN)
	wall(545, 8, BX - 147, BZ + fenceS)
	wall(225, 8, BX + 308, BZ + fenceS)
	-- столбы ворот у выезда на дорогу
	box("GatePost", Vector3.new(6, 14, 6), CFrame.new(BX + 132, RY + 8, BZ + fenceS), OLIVE, Enum.Material.Concrete)
	box("GatePost", Vector3.new(6, 14, 6), CFrame.new(BX + 188, RY + 8, BZ + fenceS), OLIVE, Enum.Material.Concrete)
	for _, s in ipairs({ { -400, fenceN + 20 }, { 400, fenceN + 20 }, { -400, fenceS - 20 }, { 400, fenceS - 20 } }) do
		box("Corner", Vector3.new(10, 22, 10), CFrame.new(BX + s[1], RY + 12, BZ + s[2]), OLIVE, Enum.Material.Concrete)
		box("CornerTop", Vector3.new(14, 2, 14), CFrame.new(BX + s[1], RY + 24, BZ + s[2]), CONC, Enum.Material.Metal)
	end
	for _, s in ipairs({ -1, 1 }) do
		lamp(BX + 160 + s * 18, BZ + 280)
		lamp(BX + 160 + s * 18, BZ + 100)
		lamp(BX + RW_X + s * 40, BZ + RW_Z - 200)
		lamp(BX + RW_X + s * 40, BZ + RW_Z + 200)
	end
	-- деревья внутри базы убрать (висят над выровненной площадкой)
	do
		local veg = workspace:FindFirstChild("Vegetation")
		if veg then
			local drop = {}
			for _, p in ipairs(veg:GetDescendants()) do
				if p:IsA("BasePart") then
					local dx = math.abs(p.Position.X - BX)
					local dz = math.abs(p.Position.Z - BZ)
					if dx < 620 and dz < 1010 then table.insert(drop, p) end
				end
			end
			for _, p in ipairs(drop) do p:Destroy() end
		end
	end
	-- выезд не прямо в холм: коротко на юг, затем на восток вдоль забора и к трассе
	local roadTop = RY + 1.15
	local function exitLeg(x1, z1, x2, z2)
		local alongX = math.abs(z1 - z2) < 1
		local len = alongX and math.abs(x2 - x1) or math.abs(z2 - z1)
		if len < 4 then return end
		local mx, mz = (x1 + x2) / 2, (z1 + z2) / 2
		local air = alongX and Vector3.new(len + 12, 48, 40) or Vector3.new(40, 48, len + 12)
		local bed = alongX and Vector3.new(len + 12, 6, 40) or Vector3.new(40, 6, len + 12)
		Terrain:FillBlock(CFrame.new(mx, roadTop + 20, mz), air, Enum.Material.Air)
		Terrain:FillBlock(CFrame.new(mx, roadTop - 4, mz), bed, Enum.Material.Ground)
		local size = alongX and Vector3.new(len, 1.2, 22) or Vector3.new(22, 1.2, len)
		box("ExitRoad", size, CFrame.new(mx, roadTop, mz), ASPH, Enum.Material.Asphalt)
	end
	local gateZ = BZ + fenceS
	local turnZ = gateZ + 70
	local outX = -1900
	exitLeg(BX + 160, gateZ, BX + 160, turnZ)
	exitLeg(BX + 160, turnZ, outX, turnZ)
	exitLeg(outX, turnZ, outX, -1200)
	print("FlyCrash: военная база собрана (ворота у дороги, без мерцания земли)")
end
do
	local ok, err = pcall(buildMilitaryBase)
	if ok then
		print("FlyCrash: военная база — сразу после хелперов")
	else
		warn("FlyCrash: база не собралась: " .. tostring(err))
	end
end


-- океан за краем карты. Куски кладём внахлёст: стык впритык даёт светлую полосу на воде.
task.spawn(function()
	local SEA = Enum.Material.Water
	local function band(x0, x1, z0, z1)
		local step, overlap = 4096, 96
		for x = x0, x1 - 1, step do
			for z = z0, z1 - 1, step do
				local w = math.min(step, x1 - x)
				local d = math.min(step, z1 - z)
				-- нахлёст только внутрь соседнего куска, не на сушу за границей полосы
				if x + step < x1 then w += overlap end
				if z + step < z1 then d += overlap end
				Terrain:FillBlock(CFrame.new(x + w / 2, -14, z + d / 2), Vector3.new(w, 32, d), SEA)
			end
			task.wait()
		end
	end
	-- восточнее острова одним полотном, включая бывшую щель по краю вокселей
	-- море начинается восточнее развёрнутого острова, чтобы не залить торец полосы
	band(6300, 24000, -18000, 18000)
	band(-20000, 5600, 6144, 18000)
	band(-20000, 5600, -18000, -6144)
	band(-20000, -6144, -6200, 6200)
	-- остров-убежище вдоль востока: длинная ось по X, заход с моря и с материка
	local IX, IZ = 4900, 0
	for _, zcap in ipairs({ 900, -900 }) do
		Terrain:FillBlock(CFrame.new(IX, 10, zcap), Vector3.new(1200, 48, 1000), Enum.Material.Air)
		Terrain:FillBlock(CFrame.new(IX, -6, zcap), Vector3.new(1200, 20, 1000), Enum.Material.Water)
	end
	Terrain:FillBlock(CFrame.new(IX, -4, IZ), Vector3.new(2300, 16, 860), Enum.Material.Sand)
	Terrain:FillBlock(CFrame.new(IX, -2, IZ), Vector3.new(2100, 12, 720), Enum.Material.Grass)
	Terrain:FillBlock(CFrame.new(IX, 30, IZ), Vector3.new(2200, 50, 700), Enum.Material.Air)
	print("FlyCrash: океан доведён до горизонта")
end)

-- Место уже с ландшафтом (его сохранили из Studio) не перестраиваем: иначе каждый Play
-- заново насыпает горы и поля, и игроки ждут минуту в пустом небе.
local function terrainFilled(a, b)
	local ok, frac = pcall(function()
		local region = Region3.new(a, b):ExpandToGrid(4)
		local materials = Terrain:ReadVoxels(region, 4)
		local size = materials.Size
		local filled, total = 0, size.X * size.Y * size.Z
		if total <= 0 then return 0 end
		for x = 1, size.X do
			for y = 1, size.Y do
				for z = 1, size.Z do
					if materials[x][y][z] ~= Enum.Material.Air then filled += 1 end
				end
			end
		end
		return filled / total
	end)
	return ok and type(frac) == "number" and frac or 0
end
local already = math.max(
	terrainFilled(Vector3.new(-480, -12, 360), Vector3.new(-400, 8, 440)),
	terrainFilled(Vector3.new(700, -12, -80), Vector3.new(780, 8, 40))
)
if true then
	print("FlyCrash: старые горы-шары не строю, рельеф делает NaturalTerrain")
else

---------------------------------------------------------------- ЗЕМЛЯ: трава до берега (верх = 0)
for x = -6144, 2048, 2048 do
	for z = -6144, 4096, 2048 do
		local w = (x == 2048) and 760 or 2048
		Terrain:FillBlock(CFrame.new(x + w / 2, -4, z + 1024), Vector3.new(w, 8, 2048), Enum.Material.Grass)
	end
	task.wait()
end

---------------------------------------------------------------- ПОЛЯ
local FIELDS = "-1718,-1119,171,143,LeafyGrass;-1323,-318,168,139,LeafyGrass;-2479,-2239,169,150,Limestone;-1327,-799,169,140,Sandstone;-197,-2230,171,141,LeafyGrass;755,154,168,142,Sandstone;-942,790,173,143,Grass;767,1443,174,147,LeafyGrass;-2477,153,175,152,Sandstone;766,964,169,148,Grass;-2664,319,174,138,Grass;-1707,962,174,141,Mud;564,2399,173,142,Limestone;-2286,-2245,176,140,Grass;2465,2393,180,139,Sandstone;-2660,-3040,174,139,Sandstone;957,1274,175,149,Sandstone;1140,-810,179,149,Limestone;194,-1752,180,152,Limestone;-1337,2406,175,146,LeafyGrass;752,-2890,182,148,Grass;2479,1432,181,137,Limestone;1325,-490,176,141,Limestone;1701,795,169,148,Sandstone;-2854,-1594,169,143,Ground;1894,2230,182,148,Grass;370,-1750,171,146,Ground;-2087,2408,172,138,LeafyGrass;-1521,-1110,169,146,Ground;768,473,170,152,Limestone;941,-472,179,143,Limestone;-2469,2874,172,151,Mud;1321,485,171,139,Mud;2467,2567,181,144,Limestone;-2480,1605,168,146,Mud;-1147,3041,180,145,Ground;-1143,-2395,179,142,Ground;-3,3035,170,141,LeafyGrass;2273,1283,178,136,Sandstone;-1339,3032,175,152,Sandstone;-1712,2076,172,146,Grass;-2271,330,166,137,Sandstone;-1326,-1437,176,139,Sandstone;1716,-2720,167,138,Mud;-1323,-3034,170,147,Mud;2286,2567,179,144,Limestone;-2461,-479,172,144,Limestone;568,-1441,166,146,Grass;954,-2713,180,138,Mud;573,803,182,136,Mud;1340,-1130,173,146,Mud;-1702,0,166,145,Ground;1522,-2724,173,137,LeafyGrass;-2670,-1601,177,146,Sandstone;-2271,-1919,175,145,Grass;1131,-1116,174,136,Ground;-2479,-1763,166,149,Mud;-1706,-2073,166,149,Ground;2288,-790,174,139,Limestone;-6,-1755,172,136,Limestone;-388,-956,179,149,Mud;-383,-10,175,150,Limestone;1323,-646,174,138,Sandstone;-1131,2714,179,142,Limestone;-1530,2724,179,137,Grass;1131,315,172,149,Ground;-2274,-1115,180,141,Sandstone;-2081,-155,180,140,Sandstone;2082,637,168,143,Limestone;-2275,1283,180,145,Limestone;-2095,-2720,177,152,Limestone;-1893,-2557,171,144,Limestone;1528,-2888,177,139,Limestone;-1719,-1926,174,148,Sandstone;-2470,-1437,168,147,Grass;752,-969,182,151,LeafyGrass;-2277,-2408,175,152,LeafyGrass;-1523,808,171,142,LeafyGrass;2083,-805,181,138,Limestone;-1516,-166,168,141,Sandstone;-1523,473,169,150,Mud;-1900,-968,174,141,Limestone;2100,1754,168,140,Mud;-1510,-2885,166,137,Limestone;-189,2074,168,148,Grass;941,-1277,174,147,Grass;2480,-1113,175,140,Mud;1515,-2400,171,142,Limestone;-2843,1115,180,141,Mud;-945,-1121,172,137,Mud;-2653,-1924,181,152,Ground;2463,-3039,175,136,Limestone;-2091,330,174,138,Limestone;-383,1277,167,148,Mud;565,-2390,169,143,LeafyGrass;2479,1926,181,150,Limestone;2272,1123,171,144,Ground;-2471,-639,169,149,Sandstone;-1524,-1604,168,152,Sandstone;1322,-2407,172,148,Mud;2083,962,171,136,Limestone;-561,2562,182,149,Sandstone;-1338,-1122,172,136,Limestone;-2461,-1127,168,136,Mud;1706,1751,172,140,Limestone;568,2885,170,143,Sandstone;569,-639,171,152,Limestone;-2849,1756,178,136,Mud;574,1599,169,152,Sandstone;577,-482,166,136,Sandstone;-1135,-1763,174,143,Ground;1910,-2880,173,144,Limestone;-1901,-2077,169,142,Mud;571,-150,177,142,Grass;-2472,-1926,174,142,Mud;-2082,-799,170,141,Limestone;1527,-312,179,137,Sandstone;-2847,2716,182,138,Ground;-2285,1450,172,151,Mud;181,1606,168,141,Ground;1141,-650,181,141,Sandstone;1330,1285,168,150,LeafyGrass;2282,963,176,140,Sandstone;941,-1441,176,152,LeafyGrass;1336,-964,167,147,Limestone;-2096,2724,177,152,LeafyGrass;-1717,793,174,138,LeafyGrass;-2848,-1448,168,140,Limestone;578,-1911,181,141,Sandstone;2276,-2727,177,150,LeafyGrass;-2275,-636,177,141,Limestone;-2659,2246,167,137,Mud;769,2,177,149,Limestone;2475,-2390,167,151,Limestone;-5,2556,182,145,Ground;-185,-1752,173,145,Limestone;-1132,1590,175,140,Grass;-1518,-1432,170,152,LeafyGrass;561,960,175,142,Sandstone;-577,-2390,173,141,Mud;1530,2557,178,145,Mud;1320,2726,176,151,Sandstone;-579,-1117,174,149,Limestone;-957,1123,178,149,Sandstone;940,-316,170,141,Limestone;-2660,1116,178,148,Limestone;-2860,-1286,167,145,Mud;1335,2396,181,149,Sandstone;940,963,172,137,Sandstone;2084,2721,181,143,Grass;-1529,2242,167,149,LeafyGrass;-1905,156,172,149,LeafyGrass;-2089,-2557,181,140,Sandstone;1909,-1119,167,138,Sandstone;-2841,2881,182,151,Sandstone;1904,2074,170,139,LeafyGrass;1144,2554,171,138,Sandstone;1320,1,182,144,LeafyGrass;940,1114,171,147,Sandstone;-2287,1914,182,151,Limestone;2460,2088,168,147,Limestone;1898,1441,175,142,Sandstone;-2090,-1435,178,137,LeafyGrass;-2476,2722,181,152,Ground;-381,-478,170,140,Mud;1138,2724,178,142,Limestone;-946,-2888,171,147,LeafyGrass;-2279,-793,178,141,Sandstone;2472,-1448,174,140,Grass;191,-1926,177,147,Limestone;1137,-1447,174,147,Grass;-1135,153,182,149,Mud;-2284,1604,172,136,Sandstone;1902,951,174,145,Sandstone;-2283,-159,174,139,Sandstone;-1340,1288,175,137,Grass;-767,3036,179,147,Sandstone;579,-3036,180,150,Mud;-756,1927,179,145,Limestone;-1147,-3033,179,141,Limestone;752,2070,166,149,Mud;-1900,650,176,142,Ground;-377,-1926,182,145,Mud;-2463,471,171,142,Limestone;-181,-1590,179,136,Mud;1134,1274,170,136,Sandstone;-2092,1274,178,143,Limestone;-187,1596,182,139,Sandstone;-1709,1445,166,138,Sandstone;-2100,968,170,140,Ground;1516,-160,166,137,Limestone;-565,969,179,149,Grass;-766,2397,168,148,Sandstone;-769,-330,171,152,Sandstone;-578,-1606,182,140,Sandstone;-957,-630,175,147,Limestone;-2650,-489,168,136,Limestone;-2663,3049,176,149,Mud;-561,640,175,149,Grass;2461,1758,175,143,Ground;-1893,1124,171,148,Limestone;383,-1610,170,150,Ground;-1703,-1610,170,151,Mud;-761,-2232,170,139,Grass;1146,154,175,140,Sandstone;-1719,-2566,166,137,Limestone;-1904,957,170,152,Limestone;380,2390,178,146,Grass;-1140,327,178,141,Limestone;955,-2077,167,146,Limestone;946,472,182,139,Sandstone;578,310,176,149,Sandstone;-1324,-1288,178,139,Sandstone;4,-1930,181,147,Grass;-1525,2885,180,137,LeafyGrass;-954,639,170,137,LeafyGrass;-2664,-1284,181,152,Limestone;2460,-1608,167,147,Grass;-1520,1929,173,136,LeafyGrass;1897,-2230,177,144,Limestone;-2284,2250,167,150,Limestone;-1336,-2725,172,141,Sandstone;-2849,649,179,138,Limestone;-2840,-2554,177,148,Mud;563,1285,168,145,Sandstone;564,646,178,147,Limestone;1900,-1765,176,140,Limestone;1700,474,170,148,LeafyGrass;-3,-2087,175,138,Grass;2088,-2885,178,141,LeafyGrass;1906,-1271,175,138,Grass;-1337,-2558,168,152,Mud;-754,-2870,181,138,LeafyGrass;-753,2,177,148,Mud;-2665,1430,175,149,Mud;1513,321,166,151,Sandstone;1719,2250,167,147,Limestone;2283,-956,167,145,Limestone;-1323,-2401,167,151,LeafyGrass;-2276,3050,166,141,Mud;1719,-2233,179,151,Grass;-8,2400,181,145,LeafyGrass;574,-2723,179,140,Limestone;-1908,-2717,169,151,Mud;-567,-2718,169,146,LeafyGrass;1903,-158,180,145,Grass;2288,7,168,150,Limestone;-2468,-1606,176,139,Grass;-953,2235,178,137,Grass;-2284,955,175,138,LeafyGrass;940,165,176,144,Limestone;-1325,487,182,151,Sandstone;-2477,633,176,144,Sandstone;-1324,-1752,181,151,Limestone;2477,2,173,148,Sandstone;-1895,1,166,145,Grass;-2273,-1604,171,144,Sandstone;2281,-2554,175,143,Sandstone;752,1930,171,139,Ground;1714,1432,172,149,Limestone;1140,-169,174,144,Grass;-2098,-2390,169,150,Sandstone;-1700,162,174,147,Ground;-762,-1283,166,139,Limestone;195,-2242,179,146,Ground;-6,2085,180,149,Limestone;-1899,-322,178,138,Sandstone;-1903,-2237,179,139,Limestone;1899,1930,172,139,LeafyGrass;-571,-809,168,140,LeafyGrass;-1708,-3045,167,144,Ground;-2468,-3040,171,147,Sandstone;200,1760,170,142,Sandstone;-957,1444,177,141,Sandstone;1892,163,167,142,Mud;-752,-2077,178,148,Limestone;-2859,1442,181,139,Ground;2477,962,168,150,Limestone;-2086,804,172,150,LeafyGrass;-2278,1762,180,144,LeafyGrass;767,2881,175,150,Limestone;-1514,1,176,150,LeafyGrass;1701,2721,182,137,Sandstone;-2278,2081,177,140,Grass;-564,1130,170,150,Limestone;1893,-630,175,143,Mud;-2657,650,178,139,Ground;565,-805,170,152,Limestone;-2656,-2080,166,143,LeafyGrass;1522,-2084,167,143,Sandstone;1323,316,182,145,Sandstone;-1518,-795,168,152,Limestone;1328,-1604,176,141,LeafyGrass;-1527,-3041,179,152,LeafyGrass;2465,1278,181,139,Mud;-1337,-471,181,141,Limestone;758,1599,171,146,Limestone;-955,1922,169,148,Mud;766,-647,173,138,Grass;1702,-1928,170,145,Sandstone;751,-1609,169,141,Limestone;1896,3035,172,152,Grass;-1326,-1923,169,142,Sandstone;762,-2719,181,151,Ground;-376,2232,181,143,LeafyGrass;-188,2875,174,137,LeafyGrass;-758,-1446,182,152,Sandstone;-765,1110,177,143,Sandstone;-1320,-159,170,138,Grass;2476,2718,176,142,Limestone;-1148,-323,172,140,Sandstone;1131,960,182,142,Limestone;2467,1602,167,143,Grass;1525,2404,172,142,LeafyGrass;193,-2396,167,149,Mud;578,166,171,152,Ground;764,-2409,178,146,Sandstone;763,-161,173,145,Sandstone;-2653,-2729,168,151,Mud;2471,-327,174,145,Sandstone;2080,2085,181,146,Sandstone;-577,2398,176,139,Mud;1329,1114,182,151,Sandstone;751,1129,169,144,Ground;1339,-2875,167,148,LeafyGrass;-1513,-2074,177,152,Limestone;-2084,2890,168,141,Limestone;-1337,-631,174,148,Limestone;2081,-2249,179,142,LeafyGrass;1335,-1446,167,137,Grass;750,-798,174,143,LeafyGrass;-1905,323,166,149,Sandstone;-2846,-311,174,136,Grass;1520,1437,168,139,Sandstone;2276,-1763,179,146,Limestone;-2650,969,176,140,LeafyGrass;-377,-1608,181,150,Ground;-1130,-2724,173,144,Sandstone;-7,1610,178,142,Limestone;-2096,471,181,138,Ground;-2844,1273,180,136,Limestone;-956,-328,169,152,Ground;-2088,1610,171,144,Limestone;-2860,955,172,152,Sandstone;1525,-1929,169,149,Ground;-386,-163,179,148,Mud;-2276,-484,168,146,Limestone;1907,-1921,173,138,LeafyGrass;-1902,-1282,181,148,Sandstone;-1717,2714,171,148,Sandstone;751,-2242,179,147,Mud;-953,-2729,177,142,Grass;-1892,-161,178,139,Limestone;382,-2080,177,146,Limestone;1134,1125,178,152,Limestone;1908,-2394,172,141,Sandstone;-2088,1126,178,142,Limestone;1511,801,166,137,Limestone;2462,799,175,143,Mud;-576,-314,170,145,Sandstone;-2467,1126,178,141,LeafyGrass;-194,2250,173,151,LeafyGrass;2089,323,178,147,Sandstone;1145,9,174,148,Mud;2468,2886,172,141,LeafyGrass;-568,-8,170,145,Grass;-377,1759,176,149,Sandstone;-756,-2552,180,152,Limestone;-2857,-1115,173,136,Sandstone;-960,1599,179,144,Mud;-1327,2569,166,145,Sandstone;940,1438,175,139,LeafyGrass;-1519,-2563,181,143,Sandstone;2087,-970,172,146,Sandstone;-1526,1448,169,146,Grass;-198,2554,176,142,Grass;1512,635,174,139,Limestone;-2083,-319,170,137,Sandstone;-1339,-2245,181,147,Limestone;-2085,-1920,171,146,Sandstone;1136,-2556,167,138,Ground;-200,2403,171,145,Sandstone;1901,2394,170,139,Sandstone;-1144,-1448,178,141,Ground;1134,-2720,179,145,Sandstone;947,323,174,148,Mud;-1511,1607,167,136,LeafyGrass;2476,-2073,173,151,Sandstone;-2460,8,170,137,Sandstone;-2090,3041,172,136,Mud;-1324,647,167,137,Sandstone;1339,-1758,178,152,Ground;-1150,-470,170,138,LeafyGrass;-2273,477,166,140,Mud;373,-1921,169,138,Grass;-2273,-1281,172,149,Sandstone;-2857,161,180,141,Sandstone;2274,-488,177,151,Limestone;-955,487,176,145,Ground;-2277,-2723,175,142,Mud;-953,1286,175,139,Grass;1529,1765,175,152,Limestone;-383,-2084,168,152,Sandstone;-1898,1769,179,141,LeafyGrass;1714,8,176,145,Mud;-2667,-810,179,149,Mud;-1339,1445,179,151,Sandstone;1324,-2238,174,150,Limestone;-1513,-314,180,142,Limestone;-1715,-2395,170,138,Limestone;-2846,1600,176,142,Mud;1510,-2558,181,148,Mud;1131,1439,177,145,Limestone;2276,2720,175,145,Grass;-2100,166,179,148,LeafyGrass;2272,-317,173,144,Sandstone;569,-1752,179,144,Mud;571,-2874,182,142,Limestone;-561,2726,173,151,Sandstone;-2093,1925,169,137,Sandstone;2091,-2391,169,140,Limestone;1704,3044,181,137,Grass;-764,956,166,147,Sandstone;-2849,329,176,149,Limestone;1524,1917,168,148,Grass;-570,-2243,174,138,Mud;-764,1598,173,138,Ground;-2479,1276,179,145,Limestone;-196,-1917,172,149,LeafyGrass;-1334,314,173,145,Ground;-2847,2235,178,136,Sandstone;4,-2710,179,144,Sandstone;377,-3046,178,147,LeafyGrass;-1700,-1767,174,144,Sandstone;1719,1598,170,140,Ground;-956,-1592,177,152,Grass;-370,967,177,141,Grass;2472,-2236,175,147,Ground;-2472,-800,181,152,Limestone;-2860,-1926,177,145,Limestone;-384,-1126,178,141,LeafyGrass;767,322,181,136,Mud;-1715,-2231,171,150,Ground;371,-2235,170,147,Sandstone;-2657,1602,175,143,Ground;1511,-2243,166,145,Limestone;2474,-960,176,151,Sandstone;-190,3039,176,147,Grass;751,-325,170,147,Ground;-1896,801,169,151,Mud;-2090,1443,179,150,Sandstone;-1,-2872,171,145,Limestone;-2845,473,181,137,Grass;-2844,-2410,168,145,Sandstone;948,2557,171,148,Limestone;-1712,-1274,178,151,Limestone;-945,969,177,150,Sandstone;-763,164,181,150,Mud;-1138,2,176,138,Sandstone;1136,-1919,176,139,Grass;580,2234,167,144,Sandstone;-2855,-2887,167,143,Limestone;-1338,-1598,180,150,Mud;2465,3038,181,145,Limestone;-6,2718,180,138,Limestone;-1716,1912,169,149,Ground;-2668,-2888,171,146,Ground;1708,963,182,142,Limestone;389,2234,180,148,Mud;-1511,-639,178,141,Sandstone;580,-310,168,138,LeafyGrass;-386,635,177,143,Grass;2471,-1764,176,147,Sandstone;5,-1603,180,144,Ground;1530,2729,168,139,Grass;184,-2088,180,149,Sandstone;-1897,1284,168,146,Mud;1146,-3031,179,137,Limestone;-1143,2876,171,150,Limestone;-2846,-10,166,141,LeafyGrass;-373,2876,180,141,Mud;-764,-161,181,149,Grass;-1321,1116,167,147,Grass;1331,-3030,168,138,Mud;1134,-2398,167,148,Sandstone;1149,3036,170,143,Grass;2277,-2233,168,142,Limestone;-2477,2084,168,142,Sandstone;2464,-164,170,146,Sandstone;1130,2390,180,138,LeafyGrass;-1146,1113,173,149,Limestone;2082,-153,176,152,Sandstone;-2858,-1758,174,137,LeafyGrass;-960,325,168,139,Grass;195,2083,174,139,Limestone;-2665,2402,167,145,Limestone;1331,957,169,143,Sandstone;2082,-1594,181,151,LeafyGrass;1910,-482,172,150,Sandstone;200,-2570,175,152,LeafyGrass;-1146,-152,170,144,Ground;374,3031,169,138,Sandstone;566,1755,171,146,Limestone;566,1445,180,136,Sandstone;-2659,793,170,145,Ground;1899,1766,173,146,Sandstone;2081,2405,168,147,Grass;-2281,1125,170,141,Ground;-1334,2725,168,141,Sandstone;-2661,1274,178,142,LeafyGrass;-2085,2087,168,138,Limestone;-2667,-1449,178,139,Sandstone;-1530,-2250,169,146,LeafyGrass;-959,160,179,136,Sandstone;2276,-1444,167,147,Limestone;1514,-1118,166,142,Grass;185,2723,169,136,Grass;946,-1764,181,141,Limestone;-752,2242,169,141,Grass;-2657,2872,175,136,Mud;762,642,171,145,Grass;1321,797,176,144,Ground;-372,796,167,140,Ground;-1134,1278,172,137,Mud;-560,-2553,176,136,LeafyGrass;-2471,-2562,172,143,Ground;1526,1115,177,151,Limestone;-1705,2562,177,139,LeafyGrass;-2841,-481,173,145,Sandstone;-2469,-2720,171,141,Sandstone;-750,480,167,137,Limestone;-1907,2243,168,147,Mud;-1897,-1915,179,145,Sandstone;2285,-631,172,147,Grass;-2465,961,169,150,Grass;-1716,-1441,175,144,LeafyGrass;-1705,-2884,178,136,Mud;-1905,-1446,176,142,Grass;2272,-1596,173,136,Limestone;-2476,-2087,171,137,Mud;757,-1444,166,145,Mud;942,-2881,170,136,Limestone;-1710,2394,169,143,Mud;-944,-485,168,145,Limestone;-1522,1110,168,142,Grass;-570,2074,179,144,LeafyGrass;-2664,-1128,173,152,Sandstone;-384,1110,181,140,Limestone;1321,2550,177,145,Mud;-381,-1761,166,150,Sandstone;1513,-483,173,151,Grass;953,2089,181,151,Sandstone;-1717,474,171,141,Ground;-2270,-1751,172,142,Limestone;-2095,630,172,148,Mud;1902,-2570,176,147,Limestone;-764,323,172,136,LeafyGrass;2090,-2561,170,139,Sandstone;1145,-330,180,138,Limestone;1705,-1280,170,139,Limestone;1896,-2714,169,143,LeafyGrass;2080,2246,180,142,Ground;1902,2884,180,148,LeafyGrass;952,3031,180,140,Mud;1144,2078,167,145,Limestone;769,-3038,173,145,LeafyGrass;945,-1929,169,149,Grass;-1908,-1128,179,144,Ground;1910,-1599,180,149,Ground;-1897,2729,172,141,Mud;2083,-2730,180,152,LeafyGrass;1134,-488,168,138,Limestone;-1513,159,173,149,LeafyGrass;-2842,1924,177,149,Mud;1327,1592,171,138,Ground;-949,-1281,166,147,Grass;-382,-327,172,140,Ground;-945,2887,166,138,Grass;-1139,2398,175,144,Sandstone;-769,1282,168,140,Limestone;-1337,-967,166,148,Grass;-1145,2248,169,140,Sandstone;1716,-2555,172,148,Ground;-1714,646,173,138,Mud;378,1919,181,138,Mud;-954,-2551,172,146,Limestone;958,800,181,143,Ground;-1717,1590,176,137,Sandstone;1512,3047,170,148,LeafyGrass;-573,-648,173,146,Grass;580,-2552,172,138,Mud;-567,1915,179,145,Ground;1132,-1605,179,148,Limestone;373,2076,174,136,Limestone;2091,2887,177,149,Grass;-1898,1590,166,148,Sandstone;-565,2890,178,150,LeafyGrass;-574,-968,173,141,LeafyGrass;-1910,2401,182,140,Limestone;-753,-1607,182,149,Limestone;1899,-7,182,140,LeafyGrass;762,3037,182,152,Sandstone;-960,-797,176,141,Sandstone;2283,1757,168,136,Sandstone;-568,1605,177,150,Limestone;-2288,2711,170,137,Limestone;-1146,-1599,176,149,Sandstone;1907,-3045,169,137,Limestone;-579,3048,182,137,Mud;562,1130,168,138,LeafyGrass;388,-2569,175,148,Sandstone;2280,-166,173,145,Grass;-2464,-969,166,150,Mud;-1511,1283,175,147,Grass;-2476,-1290,176,136,Mud;-2463,-323,171,136,Sandstone;-1334,-2073,167,138,Sandstone;2089,1448,179,152,Grass;1527,1591,182,145,Limestone;-1320,2888,173,137,LeafyGrass;1136,1600,167,143,Limestone;-1147,-954,170,152,Limestone;-751,1445,179,151,Grass;571,-954,170,142,Limestone;-575,2245,179,146,Limestone;-381,2566,178,151,Ground;-959,-2234,174,142,Ground;945,-803,182,150,Ground;-1525,-1751,179,143,Limestone;-2841,2071,177,145,Mud;-378,-1284,179,149,Sandstone;1898,-960,179,138,Ground;-2850,799,173,145,Sandstone;2092,1277,176,147,LeafyGrass;-560,-476,166,149,LeafyGrass;-2670,-648,178,144,Sandstone;1905,-1444,170,151,LeafyGrass;-1525,-2728,176,152,Limestone;2283,-1279,180,143,Sandstone;-2285,2550,172,148,Limestone;2278,162,178,140,Mud;1705,-322,167,148,Limestone;-942,2567,180,150,Sandstone;2469,2234,176,151,Sandstone;570,-1130,178,149,Sandstone;-1147,-1289,173,146,Ground;2288,3035,176,138,Sandstone;954,-3045,179,143,Limestone;-766,1759,171,151,Limestone;-1904,3045,178,149,Grass;-1338,1929,180,142,LeafyGrass;2465,169,177,137,Sandstone;-2852,2407,172,141,Grass;2278,-1117,174,141,LeafyGrass;-2657,487,181,150,Sandstone;2473,480,182,138,Limestone;957,-2396,174,144,Sandstone;4,1766,175,138,Limestone;1523,-791,173,147,Ground;-560,-1438,168,147,Ground;2087,-328,177,144,Grass;-2479,-2410,181,150,Limestone;948,-1130,168,148,Grass;-768,2554,180,152,Ground;2468,-797,181,152,Limestone;-2284,-2882,175,139,Ground;1131,645,176,147,LeafyGrass;-1713,-2710,177,141,LeafyGrass;-1904,2078,172,146,Sandstone;-768,2718,169,141,Sandstone;-1149,2566,173,140,Limestone;759,-1910,180,150,LeafyGrass;-1905,1449,176,145,Mud;1133,-2250,169,143,LeafyGrass;1892,794,170,137,Grass;941,2395,173,140,Ground;-1705,1271,182,152,Mud;2276,793,170,142,LeafyGrass;-1135,-798,166,141,Sandstone;1331,3039,168,136,Grass;-2271,-317,170,141,Limestone;-1512,2080,178,147,Mud;1719,2885,178,148,Limestone;-768,2885,172,141,Grass;-2283,2394,166,137,Ground;-1514,-1278,178,138,Mud;2273,1600,175,138,Ground;954,-634,181,145,Sandstone;-385,-2236,176,144,Mud;-1327,1,178,138,Grass;1147,-964,173,151,LeafyGrass;1719,-3039,181,141,LeafyGrass;1323,2870,169,149,Limestone;-1530,-489,167,136,Mud;1908,485,176,147,Limestone;2285,1922,167,141,Limestone;1706,643,175,137,LeafyGrass;-759,2089,173,144,Limestone;1522,-1281,177,145,Limestone;-1320,-2870,176,147,Sandstone;-371,-638,169,137,Grass;183,2403,168,146,Mud;-2272,-2569,173,138,Sandstone;-200,-2714,174,152,Mud;1894,-2086,166,150,Sandstone;-2084,-1609,174,141,Limestone;-2652,-3,177,144,Grass;570,-2087,182,139,Limestone;2085,-7,168,140,Ground;948,-968,181,149,Sandstone;945,1926,166,146,Limestone;2084,1610,180,149,Sandstone;2284,-1920,177,138,LeafyGrass;1909,1277,176,146,Sandstone;-561,1288,167,152,Mud;-2098,-965,181,146,LeafyGrass;-951,-2390,178,143,Sandstone;-387,-801,173,144,LeafyGrass;1711,-2885,173,149,Ground;-2088,-2886,176,141,Limestone;-1136,1443,168,148,Sandstone;1719,-483,173,138,Limestone;1333,-2563,178,140,Sandstone;2091,151,168,136,Sandstone;1702,2081,182,138,LeafyGrass;2092,-1126,176,145,Sandstone;569,2083,180,143,LeafyGrass;941,-158,176,137,Grass;-1139,-2072,180,146,Mud;-2856,2559,171,137,Sandstone;-196,-2090,177,150,Sandstone;1325,-317,167,147,Mud;-180,1916,176,145,Mud;1530,-637,173,138,Limestone;-1148,-650,182,148,Grass;2098,-648,178,143,Grass;-2090,1755,177,136,Limestone;1136,2870,166,147,Sandstone;-2095,-3042,166,148,Mud;370,-2888,182,138,Ground;-2100,2567,176,152,Limestone;1910,642,175,148,Sandstone;186,-1605,182,148,LeafyGrass;1526,161,168,149,Sandstone;-1716,-962,172,150,Sandstone;2100,-1276,166,143,Limestone;-2843,-2090,168,141,Limestone;2270,-2391,178,143,Grass;1711,2407,167,152,Limestone;953,-1594,175,137,LeafyGrass;1712,1123,182,147,Limestone;-2098,-2242,169,145,Mud;1702,-1124,166,139,Limestone;-2280,2886,166,149,Limestone;2288,2876,174,149,Sandstone;-1150,-2555,172,138,Grass;-953,-167,168,141,LeafyGrass;-199,-2404,178,151,Sandstone;185,3042,173,145,Mud;1512,1287,171,143,Sandstone;1719,-1768,171,152,Sandstone;-380,-1440,168,152,Limestone;-1142,1925,166,136,Sandstone;562,-2249,175,144,Sandstone;-1891,1926,177,147,Grass;2480,-648,177,139,Grass;579,-1289,178,137,Ground;-2662,-2248,173,138,Ground;-2843,3042,170,144,Mud;1327,1430,172,136,Sandstone;-569,-1921,170,150,Grass;-769,-3033,181,145,Limestone;2278,2250,167,152,LeafyGrass;1701,-953,176,138,Limestone;1328,1910,175,142,Limestone;-953,1770,173,142,LeafyGrass;-1328,1606,178,150,Limestone;570,1916,174,136,Limestone;378,1755,174,152,Grass;2469,315,175,149,Sandstone;382,-2730,176,136,Grass;-1333,2243,173,146,Limestone;-2460,2245,167,148,Sandstone;-943,-3045,169,146,Grass;377,-2403,177,140,Mud;946,2877,167,152,Mud;-766,-802,177,150,Sandstone;-2479,-164,178,142,Limestone;-768,-490,177,149,Sandstone;-944,2071,171,145,Sandstone;1130,-1273,169,136,Ground;-1530,964,173,147,Limestone;768,2556,181,139,LeafyGrass;-1907,2877,177,144,Sandstone;-953,-1444,176,145,Grass;9,2883,173,148,Sandstone;-768,805,171,137,Ground;-2281,-1442,174,142,Ground;-183,-3049,177,148,Ground;-374,1595,177,144,LeafyGrass;1713,167,172,149,Grass;-2654,-2401,182,136,Grass;1709,-2077,180,152,Grass;-1144,1760,180,146,Limestone;194,-2728,175,151,Grass;-564,-1770,179,144,Ground;-1897,-804,173,142,Mud;2474,645,172,142,Sandstone;-1899,-2400,172,140,Limestone;-576,-2079,176,145,Sandstone;-8,-3039,172,137,Sandstone;1513,486,168,149,Ground;2,-2240,181,140,Ground;1706,1276,175,139,Grass;1516,-964,174,145,Limestone;-1704,-151,176,144,Grass;1704,-641,181,150,Sandstone;-1703,1762,166,136,Ground;758,2719,176,142,Limestone;-2668,2570,177,143,Grass"
local n = 0
for entry in string.gmatch(FIELDS, "[^;]+") do
	local x, z, w, d, mat = string.match(entry, "(-?%d+),(-?%d+),(%d+),(%d+),(%a+)")
	if x then
		local m = Enum.Material[mat]
		Terrain:FillBlock(CFrame.new(tonumber(x), -1, tonumber(z)), Vector3.new(tonumber(w), 2.2, tonumber(d)), m)
		n += 1
		if n % 60 == 0 then task.wait() end
	end
end

---------------------------------------------------------------- ПЛЯЖ И МОРЕ (восток, в ~2 раза шире)
Terrain:FillBlock(CFrame.new(2960, -4, 0), Vector3.new(320, 8, 16000), Enum.Material.Sand)
Terrain:FillBlock(CFrame.new(3260, -10, 0), Vector3.new(400, 4, 16000), Enum.Material.Sand)
Terrain:FillBlock(CFrame.new(4200, -5, 0), Vector3.new(2400, 14, 16000), Enum.Material.Water)
-- остров-убежище с аэродромом (верх ≈ y 3)
-- верх острова ровно на y = 4 (сетка ландшафта — 4 studs), полоса лежит поверх
Terrain:FillBlock(CFrame.new(4900, -4, 0), Vector3.new(760, 16, 1900), Enum.Material.Sand)
Terrain:FillBlock(CFrame.new(4900, -2, 0), Vector3.new(680, 12, 1800), Enum.Material.Grass)
-- море ЗА островом — чтобы не упираться в «стену» пустоты
Terrain:FillBlock(CFrame.new(7200, -6, 0), Vector3.new(3600, 16, 16000), Enum.Material.Water)
Terrain:FillBlock(CFrame.new(9600, -6, 0), Vector3.new(2000, 16, 16000), Enum.Material.Water)
-- холмы на торцах полосы НЕ ставим: мешают заходу на посадку

---------------------------------------------------------------- ГОРЫ (разные!)
-- Типы: острый пик, хребет из нескольких вершин, столовая гора, вулкан, холмы.
local rng = Random.new(1978)
local ROCKS = { Enum.Material.Rock, Enum.Material.Slate, Enum.Material.Cobblestone, Enum.Material.Basalt }
local SNOW_LINE = 330

-- острый пик: стопка шаров, сужающихся кверху, со случайным смещением — получается неровная вершина
local function peak(x, z, r, h, rock)
	rock = rock or ROCKS[rng:NextInteger(1, #ROCKS)]
	Terrain:FillBall(Vector3.new(x, -r * 0.55, z), r * 1.05, Enum.Material.Grass)
	local steps = rng:NextInteger(4, 6)
	local ox, oz = 0, 0
	for i = 1, steps do
		local t = i / steps
		local rr = r * (1 - t * rng:NextNumber(0.7, 0.88))
		ox += rng:NextNumber(-1, 1) * r * 0.12
		oz += rng:NextNumber(-1, 1) * r * 0.12
		local cy = -r * 0.55 + h * t
		local mat = (cy + rr * 0.6 > SNOW_LINE) and Enum.Material.Snow or rock
		Terrain:FillBall(Vector3.new(x + ox, cy, z + oz), rr, mat)
	end
	task.wait()
end

-- хребет: цепочка пиков разной высоты вдоль случайного направления
local function ridge(x, z, n, r, hMin, hMax)
	local ang = rng:NextNumber(0, math.pi)
	local dx, dz = math.cos(ang), math.sin(ang)
	local rock = ROCKS[rng:NextInteger(1, #ROCKS)]
	for i = 0, n - 1 do
		local s = (i - (n - 1) / 2) * r * rng:NextNumber(0.9, 1.3)
		local rr = r * rng:NextNumber(0.7, 1.15)
		peak(x + dx * s + rng:NextNumber(-60, 60), z + dz * s + rng:NextNumber(-60, 60), rr, rng:NextNumber(hMin, hMax), rock)
	end
end

-- столовая гора: плоская вершина и крутые красноватые склоны
local function mesa(x, z, r, h)
	Terrain:FillCylinder(CFrame.new(x, h / 2 - 20, z), h + 40, r, Enum.Material.Cobblestone)
	Terrain:FillCylinder(CFrame.new(x + rng:NextNumber(-30, 30), h * 0.25, z + rng:NextNumber(-30, 30)), h * 0.5, r * 1.25, Enum.Material.Cobblestone)
	Terrain:FillCylinder(CFrame.new(x, h + 1, z), 6, r * 0.97, Enum.Material.Grass)
	Terrain:FillBall(Vector3.new(x, -r * 0.8, z), r * 1.6, Enum.Material.Grass)
	task.wait()
end

-- вулкан: тёмный конус, кратер с лавой
local function volcano(x, z, r, h)
	for i = 0, 6 do
		local t = i / 6
		Terrain:FillBall(Vector3.new(x, -r * 0.5 + h * t * 0.95, z), r * (1 - t * 0.8), i < 1 and Enum.Material.Grass or Enum.Material.Basalt)
	end
	local top = -r * 0.5 + h * 0.95 + r * 0.2
	Terrain:FillBall(Vector3.new(x, top + r * 0.12, z), r * 0.22, Enum.Material.Air)
	Terrain:FillBall(Vector3.new(x, top - r * 0.12, z), r * 0.12, Enum.Material.CrackedLava)
	task.wait()
end

-- холмы: пологие и зелёные
local function hills(x, z, n)
	for _ = 1, n do
		local r = rng:NextNumber(90, 200)
		local m = rng:NextNumber() < 0.5 and Enum.Material.Grass or Enum.Material.LeafyGrass
		Terrain:FillBall(Vector3.new(x + rng:NextNumber(-300, 300), -r * rng:NextNumber(0.55, 0.75), z + rng:NextNumber(-300, 300)), r, m)
	end
	task.wait()
end

-- запад: большой альпийский хребет + отдельные пики
for i = 0, 4 do
	ridge(-5300 + rng:NextNumber(-300, 200), -4400 + i * 2200, rng:NextInteger(3, 5), rng:NextNumber(260, 360), 380, 700)
end
for _ = 1, 4 do
	peak(rng:NextNumber(-4700, -4200), rng:NextNumber(-4000, 4000), rng:NextNumber(220, 320), rng:NextNumber(500, 820))
end
-- северо-запад: вулкан
volcano(-3900, 4600, 420, 640)
-- юго-запад: столовые горы
mesa(-3700, -4300, 260, 220)
mesa(-3100, -4900, 190, 170)
mesa(-4300, -3600, 160, 260)
-- север и юг: хребты пониже
ridge(-1500, 5600, 5, 240, 250, 480)
ridge(1200, 5700, 4, 220, 220, 420)
ridge(-1200, -5600, 5, 250, 260, 520)
ridge(1600, -5500, 3, 200, 200, 380)
-- холмы ближе к полям
hills(-3200, 1500, 6)
hills(-3300, -1500, 6)
hills(-2600, 4200, 5)
hills(500, -4600, 5)
hills(-500, 4700, 5)

end -- already

-- Убрать горы на торцах острова-убежища (подход к полосе). Работает и на старых местах.
if false then
	for _, z in ipairs({ 950, -950 }) do
		Terrain:FillBall(Vector3.new(4900, 40, z), 160, Enum.Material.Air)
		Terrain:FillBall(Vector3.new(4900, -20, z), 150, Enum.Material.Air)
		Terrain:FillBall(Vector3.new(4900, -40, z), 140, Enum.Material.Air)
	end
	-- плоские торцы вместо холмов
	for _, z in ipairs({ 900, -900 }) do
		Terrain:FillBlock(CFrame.new(4900, -4, z), Vector3.new(720, 16, 240), Enum.Material.Sand)
		Terrain:FillBlock(CFrame.new(4900, -2, z), Vector3.new(640, 12, 220), Enum.Material.Grass)
	end
	-- воздух над подходами к полосе (с воды до торца)
	for _, z in ipairs({ 980, -980 }) do
		Terrain:FillBlock(CFrame.new(4900, 40, z), Vector3.new(200, 100, 200), Enum.Material.Air)
	end
	print("FlyCrash: холмы перед посадкой на убежище убраны")
end

-- Расширить море за островом (~в 2 раза дальше), даже если ландшафт уже был в месте
if false then
	local SEA, SAND = Enum.Material.Water, Enum.Material.Sand
	-- от восточного края острова (~5280) до ~10600
	Terrain:FillBlock(CFrame.new(7000, -6, 0), Vector3.new(3400, 16, 16000), SEA)
	task.wait()
	Terrain:FillBlock(CFrame.new(9400, -6, 0), Vector3.new(2400, 16, 16000), SEA)
	task.wait()
	-- шире север/юг вокруг острова (облёт без «стены»)
	Terrain:FillBlock(CFrame.new(4900, -6, 2800), Vector3.new(1400, 14, 2800), SEA)
	Terrain:FillBlock(CFrame.new(4900, -6, -2800), Vector3.new(1400, 14, 2800), SEA)
	-- песчаная коса на восточном торце, чтобы край острова не обрывался в пустоту
	Terrain:FillBlock(CFrame.new(5350, -4, 0), Vector3.new(220, 12, 1600), SAND)
	-- вернуть газон острова поверх возможного залива
	Terrain:FillBlock(CFrame.new(4900, -2, 0), Vector3.new(680, 12, 1800), Enum.Material.Grass)
	Terrain:FillBlock(CFrame.new(4900, -4, 0), Vector3.new(760, 10, 1900), SAND)
	Terrain:FillBlock(CFrame.new(4900, -2, 0), Vector3.new(680, 12, 1800), Enum.Material.Grass)
	Lighting.FogEnd = 1e6
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		atmo.Density = math.min(atmo.Density, 0.24)
		atmo.Haze = math.min(atmo.Haze, 1.0)
	end
	print("FlyCrash: море за убежищем расширено (~2×)")
end

-- полоса убежища была вдоль севера: крутим остров до того, как снимем плечи с плит
do
	local IX = 4900
	local pivot = CFrame.new(IX, 0, 0)
	local spin = pivot * CFrame.Angles(0, math.pi / 2, 0) * pivot:Inverse()
	local runway = workspace:FindFirstChild("Runway")
	local seg = runway and runway:FindFirstChild("SafeRunwaySeg", true)
	if seg and math.abs(seg.CFrame.LookVector.Z) > 0.7 then
		local function turn(p)
			if p:IsA("BasePart") then p.CFrame = spin * p.CFrame end
		end
		for _, p in ipairs(runway:GetDescendants()) do
			if p:IsA("BasePart") and string.sub(p.Name, 1, 4) == "Safe" then turn(p) end
		end
		local safe = workspace:FindFirstChild("SafeAirport")
		if safe then
			for _, p in ipairs(safe:GetDescendants()) do turn(p) end
		end
		print("FlyCrash: остров-убежище развёрнут на 90°, полоса с востока на запад")
	end
end

-- Сборка НОВЫЙ. Газон кладётся ровно до y = 0, самолёты и здания не двигаем:
-- прошлый подъём всех моделей прятал самолёты и ломал взлёт.
do
	local X0, X1 = -2400, 2400
	local Z0, Z1 = -2400, 2400

	local function eachPart(folder, fn)
		if not folder then return end
		if folder:IsA("BasePart") then fn(folder) end
		for _, p in ipairs(folder:GetDescendants()) do
			if p:IsA("BasePart") then fn(p) end
		end
	end
	local slabs = 0
	local function pave(folder)
		eachPart(folder, function(p)
			if p.CFrame.UpVector.Y < 0.9 then return end
			if p.Position.X < X0 or p.Position.X > X1 or p.Position.Z < Z0 or p.Position.Z > Z1 then return end
			local s = p.Size
			if math.min(s.X, s.Z) >= 16 and s.Y <= 8 then
				local topY, thick = 1.4, 1.0
				p.Size = Vector3.new(s.X, thick, s.Z)
				p.CFrame = p.CFrame + Vector3.new(0, (topY - thick / 2) - p.Position.Y, 0)
				p.CanCollide = true
				-- трава над асфальтом: срезаем только ячейки 0..8 по высоте, пол ниже y=0 не трогаем
				local rot = p.CFrame - p.CFrame.Position
				Terrain:FillBlock(CFrame.new(p.Position.X, 4, p.Position.Z) * rot, Vector3.new(s.X + 12, 8, s.Z + 12), Enum.Material.Air)
				slabs += 1
			else
				local goal = 1.46
				if string.find(p.Name, "Light") then goal = 1.9 end
				local dy = goal - (p.Position.Y + s.Y / 2)
				if math.abs(dy) > 0.02 then
					p.CFrame = p.CFrame + Vector3.new(0, dy, 0)
				end
			end
		end)
	end
	-- одноимённые модели бывают в разных местах, поэтому ищем по всей карте, а не первую попавшуюся
	local PAVE = { Runway = true, Taxiways = true, RunwayMarkings = true, RunwayLights = true, Apron = true, GateApron = true,
		RunwaySeg = true, Taxiway = true, TaxiLine = true, SafeRunwaySeg = true, SafeApron = true }
	local seen = {}
	for _, inst in ipairs(workspace:GetDescendants()) do
		if PAVE[inst.Name] and not seen[inst] then
			local inside = false
			local a = inst.Parent
			while a and a ~= workspace do
				if seen[a] then inside = true break end
				a = a.Parent
			end
			if not inside then
				seen[inst] = true
				pave(inst)
			end
		end
	end
	-- контроль: меряем лучом реальную высоту травы под каждой плитой и ставим асфальт выше неё
	local terrainOnly = RaycastParams.new()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { Terrain }
	terrainOnly.IgnoreWater = false
	local slabList, raised, maxTop = {}, 0, 0
	for root in pairs(seen) do
		eachPart(root, function(p)
			local s = p.Size
			-- без рамки по X: остров-убежище тоже нужно поднять над его травой
			if p.CFrame.UpVector.Y > 0.9 and math.min(s.X, s.Z) >= 16 and s.Y <= 8 then
				table.insert(slabList, p)
			end
		end)
	end
	for _, p in ipairs(slabList) do
		local s = p.Size
		local hi = -math.huge
		local nx = math.max(2, math.ceil(s.X / 20))
		local nz = math.max(2, math.ceil(s.Z / 20))
		for i = 0, nx do
			for j = 0, nz do
				local lx = (i / nx - 0.5) * (s.X + 8)
				local lz = (j / nz - 0.5) * (s.Z + 8)
				local w = p.CFrame:PointToWorldSpace(Vector3.new(lx, 0, lz))
				local hit = workspace:Raycast(Vector3.new(w.X, 60, w.Z), Vector3.new(0, -120, 0), terrainOnly)
				if hit then hi = math.max(hi, hit.Position.Y) end
			end
		end
		local top = p.Position.Y + s.Y / 2
		local want = math.max(top, hi + 2.2)
		if want > top + 0.01 then
			local thick = math.max(s.Y, want + 2)
			p.Size = Vector3.new(s.X, thick, s.Z)
			p.CFrame = p.CFrame + Vector3.new(0, (want - thick / 2) - p.Position.Y, 0)
			raised += 1
		end
		maxTop = math.max(maxTop, want)
	end
	for _, p in ipairs(slabList) do
		local s = p.Size
		local topY = p.Position.Y + s.Y / 2
		local rot = p.CFrame - p.CFrame.Position
		Terrain:FillBlock(CFrame.new(p.Position.X, topY + 2.4, p.Position.Z) * rot, Vector3.new(s.X + 14, 4.8, s.Z + 14), Enum.Material.Air)
		-- пологий съезд с полосы, рулёжки и перрона: иначе борт отвесный и на него не заехать
		local length = math.max(s.X, s.Z)
		local halfW = math.min(s.X, s.Z) / 2
		local cf = (s.X > s.Z) and (p.CFrame * CFrame.Angles(0, math.pi / 2, 0)) or p.CFrame
		local lip, slope, step = 2.8, 22, 400
		local yOff = (topY - lip / 2) - p.Position.Y
		local nseg = math.ceil(length / step)
		for i = 1, nseg do
			local seg = math.min(step, length - (i - 1) * step)
			local z = -length / 2 + (i - 1) * step + seg / 2
			for _, side in ipairs({ -1, 1 }) do
				local wedge = Instance.new("WedgePart")
				wedge.Name = "RunwayShoulder"
				wedge.Anchored = true
				wedge.Size = Vector3.new(seg, lip, slope)
				wedge.CFrame = cf * CFrame.new(side * (halfW + slope / 2), yOff, z) * CFrame.Angles(0, side > 0 and -math.pi / 2 or math.pi / 2, 0)
				wedge.Color = p.Color
				wedge.Material = Enum.Material.Asphalt
				wedge.Parent = p.Parent
			end
		end
	end
	-- разметку и огни кладём на плиту под ними
	local onSlab = RaycastParams.new()
	onSlab.FilterType = Enum.RaycastFilterType.Include
	onSlab.FilterDescendantsInstances = slabList
	for root in pairs(seen) do
		eachPart(root, function(p)
			local s = p.Size
			if math.min(s.X, s.Z) >= 16 and s.Y <= 8 then return end
			-- только тонкая разметка и огни, здания не опускаем
			if s.Y > 2 and not string.find(p.Name, "Light") then return end
			local hit = workspace:Raycast(Vector3.new(p.Position.X, 80, p.Position.Z), Vector3.new(0, -160, 0), onSlab)
			if hit then
				local goal = hit.Position.Y + 0.06
				if string.find(p.Name, "Light") then goal = hit.Position.Y + 0.5 end
				p.CFrame = p.CFrame + Vector3.new(0, goal - (p.Position.Y + s.Y / 2), 0)
			end
		end)
	end
	print(("FlyCrash: плит поднято над травой по замеру: %d из %d, верх асфальта до %.2f"):format(raised, #slabList, maxTop))
	local function grassAt(x, z)
		local ok, frac = pcall(function()
			local region = Region3.new(Vector3.new(x - 2, 0, z - 2), Vector3.new(x + 2, 4, z + 2)):ExpandToGrid(4)
			local mats, occ = Terrain:ReadVoxels(region, 4)
			return occ[1][1][1]
		end)
		return ok and frac or -1
	end
	print(("FlyCrash: трава над полосой (0 = чисто): старт %.2f, середина %.2f, рулёжка %.2f"):format(
		grassAt(0, 1100), grassAt(0, 0), grassAt(-150, 600)))
	-- полы ангаров, площадки, вертолётные круги: тоже убираем траву сверху
	local SKIP = { Flights = true, Hangar = true, FlyCrashDebris = true, Runway = true, Taxiways = true }
	for _, p in ipairs(workspace:GetDescendants()) do
		if p:IsA("BasePart") and p.Anchored and p.CFrame.UpVector.Y > 0.95 then
			local s = p.Size
			local top = p.Position.Y + s.Y / 2
			if top > -1 and top < 2.6 and s.Y <= 4 and math.min(s.X, s.Z) >= 24
				and p.Position.X > X0 and p.Position.X < X1 and p.Position.Z > Z0 and p.Position.Z < Z1 then
				local a, skip = p.Parent, false
				while a and a ~= workspace do
					if SKIP[a.Name] then skip = true break end
					a = a.Parent
				end
				if not skip then
					local rot = p.CFrame - p.CFrame.Position
					Terrain:FillBlock(CFrame.new(p.Position.X, 4, p.Position.Z) * rot, Vector3.new(s.X + 4, 8, s.Z + 4), Enum.Material.Air)
					-- травинки газона прорастают сквозь тонкий пол: под полом бетон без травы
					local h = Vector3.new(s.X / 2 + 2, 0, s.Z / 2 + 2)
					local region = Region3.new(p.Position - h - Vector3.new(0, p.Position.Y + 8, 0), p.Position + h + Vector3.new(0, 4 - p.Position.Y, 0)):ExpandToGrid(4)
					for _, m in ipairs({ Enum.Material.Grass, Enum.Material.LeafyGrass }) do
						pcall(function() Terrain:ReplaceMaterial(region, 4, m, Enum.Material.Concrete) end)
					end
				end
			end
		end
	end
	print(("FlyCrash сборка НОВЫЙ: газон на месте, плит полосы: %d"):format(slabs))
end

-- FlyCrash: карта по схеме (материк / мост / остров), дороги, город, гора, пол под водой
-- Вызывается из WorldBuilder после базового ландшафта.

local Terrain = workspace.Terrain

local ASPHALT = Enum.Material.Asphalt
pcall(function() Terrain:SetMaterialColor(ASPHALT, Color3.fromRGB(55, 55, 58)) end)

---------------------------------------------------------------- ПОЛ МИРА — ничего не падает в бездну
do
	clearNamed("WorldBounds")
	local folder = Instance.new("Folder")
	folder.Name = "WorldBounds"
	folder.Parent = workspace

	-- край игровой зоны: суша до X0 и ±EDGE по Z, на востоке — море до X1
	local X0, X1, EDGE, TILE = -6100, 9800, 6100, 2000
	-- твёрдое дно под всей игровой зоной (детали не больше 2048 — кладём плитками)
	for x = X0 + TILE / 2, X1 + TILE / 2, TILE do
		for z = -EDGE + TILE / 2, EDGE + TILE / 2, TILE do
			part(folder, "VoidFloor", Vector3.new(TILE, 4, TILE), CFrame.new(x, -8, z), Color3.fromRGB(20, 40, 60), {
				Transparency = 1, CanQuery = false, Material = Enum.Material.Concrete,
			})
		end
	end
	Terrain:FillBlock(CFrame.new(0, -48, 0), Vector3.new(5200, 12, 5200), Enum.Material.Basalt)

	-- невидимые стены по краю — машина не уедет в пустоту
	local function wallLine(ax, az, bx, bz)
		local len = math.max(math.abs(bx - ax), math.abs(bz - az))
		local n = math.ceil(len / TILE)
		for i = 0, n - 1 do
			local t = (i + 0.5) / n
			local cx, cz = ax + (bx - ax) * t, az + (bz - az) * t
			local sx = (ax == bx) and 40 or len / n
			local sz = (az == bz) and 40 or len / n
			part(folder, "BoundWall", Vector3.new(sx, 160, sz), CFrame.new(cx, 70, cz), Color3.fromRGB(30, 60, 90), {
				Transparency = 1, CanQuery = false,
			})
		end
	end
	wallLine(X0, -EDGE, X1, -EDGE)
	wallLine(X0, EDGE, X1, EDGE)
	wallLine(X0, -EDGE, X0, EDGE)
	wallLine(X1, -EDGE, X1, EDGE)

	-- «мокрый» настил под водой: машина едет, не тонет
	for x = 2800, 4600, 400 do
		for z = -2000, 2000, 400 do
			part(folder, "SeaDeck", Vector3.new(420, 1.2, 420), CFrame.new(x, -1.5, z), Color3.fromRGB(40, 90, 120), {
				Transparency = 0.85, Material = Enum.Material.Glass, CanQuery = false,
			})
		end
		task.wait()
	end
	print("FlyCrash: WorldBounds — пол и стены мира")
end

-- MapGenerator ОТКЛЮЧЁН: он заливал море и ломал землю/спавн.
-- Убираем его артефакты и возвращаем твёрдый пол вокруг аэропорта.
do
	clearNamed("LastFlightMap", "DriveMountain", "MapCity", "MapBridge", "MapIslandProps")
	local lf = workspace:FindFirstChild("LastFlightMap")
	if lf then lf:Destroy() end

	-- дно глубоко под водой (верх −20), полосу и газон не трогаем
	local ROCK = Enum.Material.Rock
	Terrain:FillBlock(CFrame.new(3500, -32, 0), Vector3.new(3000, 24, 4000), ROCK)
	Terrain:FillBlock(CFrame.new(7000, -32, 0), Vector3.new(4000, 24, 4000), ROCK)

	local floorFolder = workspace:FindFirstChild("WorldBounds")
	if not floorFolder then
		floorFolder = Instance.new("Folder")
		floorFolder.Name = "WorldBounds"
		floorFolder.Parent = workspace
	end
	-- огромная невидимая плита под всей зоной игры; верх −46: ниже дороги тоннеля на базу (−37)
	local plate = floorFolder:FindFirstChild("EmergencyGround")
	if not plate then
		plate = Instance.new("Part")
		plate.Name = "EmergencyGround"
		plate.Size = Vector3.new(12000, 8, 12000)
		plate.Position = Vector3.new(2000, -50, 0)
		plate.Anchored = true
		plate.CanCollide = true
		plate.Transparency = 1
		plate.Material = Enum.Material.Concrete
		plate.Parent = floorFolder
	end
	print("FlyCrash: земля восстановлена, MapGenerator выключен")
end

-- поднять игроков, если упали в пустоту
task.spawn(function()
	local Players = game:GetService("Players")
	while true do
		task.wait(1)
		for _, p in ipairs(Players:GetPlayers()) do
			local char = p.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			-- зал-лобби стоит глубоко под аэропортом: игрок в нём не «упал»
			if root and root.Position.Y < -90 and p:GetAttribute("FCInLobby") ~= true then
				local sp = workspace:FindFirstChild("Spawn") or workspace:FindFirstChildWhichIsA("SpawnLocation", true)
				local pos = (sp and sp.Position.X < -1000) and sp.Position or Vector3.new(-1668, 4.7, 2800)
				root.CFrame = CFrame.new(pos + Vector3.new(0, 6, 0))
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end
end)

---------------------------------------------------------------- РЕЛЬЕФ: холмы между трассами, коридор дороги остаётся ровным
if false then
	local ROADS = "420,-1900,420,2600;-700,-1900,-700,1900;-2600,1900,420,1900;-1900,-1200,420,-1200;420,2600,1900,2600;420,1700,1900,1700;1900,1700,1900,2600;420,450,2250,450;420,-1500,2250,-1500;2250,-1500,2250,450;-700,900,-1300,900;-1300,900,-1300,1900;-700,-600,-1900,-600;-1900,-1200,-1900,-600;-450,-1200,-450,-2700;-700,-1900,420,-1900"
	local function nearRoad(x, z, pad)
		local pad2 = pad * pad
		for entry in string.gmatch(ROADS, "[^;]+") do
			local sx, sz, ex, ez = string.match(entry, "(-?%d+),(-?%d+),(-?%d+),(-?%d+)")
			if sx then
				sx, sz, ex, ez = tonumber(sx), tonumber(sz), tonumber(ex), tonumber(ez)
				local dx, dz = ex - sx, ez - sz
				local L2 = dx * dx + dz * dz
				if L2 > 1 then
					local t = math.clamp(((x - sx) * dx + (z - sz) * dz) / L2, 0, 1)
					local px, pz = sx + dx * t, sz + dz * t
					if (x - px) * (x - px) + (z - pz) * (z - pz) < pad2 then return true end
				end
			end
		end
		return false
	end
	local VILLAGES = {
		{ -1300, 900 }, { 950, 1700 }, { -900, -1900 }, { 1600, -1500 }, { 2250, 450 },
		{ -2000, -600 }, { 450, 2700 }, { -450, -2900 }, { -2600, 1900 }, { 1900, 2600 },
	}
	local function blocked(x, z)
		if x > 2400 or x < -3400 or z > 3200 or z < -3400 then return true end
		if x > -760 and x < 520 and z > -1750 and z < 1750 then return true end
		if x > -2400 and x < -1400 and z > 1700 and z < 4400 then return true end
		for _, v in ipairs(VILLAGES) do
			local dx, dz = x - v[1], z - v[2]
			if dx * dx + dz * dz < 180 * 180 then return true end
		end
		return false
	end
	local function hsh(ix, iz)
		local n = (ix * 374761393 + iz * 668265263) % 2147483647
		if n < 0 then n += 2147483647 end
		n = (n * 1274126177) % 2147483647
		return n / 2147483647
	end
	local made = 0
	for ix = -10, 8 do
		for iz = -12, 11 do
			local u = hsh(ix, iz)
			if u >= 0.38 then
				local x = ix * 300 + (u - 0.5) * 70
				local z = iz * 270 + (hsh(iz, ix) - 0.5) * 60
				local r = 90 + u * 160
				if not blocked(x, z) and not nearRoad(x, z, r * 0.72 + 36) then
					local bury = 0.40 + (1 - u) * 0.2
					Terrain:FillBall(Vector3.new(x, -r * bury, z), r, u > 0.78 and Enum.Material.LeafyGrass or Enum.Material.Grass)
					if u > 0.86 then
						Terrain:FillBall(Vector3.new(x, r * (1 - bury) * 0.45, z), r * 0.22, Enum.Material.Rock)
					end
					made += 1
					if made % 5 == 0 then task.wait() end
				end
			end
		end
	end
	-- просека: срезаем холм над трассой и кладём ровную постель, асфальт потом ложится сверху
	local carved = 0
	for entry in string.gmatch(ROADS, "[^;]+") do
		local sx, sz, ex, ez = string.match(entry, "(-?%d+),(-?%d+),(-?%d+),(-?%d+)")
		if sx then
			sx, sz, ex, ez = tonumber(sx), tonumber(sz), tonumber(ex), tonumber(ez)
			local alongX = math.abs(sz - ez) < 1
			local L = alongX and math.abs(ex - sx) or math.abs(ez - sz)
			local n = math.max(1, math.ceil(L / 640))
			for i = 1, n do
				local t0, t1 = (i - 1) / n, i / n
				local ax, az = sx + (ex - sx) * t0, sz + (ez - sz) * t0
				local bx, bz = sx + (ex - sx) * t1, sz + (ez - sz) * t1
				local mx, mz = (ax + bx) / 2, (az + bz) / 2
				local len = math.max(math.abs(bx - ax), math.abs(bz - az)) + 16
				local air = alongX and Vector3.new(len, 140, 44) or Vector3.new(44, 140, len)
				local bed = alongX and Vector3.new(len, 10, 44) or Vector3.new(44, 10, len)
				Terrain:FillBlock(CFrame.new(mx, 68, mz), air, Enum.Material.Air)
				Terrain:FillBlock(CFrame.new(mx, -4, mz), bed, Enum.Material.Ground)
				carved += 1
			end
			task.wait()
		end
	end
	-- деревья и дома стояли на y=0: поднимаем их на новый рельеф, на дороге их всё равно снесёт
	local liftParams = RaycastParams.new()
	liftParams.FilterType = Enum.RaycastFilterType.Include
	liftParams.FilterDescendantsInstances = { Terrain }
	liftParams.IgnoreWater = true
	local liftCache = {}
	local function groundAt(x, z)
		local key = math.floor(x / 8) .. ":" .. math.floor(z / 8)
		local v = liftCache[key]
		if v then return v end
		local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -700, 0), liftParams)
		v = hit and hit.Position.Y or 0
		liftCache[key] = v
		return v
	end
	local lifted = 0
	for _, name in ipairs({ "Vegetation", "Villages" }) do
		local folder = workspace:FindFirstChild(name)
		if folder then
			for _, p in ipairs(folder:GetDescendants()) do
				if p:IsA("BasePart") then
					local g = groundAt(p.Position.X, p.Position.Z)
					if g > 2 then
						p.Position += Vector3.new(0, g, 0)
						lifted += 1
					end
				end
			end
			task.wait()
		end
	end
	print(("FlyCrash: рельеф — холмов %d, просек %d, поднято деталей %d"):format(made, carved, lifted))
end

---------------------------------------------------------------- ДОРОГИ: только под прямым углом, асфальт выше травы
do
	local ROADS = "420,-1900,420,2600;-700,-1900,-700,1900;-2600,1900,420,1900;-1900,-1200,420,-1200;420,2600,1900,2600;420,1700,1900,1700;1900,1700,1900,2600;420,450,2250,450;420,-1500,2250,-1500;2250,-1500,2250,450;-700,900,-1300,900;-1300,900,-1300,1900;-700,-600,-1900,-600;-1900,-1200,-1900,-600;-450,-1200,-450,-2700;-700,-1900,420,-1900"
	local ROAD_W, TOP = 24, 1.2
	local WHITE = Color3.fromRGB(235, 235, 235)
	local old = workspace:FindFirstChild("Roads")
	if old then old:Destroy() end
	local roads = Instance.new("Model")
	roads.Name = "Roads"
	roads.Parent = workspace

	local clearIn = {}
	for _, n in ipairs({ "Villages", "Vegetation", "City" }) do
		local m = workspace:FindFirstChild(n)
		if m then table.insert(clearIn, m) end
	end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = clearIn

	local cleared = 0
	local function clearBox(cf, size)
		if #clearIn == 0 then return end
		for _, p in ipairs(workspace:GetPartBoundsInBox(cf, size, op)) do
			if p.Parent then
				-- дом/дерево — пачка деталей рядом: сносим всё в радиусе 14
				local near = workspace:GetPartBoundsInRadius(p.Position, 14, op)
				for _, q in ipairs(near) do q:Destroy() end
				p:Destroy()
				cleared += 1
			end
		end
	end

	-- высота земли под дорогой: замеряем ВСЕ дороги до любых вырезов, чтобы перекрёстки совпали
	local SAMPLE = 16
	local tparams = RaycastParams.new()
	tparams.FilterType = Enum.RaycastFilterType.Include
	tparams.FilterDescendantsInstances = { Terrain }
	tparams.IgnoreWater = true
	local hCache = {}
	local function groundH(x, z)
		local key = math.floor(x / 4 + 0.5) .. ":" .. math.floor(z / 4 + 0.5)
		local v = hCache[key]
		if v then return v end
		local deck = require(game:GetService("ServerScriptService").NaturalTerrain).riverDeck(x, z)
		if deck then
			v = deck
		else
			local hit = workspace:Raycast(Vector3.new(x, 900, z), Vector3.new(0, -1000, 0), tparams)
			v = hit and hit.Position.Y or 0
		end
		hCache[key] = v
		return v
	end

	local segs = {}
	for entry in string.gmatch(ROADS, "[^;]+") do
		local sx, sz, ex, ez = string.match(entry, "(-?%d+),(-?%d+),(-?%d+),(-?%d+)")
		if sx then
			sx, sz, ex, ez = tonumber(sx), tonumber(sz), tonumber(ex), tonumber(ez)
			local alongX = sz == ez
			local L = alongX and math.abs(ex - sx) or math.abs(ez - sz)
			if L > 0 then
				local dir = alongX and Vector3.new(math.sign(ex - sx), 0, 0) or Vector3.new(0, 0, math.sign(ez - sz))
				local side = alongX and Vector3.new(0, 0, 1) or Vector3.new(1, 0, 0)
				local start = Vector3.new(sx, 0, sz)
				local T = L + ROAD_W
				local n = math.max(1, math.ceil(T / SAMPLE))
				local NT = require(game:GetService("ServerScriptService").NaturalTerrain)
				local ts, raw, river = {}, {}, {}
				for k = 0, n do
					local t = -ROAD_W / 2 + math.min(k * SAMPLE, T)
					local p = start + dir * t
					local o = side * (ROAD_W / 2)
					ts[k + 1] = t
					river[k + 1] = NT.riverDeck(p.X, p.Z) ~= nil
					raw[k + 1] = math.max(groundH(p.X, p.Z), groundH(p.X + o.X, p.Z + o.Z), groundH(p.X - o.X, p.Z - o.Z))
				end
				-- пролёт над рекой плоский и на высоте верхней точки берега, без спуска к воде
				local i = 1
				while i <= #raw do
					if river[i] then
						local j = i
						while j < #raw and river[j + 1] do j += 1 end
						local hi = 8
						for k = math.max(1, i - 12), math.min(#raw, j + 12) do
							if not river[k] then hi = math.max(hi, raw[k]) end
						end
						for k = i, j do raw[k] = hi end
						i = j + 1
					else
						i += 1
					end
				end
				-- пологий уклон к этой верхней точке; пролёт над водой не опускаем
				local G = 0.04 * SAMPLE
				for _ = 1, #raw do
					local changed = false
					for k = 2, #raw do
						if not river[k] then
							local n = math.min(math.max(raw[k], raw[k - 1] - G), raw[k - 1] + G)
							if n ~= raw[k] then raw[k] = n changed = true end
						end
					end
					for k = #raw - 1, 1, -1 do
						if not river[k] then
							local n = math.min(math.max(raw[k], raw[k + 1] - G), raw[k + 1] + G)
							if n ~= raw[k] then raw[k] = n changed = true end
						end
					end
					if not changed then break end
				end
				table.insert(segs, { start = start, dir = dir, side = side, L = L, ts = ts, raw = raw })
			end
		end
	end
	-- перекрёстки: каждая дорога сглаживалась отдельно, и на пересечении одна ложилась мостом поперёк другой.
	-- Поднимаем нижнюю до верхней и даём ровную площадку, подъём к ней пологий
	do
		local cross = {}
		for i = 1, #segs do
			for j = i + 1, #segs do
				local a, b = segs[i], segs[j]
				local ax, bx = a.dir.X ~= 0, b.dir.X ~= 0
				local function near(sg, x, z)
					local t = (x - sg.start.X) * sg.dir.X + (z - sg.start.Z) * sg.dir.Z
					if t < -ROAD_W / 2 - 1 or t > sg.L + ROAD_W / 2 + 1 then return nil end
					return t
				end
				if ax ~= bx then
					local x, z = ax and b.start.X or a.start.X, ax and a.start.Z or b.start.Z
					local ta, tb = near(a, x, z), near(b, x, z)
					if ta and tb then table.insert(cross, { a, ta, b, tb }) end
				elseif (ax and math.abs(a.start.Z - b.start.Z) < 1) or (not ax and math.abs(a.start.X - b.start.X) < 1) then
					for _, e in ipairs({ b.start, b.start + b.dir * b.L }) do -- дороги в одну линию: общий конец
						local ta = near(a, e.X, e.Z)
						if ta then table.insert(cross, { a, ta, b, (e - b.start).Magnitude }) end
					end
				end
			end
		end
		local FLAT = 52 -- полудлина ровной площадки: сглаживание ниже её не перекосит
		local G = 0.04 * SAMPLE
		for _ = 1, 40 do
			local changed = false
			for _, c in ipairs(cross) do
				local hi = -math.huge
				for s = 1, 3, 2 do
					for k, t in ipairs(c[s].ts) do
						if math.abs(t - c[s + 1]) <= FLAT then hi = math.max(hi, c[s].raw[k]) end
					end
				end
				for s = 1, 3, 2 do
					for k, t in ipairs(c[s].ts) do
						if math.abs(t - c[s + 1]) <= FLAT and c[s].raw[k] < hi - 0.01 then
							c[s].raw[k] = hi
							changed = true
						end
					end
				end
			end
			for _, sg in ipairs(segs) do -- только поднимаем: так всё сходится
				local raw = sg.raw
				for k = 2, #raw do
					if raw[k] < raw[k - 1] - G - 0.001 then raw[k] = raw[k - 1] - G changed = true end
				end
				for k = #raw - 1, 1, -1 do
					if raw[k] < raw[k + 1] - G - 0.001 then raw[k] = raw[k + 1] - G changed = true end
				end
			end
			if not changed then break end
		end
		print(("FlyCrash: перекрёстков выровнено: %d"):format(#cross))
	end
	task.wait()

	local function smooth(a)
		local out = {}
		for i = 1, #a do
			local s, c = 0, 0
			for j = math.max(1, i - 1), math.min(#a, i + 1) do s += a[j] c += 1 end
			out[i] = s / c
		end
		return out
	end

	local count, pieces = 0, 0
	local ASPHALT = Color3.fromRGB(62, 64, 68)
	for _, sg in ipairs(segs) do
		local ts, raw = sg.ts, sg.raw
		local sm = smooth(smooth(raw))
		local top = {}
		for i = 1, #ts do top[i] = math.max(sm[i], raw[i]) + TOP end
		local function at(t, y) return sg.start + sg.dir * t + Vector3.new(0, y, 0) end

		-- куски: ровные участки сливаем, на изгибах земли — короткие наклонные плиты
		local list = {}
		local a = 1
		while a < #ts do
			local b = a + 1
			while b + 1 <= #ts and ts[b + 1] - ts[a] <= 600 do
				local ok = true
				for k = a + 1, b do
					local f = (ts[k] - ts[a]) / (ts[b + 1] - ts[a])
					if math.abs(top[k] - (top[a] + (top[b + 1] - top[a]) * f)) > 0.25 then ok = false break end
				end
				if not ok then break end
				b += 1
			end
			table.insert(list, { ta = ts[a], tb = ts[b], ya = top[a], yb = top[b] })
			a = b
		end

		local lo, hi = math.huge, -math.huge
		for i = 1, #top do lo = math.min(lo, top[i]) hi = math.max(hi, top[i]) end
		local midT = sg.L / 2
		local midP = at(midT, 0)
		local sizeXZ = (sg.dir.X ~= 0) and Vector3.new(sg.L + ROAD_W, 0, ROAD_W) or Vector3.new(ROAD_W, 0, sg.L + ROAD_W)
		clearBox(CFrame.new(midP.X, (lo + hi) / 2 + 20, midP.Z), sizeXZ + Vector3.new(4, 40 + (hi - lo), 4))
		local h = sizeXZ / 2 + Vector3.new(2, 0, 2)
		local region = Region3.new(Vector3.new(midP.X - h.X, lo - 10, midP.Z - h.Z), Vector3.new(midP.X + h.X, hi + 2, midP.Z + h.Z)):ExpandToGrid(4)
		for _, m in ipairs({ Enum.Material.Grass, Enum.Material.LeafyGrass }) do
			pcall(function() Terrain:ReplaceMaterial(region, 4, m, Enum.Material.Ground) end)
		end

		for _, pc in ipairs(list) do
			local A, B = at(pc.ta, pc.ya), at(pc.tb, pc.yb)
			local len = (B - A).Magnitude
			local cf = CFrame.lookAt((A + B) / 2, B)
			-- широкий вырез над плитой, чтобы холм не закрыл асфальт
			-- неглубокий широкий вырез: асфальт виден, но берег не отвесный прямо у колеса
			Terrain:FillBlock(cf * CFrame.new(0, 3.6, 0), Vector3.new(ROAD_W + 36, 5, len + 8), Enum.Material.Air)
			-- и под плитой: иначе издали рельеф вылезает сквозь асфальт серыми пятнами
			Terrain:FillBlock(cf * CFrame.new(0, -1.4, 0), Vector3.new(ROAD_W + 8, 6, len + 0.6), Enum.Material.Air)
			part(roads, "Road", Vector3.new(ROAD_W, 1.6, len + 0.6), cf * CFrame.new(0, 0.5, 0), ASPHALT, { Material = Enum.Material.Asphalt })
			local mid = (A + B) / 2
			local under = workspace:Raycast(Vector3.new(mid.X, mid.Y + 2, mid.Z), Vector3.new(0, -120, 0), tparams)
			-- дорога поднялась над землёй: насыпь, чтобы плита не висела в воздухе
			if under and mid.Y - under.Position.Y > 5 and mid.Y - under.Position.Y <= 16
				and require(game:GetService("ServerScriptService").NaturalTerrain).riverDeck(mid.X, mid.Z) == nil then
				local gap = mid.Y - under.Position.Y
				Terrain:FillBlock(cf * CFrame.new(0, -2.4 - gap / 2, 0), Vector3.new(ROAD_W + 22, gap, len + 6), Enum.Material.Grass)
			end
			if under and mid.Y - under.Position.Y > 14 then
				local gap = mid.Y - under.Position.Y
				part(roads, "Pier", Vector3.new(5, gap, 5), CFrame.new(mid.X, under.Position.Y + gap / 2, mid.Z),
					Color3.fromRGB(150, 148, 142), { Material = Enum.Material.Concrete })
			end
			-- пологий съезд по бокам: клин, а не вертикальный борт, иначе машина застревает
			for _, s in ipairs({ -1, 1 }) do
				local wedge = Instance.new("WedgePart")
				wedge.Name = "Shoulder"
				wedge.Anchored = true
				wedge.Size = Vector3.new(len + 0.6, 1.6, 10)
				wedge.CFrame = cf * CFrame.new(s * (ROAD_W / 2 + 5), 0.5, 0) * CFrame.Angles(0, s > 0 and -math.pi / 2 or math.pi / 2, 0)
				wedge.Color = ASPHALT
				wedge.Material = Enum.Material.Asphalt
				wedge.Parent = roads
			end
			pieces += 1
			-- края: не заходим на перекрёстки у концов
			local ea, eb = math.max(pc.ta, ROAD_W / 2), math.min(pc.tb, sg.L - ROAD_W / 2)
			if sg.L > ROAD_W * 2 and eb - ea > 1 then
				local f = ((ea + eb) / 2 - pc.ta) / (pc.tb - pc.ta)
				local m = A:Lerp(B, f)
				local ecf = CFrame.lookAt(m, m + (B - A).Unit)
				for _, s in ipairs({ -1, 1 }) do
					part(roads, "RoadEdge", Vector3.new(0.5, 0.06, (eb - ea) * len / (pc.tb - pc.ta)),
						ecf * CFrame.new(s * (ROAD_W / 2 - 1.2), 1.33, 0), WHITE, { CanCollide = false, CanQuery = false })
				end
			end
			local t0 = ROAD_W + 6
			local first = math.max(t0, t0 + math.ceil((pc.ta - t0) / 40) * 40)
			for t = first, math.min(pc.tb, sg.L - ROAD_W - 6), 40 do
				if t >= pc.ta and t < pc.tb then
					local m = A:Lerp(B, (t - pc.ta) / (pc.tb - pc.ta))
					part(roads, "RoadDash", Vector3.new(0.5, 0.06, 14), CFrame.lookAt(m, m + (B - A).Unit) * CFrame.new(0, 1.33, 0), WHITE,
						{ CanCollide = false, CanQuery = false })
				end
			end
		end
		count += 1
		task.wait()
	end
	print(("FlyCrash: дороги по рельефу: %d участков, %d плит, убрано помех: %d"):format(count, pieces, cleared))

	---------------------------------------------------------------- ГОРОДСКОЙ АЭРОПОРТ (у небоскрёбов)
	-- полоса вдоль Z (как главная), перрон и терминал — с восточной стороны, напротив небоскрёбов
	local CX, RCZ, CZ, LEN, W = -1900, 3050, 2800, 1900, 120
	local old2 = workspace:FindFirstChild("CityAirport")
	if old2 then old2:Destroy() end
	local ap = Instance.new("Model")
	ap.Name = "CityAirport"
	ap.Parent = workspace
	-- площадка выше травы: газон до y=2.2, асфальт на y=4
	Terrain:FillBlock(CFrame.new(CX - 40, 40, RCZ), Vector3.new(720, 70, LEN + 600), Enum.Material.Air)
	Terrain:FillBlock(CFrame.new(CX - 40, -0.9, RCZ), Vector3.new(720, 6.2, LEN + 600), Enum.Material.Grass)
	clearBox(CFrame.new(CX - 40, 24, RCZ), Vector3.new(720, 40, LEN + 600))
	local ASPH = Color3.fromRGB(58, 60, 64)
	local YEL = Color3.fromRGB(255, 210, 60)
	local RY = 3.2 -- центр плиты толщиной 1.6, верх = 4
	local MY = 4.06
	local function mark(name, sx, sz, x, z, col)
		part(ap, name, Vector3.new(sx, 0.05, sz), CFrame.new(x, MY, z), col or WHITE, { CanCollide = false, CanQuery = false })
	end
	local function lamp(name, x, y, z, col, s)
		part(ap, name, Vector3.new(s or 0.8, s or 0.8, s or 0.8), CFrame.new(x, y, z), col,
			{ Material = Enum.Material.Neon, CanCollide = false, CanQuery = false })
	end
	part(ap, "CityRunwaySeg", Vector3.new(W, 1.6, LEN), CFrame.new(CX, RY, RCZ), ASPH, { Material = Enum.Material.Asphalt })
	for _, s in ipairs({ -1, 1 }) do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "RunwayShoulder"
		wedge.Anchored = true
		wedge.Size = Vector3.new(LEN, 2.2, 24)
		wedge.CFrame = CFrame.new(CX + s * (W / 2 + 12), RY - 0.3, RCZ) * CFrame.Angles(0, s > 0 and -math.pi / 2 or math.pi / 2, 0)
		wedge.Color = ASPH
		wedge.Material = Enum.Material.Asphalt
		wedge.Parent = ap
	end
	for z = RCZ - LEN / 2 + 110, RCZ + LEN / 2 - 110, 60 do mark("CenterLine", 1.4, 30, CX, z) end
	for _, s in ipairs({ -1, 1 }) do mark("EdgeLine", 1.2, LEN, CX + s * (W / 2 - 3), RCZ) end

	-- цифры 7-сегментные, читаются со стороны захода
	local SEG = { ["1"] = "bc", ["3"] = "abgcd", ["6"] = "afgedc", ["8"] = "abcdefg" }
	local SEGS = {
		a = { 0, 11, 10, 2.4 }, g = { 0, 0, 10, 2.4 }, d = { 0, -11, 10, 2.4 },
		f = { -5, 5.5, 2.4, 11 }, b = { 5, 5.5, 2.4, 11 }, e = { -5, -5.5, 2.4, 11 }, c = { 5, -5.5, 2.4, 11 },
	}
	for _, e in ipairs({ -1, 1 }) do
		local zEnd = RCZ + e * LEN / 2
		-- «пианино», поперечная черта, зоны приземления, точки прицеливания
		for k = 0, 11 do
			mark("Threshold", 4, 45, CX - 50 + k * 8.2 + (k >= 6 and 8 or 0), zEnd - e * 30)
		end
		mark("ThresholdBar", W - 2, 2, CX, zEnd - e * 4)
		for _, dn in ipairs({ { 260, 3 }, { 380, 2 }, { 500, 2 }, { 620, 1 } }) do
			for _, s in ipairs({ -1, 1 }) do
				for j = 0, dn[2] - 1 do
					mark("TouchdownZone", 2.2, 24, CX + s * (14 + j * 5), zEnd - e * (30 + dn[1]))
				end
			end
		end
		for _, s in ipairs({ -1, 1 }) do mark("AimingPoint", 8, 50, CX + s * 18, zEnd - e * 350) end
		local text = e > 0 and "36" or "18"
		local flip = e < 0
		for i = 1, 2 do
			local off = (i - 1.5) * 16
			local cx, cz = CX + (flip and -off or off), zEnd - e * 100
			for sn in string.gmatch(SEG[string.sub(text, i, i)], ".") do
				local sg = SEGS[sn]
				mark("RunwayNumber", sg[3], sg[4], cx + (flip and -sg[1] or sg[1]), cz + (flip and sg[2] or -sg[2]))
			end
		end
		-- огни торца и подхода
		for x = -56, 56, 8 do
			lamp("ThresholdLight", CX + x, 4.5, zEnd + e * 3, e > 0 and Color3.fromRGB(60, 255, 90) or Color3.fromRGB(255, 60, 60))
		end
		for k = 1, 8 do
			for _, x in ipairs({ -6, 0, 6 }) do
				lamp("ApproachLight", CX + x, 4.6, zEnd + e * (3 + k * 30), Color3.fromRGB(255, 250, 230), 0.9)
			end
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		for z = RCZ - LEN / 2 + 20, RCZ + LEN / 2 - 20, 80 do
			lamp("EdgeLight", CX + s * 62, 4.5, z, Color3.fromRGB(255, 250, 230))
		end
	end

	-- перрон вплотную к полосе: стоянки, жёлтая кромка, синие огни
	local AX = CX + W / 2 + 40
	part(ap, "CityApron", Vector3.new(80, 1.6, 900), CFrame.new(AX, RY, CZ), Color3.fromRGB(80, 82, 86), { Material = Enum.Material.Asphalt })
	mark("ApronLine", 0.8, 900, AX + 38, CZ, YEL)
	for z = CZ - 360, CZ + 360, 120 do
		mark("StandLine", 60, 1, AX + 4, z, YEL)
		lamp("TaxiLight", AX + 39, 4.5, z + 60, Color3.fromRGB(70, 140, 255), 0.7)
	end
	-- терминал, где ждут пассажиры, и вышка
	local term, cafeStand = buildCityTerminal(ap, CX + 190, CZ)
	-- кафе в зале ожидания продаёт через общий прилавок (ShopService), если модуль есть
	task.spawn(function()
		local ok, Shop = pcall(function() return require(game:GetService("ServerScriptService"):WaitForChild("ShopService", 60)) end)
		if ok and Shop and cafeStand then
			for _, id in ipairs({ "coffee", "cola", "fries" }) do
				local q = cafeStand:Clone()
				q.Name, q.Transparency = "CafeItem_" .. id, 1
				q.CFrame = cafeStand.CFrame * CFrame.new((id == "coffee" and -4 or id == "cola" and 0 or 4), 0, 0) -- вдоль стойки
				q.Parent = cafeStand.Parent
				Shop.stand({ part = q, id = id, shop = "airport", dist = 9 })
			end
		end
	end)
	part(ap, "CityTowerLeg", Vector3.new(12, 48, 12), CFrame.new(CX + 200, 28, CZ + 140), Color3.fromRGB(210, 210, 215),
		{ Material = Enum.Material.Concrete })
	part(ap, "CityTowerCab", Vector3.new(20, 10, 20), CFrame.new(CX + 200, 56, CZ + 140), Color3.fromRGB(70, 120, 150),
		{ Material = Enum.Material.Glass, Transparency = 0.3 })
	part(ap, "CityTowerRoof", Vector3.new(22, 1.4, 22), CFrame.new(CX + 200, 61.7, CZ + 140), Color3.fromRGB(80, 82, 86))
	labelBillboard(term, "ГОРОДСКОЙ АЭРОПОРТ", Color3.fromRGB(120, 220, 255))
	local termBB = term:FindFirstChildOfClass("BillboardGui")
	if termBB then termBB.StudsOffset = Vector3.new(0, 36, 0) end -- над крышей терминала, а не внутри зала

	-- ангар с западной стороны, воротами к полосе, как на главном аэропорту.
	-- Стоит севернее города: раньше (CZ + 80) его задняя стена перекрывала улицу у Бруно Бара и съезд к аэропорту
	local hx, hz = CX - 175, 3720
	part(ap, "CityHangarFloor", Vector3.new(150, 1.6, 200), CFrame.new(hx - 10, RY, hz), ASPH, { Material = Enum.Material.Asphalt })
	part(ap, "CityHangarBack", Vector3.new(3, 24, 150), CFrame.new(hx - 78, 16, hz), Color3.fromRGB(210, 212, 216),
		{ Material = Enum.Material.Concrete })
	part(ap, "CityHangarSide", Vector3.new(90, 24, 3), CFrame.new(hx - 32, 16, hz - 74), Color3.fromRGB(210, 212, 216),
		{ Material = Enum.Material.Concrete })
	part(ap, "CityHangarSide", Vector3.new(90, 24, 3), CFrame.new(hx - 32, 16, hz + 74), Color3.fromRGB(210, 212, 216),
		{ Material = Enum.Material.Concrete })
	part(ap, "CityHangarRoof", Vector3.new(96, 2, 156), CFrame.new(hx - 32, 29, hz), Color3.fromRGB(70, 74, 82),
		{ Material = Enum.Material.Metal })
	for i = -1, 1 do
		part(ap, "CityHangarPier", Vector3.new(3, 24, 4), CFrame.new(hx + 12, 16, hz + i * 48), Color3.fromRGB(230, 200, 60))
	end
	part(ap, "CityHangarBeam", Vector3.new(3, 3, 150), CFrame.new(hx + 12, 26.5, hz), Color3.fromRGB(230, 200, 60))
	local hsign = part(ap, "CityHangarSign", Vector3.new(1, 8, 40), CFrame.new(hx - 80, 22, hz), Color3.fromRGB(20, 60, 120))
	labelBillboard(hsign, "АНГАР", Color3.fromRGB(255, 220, 80))
	for z = hz - 60, hz + 60, 30 do
		mark("HangarLead", 70, 1.2, hx + 50, z, YEL)
	end
	local spawnPad = workspace:FindFirstChild("Spawn") or workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawnPad and spawnPad:IsA("BasePart") then
		spawnPad.CFrame = CFrame.new(-1668, 4.7, 2800)
		spawnPad.Size = Vector3.new(12, 1, 12)
	end
	print("FlyCrash: городской аэропорт готов")
end

-- въезд в аэропорт, мосты через реку, горная дорога, город
pcall(function()
	local SSS = game:GetService("ServerScriptService")
	local NT = require(SSS:WaitForChild("NaturalTerrain"))
	require(SSS:WaitForChild("MapFeatures")).build(NT, "420,-1900,420,2600;-700,-1900,-700,1900;-2600,1900,420,1900;-1900,-1200,420,-1200;420,2600,1900,2600;420,1700,1900,1700;1900,1700,1900,2600;420,450,2250,450;420,-1500,2250,-1500;2250,-1500,2250,450;-700,900,-1300,900;-1300,900,-1300,1900;-700,-600,-1900,-600;-1900,-1200,-1900,-600;-450,-1200,-450,-2700;-700,-1900,420,-1900")
end)

---------------------------------------------------------------- ВЪЕЗД В АЭРОПОРТ: обрыв, река, серпантин, город за мостом
if false then
	local scenic = Instance.new("Model")
	scenic.Name = "Scenic"
	scenic.Parent = workspace
	local ASPH = Color3.fromRGB(55, 57, 60)
	local WHITE = Color3.fromRGB(235, 235, 235)
	local CONC = Color3.fromRGB(168, 166, 160)
	local RAIL = Color3.fromRGB(176, 180, 184)
	-- долина к востоку от плато аэропорта. Кольцевая на x=420 и полоса не трогаются.
	Terrain:FillBlock(CFrame.new(1135, -15, -100), Vector3.new(1030, 110, 2000), Enum.Material.Air)
	task.wait()
	Terrain:FillBlock(CFrame.new(1100, -62, -100), Vector3.new(980, 18, 1900), Enum.Material.Grass)
	Terrain:FillBlock(CFrame.new(760, -36, -100), Vector3.new(220, 28, 1900), Enum.Material.Grass)
	Terrain:FillBlock(CFrame.new(600, -18, -100), Vector3.new(70, 48, 1900), Enum.Material.Rock)
	Terrain:FillBlock(CFrame.new(1360, -56, -100), Vector3.new(200, 14, 1700), Enum.Material.Water)
	-- просека под серпантин, чтобы скала его не закрыла
	Terrain:FillBlock(CFrame.new(750, 4, -160), Vector3.new(420, 50, 56), Enum.Material.Air)
	Terrain:FillBlock(CFrame.new(860, -6, -340), Vector3.new(56, 44, 400), Enum.Material.Air)
	Terrain:FillBlock(CFrame.new(980, -22, -520), Vector3.new(300, 40, 56), Enum.Material.Air)
	Terrain:FillBlock(CFrame.new(1100, -26, -340), Vector3.new(56, 40, 400), Enum.Material.Air)
	-- городская площадка за рекой, ниже плато
	Terrain:FillBlock(CFrame.new(1900, 20, -80), Vector3.new(520, 80, 780), Enum.Material.Air)
	Terrain:FillBlock(CFrame.new(1900, -28, -80), Vector3.new(520, 20, 780), Enum.Material.Grass)
	task.wait()

	local function drive(a, b, bridge, walled)
		local A, B = Vector3.new(a[1], a[2], a[3]), Vector3.new(b[1], b[2], b[3])
		local delta = B - A
		local len = delta.Magnitude
		if len < 4 then return end
		local cf = CFrame.lookAt((A + B) / 2, B)
		Terrain:FillBlock(cf * CFrame.new(0, 12, 0), Vector3.new(36, 28, len + 8), Enum.Material.Air)
		if not bridge then
			Terrain:FillBlock(cf * CFrame.new(0, -3, 0), Vector3.new(28, 6, len + 4), Enum.Material.Ground)
		end
		part(scenic, "Drive", Vector3.new(22, 1.4, len + 0.5), cf * CFrame.new(0, -0.7, 0), ASPH, { Material = Enum.Material.Asphalt })
		for _, s in ipairs({ -1, 1 }) do
			part(scenic, "DriveEdge", Vector3.new(0.45, 0.08, len), cf * CFrame.new(s * 9.4, 0.08, 0), WHITE, { CanCollide = false, CanQuery = false })
			if walled then
				part(scenic, "DriveWall", Vector3.new(1.1, 2.6, len), cf * CFrame.new(s * 11.3, 0.7, 0), CONC, { Material = Enum.Material.Concrete })
				part(scenic, "DriveRail", Vector3.new(0.28, 0.28, len), cf * CFrame.new(s * 11.3, 2.15, 0), RAIL, { Material = Enum.Material.Metal, CanCollide = false, CanQuery = false })
			end
		end
		local steps = math.floor(len / 22)
		for i = 1, steps do
			local m = A:Lerp(B, i / (steps + 1))
			local dashCf = CFrame.lookAt(m, B)
			part(scenic, "DriveDash", Vector3.new(0.45, 0.06, 8), dashCf * CFrame.new(0, 0.06, 0), WHITE, { CanCollide = false, CanQuery = false })
		end
		if bridge then
			local n = math.max(2, math.floor(len / 70))
			for i = 1, n do
				local m = A:Lerp(B, i / (n + 1))
				local pierH = m.Y + 58
				part(scenic, "Pier", Vector3.new(4, pierH, 4), CFrame.new(m.X, m.Y - pierH / 2, m.Z), CONC, { Material = Enum.Material.Concrete })
				part(scenic, "PierCap", Vector3.new(16, 1.2, 8), CFrame.new(m.X, m.Y - 1.2, m.Z), CONC, { Material = Enum.Material.Concrete })
			end
		end
	end

	local way = {
		{ 430, 2.2, -160 },
		{ 640, 2.2, -160 },
		{ 860, -16, -160 },
		{ 860, -16, -520 },
		{ 1100, -34, -520 },
		{ 1100, -34, -160 },
		{ 1240, -44, -160 },
		{ 1560, -44, -160 },
		{ 1780, -17, -160 },
		{ 1780, -17, 40 },
	}
	for i = 1, #way - 1 do
		local bridge = way[i][1] >= 1240 and way[i + 1][1] <= 1560 and math.abs(way[i][3] - way[i + 1][3]) < 5
		drive(way[i], way[i + 1], bridge, true)
	end
	-- улицы города на нижней площадке
	local function street(x1, z1, x2, z2)
		drive({ x1, -17, z1 }, { x2, -17, z2 }, false, false)
	end
	street(1780, 40, 2120, 40)
	street(1780, -80, 2120, -80)
	street(1780, -220, 2120, -220)
	street(1900, 40, 1900, -280)
	street(2060, 40, 2060, -280)
	local blocks = {
		{ 1840, 12, -20, 28, 22, 36, Color3.fromRGB(214, 206, 190) },
		{ 1840, 18, -150, 26, 34, 30, Color3.fromRGB(186, 196, 204) },
		{ 1840, 9, -250, 24, 16, 28, Color3.fromRGB(196, 168, 140) },
		{ 1980, 28, -20, 22, 54, 24, Color3.fromRGB(70, 96, 120) },
		{ 1980, 14, -150, 30, 26, 34, Color3.fromRGB(210, 210, 214) },
		{ 1980, 8, -250, 26, 14, 30, Color3.fromRGB(168, 92, 78) },
		{ 1840, 7, 110, 36, 12, 22, Color3.fromRGB(230, 196, 120) },
		{ 1980, 16, 120, 24, 30, 26, Color3.fromRGB(150, 158, 168) },
	}
	for _, b in ipairs(blocks) do
		local h = b[5]
		part(scenic, "CityBlock", Vector3.new(b[4], h, b[6]), CFrame.new(b[1], -17 + h / 2, b[3]), b[7], { Material = Enum.Material.Concrete })
		part(scenic, "CityGlass", Vector3.new(b[4] - 2, h * 0.55, 0.6), CFrame.new(b[1], -17 + h * 0.55, b[3] + b[6] / 2), Color3.fromRGB(140, 190, 210),
			{ Material = Enum.Material.Glass, Transparency = 0.25, CanCollide = false })
	end
	local tower = part(scenic, "CityTower", Vector3.new(18, 70, 18), CFrame.new(2060, 18, -20), Color3.fromRGB(56, 70, 86), { Material = Enum.Material.Concrete })
	labelBillboard(tower, "ГОРОД", Color3.fromRGB(255, 230, 120))
	-- опоры под восточной трассой, которая теперь идёт мостом над долиной
	for x = 760, 1560, 140 do
		part(scenic, "HighwayPier", Vector3.new(5, 58, 5), CFrame.new(x, -28, 450), CONC, { Material = Enum.Material.Concrete })
		part(scenic, "HighwayCap", Vector3.new(18, 1.4, 10), CFrame.new(x, 0.2, 450), CONC, { Material = Enum.Material.Concrete })
	end
	local veg = workspace:FindFirstChild("Vegetation")
	if veg then
		local drop = {}
		for _, p in ipairs(veg:GetDescendants()) do
			if p:IsA("BasePart") and p.Position.X > 640 and p.Position.X < 2100 and p.Position.Z > -1150 and p.Position.Z < 850 then
				table.insert(drop, p)
			end
		end
		for _, p in ipairs(drop) do p:Destroy() end
	end
	print("FlyCrash: въезд в аэропорт и город за рекой")
end

workspace:SetAttribute("WorldReady", true)

---------------------------------------------------------------- ГОРЫ ПО КРАЮ СУШИ: стена из высоких вершин
if false then task.spawn(function()
	local rng2 = Random.new(4242)
	local GRASS, ROCK, SNOW = Enum.Material.Grass, Enum.Material.Rock, Enum.Material.Snow
	pcall(function() Terrain:SetMaterialColor(ROCK, Color3.fromRGB(118, 116, 112)) end)
	-- гора — конус из тонких слоёв: вогнутый склон, зелёное подножие, серые скалы, снежная шапка
	local LAYER = 16
	local function cone(x, z, r, h)
		local n = math.max(8, math.floor(h / LAYER))
		local ox, oz = 0, 0
		for i = 0, n - 1 do
			local t = i / n
			local y = -20 + h * (i + 0.5) / n
			local rr = r * (1 - t) ^ 1.6 + 10
			ox += rng2:NextNumber(-1, 1) * 3
			oz += rng2:NextNumber(-1, 1) * 3
			local mat = (t > 0.62 and h > 420) and SNOW or (t > 0.22 and ROCK or GRASS)
			Terrain:FillCylinder(CFrame.new(x + ox, y, z + oz), h / n + 6, rr, mat)
		end
	end
	local function massif(x, z)
		local r = rng2:NextNumber(480, 620)
		local h = rng2:NextNumber(620, 980)
		-- пологие зелёные предгорья
		Terrain:FillBall(Vector3.new(x, -r * 0.75, z), r * 1.05, GRASS)
		cone(x, z, r, h)
		task.wait()
		for _ = 1, 2 do
			local a = rng2:NextNumber(0, math.pi * 2)
			local d = rng2:NextNumber(0.35, 0.6) * r
			cone(x + math.cos(a) * d, z + math.sin(a) * d, r * rng2:NextNumber(0.5, 0.7), h * rng2:NextNumber(0.45, 0.7))
			task.wait()
		end
	end
	local EDGE, STEP = 5800, 520
	for z = -EDGE, EDGE, STEP do massif(-EDGE + rng2:NextNumber(-80, 80), z) end
	for x = -EDGE + STEP, 2500, STEP do
		massif(x, EDGE + rng2:NextNumber(-80, 80))
		massif(x, -EDGE + rng2:NextNumber(-80, 80))
	end
	print("FlyCrash: горы по краю суши готовы")
end) end

---------------------------------------------------------------- КАТЕРА в проливе у острова
task.spawn(function()
	local WATER_Y = 2
	local boats = {}
	local folder = workspace:FindFirstChild("Boats") or Instance.new("Folder")
	folder.Name = "Boats"
	folder.Parent = workspace

	local function makeBoat(model, title)
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("BodyMover") or d:IsA("JointInstance") or d:IsA("WeldConstraint") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		local cf, size = model:GetBoundingBox()
		local fwd = size.X > size.Z and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
		local oldSeat = model:FindFirstChildWhichIsA("VehicleSeat", true) or model:FindFirstChildWhichIsA("Seat", true)
		local engine = model:FindFirstChild("Engine", true)
		if oldSeat then
			if oldSeat.CFrame.LookVector:Dot(fwd) < 0 then fwd = -fwd end
		elseif engine then
			if (cf.Position - engine:GetPivot().Position):Dot(fwd) < 0 then fwd = -fwd end
		end
		local seatPos
		if oldSeat then
			seatPos = oldSeat.Position
			oldSeat:Destroy()
		else
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Include
			rp.FilterDescendantsInstances = { model }
			local from = cf.Position + Vector3.new(0, size.Y, 0) - fwd * math.max(size.X, size.Z) * 0.15
			local hit = workspace:Raycast(from, Vector3.new(0, -size.Y * 3, 0), rp)
			seatPos = (hit and hit.Position or cf.Position) + Vector3.new(0, 1, 0)
		end
		local root = Instance.new("Part")
		root.Name = "BoatRoot"
		root.Size = Vector3.new(1, 1, 1)
		root.Transparency = 1
		root.Anchored = true
		root.CanCollide = false
		root.CanQuery = false
		root.CFrame = CFrame.lookAt(cf.Position, cf.Position + fwd)
		root.Parent = model
		model.PrimaryPart = root
		local seat = Instance.new("VehicleSeat")
		seat.Name = "BoatSeat"
		seat.Size = Vector3.new(2, 1, 2)
		seat.CFrame = CFrame.lookAt(seatPos, seatPos + fwd)
		seat.Anchored = true
		seat.MaxSpeed = 0
		seat.Torque = 0
		seat.Color = Color3.fromRGB(40, 40, 45)
		seat.HeadsUpDisplay = false
		seat.Parent = model
		model.Name = title
		model.Parent = folder
		return { model = model, seat = seat, len = math.max(size.X, size.Z), wid = math.min(size.X, size.Z),
			halfH = size.Y / 2, speed = 0, yaw = 0, t = math.random() * 10 }
	end

	local found = {}
	local fishing = workspace:FindFirstChild("Fishing Boat")
	if fishing and fishing:IsA("Model") then table.insert(found, { fishing, "Рыболовный катер" }) end
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and m ~= fishing and m.Name == "Model" then
			local hull = m:FindFirstChild("Boat", true)
			if hull and hull:IsA("Model") and hull.Parent:FindFirstChild("Engine") then
				local grp = Instance.new("Model")
				local eng = hull.Parent:FindFirstChild("Engine")
				hull.Parent = grp
				if eng and eng:IsA("Model") then eng.Parent = grp end
				grp.Parent = workspace
				table.insert(found, { grp, "Катер" })
				-- причалы остались на аэродроме / в песке острова — убираем
				m:Destroy()
			end
		end
	end

	local slot = 0
	for _, f in ipairs(found) do
		local ok, b = pcall(makeBoat, f[1], f[2])
		if ok and b then
			-- выстраиваем у западного берега острова, носом на север
			local pos = Vector3.new(4380 - (slot % 2) * 60, WATER_Y - 1.2 + b.halfH, -880 + slot * 110)
			b.pos = pos
			b.spawn = pos
			b.model:PivotTo(CFrame.new(pos))
			b.template = b.model:Clone()
			table.insert(boats, b)
			slot += 1
		else
			warn("FlyCrash: катер не собрался: " .. tostring(b))
		end
	end
	print(("FlyCrash: катеров на воде: %d"):format(#boats))
	if #boats == 0 then return end

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { Terrain }
	local function isWater(p)
		local hit = workspace:Raycast(Vector3.new(p.X, 60, p.Z), Vector3.new(0, -120, 0), rp)
		return hit ~= nil and hit.Material == Enum.Material.Water
	end

	-- причал на материке, у пролива, не на острове: ищем берег с воды на запад
	local shoreZ = -640
	local shoreX = nil
	for _ = 1, 30 do
		for x = 4300, 2400, -16 do
			local hit = workspace:Raycast(Vector3.new(x, 90, shoreZ), Vector3.new(0, -180, 0), rp)
			if hit and hit.Material ~= Enum.Material.Water and hit.Position.Y > -2 then
				shoreX = x
				break
			end
		end
		if shoreX then break end
		task.wait(1)
	end
	shoreX = shoreX or 3050
	local dock = Instance.new("Model")
	dock.Name = "MainlandPier"
	dock.Parent = workspace
	local WOOD = Color3.fromRGB(122, 86, 50)
	local POST = Color3.fromRGB(72, 52, 34)
	local deckLen, deckW, deckY = 100, 14, 5.2
	local x0, x1 = shoreX - 20, shoreX + deckLen
	local deck = Instance.new("Part")
	deck.Name = "Deck"
	deck.Anchored = true
	deck.Size = Vector3.new(x1 - x0, 1.2, deckW)
	deck.CFrame = CFrame.new((x0 + x1) / 2, deckY, shoreZ)
	deck.Color = WOOD
	deck.Material = Enum.Material.WoodPlanks
	deck.Parent = dock
	for x = x0 + 10, x1 - 6, 16 do
		for _, s in ipairs({ -1, 1 }) do
			local post = Instance.new("Part")
			post.Name = "Post"
			post.Anchored = true
			post.Size = Vector3.new(1.3, deckY + 6, 1.3)
			post.CFrame = CFrame.new(x, (deckY - 6) / 2, shoreZ + s * (deckW / 2 - 1.1))
			post.Color = POST
			post.Material = Enum.Material.Wood
			post.Parent = dock
		end
	end
	local sign = Instance.new("Part")
	sign.Name = "Sign"
	sign.Anchored = true
	sign.CanCollide = false
	sign.Size = Vector3.new(0.4, 3.2, 8)
	sign.CFrame = CFrame.new(x0 + 8, deckY + 2.6, shoreZ)
	sign.Color = Color3.fromRGB(22, 26, 34)
	sign.Parent = dock
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(180, 42)
	bb.StudsOffset = Vector3.new(0, 2.2, 0)
	bb.Parent = sign
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBlack
	tl.TextScaled = true
	tl.TextColor3 = Color3.new(1, 1, 1)
	tl.Text = "ПРИЧАЛ"
	tl.Parent = bb
	if boats[1] and boats[1].template then
		local src = boats[1]
		local spots = {
			Vector3.new(shoreX + 58, WATER_Y - 1.2 + src.halfH, shoreZ + deckW / 2 + 10),
			Vector3.new(shoreX + 58, WATER_Y - 1.2 + src.halfH, shoreZ - deckW / 2 - 10),
		}
		for _, pos in ipairs(spots) do
			if isWater(pos) then
				local nm = src.template:Clone()
				nm.Name = "Катер"
				nm.Parent = folder
				nm:PivotTo(CFrame.new(pos))
				local b = {
					model = nm, seat = nm:FindFirstChild("BoatSeat"),
					len = src.len, wid = src.wid, halfH = src.halfH,
					speed = 0, yaw = 0, t = math.random() * 10, pos = pos, spawn = pos,
				}
				b.template = nm:Clone()
				table.insert(boats, b)
			end
		end
	end
	print(("FlyCrash: причал материка x=%.0f, катеров %d"):format(shoreX, #boats))

	local function dirOf(b)
		return Vector3.new(-math.sin(b.yaw), 0, -math.cos(b.yaw))
	end
	-- корпус = три круга вдоль оси (нос, середина, корма)
	local function hits(a, pa, b, pb)
		local da, db = dirOf(a), dirOf(b)
		local ra, rb = a.wid * 0.45, b.wid * 0.45
		local ka, kb = math.max(0, a.len / 2 - ra), math.max(0, b.len / 2 - rb)
		for i = -1, 1 do
			local p = pa + da * ka * i
			for j = -1, 1 do
				local q = pb + db * kb * j
				if Vector2.new(p.X - q.X, p.Z - q.Z).Magnitude < ra + rb then return true end
			end
		end
		return false
	end

	local function wreck(b)
		if b.dead then return end
		b.dead = true
		local m = b.model
		local occ = b.seat.Occupant
		if occ then occ.Sit = false end
		local vel = dirOf(b) * b.speed
		local center = m:GetPivot().Position
		local ex = Instance.new("Explosion")
		ex.ExplosionType = Enum.ExplosionType.NoCraters -- землю не рвём
		ex.Position = center
		ex.BlastRadius = 18
		ex.BlastPressure = 120000
		ex.DestroyJointRadiusPercent = 0
		ex.Parent = workspace
		local n = 0
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Anchored = false
				p.CanCollide = true
				p.AssemblyLinearVelocity = vel * 0.4 + Vector3.new(math.random(-35, 35), math.random(25, 70), math.random(-35, 35))
				p.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6))
				n += 1
				if n % 25 == 1 then
					local fire = Instance.new("Fire")
					fire.Size = 8
					fire.Parent = p
				end
			end
		end
		game:GetService("Debris"):AddItem(m, 9)
		task.delay(12, function()
			local nm = b.template:Clone()
			nm:PivotTo(CFrame.new(b.spawn))
			nm.Parent = folder
			b.model = nm
			b.seat = nm:FindFirstChild("BoatSeat")
			b.pos, b.speed, b.yaw = b.spawn, 0, 0
			b.dead = false
		end)
	end

	game:GetService("RunService").Heartbeat:Connect(function(dt)
		local nxt = {}
		for _, b in ipairs(boats) do
			if b.dead or not b.seat then continue end
			local occ = b.seat.Occupant ~= nil
			local thr = occ and b.seat.ThrottleFloat or 0
			local steer = occ and b.seat.SteerFloat or 0
			b.steer = steer
			if not occ and math.abs(b.speed) < 0.2 then continue end
			local target = thr >= 0 and thr * 90 or thr * 25
			b.speed += (target - b.speed) * math.min(1, dt * (thr ~= 0 and 0.7 or 0.4))
			local grip = math.clamp(math.abs(b.speed) / 25, 0.2, 1)
			b.yaw -= steer * dt * 0.8 * grip * (b.speed >= 0 and 1 or -1)
			local dir = dirOf(b)
			local np = b.pos + dir * b.speed * dt
			local nose = np + dir * (b.len / 2) * (b.speed >= 0 and 1 or -1)
			if isWater(nose) then
				nxt[b] = np
			else
				b.speed = -b.speed * 0.2
			end
		end
		-- катера не проходят друг сквозь друга: сильный удар — оба в щепки
		for i = 1, #boats do
			local a = boats[i]
			for j = i + 1, #boats do
				local c = boats[j]
				if a.dead or c.dead then continue end
				local pa, pc = nxt[a] or a.pos, nxt[c] or c.pos
				if (nxt[a] or nxt[c]) and hits(a, pa, c, pc) then
					local rel = (dirOf(a) * a.speed - dirOf(c) * c.speed).Magnitude
					if rel > 30 then
						wreck(a)
						wreck(c)
					else
						a.speed, c.speed = -a.speed * 0.3, -c.speed * 0.3
						nxt[a], nxt[c] = nil, nil
					end
				end
			end
		end
		local Players = game:GetService("Players")
		local function crushWalkers(b)
			if b.dead or math.abs(b.speed) < 10 or not (b.seat and b.seat.Occupant) then return end
			local zf = workspace:FindFirstChild("ZombiesLive")
			if not zf then return end
			local center = b.pos
			local radius = math.max(22, b.len * 0.65)
			local params = OverlapParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { zf }
			local seen, n = {}, 0
			local dir = dirOf(b)
			for _, p in ipairs(workspace:GetPartBoundsInRadius(center, radius, params)) do
				local m = p
				while m and m.Parent ~= zf do m = m.Parent end
				if m and not seen[m] then
					seen[m] = true
					local h = m:FindFirstChildOfClass("Humanoid")
					local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
					if h and h.Health > 0 and root and math.abs(root.Position.Y - center.Y) < 18 then
						h.Health = 0
						n += 1
						pcall(function()
							root.AssemblyLinearVelocity = dir * math.abs(b.speed) + Vector3.new(0, 36, 0)
						end)
					end
				end
			end
			if n > 0 then
				local plr = Players:GetPlayerFromCharacter(b.seat.Occupant.Parent)
				local ev = game:GetService("ServerStorage"):FindFirstChild("FlyCrashBoatKill")
				if plr and ev then ev:Fire(plr, n) end
			end
		end
		for _, b in ipairs(boats) do
			if b.dead then continue end
			crushWalkers(b)
			if nxt[b] then b.pos = nxt[b] end
			if not nxt[b] and math.abs(b.speed) < 0.2 and not (b.seat and b.seat.Occupant) then continue end
			b.t += dt
			local bob = math.sin(b.t * 1.6) * 0.25
			local pitch = math.clamp(b.speed / 90, -0.2, 1) * 0.07
			local roll = (b.steer or 0) * math.clamp(b.speed / 50, 0, 1) * 0.1
			b.model:PivotTo(CFrame.new(b.pos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, b.yaw, 0) * CFrame.Angles(pitch, 0, roll))
		end
	end)
end)

---------------------------------------------------------------- РАКЕТА на острове: старт по кнопке
task.spawn(function()
	local ship = workspace:FindFirstChild("Rocket Ship")
	if not ship then return end
	local core = ship:FindFirstChild("Core", true)
	if not core then return end
	local AX, AZ = core.Position.X, core.Position.Z
	local TOWER = { Truss = true, ladder = true, Ladder_light = true, Alarm = true }
	local body, seats, flames, sounds, lights = {}, {}, {}, {}, {}
	for _, d in ipairs(ship:GetDescendants()) do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	for _, d in ipairs(ship:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			local inTower = TOWER[d.Name] or d:FindFirstAncestor("Bridge") ~= nil
			local r = Vector2.new(d.Position.X - AX, d.Position.Z - AZ).Magnitude
			if not inTower and r < 12.5 and d.Position.Y > 12 then
				table.insert(body, d)
				if d:IsA("Seat") then table.insert(seats, d) end
			end
		end
	end
	local inBody = {}
	for _, p in ipairs(body) do inBody[p] = true end
	for _, d in ipairs(ship:GetDescendants()) do
		if (d:IsA("JointInstance") or d:IsA("WeldConstraint")) then
			local p0, p1 = d.Part0, d.Part1
			if inBody[p0] or inBody[p1] or inBody[d.Parent] then d:Destroy() end
		elseif d:IsA("ParticleEmitter") or d:IsA("Fire") or d:IsA("Smoke") then
			local holder = d:FindFirstAncestorWhichIsA("BasePart")
			if holder and string.sub(holder.Name, 1, 3) == "Emi" then
				d.Enabled = false
				table.insert(flames, d)
			end
		elseif d:IsA("Sound") then
			local holder = d:FindFirstAncestorWhichIsA("BasePart")
			if holder and string.sub(holder.Name, 1, 3) == "Emi" then table.insert(sounds, d) end
		elseif d:IsA("Light") then
			local holder = d:FindFirstAncestorWhichIsA("BasePart")
			if holder and string.match(holder.Name, "^E%d") then
				d.Enabled = false
				table.insert(lights, d)
			end
		end
	end
	-- кресла в кабине: оригинальные были выключены (их включал скрипт модели)
	for _, s in ipairs(seats) do
		s.Disabled = false
		s.CanTouch = true
	end
	if #seats < 2 then
		for i = 1, 3 do
			local a = i / 3 * math.pi * 2
			local s = Instance.new("Seat")
			s.Name = "RocketSeat"
			s.Size = Vector3.new(2, 1, 2)
			s.Transparency = 1
			s.Anchored = true
			s.CanCollide = false
			local p = core.Position + Vector3.new(math.cos(a) * 2.5, -2, math.sin(a) * 2.5)
			s.CFrame = CFrame.lookAt(p, Vector3.new(core.Position.X, p.Y, core.Position.Z))
			s.Parent = ship
			table.insert(body, s)
			table.insert(seats, s)
		end
	end
	local alarm = ship:FindFirstChild("Alarm", true)
	local base = {}
	for i, p in ipairs(body) do base[i] = p.CFrame end

	-- пульт у подножия
	local pad = Instance.new("Part")
	pad.Name = "LaunchConsole"
	pad.Size = Vector3.new(3, 4, 2)
	pad.Anchored = true
	pad.Color = Color3.fromRGB(200, 40, 40)
	pad.Material = Enum.Material.Metal
	-- ставим на землю: луч только по рельефу, иначе пульт повисал на мостике вышки
	local gy = 4
	local trp = RaycastParams.new()
	trp.FilterType = Enum.RaycastFilterType.Include
	trp.FilterDescendantsInstances = { Terrain }
	local hit = workspace:Raycast(Vector3.new(AX + 30, 200, AZ), Vector3.new(0, -400, 0), trp)
	if hit then gy = hit.Position.Y end
	pad.CFrame = CFrame.lookAt(Vector3.new(AX + 30, gy + 2, AZ), Vector3.new(AX, gy + 2, AZ))
	pad.Parent = ship
	local launchPrompt = Instance.new("ProximityPrompt")
	launchPrompt.ActionText = "ЗАПУСК"
	launchPrompt.ObjectText = "Ракета"
	launchPrompt.HoldDuration = 1
	launchPrompt.MaxActivationDistance = 14
	launchPrompt.RequiresLineOfSight = false
	launchPrompt.Parent = pad
	local boardPrompt = Instance.new("ProximityPrompt")
	boardPrompt.ActionText = "СЕСТЬ В РАКЕТУ"
	boardPrompt.ObjectText = "Ракета"
	boardPrompt.KeyboardKeyCode = Enum.KeyCode.F
	boardPrompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	boardPrompt.UIOffset = Vector2.new(0, 70)
	boardPrompt.MaxActivationDistance = 14
	boardPrompt.RequiresLineOfSight = false
	boardPrompt.Parent = pad
	local cabinPrompt = Instance.new("ProximityPrompt")
	cabinPrompt.ActionText = "ЗАПУСК"
	cabinPrompt.ObjectText = "Ракета"
	cabinPrompt.HoldDuration = 1
	cabinPrompt.MaxActivationDistance = 16
	cabinPrompt.RequiresLineOfSight = false
	cabinPrompt.Parent = core

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(260, 90)
	bb.StudsOffset = Vector3.new(0, 6, 0)
	bb.MaxDistance = 600
	bb.Parent = pad
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextScaled = true
	lbl.TextColor3 = Color3.fromRGB(255, 220, 80)
	lbl.TextStrokeTransparency = 0.3
	lbl.Text = "РАКЕТА ГОТОВА"
	lbl.Parent = bb

	local busy, flying = false, false
	local function setFire(on)
		for _, f in ipairs(flames) do f.Enabled = on end
		for _, l in ipairs(lights) do l.Enabled = on end
		for _, s in ipairs(sounds) do
			if on then s.Looped = true s:Play() else s:Stop() end
		end
	end
	local function moveTo(h)
		local cfs = table.create(#body)
		local off = CFrame.new(0, h, 0)
		for i in ipairs(body) do cfs[i] = off * base[i] end
		workspace:BulkMoveTo(body, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local function launch()
		if busy then return end
		busy = true
		local aSound = alarm and (alarm:FindFirstChild("Countdown") or alarm:FindFirstChild("Alarm"))
		if aSound and aSound:IsA("Sound") then aSound:Play() end
		for i = 10, 1, -1 do
			lbl.Text = "СТАРТ ЧЕРЕЗ " .. i
			task.wait(1)
		end
		if aSound and aSound:IsA("Sound") then aSound:Stop() end
		lbl.Text = "ПОЕХАЛИ!"
		flying = true
		setFire(true)
		local RS = game:GetService("RunService")
		local UP, HOLD, DOWN, TOPH = 26, 5, 26, 3200
		local t = 0
		local spaceShown, sent = false, false
		local function riders()
			local list = {}
			for _, s in ipairs(seats) do
				local hum = s.Occupant
				local plr = hum and game:GetService("Players"):GetPlayerFromCharacter(hum.Parent)
				if plr then table.insert(list, plr) end
			end
			return list
		end
		while t < UP + HOLD + DOWN do
			t += RS.Heartbeat:Wait()
			local h
			if t < UP then
				h = TOPH * (t / UP) ^ 2
				-- выше облаков — космос: тёмный экран со звёздами у пассажиров
				if not spaceShown and h > 1400 then
					spaceShown = true
					for _, plr in ipairs(riders()) do
						local pg = plr:FindFirstChildOfClass("PlayerGui")
						if pg then
							local g = Instance.new("ScreenGui")
							g.Name = "SpaceView"
							g.IgnoreGuiInset = true
							g.ResetOnSpawn = true
							g.DisplayOrder = 50
							local sky = Instance.new("Frame")
							sky.Size = UDim2.fromScale(1, 1)
							sky.BackgroundColor3 = Color3.fromRGB(2, 4, 16)
							sky.BackgroundTransparency = 1
							sky.Parent = g
							for _ = 1, 90 do
								local st = Instance.new("Frame")
								local sz = math.random(1, 3)
								st.Size = UDim2.fromOffset(sz, sz)
								st.Position = UDim2.fromScale(math.random(), math.random())
								st.BackgroundColor3 = Color3.new(1, 1, 1)
								st.BorderSizePixel = 0
								st.Parent = sky
							end
							local txt = Instance.new("TextLabel")
							txt.Size = UDim2.fromScale(1, 0.2)
							txt.Position = UDim2.fromScale(0, 0.4)
							txt.BackgroundTransparency = 1
							txt.Font = Enum.Font.GothamBlack
							txt.TextScaled = true
							txt.TextColor3 = Color3.fromRGB(255, 230, 120)
							txt.TextTransparency = 1
							txt.Text = "ТЫ В КОСМОСЕ!"
							txt.Parent = sky
							g.Parent = pg
							local TS = game:GetService("TweenService")
							TS:Create(sky, TweenInfo.new(4), { BackgroundTransparency = 0.15 }):Play()
							TS:Create(txt, TweenInfo.new(2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 2),
								{ TextTransparency = 0 }):Play()
						end
					end
				end
			elseif t < UP + HOLD then
				h = TOPH
				if #flames > 0 and flames[1].Enabled then setFire(false) end
				-- полёт окончен: пассажиры снова в ангаре, ракета садится пустой
				if not sent and t > UP + 2 then
					sent = true
					for _, plr in ipairs(riders()) do
						task.spawn(function()
							plr:LoadCharacter()
							plr:SetAttribute("FCOpenHangar", os.clock())
						end)
					end
				end
			else
				local k = math.clamp((t - UP - HOLD) / DOWN, 0, 1)
				h = TOPH * (1 - (k * k * (3 - 2 * k)))
				if k > 0.55 and #flames > 0 and not flames[1].Enabled then setFire(true) end
			end
			moveTo(h)
		end
		moveTo(0)
		setFire(false)
		flying = false
		lbl.Text = "ПЕРЕЗАРЯДКА…"
		task.wait(15)
		lbl.Text = "РАКЕТА ГОТОВА"
		busy = false
	end
	launchPrompt.Triggered:Connect(function() task.spawn(launch) end)
	cabinPrompt.Triggered:Connect(function() task.spawn(launch) end)
	for _, cd in ipairs(ship:GetDescendants()) do
		if cd:IsA("ClickDetector") then
			cd.MouseClick:Connect(function() task.spawn(launch) end)
		end
	end
	for _, s in ipairs(seats) do
		s:GetPropertyChangedSignal("Occupant"):Connect(function()
			if s.Occupant and not busy then task.spawn(launch) end
		end)
	end
	boardPrompt.Triggered:Connect(function(plr)
		if flying then return end
		local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
		if not hum then return end
		for _, s in ipairs(seats) do
			if not s.Occupant then
				plr.Character:PivotTo(s.CFrame + Vector3.new(0, 3, 0))
				task.wait(0.1)
				s:Sit(hum)
				return
			end
		end
	end)
	print(("FlyCrash: ракета готова — деталей корпуса %d, мест %d, огней %d"):format(#body, #seats, #flames))
end)

---------------------------------------------------------------- ТОННЕЛЬ: холм над дорогой, проезд вырезан в ландшафте
local function buildTunnel(name, cx, cz, alongZ, length)
	clearNamed(name)
	local ROAD_W = 44 -- по две машины в каждую сторону: встречные свободно расходятся
	local roads = workspace:FindFirstChild("Roads")
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = roads and { roads } or { Terrain }
	ray.IgnoreWater = true
	local function surfaceAt(x, z)
		local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -900, 0), ray)
		return hit and hit.Position.Y or 1.2
	end
	local y0 = surfaceAt(cx, cz)
	local half = length / 2
	local yLow = y0 -- дорога внутри идёт с уклоном: проход режем от самой низкой её точки
	for a = -half - 12, half + 12, 8 do
		local y = alongZ and surfaceAt(cx, cz + a) or surfaceAt(cx + a, cz)
		y0, yLow = math.max(y0, y), math.min(yLow, y)
	end

	local function offset(across, along)
		if alongZ then return Vector3.new(cx + across, 0, cz + along) end
		return Vector3.new(cx + along, 0, cz + across)
	end
	local function ball(across, up, along, radius, mat)
		local p = offset(across, along)
		Terrain:FillBall(Vector3.new(p.X, y0 + up, p.Z), radius, mat)
	end

	-- холм шире проезда: ядро и шары, чтобы склоны не были отвесными
	local hillW, hillL = 260, length + 80
	local core = alongZ and Vector3.new(hillW * 0.62, 36, hillL * 0.5) or Vector3.new(hillL * 0.5, 36, hillW * 0.62)
	Terrain:FillBlock(CFrame.new(cx, y0 + 6, cz), core, Enum.Material.Rock)
	ball(0, -12, 0, 57, Enum.Material.Rock)
	ball(0, 4, 0, 36, Enum.Material.Rock)
	ball(90, -18, 0, 52, Enum.Material.Rock)
	ball(-90, -18, 0, 52, Enum.Material.Rock)
	ball(50, -6, 28, 34, Enum.Material.Rock)
	ball(-50, -6, -28, 34, Enum.Material.Rock)
	ball(0, 14, 0, 26, Enum.Material.Grass)
	ball(0, 10, 24, 22, Enum.Material.Grass)
	ball(0, 10, -24, 22, Enum.Material.Grass)
	ball(36, 6, 0, 20, Enum.Material.Grass)
	ball(-36, 6, 0, 20, Enum.Material.Grass)
	local cap = alongZ and Vector3.new(120, 10, length * 0.45) or Vector3.new(length * 0.45, 10, 120)
	Terrain:FillBlock(CFrame.new(cx, y0 + 30, cz), cap, Enum.Material.Grass)

	-- проезд: только ландшафт над асфальтом, шириной с дорогу плюс запас
	local boreW, boreH = ROAD_W + 10, 24
	local bottom = yLow - 4 -- ниже плиты дороги, чтобы скала не торчала сквозь асфальт
	local cutH = y0 + boreH - bottom
	local bore = alongZ and Vector3.new(boreW, cutH, length + 24) or Vector3.new(length + 24, cutH, boreW)
	Terrain:FillBlock(CFrame.new(cx, bottom + cutH / 2, cz), bore, Enum.Material.Air)

	-- подходы: рельеф у въездов срезаем на ту же ширину
	for _, s in ipairs({ -1, 1 }) do
		local c = offset(0, s * (half + 22))
		Terrain:FillBlock(CFrame.new(c.X, bottom + 19, c.Z), alongZ and Vector3.new(ROAD_W + 14, 38, 60) or Vector3.new(60, 38, ROAD_W + 14), Enum.Material.Air)
	end
	-- широкое полотно поверх старой дороги, по её же уклону
	if roads then
		local STEP, reach = 20, half + 50
		local pts = {}
		for a = -reach, reach, STEP do
			local q = offset(0, a)
			table.insert(pts, Vector3.new(q.X, surfaceAt(q.X, q.Z) + 0.12, q.Z))
		end
		local ASPH, WHITE = Color3.fromRGB(62, 64, 68), Color3.fromRGB(235, 235, 235)
		local GHOST = { CanCollide = false, CanQuery = false }
		for i = 1, #pts - 1 do
			local A, B = pts[i], pts[i + 1]
			local cf, len = CFrame.lookAt((A + B) / 2, B), (B - A).Magnitude
			part(roads, "Road", Vector3.new(ROAD_W, 1.6, len + 0.3), cf * CFrame.new(0, -0.8, 0), ASPH, { Material = Enum.Material.Asphalt })
			part(roads, "RoadDash", Vector3.new(0.5, 0.06, 12), cf * CFrame.new(0, 0.04, 0), WHITE, GHOST)
			for _, s in ipairs({ -1, 1 }) do
				part(roads, "RoadEdge", Vector3.new(0.5, 0.06, len), cf * CFrame.new(s * (ROAD_W / 2 - 1.5), 0.04, 0), WHITE, GHOST)
				-- пологая обочина: у края дороги нет ступеньки
				local wedge = Instance.new("WedgePart")
				wedge.Name, wedge.Anchored = "Shoulder", true
				wedge.Size = Vector3.new(len + 0.3, 1.6, 8)
				wedge.CFrame = cf * CFrame.new(s * (ROAD_W / 2 + 4), -0.8, 0) * CFrame.Angles(0, s > 0 and -math.pi / 2 or math.pi / 2, 0)
				wedge.Color, wedge.Material = ASPH, Enum.Material.Asphalt
				wedge.Parent = roads
			end
		end
	end

	local model = Instance.new("Model")
	model.Name = name
	model.Parent = workspace
	local CONC = Color3.fromRGB(58, 60, 64)
	local shellL = length - 1
	local wallT = 8
	local wallX = boreW / 2
	for _, side in ipairs({ -1, 1 }) do
		local c = offset(side * wallX, 0)
		part(model, "Wall", alongZ and Vector3.new(wallT, cutH, shellL) or Vector3.new(shellL, cutH, wallT),
			CFrame.new(c.X, bottom + cutH / 2, c.Z), CONC, { Material = Enum.Material.Concrete })
	end
	local ceilCf = CFrame.new(cx, y0 + boreH - 1, cz)
	part(model, "Ceiling", alongZ and Vector3.new(boreW + 12, 6, shellL) or Vector3.new(shellL, 6, boreW + 12),
		ceilCf, CONC, { Material = Enum.Material.Concrete })

	local function portal(along, outward)
		local mouth = offset(0, along)
		local yBeam = y0 + boreH + 1.5
		for _, side in ipairs({ -1, 1 }) do
			local col = offset(side * (boreW / 2 - 1), along)
			part(model, "PortalColumn", Vector3.new(4, boreH + 2, 4),
				CFrame.new(col.X, y0 + (boreH + 2) / 2, col.Z), CONC, { Material = Enum.Material.Concrete })
		end
		local beamPos = Vector3.new(mouth.X, yBeam, mouth.Z)
		local beam = part(model, "PortalBeam", Vector3.new(boreW + 8, 4, 3),
			CFrame.lookAt(beamPos, beamPos + outward), CONC, { Material = Enum.Material.Concrete })
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 18
		gui.LightInfluence = 0.2
		gui.Parent = beam
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3 = Color3.fromRGB(48, 50, 54)
		label.BorderSizePixel = 0
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(236, 236, 236)
		label.Text = "ТОННЕЛЬ"
		label.Parent = gui
	end
	local axis = alongZ and Vector3.new(0, 0, 1) or Vector3.new(1, 0, 0)
	portal(half, axis)
	portal(-half, -axis)

	local lampZ = -half + 20
	while lampZ <= half - 20 do
		local lp = offset(0, lampZ)
		local lamp = part(model, "TunnelLamp", Vector3.new(2.2, 0.6, 1.2),
			CFrame.new(lp.X, y0 + boreH - 5.6, lp.Z), Color3.fromRGB(255, 140, 40),
			{ Material = Enum.Material.Neon, CanCollide = false, CanQuery = false })
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 150, 60)
		light.Range = 22
		light.Brightness = 1.5
		light.Shadows = false
		light.Parent = lamp
		lampZ += 25
	end

	local function spawnPoint(suffix, along, look)
		local sp = offset(0, along)
		part(model, "TrafficSpawn_" .. name .. "_" .. suffix, Vector3.new(4, 2, 6),
			CFrame.lookAt(Vector3.new(sp.X, y0 + 1, sp.Z), Vector3.new(sp.X, y0 + 1, sp.Z) + look),
			Color3.new(1, 1, 1),
			{ Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
	end
	spawnPoint("N", half - 15, axis)
	spawnPoint("S", -(half - 15), -axis)
	print(("FlyCrash: тоннель %s готов, верх дороги %.1f"):format(name, y0))
end

-- ручная труба в месте: модель "Model" у этой точки, тоннель теперь строится кодом
do
	local spot = Vector3.new(-700, 0, -1822)
	for _, ch in ipairs(workspace:GetChildren()) do
		if ch:IsA("Model") and ch.Name == "Model" then
			local ok, pivot = pcall(function() return ch:GetPivot().Position end)
			if ok and (Vector3.new(pivot.X, 0, pivot.Z) - spot).Magnitude < 90 then
				ch:Destroy()
			end
		end
	end
end
buildTunnel("HillTunnel", -700, -1700, true, 140)

---------------------------------------------------------------- ТОННЕЛЬ: АЭРОДРОМ — ВОЕННАЯ БАЗА
-- Въезд с дороги у ангара, дальше под холмом, дорогами и полями, выезд прямо к воротам базы.
-- Съезд в открытой выемке с подпорными стенками, потом портал и закрытая часть на глубине.
local function buildBaseTunnel()
	clearNamed("BaseTunnel")
	local DEPTH = -37            -- верх дороги в закрытой части
	local RAMP = 430             -- длина съезда
	local HW = 21                -- полуширина проезда от стены до стены
	local CLEAR = 27             -- высота свода над дорогой
	local R = 150                -- радиус поворотов
	local CORNERS = { { -711, 175 }, { -960, 175 }, { -1560, -1330 }, { -1900.5, -1330 } }
	local root = Instance.new("Folder")
	root.Name = "BaseTunnel"
	root.Parent = workspace

	local ASPH, CONC = Color3.fromRGB(52, 54, 58), Color3.fromRGB(150, 148, 142)
	local DARK, WHITE = Color3.fromRGB(112, 112, 110), Color3.fromRGB(236, 236, 230)
	local YEL, WARM = Color3.fromRGB(240, 200, 60), Color3.fromRGB(255, 232, 190)
	local CM = Enum.Material.Concrete
	local GHOST = { CanCollide = false, CanQuery = false, CastShadow = false }
	local GLOW = { CanCollide = false, CanQuery = false, CastShadow = false, Material = Enum.Material.Neon }

	-- ось: прямые и дуги, через каждые ~12 studs
	local pts = {}
	local function add(x, z)
		local l = pts[#pts]
		if l and (l.x - x) ^ 2 + (l.z - z) ^ 2 < 1 then return end
		table.insert(pts, { x = x, z = z })
	end
	local function straight(x0, z0, x1, z1)
		local n = math.max(1, math.ceil(math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2) / 12))
		for i = 0, n do add(x0 + (x1 - x0) * i / n, z0 + (z1 - z0) * i / n) end
	end
	local cx, cz = CORNERS[1][1], CORNERS[1][2]
	for i = 2, #CORNERS do
		local p = CORNERS[i]
		local n = CORNERS[i + 1]
		local dx, dz = p[1] - cx, p[2] - cz
		local l = math.sqrt(dx * dx + dz * dz)
		dx, dz = dx / l, dz / l
		if not n then
			straight(cx, cz, p[1], p[2])
		else
			local ex, ez = n[1] - p[1], n[2] - p[2]
			local m = math.sqrt(ex * ex + ez * ez)
			ex, ez = ex / m, ez / m
			local turn = math.acos(math.clamp(dx * ex + dz * ez, -1, 1))
			local sign = (dx * ez - dz * ex) > 0 and 1 or -1
			local tl = R * math.tan(turn / 2)
			local sx, sz = p[1] - dx * tl, p[2] - dz * tl
			straight(cx, cz, sx, sz)
			local steps = math.max(2, math.ceil(R * turn / 12))
			local ox, oz = sx - dz * R * sign, sz + dx * R * sign -- центр дуги
			for k = 1, steps do
				local a = turn * k / steps * sign
				local vx, vz = sx - ox, sz - oz
				add(ox + vx * math.cos(a) - vz * math.sin(a), oz + vx * math.sin(a) + vz * math.cos(a))
			end
			cx, cz = p[1] + ex * tl, p[2] + ez * tl
		end
	end

	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = { Terrain }
	ray.IgnoreWater = true
	local function ground(x, z)
		local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -700, 0), ray)
		return hit and hit.Position.Y or 0
	end
	local function roadTop(x, z, name, default)
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { workspace:FindFirstChild(name) }
		local hit = workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -320, 0), rp)
		return hit and hit.Position.Y or default
	end
	local n = #pts
	local yA = roadTop(-700, 175, "Roads", 1.2) - 0.04 -- чуть ниже, чтобы стык не мерцал
	local yB = roadTop(-1904, -1330, "MilitaryBase", 4.95) - 0.04

	local total = 0
	for i = 1, n do
		if i > 1 then total += math.sqrt((pts[i].x - pts[i - 1].x) ^ 2 + (pts[i].z - pts[i - 1].z) ^ 2) end
		pts[i].s = total
	end
	local function smooth(t)
		t = math.clamp(t, 0, 1)
		return t * t * (3 - 2 * t)
	end
	for i = 1, n do
		local p = pts[i]
		local a, b = pts[math.max(1, i - 1)], pts[math.min(n, i + 1)]
		local l = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
		p.tx, p.tz = (b.x - a.x) / l, (b.z - a.z) / l
		if p.s < total / 2 then
			p.y = yA + (DEPTH - yA) * smooth((p.s - 22) / RAMP)
		else
			p.y = yB + (DEPTH - yB) * smooth((total - p.s - 14) / RAMP)
		end
		-- земля до раскопок: по оси и у обеих стен
		p.g = ground(p.x, p.z)
		p.gl = ground(p.x + p.tz * (HW + 6), p.z - p.tx * (HW + 6))
		p.gr = ground(p.x - p.tz * (HW + 6), p.z + p.tx * (HW + 6))
	end
	-- портал там, где над сводом уже есть гора, или где дорога ушла на 20 вниз
	local first, last
	for i = 1, n do
		local p = pts[i]
		if p.s > 50 and (math.min(p.g, p.gl, p.gr) > p.y + CLEAR + 8 or p.y < yA - 20) then first = i break end
	end
	for i = n, 1, -1 do
		local p = pts[i]
		if total - p.s > 50 and (math.min(p.g, p.gl, p.gr) > p.y + CLEAR + 8 or p.y < yB - 20) then last = i break end
	end

	local function seg(i, j)
		local a, b = pts[i], pts[j]
		local A, B = Vector3.new(a.x, a.y, a.z), Vector3.new(b.x, b.y, b.z)
		return CFrame.lookAt((A + B) / 2, B), (B - A).Magnitude
	end
	-- 0) где дорога на съезде выше земли, подсыпаем под неё
	for i = 1, n - 1 do
		if i < first or i >= last then
			local p = pts[i]
			local low = math.min(p.g, p.gl, p.gr)
			if low < p.y - 1.5 then
				local cf, len = seg(i, i + 1)
				local h = p.y - 1.4 - low + 3
				Terrain:FillBlock(CFrame.new(cf.X, p.y - 1.4 - h / 2, cf.Z) * CFrame.Angles(0, math.atan2(-p.tx, -p.tz), 0),
					Vector3.new(HW * 2 + 24, h, len + 4), Enum.Material.Ground)
			end
		end
	end
	-- рельеф — тонкая корка, под ней пусто: вокруг тоннеля набиваем скалу, чтобы в пустоту не попасть
	for i = 1, n - 1 do
		local p = pts[i]
		local cf, len = seg(i, i + 1)
		local topY = math.min(math.min(p.g, p.gl, p.gr) - 3, p.y + CLEAR + 16)
		local h = topY - (p.y - 6)
		if h > 2 then
			Terrain:FillBlock(CFrame.new(cf.X, topY - h / 2, cf.Z) * CFrame.Angles(0, math.atan2(-p.tx, -p.tz), 0),
				Vector3.new(HW * 2 + 56, h, len + 6), Enum.Material.Rock)
		end
	end
	-- 1) насыпь: над закрытой частью всегда есть земля. У порталов — холмик
	for i = first, last - 1 do
		local cf, len = seg(i, i + 1)
		local p = pts[i]
		local near = math.min(p.s - pts[first].s, pts[last].s - p.s)
		local want = p.y + CLEAR + 3 + (near < 110 and 7 * (1 - near / 110) + 5 or 5)
		local low = math.min(p.g, p.gl, p.gr)
		if low < want then
			local h = want - low + 6
			local flat = CFrame.new(cf.X, want - h / 2, cf.Z) * CFrame.Angles(0, math.atan2(-p.tx, -p.tz), 0)
			Terrain:FillBlock(flat, Vector3.new(HW * 2 + 34, h, len + 6), Enum.Material.Grass)
			-- пологие бока, чтобы насыпь не торчала кубом
			if near < 110 and i % 2 == 0 then
				for _, s in ipairs({ -1, 1 }) do
					Terrain:FillBall(Vector3.new(cf.X + p.tz * s * (HW + 16), want - 15, cf.Z - p.tx * s * (HW + 16)), 15, Enum.Material.Grass)
				end
			end
		end
	end
	-- 2) выемка и проход
	for i = 1, n - 1 do
		local cf, len = seg(i, i + 1)
		local p = pts[i]
		local open = i < first or i >= last
		-- Рельеф сглаживается и вылезает за срез на 2–3 studs: режем с запасом, а стены и свод
		-- толстые и закрывают этот запас. Иначе земля торчит внутрь и проезд сужается.
		local up = open and math.max(p.g, p.gl, p.gr, p.y) - p.y + 14 or CLEAR + 3.5
		Terrain:FillBlock(cf * CFrame.new(0, up / 2 - 2.5, 0), Vector3.new(HW * 2 + 10, up + 5, len + 3), Enum.Material.Air)
		if i % 40 == 0 then task.wait() end
	end
	-- деревья над выемкой и порталами убираем
	local veg = workspace:FindFirstChild("Vegetation")
	if veg then
		local drop = {}
		for _, t in ipairs(veg:GetDescendants()) do
			if t:IsA("BasePart") then
				local q = t.Position
				if q.X < -690 and q.X > -1930 and q.Z < 260 and q.Z > -1420 then
					for i = 1, n do
						local p = pts[i]
						if (i < first + 10 or i > last - 10) and (p.x - q.X) ^ 2 + (p.z - q.Z) ^ 2 < 46 ^ 2 then
							table.insert(drop, t)
							break
						end
					end
				end
			end
		end
		for _, t in ipairs(drop) do t:Destroy() end
	end

	-- 3) дорога, стены, свод. Ровные прямые собираем длинными плитами
	local i, lampS, count = 1, 0, 0
	while i < n do
		local open = i < first or i >= last
		local j = i + 1
		while not open and j < last and pts[j + 1].s - pts[i].s <= 50
			and pts[i].tx * pts[j + 1].tx + pts[i].tz * pts[j + 1].tz > 0.99999
			and math.abs(pts[j + 1].y - pts[i].y) < 0.02 do
			j += 1
		end
		local a, b = pts[i], pts[j]
		local cf, len = seg(i, j)
		local bend = math.abs(a.tx * b.tz - a.tz * b.tx)
		local ext = 1 + HW * 3 * bend
		part(root, "Road", Vector3.new(HW * 2, 2, len + ext), cf * CFrame.new(0, -1, 0), ASPH, { Material = Enum.Material.Asphalt })
		for _, s in ipairs({ -1, 1 }) do
			part(root, "Edge", Vector3.new(0.5, 0.08, len + ext), cf * CFrame.new(s * 11, 0.04, 0), WHITE, GHOST)
			local h, drop = CLEAR + 5, 2
			if open then -- подпорная стенка чуть выше земли
				local g = math.max(s < 0 and a.gl or a.gr, s < 0 and b.gl or b.gr, a.y)
				h = math.max(1.6, g - a.y + 2.5)
				if a.s < 20 or total - a.s < 14 then h = 0 end -- у самой дороги въезд открыт
				drop = 2
			end
			if h > 0 then
				part(root, "Wall", Vector3.new(8, h + 2 + drop, len + ext), cf * CFrame.new(s * (HW + 4), (h - 2 - drop) / 2, 0), CONC, { Material = CM })
				part(root, "Curb", Vector3.new(1.4, 0.7, len + ext), cf * CFrame.new(s * (HW - 2.5), 0.35, 0), YEL, { Material = CM, CanCollide = false, CanQuery = false })
			end
		end
		if (i // 1) % 2 == 0 or len > 20 then
			part(root, "Dash", Vector3.new(0.5, 0.08, math.min(len, 10)), cf * CFrame.new(0, 0.04, 0), WHITE, GHOST)
		end
		if not open then
			part(root, "Ceiling", Vector3.new(HW * 2 + 16, 5, len + ext), cf * CFrame.new(0, CLEAR + 2.5, 0), DARK, { Material = CM })
			local mid = (a.s + b.s) / 2
			if mid - lampS >= 22 then
				lampS = mid
				count += 1
				local l = part(root, "TunnelLamp", Vector3.new(10, 0.3, 1.4), cf * CFrame.new(0, CLEAR - 0.2, 0), WARM, GLOW)
				if count % 2 == 1 then
					local light = Instance.new("PointLight")
					light.Color, light.Range, light.Brightness, light.Shadows = WARM, 60, 1.6, false
					light.Parent = l
				end
			end
		end
		i = j
	end

	-- дорога от ворот базы к тоннелю: старые плиты утонули в земле, кладём заново
	local base = workspace:FindFirstChild("MilitaryBase")
	for _, o in ipairs(base and base:GetChildren() or {}) do
		if o.Name == "ExitRoad" then o:Destroy() end
	end
	local yR = yB + 0.04
	for _, l in ipairs({ { -2240, -1404, -2240, -1319 }, { -2229, -1330, -1900.5, -1330 }, { -1889.5, -1319, -1889.5, -1204 } }) do
		local A, B = Vector3.new(l[1], yR, l[2]), Vector3.new(l[3], yR, l[4])
		if l[1] == -1889.5 then -- к перекрёстку старых дорог: плавно на их высоту
			A, B = Vector3.new(-1900, yR, -1319), Vector3.new(-1900, roadTop(-1900, -1200, "Roads", 1.3), -1204)
		end
		local cf, len = CFrame.lookAt((A + B) / 2, B), (B - A).Magnitude
		Terrain:FillBlock(cf * CFrame.new(0, 8, 0), Vector3.new(46, 22, len + 4), Enum.Material.Air)
		Terrain:FillBlock(cf * CFrame.new(0, -7.5, 0), Vector3.new(54, 7, len + 10), Enum.Material.Ground)
		part(root, "ExitRoad", Vector3.new(22, 2, len), cf * CFrame.new(0, -1, 0), ASPH, { Material = Enum.Material.Asphalt })
		for _, s in ipairs({ -1, 1 }) do
			part(root, "Edge", Vector3.new(0.5, 0.08, len), cf * CFrame.new(s * 10, 0.04, 0), WHITE, GHOST)
			local w = Instance.new("WedgePart") -- пологая обочина до земли
			w.Name, w.Anchored = "Shoulder", true
			w.Size = Vector3.new(len, 4, 16)
			w.CFrame = cf * CFrame.new(s * 19, -2, 0) * CFrame.Angles(0, s > 0 and -math.pi / 2 or math.pi / 2, 0)
			w.Color, w.Material = Color3.fromRGB(106, 127, 63), Enum.Material.Grass
			w.Parent = root
		end
	end
	-- угол у выезда и стык с тоннелем
	part(root, "ExitRoad", Vector3.new(22, 2, 22), CFrame.new(-1900, yR - 1.02, -1330), ASPH, { Material = Enum.Material.Asphalt })
	part(root, "ExitRoad", Vector3.new(22, 2, 22), CFrame.new(-2240, yR - 1.02, -1330), ASPH, { Material = Enum.Material.Asphalt })

	-- 4) порталы и указатели
	local function board(p, text, color)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 18
		gui.LightInfluence = 0.2
		gui.Parent = p
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundColor3, t.BorderSizePixel = color, 0
		t.Font, t.TextScaled, t.TextColor3 = Enum.Font.GothamBold, true, WHITE
		t.Text = text
		t.Parent = gui
	end
	local BLUE, GREEN = Color3.fromRGB(30, 90, 160), Color3.fromRGB(30, 110, 60)
	local function portal(k, sign, text)
		local p = pts[k]
		local at = Vector3.new(p.x, p.y, p.z)
		local out = Vector3.new(p.tx, 0, p.tz) * sign -- наружу, навстречу въезжающему
		local cf = CFrame.lookAt(at, at + out)
		local head = part(root, "PortalHead", Vector3.new(HW * 2 + 30, 13, 4), cf * CFrame.new(0, CLEAR + 6.5, 0), CONC, { Material = CM })
		for _, s in ipairs({ -1, 1 }) do
			part(root, "PortalWing", Vector3.new(13, CLEAR + 4, 4), cf * CFrame.new(s * (HW + 8.5), CLEAR / 2 - 2, 0), CONC, { Material = CM })
		end
		part(root, "PortalStripe", Vector3.new(HW * 2, 1, 4.4), cf * CFrame.new(0, CLEAR + 0.6, 0), YEL, GLOW)
		local b = part(root, "PortalSign", Vector3.new(34, 6, 0.6), cf * CFrame.new(0, CLEAR + 7, -2.4), BLUE, GHOST)
		board(b, text, BLUE)
		return head
	end
	portal(first, -1, "ТОННЕЛЬ · ВОЕННАЯ БАЗА")
	portal(last, 1, "ТОННЕЛЬ · АЭРОДРОМ")
	-- щит на ногах у съезда
	local function road(x, z, y, toward, text)
		local cf = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(toward.X, y, toward.Z))
		for _, s in ipairs({ -1, 1 }) do
			part(root, "SignLeg", Vector3.new(0.6, 10, 0.6), cf * CFrame.new(s * 8, 5, 0), DARK, { Material = Enum.Material.Metal, CanCollide = false })
		end
		local b = part(root, "RoadSign", Vector3.new(22, 6, 0.6), cf * CFrame.new(0, 11, 0), GREEN, GHOST)
		board(b, text, GREEN)
	end
	road(-724, 208, yA, Vector3.new(-700, 0, 330), "← ТОННЕЛЬ НА БАЗУ")
	road(-724, 142, yA, Vector3.new(-700, 0, 20), "ТОННЕЛЬ НА БАЗУ →")
	-- невидимый страховочный пол мира (VoidFloor, верх −6) проходил прямо сквозь тоннель,
	-- и машина ехала по нему над дорогой: вырезаем в нём коридор по трассе
	local bounds = workspace:FindFirstChild("WorldBounds")
	local CELL, GAP = 50, 72 -- клетка пола и отступ её центра от оси тоннеля
	for _, tile in ipairs(bounds and bounds:GetChildren() or {}) do
		if tile.Name == "VoidFloor" then
			local c, s = tile.Position, tile.Size
			local near = {}
			for i = 1, n do
				if math.abs(pts[i].x - c.X) < s.X / 2 + GAP and math.abs(pts[i].z - c.Z) < s.Z / 2 + GAP then
					table.insert(near, pts[i])
				end
			end
			if #near > 0 then
				local x0, z0 = c.X - s.X / 2, c.Z - s.Z / 2
				local nx, nz = math.floor(s.X / CELL + 0.5), math.floor(s.Z / CELL + 0.5)
				local function piece(ia, ib, ja, jb) -- клетки ia..ib по X, ja..jb по Z
					part(bounds, "VoidFloor", Vector3.new((ib - ia + 1) * CELL, s.Y, (jb - ja + 1) * CELL),
						CFrame.new(x0 + (ia - 1 + ib) / 2 * CELL, c.Y, z0 + (ja - 1 + jb) / 2 * CELL),
						tile.Color, { Transparency = 1, CanQuery = false, Material = CM })
				end
				local fullFrom = nil -- подряд идущие полосы без тоннеля кладём одной плитой
				for ix = 1, nx + 1 do
					local runs, from, cut = {}, nil, false
					if ix <= nx then
						for iz = 1, nz + 1 do
							local free = iz <= nz
							if free then
								local px, pz = x0 + (ix - 0.5) * CELL, z0 + (iz - 0.5) * CELL
								for _, p in ipairs(near) do
									if (p.x - px) ^ 2 + (p.z - pz) ^ 2 < GAP * GAP then
										free = false
										cut = true
										break
									end
								end
							end
							if free then
								from = from or iz
							elseif from then
								table.insert(runs, { from, iz - 1 })
								from = nil
							end
						end
					end
					if ix <= nx and not cut then
						fullFrom = fullFrom or ix
					else
						if fullFrom then
							piece(fullFrom, ix - 1, 1, nz)
							fullFrom = nil
						end
						for _, r in ipairs(runs) do piece(ix, ix, r[1], r[2]) end
					end
				end
				tile:Destroy()
			end
		end
	end
	-- трасса для машин трафика: точки оси дороги через ~36 studs
	local way, nextS = {}, 36
	for i = 1, n do
		local p = pts[i]
		if i == n or (p.s >= nextS and total - p.s > 20) then
			table.insert(way, ("%.1f,%.2f,%.1f"):format(p.x, p.y, p.z))
			nextS = p.s + 36
		end
	end
	root:SetAttribute("Way", table.concat(way, ";"))
	print(("FlyCrash: тоннель аэродром — база готов: длина %.0f, закрыто %.0f, деталей %d"):format(
		total, pts[last].s - pts[first].s, #root:GetChildren()))
end
do
	local ok, err = pcall(buildBaseTunnel)
	if not ok then warn("FlyCrash: тоннель на базу не собрался: " .. tostring(err)) end
end

-- вся карта стоит: лобби выпускает игроков только после этого, чтобы она не строилась у них на глазах
task.spawn(function()
	pcall(function() require(game:GetService("ServerScriptService"):WaitForChild("NaturalTerrain")).waitDone() end)
	local okV, errV = pcall(function() require(game:GetService("ServerScriptService"):WaitForChild("MapFeatures")).openVillages() end)
	if not okV then warn("FlyCrash: дома в деревнях: " .. tostring(errV)) end
	workspace:SetAttribute("MapDone", true)
	print(("FlyCrash: карта готова целиком через %.0f с после старта сервера"):format(workspace.DistributedGameTime))
end)
