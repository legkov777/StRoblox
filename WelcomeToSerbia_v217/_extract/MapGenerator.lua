--[[
	Last Flight — генератор карты (ModuleScript)

	Что строит:
	  • море и материк из Terrain, гору со снежной вершиной
	  • серпантин из 6 поворотов с отбойниками, смотровую с вертолётной площадкой
	  • город (8 кварталов), бургерную "BURGER BOOM" с парковкой и вывеской
	  • аэропорт: полоса, терминал, диспетчерская вышка
	  • мост на остров спасения: вулкан с лавой (убивает), взлётка,
	    зона эвакуации (вертолётная площадка), маяк с вращающимся лучом, пирс
	  • деревья и пальмы, фонари вдоль главной дороги

	Как запустить:
	  1. Сохрани копию плейса (File → Save to File As) на всякий случай.
	  2. Создай ModuleScript в ServerStorage, назови MapGenerator, вставь этот код.
	  3. View → Command Bar, выполни:
	       require(game.ServerStorage.MapGenerator)()
	     Или со своими настройками, например подальше от существующей карты:
	       require(game.ServerStorage.MapGenerator)({ ORIGIN = Vector3.new(5000, 0, 0) })
	  4. Если правил этот код и запускаешь снова в той же сессии Studio:
	       require(game.ServerStorage.MapGenerator:Clone())()
	  Studio может «подвиснуть» на 10–30 секунд, пока строится рельеф — это нормально.
	  Отменить всё можно через Ctrl+Z.
]]

local DEFAULTS = {
	ORIGIN = Vector3.new(0, 0, 0), -- где будет центр карты
	SCALE = 4,                     -- студов на 1 единицу схемы (вся карта ≈ 2700×2100 студов)
	CELL = 8,                      -- шаг сетки рельефа в студах (больше = быстрее, грубее)
	LAND = 4,                      -- высота суши над водой
	SEA_BOTTOM = -40,              -- глубина моря
	MOUNTAIN_HEIGHT = 280,
	VOLCANO_HEIGHT = 90,
	TREES_MAINLAND = 140,
	PALMS_ISLAND = 25,
	STREET_LAMPS = true,
	CREATE_SPAWN = false,          -- true, если в игре ещё нет SpawnLocation
	CLEAR_TERRAIN = false,         -- true — стереть весь старый Terrain перед постройкой
	SEED = 42,
}

-- Контуры суши в координатах схемы (x вправо, y вниз)
local MAINLAND = {
	{-60, -60}, {420, -60}, {430, 60}, {415, 120}, {420, 180}, {430, 230},
	{440, 300}, {428, 360}, {435, 420}, {440, 460}, {410, 505}, {360, 560}, {-60, 560},
}
local ISLAND = {
	{505, 330}, {515, 285}, {550, 255}, {610, 255}, {645, 275}, {662, 320},
	{655, 370}, {630, 410}, {590, 432}, {550, 425}, {515, 405}, {503, 370},
}

local COLORS = {
	road = Color3.fromRGB(60, 60, 62),
	line = Color3.fromRGB(250, 199, 117),
	white = Color3.fromRGB(245, 245, 245),
	rail = Color3.fromRGB(200, 200, 205),
	concrete = Color3.fromRGB(205, 200, 190),
	sidewalk = Color3.fromRGB(180, 178, 170),
	red = Color3.fromRGB(216, 67, 43),
	yellow = Color3.fromRGB(242, 201, 76),
	wood = Color3.fromRGB(139, 94, 60),
	trunk = Color3.fromRGB(110, 80, 55),
	palm = Color3.fromRGB(70, 150, 70),
	glass = Color3.fromRGB(150, 200, 230),
	lava = Color3.fromRGB(255, 110, 30),
	buildings = {
		Color3.fromRGB(222, 214, 196), Color3.fromRGB(190, 200, 215), Color3.fromRGB(230, 190, 160),
		Color3.fromRGB(200, 215, 190), Color3.fromRGB(170, 170, 180), Color3.fromRGB(235, 225, 200),
	},
	leaves = {
		Color3.fromRGB(62, 123, 58), Color3.fromRGB(80, 140, 60), Color3.fromRGB(50, 105, 50),
	},
}

local function inPoly(poly, x, y)
	local inside = false
	local j = #poly
	for i = 1, #poly do
		local xi, yi = poly[i][1], poly[i][2]
		local xj, yj = poly[j][1], poly[j][2]
		if ((yi > y) ~= (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi) + xi) then
			inside = not inside
		end
		j = i
	end
	return inside
end

local function distSeg(px, py, ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	local l2 = dx * dx + dy * dy
	local t = 0
	if l2 > 0 then
		t = math.clamp(((px - ax) * dx + (py - ay) * dy) / l2, 0, 1)
	end
	local qx, qy = ax + t * dx - px, ay + t * dy - py
	return math.sqrt(qx * qx + qy * qy)
end

-- Серпантин: те же повороты, что на схеме
local function buildSerpentine()
	local pts = {}
	local cur
	local function add(p)
		table.insert(pts, p)
		cur = p
	end
	local function L(x, y)
		local sx, sy = cur[1], cur[2]
		local dx, dy = x - sx, y - sy
		local n = math.max(1, math.ceil(math.sqrt(dx * dx + dy * dy) / 4))
		for i = 1, n do
			add({ sx + dx * i / n, sy + dy * i / n })
		end
	end
	local function Q(cx, cy, x, y)
		local sx, sy = cur[1], cur[2]
		for i = 1, 8 do
			local t = i / 8
			local u = 1 - t
			add({ u * u * sx + 2 * u * t * cx + t * t * x, u * u * sy + 2 * u * t * cy + t * t * y })
		end
	end
	add({ 150, 300 })
	L(150, 258) Q(150, 250, 158, 250) L(215, 250)
	Q(228, 250, 228, 238) Q(228, 226, 215, 226) L(90, 226)
	Q(76, 226, 76, 214) Q(76, 202, 90, 202) L(210, 202)
	Q(222, 202, 222, 190) Q(222, 178, 210, 178) L(100, 178)
	Q(88, 178, 88, 168) Q(88, 158, 100, 158) L(190, 158)
	Q(200, 158, 200, 150) Q(200, 142, 190, 142) L(150, 142)
	return pts
end

local function build(overrides)
	local C = {}
	for k, v in pairs(DEFAULTS) do C[k] = v end
	if overrides then
		for k, v in pairs(overrides) do C[k] = v end
	end

	local S, O, LAND, BOTTOM = C.SCALE, C.ORIGIN, C.LAND, C.SEA_BOTTOM
	local rng = Random.new(C.SEED)
	local terrain = workspace.Terrain
	local Mat = Enum.Material
	local t0 = os.clock()

	local CHS = game:GetService("ChangeHistoryService")
	pcall(function() CHS:SetWaypoint("Before Last Flight map") end)

	local function W(x, y, h)
		return O + Vector3.new((x - 340) * S, h or 0, (y - 260) * S)
	end

	-- ── папки ─────────────────────────────────────────────
	local old = workspace:FindFirstChild("LastFlightMap")
	if old then old:Destroy() end
	if C.CLEAR_TERRAIN then terrain:Clear() end

	local root = Instance.new("Folder")
	root.Name = "LastFlightMap"
	root.Parent = workspace
	local function folder(name)
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = root
		return f
	end
	local fRoads, fMountain, fTown, fAirport = folder("Roads"), folder("Mountain"), folder("Town"), folder("Airport")
	local fIsland, fNature, fLights = folder("Island"), folder("Nature"), folder("Lights")

	local function P(parent, size, cf, color, mat, name, shape)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat or Mat.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if shape then p.Shape = shape end
		p.Name = name or "Part"
		p.Parent = parent
		return p
	end

	local function addScript(parent, name, source)
		pcall(function()
			local s = Instance.new("Script")
			s.Name = name
			s.Source = source
			s.Parent = parent
		end)
	end

	-- ── рельеф ────────────────────────────────────────────
	local MH, VH = C.MOUNTAIN_HEIGHT, C.VOLCANO_HEIGHT
	local noiseZ = C.SEED * 0.37 + 0.13

	local function mountainH(x, y)
		local dx, dy = (x - 150) / 120, (y - 150) / 105
		local d = math.sqrt(dx * dx + dy * dy)
		if d >= 1 then return 0 end
		local h = MH * (1 - d) ^ 1.4 + math.noise(x * 0.06, y * 0.06, noiseZ) * 10 * (1 - d)
		return math.max(h, 0)
	end

	local VRIM = VH * (0.65 ^ 1.2)
	local function volcanoH(x, y)
		local dx, dy = (x - 610) / 26, (y - 300) / 22
		local d = math.sqrt(dx * dx + dy * dy)
		if d >= 1 then return 0, false end
		if d < 0.35 then return VRIM - 22, true end
		return VH * (1 - d) ^ 1.2, false
	end

	-- Высота поверхности и материал ячейки; nil = море
	local function cellInfo(x, y)
		local land = inPoly(MAINLAND, x, y)
		local isl = (not land) and inPoly(ISLAND, x, y)
		if not land and not isl then return nil end
		local poly = land and MAINLAND or ISLAND
		local e = land and 4 or 7
		local coast = not (inPoly(poly, x + e, y) and inPoly(poly, x - e, y)
			and inPoly(poly, x, y + e) and inPoly(poly, x, y - e))
		if land then
			local mh = mountainH(x, y)
			if mh > 1 then
				local m = Mat.Grass
				if mh > 200 then m = Mat.Snow elseif mh > 70 then m = Mat.Rock end
				return LAND + mh, m
			end
		else
			local vh, crater = volcanoH(x, y)
			if vh > 0 then
				return LAND + vh, crater and Mat.CrackedLava or Mat.Basalt
			end
		end
		if coast then return LAND - 1.5, Mat.Sand end
		return LAND, Mat.Grass
	end

	local X0, X1, Y0, Y1 = -100, 780, -100, 620

	-- море кусками по 512 студов
	local tile = 128
	for x = X0, X1 - 1, tile do
		for y = Y0, Y1 - 1, tile do
			local w, h = math.min(tile, X1 - x), math.min(tile, Y1 - y)
			local cx, cy = x + w / 2, y + h / 2
			terrain:FillBlock(CFrame.new(W(cx, cy, BOTTOM / 2)), Vector3.new(w * S, -BOTTOM, h * S), Mat.Water)
			terrain:FillBlock(CFrame.new(W(cx, cy, BOTTOM - 4)), Vector3.new(w * S, 8, h * S), Mat.Sand)
		end
	end

	-- суша: ряды ячеек, одинаковые соседние ячейки сливаются в одну полосу
	local step = C.CELL / S
	local function flush(xa, xb, y, top, mat)
		local width = (xb - xa + step) * S
		terrain:FillBlock(CFrame.new(W((xa + xb) / 2, y, (top + BOTTOM) / 2)), Vector3.new(width, top - BOTTOM, C.CELL), mat)
	end
	local y = Y0 + step / 2
	while y < Y1 do
		local runA, runB, runTop, runMat
		local x = X0 + step / 2
		while x < X1 do
			local top, mat = cellInfo(x, y)
			if top then top = math.floor(top + 0.5) end
			if runMat and (mat ~= runMat or top ~= runTop) then
				flush(runA, runB, y, runTop, runMat)
				runMat = nil
			end
			if mat then
				if not runMat then runA, runTop, runMat = x, top, mat end
				runB = x
			end
			x = x + step
		end
		if runMat then flush(runA, runB, y, runTop, runMat) end
		y = y + step
	end
	print(("[MapGen] Рельеф готов за %.1f c"):format(os.clock() - t0))

	-- ── дороги ────────────────────────────────────────────
	local ROAD_W, SERP_W = 32, 28

	local function roadSeg(a, b, width, opts)
		local len = (b - a).Magnitude
		if len < 0.05 then return end
		local cf = CFrame.lookAt((a + b) / 2, b)
		local ext = opts.extend or 1
		P(fRoads, Vector3.new(width, 1, len + ext), cf, COLORS.road, Mat.Asphalt, "Road")
		if opts.line then
			P(fRoads, Vector3.new(0.8, 0.1, len + ext), cf * CFrame.new(0, 0.55, 0), COLORS.line, Mat.SmoothPlastic, "CenterLine")
		end
		if opts.rails then
			for _, side in ipairs({ -1, 1 }) do
				P(fRoads, Vector3.new(1, 3, len + 0.5), cf * CFrame.new(side * (width / 2 + 0.5), 2, 0), COLORS.rail, Mat.Metal, "Guardrail")
			end
		end
	end

	local function flatRoad(pts)
		for i = 2, #pts do
			local a = W(pts[i - 1][1], pts[i - 1][2], LAND + 0.5)
			local b = W(pts[i][1], pts[i][2], LAND + 0.5)
			roadSeg(a, b, ROAD_W, { extend = ROAD_W, line = true })
		end
	end

	local MAIN_ROAD = { { 150, 300 }, { 150, 360 }, { 428, 360 } }
	local AIRPORT_ROAD = { { 330, 360 }, { 330, 76 } }
	local TOWN_STREET = { { 165, 422 }, { 360, 422 } }
	local ISLAND_ROAD_1 = { { 512, 360 }, { 530, 346 }, { 545, 330 } }
	local ISLAND_ROAD_2 = { { 512, 360 }, { 536, 386 } }
	for _, r in ipairs({ MAIN_ROAD, AIRPORT_ROAD, TOWN_STREET, ISLAND_ROAD_1, ISLAND_ROAD_2 }) do
		flatRoad(r)
	end

	-- серпантин: высота растёт плавно от подножия до вершины
	local SERP = buildSerpentine()
	local cum = { 0 }
	for i = 2, #SERP do
		local dx, dy = SERP[i][1] - SERP[i - 1][1], SERP[i][2] - SERP[i - 1][2]
		cum[i] = cum[i - 1] + math.sqrt(dx * dx + dy * dy)
	end
	local total = cum[#SERP]
	local last = SERP[#SERP]
	local topH = LAND + mountainH(last[1], last[2])
	local serpW = {}
	for i, p in ipairs(SERP) do
		local t = cum[i] / total
		serpW[i] = W(p[1], p[2], LAND + 0.5 + (topH - LAND) * t ^ 1.3)
	end

	-- насыпь под дорогой и выемка над ней, чтобы склон не торчал сквозь асфальт
	local bottomY = O.Y + BOTTOM
	for i = 2, #serpW do
		local a, b = serpW[i - 1], serpW[i]
		local mid = (a + b) / 2
		local len = (b - a).Magnitude
		if len > 0.05 then
			local yaw = CFrame.lookAt(Vector3.new(mid.X, 0, mid.Z), Vector3.new(b.X, 0, b.Z)).Rotation
			local topY = mid.Y - 0.5
			terrain:FillBlock(CFrame.new(mid.X, (topY + bottomY) / 2, mid.Z) * yaw, Vector3.new(SERP_W + 8, topY - bottomY, len + 2), Mat.Rock)
			terrain:FillBlock(CFrame.lookAt(mid, b) * CFrame.new(0, 60.5, 0), Vector3.new(SERP_W + 8, 120, len + 2), Mat.Air)
		end
	end
	local peak = serpW[#serpW]
	terrain:FillCylinder(CFrame.new(peak + Vector3.new(0, -40.5, 0)), 80, 46, Mat.Rock)
	terrain:FillCylinder(CFrame.new(peak + Vector3.new(0, 100.5, 0)), 200, 46, Mat.Air)

	for i = 2, #serpW do
		roadSeg(serpW[i - 1], serpW[i], SERP_W, { extend = 1.5, line = true, rails = true })
	end

	-- ── вертолётная площадка (используется на вершине и на острове) ──
	local function helipad(parent, pos, r)
		P(parent, Vector3.new(0.4, r * 2, r * 2), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), COLORS.yellow, Mat.SmoothPlastic, "Helipad", Enum.PartType.Cylinder)
		local s = r / 26
		local yy = pos.Y + 0.25
		P(parent, Vector3.new(4 * s, 0.2, 26 * s), CFrame.new(pos.X - 8 * s, yy, pos.Z), COLORS.white, Mat.SmoothPlastic, "H")
		P(parent, Vector3.new(4 * s, 0.2, 26 * s), CFrame.new(pos.X + 8 * s, yy, pos.Z), COLORS.white, Mat.SmoothPlastic, "H")
		P(parent, Vector3.new(12 * s, 0.2, 4 * s), CFrame.new(pos.X, yy, pos.Z), COLORS.white, Mat.SmoothPlastic, "H")
	end

	-- ── смотровая на вершине ─────────────────────────────
	P(fMountain, Vector3.new(1, 84, 84), CFrame.new(peak) * CFrame.Angles(0, 0, math.rad(90)), COLORS.concrete, Mat.Concrete, "LookoutPlatform", Enum.PartType.Cylinder)
	helipad(fMountain, peak + Vector3.new(0, 0.7, 0), 22)
	for k = 1, 15 do -- ограждение по кругу, разрыв с востока — въезд с дороги
		local a = k / 16 * math.pi * 2
		local cf = CFrame.new(peak) * CFrame.Angles(0, a, 0) * CFrame.new(41, 2, 0)
		P(fMountain, Vector3.new(1, 3, 16.5), cf, COLORS.rail, Mat.Metal, "Fence")
	end

	-- ── фонари ────────────────────────────────────────────
	local function lamp(x, yy)
		local base = W(x, yy, LAND)
		P(fLights, Vector3.new(1, 16, 1), CFrame.new(base + Vector3.new(0, 8, 0)), COLORS.rail, Mat.Metal, "LampPole")
		local bulb = P(fLights, Vector3.new(2, 1, 2), CFrame.new(base + Vector3.new(0, 16.5, 0)), Color3.fromRGB(255, 240, 200), Mat.Neon, "Lamp")
		local light = Instance.new("PointLight")
		light.Range = 40
		light.Brightness = 1.5
		light.Color = Color3.fromRGB(255, 225, 170)
		light.Parent = bulb
	end
	if C.STREET_LAMPS then
		for x = 170, 420, 20 do lamp(x, 367) end
		for yy = 100, 340, 30 do lamp(337, yy) end
	end

	-- ── город ─────────────────────────────────────────────
	local LOTS = {
		{ 175, 320, 40, 30 }, { 225, 320, 40, 30 }, { 275, 315, 40, 35 },
		{ 175, 380, 55, 35 }, { 312, 380, 40, 35 },
		{ 175, 430, 50, 35 }, { 240, 430, 50, 35 }, { 305, 430, 45, 35 },
	}
	for _, lot in ipairs(LOTS) do
		local lx, ly, lw, lh = lot[1], lot[2], lot[3], lot[4]
		local cx, cy = lx + lw / 2, ly + lh / 2
		local wS, hS = lw * S, lh * S
		P(fTown, Vector3.new(wS, 0.6, hS), CFrame.new(W(cx, cy, LAND + 0.3)), COLORS.sidewalk, Mat.Concrete, "Sidewalk")
		local bw, bd = (wS - 8 - 6) / 2, (hS - 8 - 6) / 2
		for ix = -1, 1, 2 do
			for iz = -1, 1, 2 do
				local h = rng:NextNumber(24, 90)
				local col = COLORS.buildings[rng:NextInteger(1, #COLORS.buildings)]
				local pos = W(cx, cy, LAND + 0.6 + h / 2) + Vector3.new(ix * (bw / 2 + 3), 0, iz * (bd / 2 + 3))
				P(fTown, Vector3.new(bw, h, bd), CFrame.new(pos), col, Mat.Concrete, "Building")
				P(fTown, Vector3.new(bw + 1, 1.5, bd + 1), CFrame.new(pos + Vector3.new(0, h / 2 + 0.75, 0)), col:Lerp(Color3.new(0, 0, 0), 0.25), Mat.Concrete, "Roof")
			end
		end
	end

	-- полое здание с дверью на север (к дороге)
	local function hollow(parent, floorPos, sx, sy, sz, wallCol, roofCol, name)
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = parent
		local t, door, dh = 1, 10, 10
		local side = (sx - door) / 2
		P(m, Vector3.new(sx, 0.4, sz), CFrame.new(floorPos + Vector3.new(0, 0.2, 0)), COLORS.concrete, Mat.Concrete, "Floor")
		P(m, Vector3.new(sx, sy, t), CFrame.new(floorPos + Vector3.new(0, sy / 2, sz / 2 - t / 2)), wallCol, Mat.SmoothPlastic, "WallBack")
		P(m, Vector3.new(t, sy, sz), CFrame.new(floorPos + Vector3.new(-(sx / 2 - t / 2), sy / 2, 0)), wallCol, Mat.SmoothPlastic, "WallLeft")
		P(m, Vector3.new(t, sy, sz), CFrame.new(floorPos + Vector3.new(sx / 2 - t / 2, sy / 2, 0)), wallCol, Mat.SmoothPlastic, "WallRight")
		P(m, Vector3.new(side, sy, t), CFrame.new(floorPos + Vector3.new(-(door / 2 + side / 2), sy / 2, -sz / 2 + t / 2)), wallCol, Mat.SmoothPlastic, "WallFront")
		P(m, Vector3.new(side, sy, t), CFrame.new(floorPos + Vector3.new(door / 2 + side / 2, sy / 2, -sz / 2 + t / 2)), wallCol, Mat.SmoothPlastic, "WallFront")
		P(m, Vector3.new(door, sy - dh, t), CFrame.new(floorPos + Vector3.new(0, dh + (sy - dh) / 2, -sz / 2 + t / 2)), wallCol, Mat.SmoothPlastic, "Lintel")
		P(m, Vector3.new(sx + 2, 1, sz + 2), CFrame.new(floorPos + Vector3.new(0, sy + 0.5, 0)), roofCol, Mat.SmoothPlastic, "Roof")
		return m
	end

	-- бургерная
	local burger = Instance.new("Model")
	burger.Name = "BurgerBoom"
	burger.Parent = fTown
	P(burger, Vector3.new(58 * S, 0.6, 35 * S), CFrame.new(W(274, 397.5, LAND + 0.3)), COLORS.road, Mat.Asphalt, "Parking")
	for i = 0, 5 do
		P(burger, Vector3.new(0.6, 0.1, 40), CFrame.new(W(272 + i * 5, 391, LAND + 0.65)), COLORS.white, Mat.SmoothPlastic, "ParkingLine")
	end
	local bFloor = W(257, 397, LAND + 0.6)
	local shop = hollow(burger, bFloor, 72, 18, 52, COLORS.red, COLORS.yellow, "Restaurant")
	P(shop, Vector3.new(40, 4, 4), CFrame.new(bFloor + Vector3.new(0, 2.4, 12)), COLORS.wood, Mat.Wood, "Counter")
	P(shop, Vector3.new(72.4, 3, 1.4), CFrame.new(bFloor + Vector3.new(0, 15, -26)), COLORS.yellow, Mat.SmoothPlastic, "Stripe")
	local signBase = W(298, 383, LAND + 0.6)
	P(burger, Vector3.new(1.5, 26, 1.5), CFrame.new(signBase + Vector3.new(0, 13, 0)), COLORS.rail, Mat.Metal, "SignPole")
	local board = P(burger, Vector3.new(30, 10, 1), CFrame.new(signBase + Vector3.new(0, 30, 0)), COLORS.red, Mat.SmoothPlastic, "Sign")
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local g = Instance.new("SurfaceGui")
		g.Face = face
		g.Parent = board
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.Text = "BURGER BOOM"
		l.TextScaled = true
		l.Font = Enum.Font.FredokaOne
		l.TextColor3 = COLORS.yellow
		l.Parent = g
	end

	if C.CREATE_SPAWN then
		local sp = Instance.new("SpawnLocation")
		sp.Anchored = true
		sp.Size = Vector3.new(12, 1, 12)
		sp.CFrame = CFrame.new(W(240, 371, LAND + 0.5))
		sp.Parent = fTown
	end

	-- ── аэропорт ──────────────────────────────────────────
	P(fAirport, Vector3.new(480, 1, 64), CFrame.new(W(340, 68, LAND + 0.5)), COLORS.road, Mat.Asphalt, "Runway")
	for i = -10, 10 do
		P(fAirport, Vector3.new(12, 0.1, 1.5), CFrame.new(W(340, 68, LAND + 1.05) + Vector3.new(i * 22, 0, 0)), COLORS.white, Mat.SmoothPlastic, "RunwayMark")
	end
	hollow(fAirport, W(362, 93, LAND), 136, 30, 72, COLORS.concrete, COLORS.rail, "Terminal")
	local towerBase = W(386, 92, LAND)
	P(fAirport, Vector3.new(14, 50, 14), CFrame.new(towerBase + Vector3.new(0, 25, 0)), COLORS.concrete, Mat.Concrete, "TowerShaft")
	local cab = P(fAirport, Vector3.new(22, 10, 22), CFrame.new(towerBase + Vector3.new(0, 55, 0)), COLORS.glass, Mat.Glass, "TowerCab")
	cab.Transparency = 0.4
	P(fAirport, Vector3.new(24, 1, 24), CFrame.new(towerBase + Vector3.new(0, 60.5, 0)), COLORS.rail, Mat.Metal, "TowerRoof")

	-- ── мост ──────────────────────────────────────────────
	local bridge = Instance.new("Model")
	bridge.Name = "Bridge"
	bridge.Parent = fRoads
	local bc = W(469, 360, 0)
	local blen = 90 * S
	P(bridge, Vector3.new(blen, 1, 44), CFrame.new(bc + Vector3.new(0, LAND - 0.1, 0)), COLORS.wood, Mat.WoodPlanks, "Deck")
	P(bridge, Vector3.new(blen, 1, ROAD_W), CFrame.new(bc + Vector3.new(0, LAND + 0.5, 0)), COLORS.road, Mat.Asphalt, "BridgeRoad")
	for _, side in ipairs({ -1, 1 }) do
		P(bridge, Vector3.new(blen, 3, 1), CFrame.new(bc + Vector3.new(0, LAND + 1.9, side * 21.5)), COLORS.rail, Mat.Metal, "BridgeRail")
		for px = -150, 150, 60 do
			P(bridge, Vector3.new(6, 50, 6), CFrame.new(bc + Vector3.new(px, LAND - 25.6, side * 18)), COLORS.concrete, Mat.Concrete, "Pillar")
		end
	end

	-- ── остров ────────────────────────────────────────────
	helipad(fIsland, W(545, 315, LAND + 0.2), 52)

	local strip = CFrame.new(W(575, 376, LAND + 0.5)) * CFrame.Angles(0, math.rad(15), 0)
	P(fIsland, Vector3.new(320, 1, 48), strip, COLORS.road, Mat.Asphalt, "IslandAirstrip")
	for i = -6, 6 do
		P(fIsland, Vector3.new(12, 0.1, 1.5), strip * CFrame.new(i * 22, 0.55, 0), COLORS.white, Mat.SmoothPlastic, "StripMark")
	end

	-- лава в кратере
	local lava = P(fIsland, Vector3.new(1, 56, 56), CFrame.new(W(610, 298, LAND + VRIM - 21)) * CFrame.Angles(0, 0, math.rad(90)), COLORS.lava, Mat.Neon, "Lava", Enum.PartType.Cylinder)
	local fire = Instance.new("Fire")
	fire.Size = 20
	fire.Heat = 15
	fire.Parent = lava
	local smoke = Instance.new("Smoke")
	smoke.Size = 20
	smoke.RiseVelocity = 10
	smoke.Opacity = 0.15
	smoke.Parent = lava
	local glow = Instance.new("PointLight")
	glow.Range = 60
	glow.Color = COLORS.lava
	glow.Brightness = 3
	glow.Parent = lava
	addScript(lava, "LavaDamage", [[
local lava = script.Parent
lava.Touched:Connect(function(hit)
	local hum = hit.Parent and hit.Parent:FindFirstChildOfClass("Humanoid")
	if hum then hum.Health = 0 end
end)
]])

	-- маяк
	local lhTop = cellInfo(650, 345) or LAND
	local lh = Instance.new("Model")
	lh.Name = "Lighthouse"
	lh.Parent = fIsland
	local lhBase = W(650, 345, lhTop)
	for i = 0, 3 do
		local col = (i % 2 == 0) and COLORS.white or COLORS.red
		P(lh, Vector3.new(18, 16, 16), CFrame.new(lhBase + Vector3.new(0, 9 + i * 18, 0)) * CFrame.Angles(0, 0, math.rad(90)), col, Mat.SmoothPlastic, "Tower", Enum.PartType.Cylinder)
	end
	P(lh, Vector3.new(1, 24, 24), CFrame.new(lhBase + Vector3.new(0, 72.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), COLORS.rail, Mat.Metal, "Gallery", Enum.PartType.Cylinder)
	local lantern = P(lh, Vector3.new(6, 6, 6), CFrame.new(lhBase + Vector3.new(0, 77, 0)), Color3.fromRGB(255, 245, 200), Mat.Neon, "Lamp")
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Range = 60
	spot.Angle = 40
	spot.Brightness = 10
	spot.Parent = lantern
	addScript(lantern, "Rotate", [[
local lamp = script.Parent
local base = lamp.CFrame
local a = 0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	a = a + dt * 1.2
	lamp.CFrame = base * CFrame.Angles(0, a, 0)
end)
]])
	P(lh, Vector3.new(1, 10, 10), CFrame.new(lhBase + Vector3.new(0, 80.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), COLORS.red, Mat.SmoothPlastic, "Cap", Enum.PartType.Cylinder)

	-- пирс
	local pierC = W(590, 452.5, 0)
	P(fIsland, Vector3.new(40, 1, 180), CFrame.new(pierC + Vector3.new(0, 3, 0)), COLORS.wood, Mat.WoodPlanks, "Pier")
	for pz = -80, 80, 40 do
		for _, px in ipairs({ -18, 18 }) do
			P(fIsland, Vector3.new(2, 44, 2), CFrame.new(pierC + Vector3.new(px, -19, pz)), COLORS.trunk, Mat.Wood, "PierPost")
		end
	end

	-- ── деревья ───────────────────────────────────────────
	local ROAD_LINES = { SERP, MAIN_ROAD, AIRPORT_ROAD, TOWN_STREET, ISLAND_ROAD_1, ISLAND_ROAD_2,
		{ { 424, 360 }, { 514, 360 } }, { { 536, 386 }, { 614, 366 } }, { { 590, 430 }, { 590, 476 } } }

	local function okSpot(x, yy)
		if x > 160 and x < 370 and yy > 300 and yy < 475 then return false end -- город
		if x > 265 and x < 415 and yy > 40 and yy < 112 then return false end  -- аэропорт
		if math.sqrt((x - 150) ^ 2 + (yy - 142) ^ 2) < 16 then return false end -- смотровая
		if math.sqrt((x - 545) ^ 2 + (yy - 315) ^ 2) < 22 then return false end -- зона эвакуации
		if math.sqrt((x - 650) ^ 2 + (yy - 345) ^ 2) < 12 then return false end -- маяк
		if math.sqrt(((x - 610) / 26) ^ 2 + ((yy - 300) / 22) ^ 2) < 1.15 then return false end
		for _, line in ipairs(ROAD_LINES) do
			for i = 2, #line do
				if distSeg(x, yy, line[i - 1][1], line[i - 1][2], line[i][1], line[i][2]) < 11 then return false end
			end
		end
		return true
	end

	local function tree(pos)
		local h = rng:NextNumber(14, 24)
		P(fNature, Vector3.new(2.5, h, 2.5), CFrame.new(pos + Vector3.new(0, h / 2 - 1, 0)), COLORS.trunk, Mat.Wood, "Trunk")
		local r = rng:NextNumber(10, 16)
		P(fNature, Vector3.new(r, r, r), CFrame.new(pos + Vector3.new(0, h + r * 0.25, 0)), COLORS.leaves[rng:NextInteger(1, #COLORS.leaves)], Mat.Grass, "Leaves", Enum.PartType.Ball)
	end

	local function palm(pos)
		local h = rng:NextNumber(16, 24)
		P(fNature, Vector3.new(2, h, 2), CFrame.new(pos + Vector3.new(0, h / 2 - 1, 0)), COLORS.trunk, Mat.Wood, "PalmTrunk")
		local top = pos + Vector3.new(0, h - 1, 0)
		local turn = rng:NextNumber(0, math.pi)
		for k = 1, 5 do
			local a = turn + k / 5 * math.pi * 2
			P(fNature, Vector3.new(2.5, 0.5, 12), CFrame.new(top) * CFrame.Angles(0, a, 0) * CFrame.Angles(math.rad(-20), 0, 0) * CFrame.new(0, 0, -6), COLORS.palm, Mat.Grass, "PalmLeaf")
		end
	end

	local placed, tries = 0, 0
	while placed < C.TREES_MAINLAND and tries < C.TREES_MAINLAND * 25 do
		tries = tries + 1
		local x, yy = rng:NextNumber(-60, 440), rng:NextNumber(-60, 560)
		local top, mat = cellInfo(x, yy)
		if mat == Mat.Grass and inPoly(MAINLAND, x, yy) and okSpot(x, yy) then
			tree(W(x, yy, top))
			placed = placed + 1
		end
	end
	placed, tries = 0, 0
	while placed < C.PALMS_ISLAND and tries < C.PALMS_ISLAND * 40 do
		tries = tries + 1
		local x, yy = rng:NextNumber(500, 665), rng:NextNumber(250, 435)
		local top, mat = cellInfo(x, yy)
		if (mat == Mat.Grass or mat == Mat.Sand) and inPoly(ISLAND, x, yy) and okSpot(x, yy) then
			palm(W(x, yy, top))
			placed = placed + 1
		end
	end

	pcall(function() CHS:SetWaypoint("Last Flight map generated") end)
	print(("[MapGen] Готово за %.1f c. Всё лежит в Workspace.LastFlightMap"):format(os.clock() - t0))
	return root
end

return build
