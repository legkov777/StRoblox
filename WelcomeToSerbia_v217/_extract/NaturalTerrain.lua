-- NaturalTerrain: природный рельеф вместо «шаров» и «конусов».
-- Высота считается шумом (как в настоящих генераторах): пологие холмы, долины,
-- озёра в низинах, рваный песчаный берег, хребты со скалами и снегом по краю карты.
-- Аэропорты, деревни, город и остров-убежище остаются ровными (y = 0 / y = 4),
-- под дорогами рельеф смягчается, деревья садятся на землю.
--
-- Запуск при старте сервера: WorldBuilder вызывает build().
-- Чтобы сервер не строил ландшафт каждый раз, его можно «запечь» в место:
--   в Studio, в Command Bar (режим редактирования):
--   require(game.ServerScriptService.NaturalTerrain).build({ bake = true })
--   дождаться в Output «NaturalTerrain: готово», сохранить место.

local M = {}
M.VERSION = 4

local Terrain = workspace.Terrain
local noise = math.noise
local abs, max, min, floor, ceil, sqrt = math.abs, math.max, math.min, math.floor, math.ceil, math.sqrt
local atan2 = math.atan2 or math.atan
local cos, sin = math.cos, math.sin
local tcreate = table.create or function() return {} end
local Mat = Enum.Material

---------------------------------------------------------------- НАСТРОЙКИ
local WL = 2                         -- уровень моря (верх воды)
local RES = 4                        -- размер вокселя
local CH = 16                        -- колонок в куске (16 × 4 = 64 studs)
local WX0, WX1, WZ0, WZ1 = -6144, 5632, -6144, 6144 -- рельеф вокселями
local SEA_X1 = 16000                 -- дальше острова — ровное море блоками
local CORE = { -3000, 2650, -3250, 3350 } -- поля, деревни, дороги
local PAD_R = 56                     -- плавный переход вокруг ровных площадок
local ROAD_R = 90                    -- зона смягчения вокруг дорог
local ISLAND = { x = 4900, z = 0, rx = 1100, rz = 420, top = 4 }

-- озёра: x, z, радиус (уровень воды считается сам, по окружающему рельефу)
local LAKES = {
	{ -3900, -300, 230 }, { -3700, -2500, 180 }, { -4300, 2300, 200 }, { -1300, -4300, 210 },
	{ 1300, 4400, 190 }, { 1900, -4300, 170 }, { -5000, 900, 150 }, { -200, 4000, 140 },
}

-- дороги (только прямые углы) — WorldBuilder строит их по этой же строке
M.ROADS = "420,-1900,420,2600;-700,-1900,-700,1900;-2600,1900,420,1900;-1900,-1200,420,-1200;420,2600,1900,2600;420,1700,1900,1700;1900,1700,1900,2600;420,450,2250,450;420,-1500,2250,-1500;2250,-1500,2250,450;-700,900,-1300,900;-1300,900,-1300,1900;-700,-600,-1900,-600;-1900,-1200,-1900,-600;-450,-1200,-450,-2700;-700,-1900,420,-1900"

-- всегда ровные зоны: x0, x1, z0, z1
local FLAT = {
	{ -650, 420, -1350, 1500 },      -- главный аэропорт, ангары, перроны
	{ -2000, -1560, 1840, 4260 },    -- городской аэропорт с огнями подхода
	{ -3380, -2120, 2110, 3590 },    -- город: кварталы, улицы, парки
	{ -3010, -1790, -3230, -1250 },  -- военная база с полосой вокруг забора
}

-- холм к западу от главного аэропорта: с него спускается въездная дорога
local FEATURES = {
	{ x = -1220, z = 180, rx = 520, rz = 520, h = 60 },
}

-- Коридоры: дороги по плавной кривой и река. Точки {x, z, y}; y = nil — высота земли.
-- Рельеф подстраивается под дорогу: выемки (с подпорными стенками), насыпи,
-- там, где гора намного выше дороги, — тоннель, где земля намного ниже — эстакада.
M.CORRIDORS = {
	-- исток восточнее базы: раньше русло шло прямо через её ворота, и площадка базы обрубала воду стеной
	{ name = "River", kind = "river", w = 56, depth = 9, pts = {
		{ -1330, -1960 }, { -1180, -2280 }, { -850, -2540 }, { -450, -2560 }, { -50, -2700 }, { 600, -2880 },
		{ 1250, -3120 }, { 1900, -3320 }, { 2500, -3420 }, { 3150, -3470 } } },
	-- высота дороги = рельеф, сглаженный до допустимого уклона grade; заданные y — опорные точки
	{ name = "AirportEntrance", kind = "road", w = 22, walls = true, rail = "steel", lamps = 56, gate = true, grade = 0.12, pts = {
		{ -1300, -600, 0 }, { -1272, -418 }, { -1530, -262 }, { -1655, -23 }, { -1638, 217 }, { -1515, 386 }, { -1347, 452 }, { -1198, 429 }, { -1040, 410 }, { -940, 380 }, { -840, 330 }, { -760, 300 }, { -700, 300, 4.4 }, { -610, 300, 4.0 } } },
	{ name = "MountainRoad", kind = "road", w = 20, walls = true, rail = "redwhite", lamps = 0, tunnel = true, grade = 0.05, pts = {
		{ -2600, 3560, 0.6 }, { -2600, 3680 }, { -2780, 3800 }, { -2560, 3880 }, { -2320, 3940 },
		{ -2520, 4030 }, { -2800, 4100 }, { -2700, 4230 }, { -2450, 4320 }, { -2150, 4420 },
		{ -1800, 4560 }, { -1450, 4700 }, { -1250, 4760 } } },
	{ name = "CityLink", kind = "road", w = 24, rail = "none", lamps = 60, grade = 0.06, pts = { { -2300, 1912, 1.2 }, { -2300, 2130, 0.6 } } },
	-- подъезд к терминалу городского аэропорта: с трассы на север по ровной площадке к стоянке такси у выхода в город
	{ name = "AirportLink", kind = "road", w = 24, rail = "none", lamps = 60, grade = 0.06, pts = { { -1645, 1912, 1.2 }, { -1645, 2700 }, { -1650, 2800 } } },
}

-- не считаем площадками: их двигают/строят отдельно
local SKIP = { Vegetation = true, Roads = true, WorldBounds = true, Zombies = true, Birds = true, Drones = true,
	Boats = true, Flights = true, FlyCrashDebris = true, LastFlightMap = true, LobbyHall = true }

---------------------------------------------------------------- МАТЕМАТИКА
local function clamp01(t) if t < 0 then return 0 elseif t > 1 then return 1 end return t end
local function ss(e0, e1, x)
	local t = clamp01((x - e0) / (e1 - e0))
	return t * t * (3 - 2 * t)
end
local function fbm(x, z, oct, s)
	local t, a, f, n = 0, 1, 1, 0
	for i = 0, oct - 1 do
		t = t + a * noise(x * f, z * f, s + i * 1.7)
		n = n + a
		a = a * 0.5
		f = f * 2.03
	end
	return t / n * 2.2
end
local function ridged(x, z, oct, s)
	local t, a, f, n, w = 0, 1, 1, 0, 1
	for i = 0, oct - 1 do
		local r = clamp01(1 - abs(noise(x * f, z * f, s + i * 2.3) * 2.2))
		r = r * r * w
		w = clamp01(r * 1.6)
		t = t + a * r
		n = n + a
		a = a * 0.5
		f = f * 2.1
	end
	return t / n
end
local function coastX(z)
	return 2990 + 190 * noise(z / 1300, 0.5, 31.1) + 80 * noise(z / 380, 0.5, 32.7) + 25 * noise(z / 90, 0.5, 33.9)
end

---------------------------------------------------------------- СЕТКИ ПЛОЩАДОК, ДОРОГ, ПОЛЕЙ (шаг 16)
local G = 16
local GX0, GZ0, GNX, GNZ = -3600, -3600, 576, 450 -- x -3600..5616, z -3600..3600
local padGrid, roadGrid, fieldGrid

local function newGrid(v)
	local g = tcreate(GNX * GNZ)
	for i = 1, GNX * GNZ do g[i] = v end
	return g
end

local function stampRect(grid, x0, x1, z0, z1, inner, R, floorV)
	local i0 = max(0, floor((x0 - R - GX0) / G))
	local i1 = min(GNX - 1, floor((x1 + R - GX0) / G))
	local j0 = max(0, floor((z0 - R - GZ0) / G))
	local j1 = min(GNZ - 1, floor((z1 + R - GZ0) / G))
	for i = i0, i1 do
		local cx = GX0 + (i + 0.5) * G
		local dx = max(x0 - cx, cx - x1, 0)
		local base = i * GNZ + 1
		for j = j0, j1 do
			local cz = GZ0 + (j + 0.5) * G
			local dz = max(z0 - cz, cz - z1, 0)
			local v = floorV + (1 - floorV) * ss(inner, R, sqrt(dx * dx + dz * dz))
			local k = base + j
			if v < grid[k] then grid[k] = v end
		end
	end
end

local function gridAt(grid, x, z)
	local fx = (x - GX0) / G - 0.5
	local fz = (z - GZ0) / G - 0.5
	if fx < 0 or fz < 0 or fx >= GNX - 1 or fz >= GNZ - 1 then return 1 end
	local i, j = floor(fx), floor(fz)
	local tx, tz = fx - i, fz - j
	local k = i * GNZ + j + 1
	local a, b, c, d = grid[k], grid[k + 1], grid[k + GNZ], grid[k + GNZ + 1]
	return (a * (1 - tz) + b * tz) * (1 - tx) + (c * (1 - tz) + d * tz) * tx
end

local villages = {}
local function collectPads(opts)
	villages = {}
	local vf = workspace:FindFirstChild("Villages")
	if vf then
		for _, p in ipairs(vf:GetDescendants()) do
			if p:IsA("BasePart") and (p.Name == "House" or p.Name == "Church") then
				local pos = p.Position
				local found = false
				for _, c in ipairs(villages) do
					if (c[1] / c[3] - pos.X) ^ 2 + (c[2] / c[3] - pos.Z) ^ 2 < 300 * 300 then
						c[1], c[2], c[3] = c[1] + pos.X, c[2] + pos.Z, c[3] + 1
						found = true
						break
					end
				end
				if not found then table.insert(villages, { pos.X, pos.Z, 1 }) end
			end
		end
		for _, c in ipairs(villages) do c[1], c[2] = c[1] / c[3], c[2] / c[3] end
	end
	M.villages = villages
	padGrid = newGrid(1)
	roadGrid = newGrid(1)
	for _, r in ipairs(FLAT) do stampRect(padGrid, r[1], r[2], r[3], r[4], 0, PAD_R, 0) end
	for _, r in ipairs(opts.extraPads or {}) do stampRect(padGrid, r[1], r[2], r[3], r[4], 0, PAD_R, 0) end
	local n = 0
	-- всё, что стоит на земле (дома, ангары, полосы, вышки, машины), получает ровную площадку
	for _, top in ipairs(workspace:GetChildren()) do
		if not SKIP[top.Name] and top ~= Terrain and not top:IsA("Camera") then
			local list = top:GetDescendants()
			table.insert(list, top)
			for _, p in ipairs(list) do
				if p:IsA("BasePart") then
					local s, cf = p.Size, p.CFrame
					local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
					local ex = (abs(r.X) * s.X + abs(u.X) * s.Y + abs(l.X) * s.Z) / 2
					local ey = (abs(r.Y) * s.X + abs(u.Y) * s.Y + abs(l.Y) * s.Z) / 2
					local ez = (abs(r.Z) * s.X + abs(u.Z) * s.Y + abs(l.Z) * s.Z) / 2
					local pos = cf.Position
					if pos.Y - ey < 14 and max(ex, ez) >= 1 and max(ex, ez) < 1500 then
						stampRect(padGrid, pos.X - ex, pos.X + ex, pos.Z - ez, pos.Z + ez, 6, PAD_R, 0)
						n = n + 1
					end
				end
			end
		end
	end
	for a, b, c, d in string.gmatch(opts.roads or M.ROADS, "(-?%d+),(-?%d+),(-?%d+),(-?%d+)") do
		local sx, sz, ex, ez = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
		stampRect(roadGrid, min(sx, ex) - 12, max(sx, ex) + 12, min(sz, ez) - 12, max(sz, ez) + 12, 4, ROAD_R, 0)
	end
	return n
end

local FIELD_MATS = { "LeafyGrass", "Limestone", "Sandstone", "Grass", "Mud", "Ground" }
-- поля: вокруг деревень — все (в радиусе FIELD_RADIUS), вдали — доля FIELD_SHARE
M.FIELD_SHARE = 0.06
M.FIELD_RADIUS = 480
local function buildFields(str)
	fieldGrid = newGrid(0)
	local idx = {}
	for i, nm in ipairs(FIELD_MATS) do idx[nm] = i end
	local n = 0
	for sx, sz, sw, sd, m in string.gmatch(str, "(-?%d+),(-?%d+),(%d+),(%d+),(%a+)") do
		local x, z, w, d = tonumber(sx), tonumber(sz), tonumber(sw), tonumber(sd)
		local id = idx[m]
		n = n + 1
		if id then
			for _, r in ipairs(FLAT) do
				if x + w / 2 > r[1] and x - w / 2 < r[2] and z + d / 2 > r[3] and z - d / 2 < r[4] then id = nil break end
			end
		end
		if id then
			local near = false
			for _, c in ipairs(villages) do
				if (c[1] - x) ^ 2 + (c[2] - z) ^ 2 < M.FIELD_RADIUS ^ 2 then near = true break end
			end
			if not near and ((n * 7919) % 1000) / 1000 >= M.FIELD_SHARE then id = nil end
		end
		if id then
			local i0 = max(0, floor((x - w / 2 - GX0) / G + 0.5))
			local i1 = min(GNX - 1, floor((x + w / 2 - GX0) / G - 0.5))
			local j0 = max(0, floor((z - d / 2 - GZ0) / G + 0.5))
			local j1 = min(GNZ - 1, floor((z + d / 2 - GZ0) / G - 0.5))
			for i = i0, i1 do
				for j = j0, j1 do fieldGrid[i * GNZ + j + 1] = id end
			end
		end
	end
end
local function fieldAt(x, z)
	local i, j = floor((x - GX0) / G), floor((z - GZ0) / G)
	if i < 0 or j < 0 or i >= GNX or j >= GNZ then return 0 end
	return fieldGrid[i * GNZ + j + 1]
end

---------------------------------------------------------------- ВЫСОТА
local lakeWL = {}

-- рельеф суши без озёр, берега и острова
local function landHeight(x, z, pad, road)
	-- к краю рельефа земля плавно сходит на ноль: дальше лежит ровная плита, а не обрыв
	if z < 3400 then pad = pad * ss(-2800, -2560, x) end -- южнее идёт горная дорога, её профиль не меняем
	if z < -2560 then pad = pad * (1 - ss(-1000, -1300, x) * (1 - ss(-2800, -2560, z))) end -- у реки не трогаем
	if z > 2560 and z < 3400 then pad = pad * (1 - ss(700, 300, x) * (1 - ss(2800, 2560, z))) end
	local wx = x + 280 * noise(x / 1700, z / 1700, 11.3)
	local wz = z + 280 * noise(x / 1700, z / 1700, 12.9)
	local low = fbm(wx / 1500, wz / 1500, 4, 1.1)
	local mid = fbm(wx / 420, wz / 420, 3, 5.3)
	local det = fbm(wx / 110, wz / 110, 2, 7.7)
	local core = 6 + 12 * low + 6 * mid * (0.4 + 0.6 * road) + 0.8 * det
	local dx = max(CORE[1] - x, x - CORE[2], 0)
	local dz = max(CORE[3] - z, z - CORE[4], 0)
	local dcore = sqrt(dx * dx + dz * dz) + 260 * noise(x / 900, z / 900, 21.5)
	local h = core
	local t1 = ss(-200, 800, dcore)
	if t1 > 0 then
		local hills = 150 * clamp01(low * 0.5 + 0.55) ^ 1.5 + 45 * mid * min(max(low + 0.8, 0.3), 1.2) + 4 * det
		h = h + t1 * hills
	end
	local dedge = min(x - WX0, WZ1 - abs(z))
	local t2 = max(ss(900, 2700, dcore) * ss(0.05, 0.45, noise(wx / 2600, wz / 2600, 41.0) + 0.15), ss(2100, 500, dedge))
	if t2 > 0 then
		local env = clamp01(fbm(wx / 2300, wz / 2300, 3, 51.7) * 0.6 + 0.62)
		local rid = ridged(wx / 1050, wz / 1050, 5, 3.3)
		h = h + t2 * 720 * env * env * (0.3 + 0.7 * rid ^ 1.3)
	end
	for fi = 1, #FEATURES do
		local F = FEATURES[fi]
		local qx, qz = (x - F.x) / F.rx, (z - F.z) / F.rz
		local q = sqrt(qx * qx + qz * qz) * (1 + 0.08 * noise(x / 300, z / 300, 91.7))
		if q < 1 then h = h + F.h * ss(1.0, 0.2, q) end
	end
	h = h * road + (1 - road) * (core * 0.35 + 1.5)
	return h * pad
end

-- итоговая высота; второе значение — уровень воды над этой точкой (или nil),
-- третье — признак зоны: 1 морской пляж, 2 берег озера, 3 остров
local function baseHeight0(x, z)
	local cd = x - coastX(z)
	if cd >= 0 then
		-- море и остров-убежище
		local h = WL - 1.2 - 22 * ss(0, 420, cd) - 10 * ss(400, 1400, cd) + 2 * 2.2 * noise(x / 110, z / 110, 7.7)
		local zone = 1
		local ix, iz = (x - ISLAND.x) / ISLAND.rx, (z - ISLAND.z) / ISLAND.rz
		local qi = (ix ^ 4 + iz ^ 4) ^ 0.25 * (1 + 0.1 * noise(x / 160, z / 160, 71.3))
		if qi < 1.25 then
			local isl
			if qi < 0.92 then isl = ISLAND.top
			elseif qi < 1 then isl = ISLAND.top - (qi - 0.92) / 0.08 * 1.5
			else isl = ISLAND.top - 1.5 - (qi - 1) / 0.18 * 16 end
			if isl > h then h = isl end
			if qi < 0.92 then zone = 3 end
		end
		return h, WL, zone, WL
	end
	local pad, road = gridAt(padGrid, x, z), gridAt(roadGrid, x, z)
	local h = landHeight(x, z, pad, road)
	local water, zone, shore
	for li = 1, #LAKES do
		local L = LAKES[li]
		local ddx, ddz = x - L[1], z - L[2]
		local d2 = ddx * ddx + ddz * ddz
		local rmax = L[3] * 1.3 * 4
		if d2 < rmax * rmax then
			local ang = atan2(ddz, ddx)
			local rr = L[3] * (1 + 0.28 * 2 * noise(cos(ang) * 1.3 + L[1] * 0.01, sin(ang) * 1.3, 61 + L[1] * 0.001))
			local q = sqrt(d2) / rr
			local wl = lakeWL[li]
			-- в широкой округе рельеф стекает к озеру, у воды — чаша с пологим берегом
			local k = 0.65 * ss(4.0, 1.4, q)
			h = h * (1 - k) + (wl + 6) * k
			local bottom
			if q < 1 then bottom = max(wl - 1.5 - 16 * (1 - q * q), -18) else bottom = wl - 1.5 + (q - 1) * 25 end
			local s = ss(2.8, 1.0, q)
			h = h * (1 - s) + bottom * s
			if q < 1.15 then water = wl end
			if q < 1.35 then zone, shore = 2, wl end
		end
	end
	if cd > -340 then
		-- пляж: суша плавно опускается к воде и не бывает ниже уровня моря у кромки
		local beach = WL + 0.7 + 9 * ss(0, -320, cd)
		local s = ss(-340, -30, cd)
		h = h * (1 - s) + min(h, beach) * s
		if cd > -60 then h = max(h, WL + 0.6 + (-cd) / 60 * 0.5) end
		if cd > -110 + 80 * noise(x / 120, z / 120, 86.6) and h < WL + 7 then zone, shore = 1, WL end
	end
	return h, water, zone, shore
end

local function computeLakeLevels()
	for li, L in ipairs(LAKES) do
		local hs = {}
		for a = 0, 47 do
			local ang = a / 48 * math.pi * 2
			local x, z = L[1] + cos(ang) * L[3] * 1.3, L[2] + sin(ang) * L[3] * 1.3
			hs[#hs + 1] = landHeight(x, z, gridAt(padGrid, x, z), gridAt(roadGrid, x, z))
		end
		table.sort(hs)
		lakeWL[li] = max(hs[10] - 3, -6)
	end
end


---------------------------------------------------------------- КОРИДОРЫ: ДОРОГИ ПО КРИВОЙ И РЕКА
local SAMPLE = 8                     -- шаг точек вдоль кривой
local HC = 64                        -- ячейка пространственного индекса
local hash = {}
local function hkey(cx, cz) return (cx + 400) * 2000 + (cz + 400) end

local function catmull(p0, p1, p2, p3, t)
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

-- рельеф с озёрами, берегом и реками (без дорог) — для уровня дорог, стен и опор
local rivers = {}
local function applyRivers(x, z, h, water, zone, shore)
	if #rivers == 0 or x - coastX(z) > -20 then return h, water, zone, shore end
	for ri = 1, #rivers do
		local C = rivers[ri]
		local S = C.samples
		local bd, bk, bu = math.huge, nil, 0
		local list = hash[hkey(floor(x / HC), floor(z / HC))]
		if list then
			for e = 1, #list do
				local it = list[e]
				if it[1] == C then
					local k = it[2]
					local a, b = S[k], S[k + 1]
					local vx, vz = b.x - a.x, b.z - a.z
					local L2 = vx * vx + vz * vz
					local u = L2 > 0 and clamp01(((x - a.x) * vx + (z - a.z) * vz) / L2) or 0
					local px, pz = a.x + vx * u - x, a.z + vz * u - z
					local d = px * px + pz * pz
					if d < bd then bd, bk, bu = d, k, u end
				end
			end
		end
		if bk then
			local d = sqrt(bd)
			local half = C.w / 2
			local a, b = S[bk], S[bk + 1]
			local level = a.level + (b.level - a.level) * bu
			if d < half then
				local t = d / half
				h = level - 0.6 - C.depth * (1 - t * t)
				water, zone, shore = level, 2, level
			elseif d < half + 70 then
				-- берег: невысокая бровка над водой, дальше плавно к естественной земле
				local bank = level + 1.2 + (d - half) * 0.25
				local s = ss(half, half + 70, d)
				h = bank * (1 - s) + max(h, bank) * s
				if d < half + 14 then zone, shore = 2, level end
				if d < half + 3 then water = level end
			end
		end
	end
	return h, water, zone, shore
end

local function baseHeight(x, z)
	local h, w, zn, sh = baseHeight0(x, z)
	return applyRivers(x, z, h, w, zn, sh)
end
M.baseHeight = baseHeight

local roads = {}
local function height(x, z)
	local h, water, zone, shore = baseHeight(x, z)
	local fl
	if #roads == 0 then return h, water, zone, shore end
	local list = hash[hkey(floor(x / HC), floor(z / HC))]
	if not list then return h, water, zone, shore end
	for ri = 1, #roads do
		local C = roads[ri]
		local S = C.samples
		local bd, bk, bu = math.huge, nil, 0
		for e = 1, #list do
			local it = list[e]
			if it[1] == C then
				local k = it[2]
				local a, b = S[k], S[k + 1]
				local vx, vz = b.x - a.x, b.z - a.z
				local L2 = vx * vx + vz * vz
				local u = L2 > 0 and clamp01(((x - a.x) * vx + (z - a.z) * vz) / L2) or 0
				local px, pz = a.x + vx * u - x, a.z + vz * u - z
				local d = px * px + pz * pz
				if d < bd then bd, bk, bu = d, k, u end
			end
		end
		if bk then
			local d = sqrt(bd)
			local a, b = S[bk], S[bk + 1]
			local sp = (bu < 0.5) and a or b
			local y = a.y + (b.y - a.y) * bu - 0.3
			local half = C.w / 2
			local inner = half + 4
			if sp.tunnel then
				if d < inner + 16 then fl = y - 6 end
			elseif sp.viaduct then
				if d < inner then h = min(h, y - 8) end
			else
				-- под плитой земля ниже асфальта, сразу за кромкой — ровная обочина,
				-- дальше пологий съезд (примерно 1:6), чтобы машина могла сойти с дороги
				local gh = h
				if d < half - 1 then
					h = y - 1.6
				else
					local edge = half - 1
					local deck = y + 0.15
					local dh = gh - deck
					local R = min(170, 56 + abs(dh) * 6)
					h = deck + dh * ss(edge, edge + R, d)
				end
				if d < inner + 8 and water and water > h then water = nil end
			end
		end
	end
	return h, water, zone, shore, fl
end
M.height = height

-- внутри тоннеля: высота дороги (иначе nil). Дыру закладываем прямо в рельеф.
local function tunnelAt(x, z)
	local list = hash[hkey(floor(x / HC), floor(z / HC))]
	if not list then return nil end
	for ri = 1, #roads do
		local C = roads[ri]
		if C.tunnel then
			local S = C.samples
			local bd, bk, bu = math.huge, nil, 0
			for e = 1, #list do
				local it = list[e]
				if it[1] == C then
					local k = it[2]
					local a, b = S[k], S[k + 1]
					local vx, vz = b.x - a.x, b.z - a.z
					local L2 = vx * vx + vz * vz
					local u = L2 > 0 and clamp01(((x - a.x) * vx + (z - a.z) * vz) / L2) or 0
					local px, pz = a.x + vx * u - x, a.z + vz * u - z
					local d = px * px + pz * pz
					if d < bd then bd, bk, bu = d, k, u end
				end
			end
			if bk then
				local a, b = S[bk], S[bk + 1]
				if a.tunnel and b.tunnel and bd < (C.w / 2 + 12) ^ 2 then
					return a.y + (b.y - a.y) * bu
				end
			end
		end
	end
	return nil
end
M.tunnelAt = tunnelAt

local function sampleCorridor(C)
	local P = C.pts
	local n = #P
	local cy = {}
	for i = 1, n do
		cy[i] = P[i][3] or (baseHeight(P[i][1], P[i][2]))
	end
	local S = {}
	local anchorAt = {}
	for i = 1, n - 1 do
		local i0, i3 = max(1, i - 1), min(n, i + 2)
		local p0, p1, p2, p3 = P[i0], P[i], P[i + 1], P[i3]
		local len = sqrt((p2[1] - p1[1]) ^ 2 + (p2[2] - p1[2]) ^ 2)
		local steps = max(1, ceil(len / SAMPLE))
		if P[i][3] then anchorAt[#S + 1] = P[i][3] end
		for st = 0, steps - 1 do
			local t = st / steps
			S[#S + 1] = {
				x = catmull(p0[1], p1[1], p2[1], p3[1], t),
				z = catmull(p0[2], p1[2], p2[2], p3[2], t),
				y = catmull(cy[i0], cy[i], cy[i + 1], cy[i3], t),
			}
		end
	end
	S[#S + 1] = { x = P[n][1], z = P[n][2], y = cy[n] }
	if P[n][3] then anchorAt[#S] = P[n][3] end
	if C.grade then
		-- профиль: рельеф вдоль дороги, сглаженный и ограниченный по уклону, через опорные точки
		local g = {}
		for k = 1, #S do g[k] = (baseHeight(S[k].x, S[k].z)) end
		local y = {}
		-- у тоннельной дороги профиль широкий: дорога режет хребет, а не переваливает через него
		local win = C.tunnel and 26 or 5
		for k = 1, #S do
			local s, c = 0, 0
			for j = max(1, k - win), min(#S, k + win) do s = s + g[j] c = c + 1 end
			y[k] = anchorAt[k] or (s / c)
		end
		local G = C.grade * SAMPLE
		for _ = 1, 3 do
			for k = 2, #S do
				if not anchorAt[k] then y[k] = min(max(y[k], y[k - 1] - G), y[k - 1] + G) end
			end
			for k = #S - 1, 1, -1 do
				if not anchorAt[k] then y[k] = min(max(y[k], y[k + 1] - G), y[k + 1] + G) end
			end
		end
		for k = 1, #S do S[k].y = y[k] end
	end
	for k = 1, #S do
		local a, b = S[max(1, k - 1)], S[min(#S, k + 1)]
		local dx, dz = b.x - a.x, b.z - a.z
		local L = sqrt(dx * dx + dz * dz)
		if L < 1e-6 then L = 1 end
		S[k].tx, S[k].tz = dx / L, dz / L
	end
	C.samples = S
	return S
end

local function markRuns(S, key, minLen, pad)
	local k = 1
	while k <= #S do
		if S[k]["_" .. key] then
			local e = k
			while e + 1 <= #S and S[e + 1]["_" .. key] do e = e + 1 end
			if e - k + 1 >= minLen then
				for j = max(1, k - pad), min(#S, e + pad) do S[j][key] = true end
			end
			k = e + 1
		else
			k = k + 1
		end
	end
end

local function indexCorridor(C, radius)
	local S = C.samples
	for k = 1, #S - 1 do
		local a, b = S[k], S[k + 1]
		local cx0 = floor((min(a.x, b.x) - radius) / HC)
		local cx1 = floor((max(a.x, b.x) + radius) / HC)
		local cz0 = floor((min(a.z, b.z) - radius) / HC)
		local cz1 = floor((max(a.z, b.z) + radius) / HC)
		for cx = cx0, cx1 do
			for cz = cz0, cz1 do
				local key = hkey(cx, cz)
				local l = hash[key]
				if not l then l = {} hash[key] = l end
				l[#l + 1] = { C, k }
			end
		end
	end
end

local function prepareCorridors()
	hash, rivers, roads = {}, {}, {}
	for _, C in ipairs(M.CORRIDORS) do
		if C.kind == "river" then
			local S = sampleCorridor(C)
			local g = {}
			for k = 1, #S do
				local h, w = baseHeight0(S[k].x, S[k].z)
				g[k] = (w == WL and h < WL) and WL or h
			end
			local L = C.startLake and lakeWL[C.startLake] or (g[1] - 3)
			for k = 1, #S do
				local s, c = 0, 0
				for j = max(1, k - 6), min(#S, k + 6) do s = s + g[j] c = c + 1 end
				L = min(L, s / c - 3.5)
				S[k].level = max(L, WL)
			end
			indexCorridor(C, C.w / 2 + 72)
			table.insert(rivers, C)
		end
	end
	for _, C in ipairs(M.CORRIDORS) do
		if C.kind == "road" then
			local S = sampleCorridor(C)
			for k = 1, #S do
				local p = S[k]
				p.g = (baseHeight(p.x, p.z))
				local diff = p.g - p.y
				p._tunnel = C.tunnel and diff > 16
				p._viaduct = diff < -9
			end
			markRuns(S, "tunnel", 4, 2)
			markRuns(S, "viaduct", 2, 1)
			for k = 1, #S do if S[k].tunnel then S[k].viaduct = nil end end
			-- подпорная стенка только на косогоре: склон выше дороги с одной стороны, ниже — с другой.
			-- если дорога врезана в гребень с обеих сторон — пологая выемка без стен
			for k = 1, #S do
				local p = S[k]
				local nx, nz = p.tz, -p.tx
				local off = C.w / 2 + 10
				local cr = (baseHeight(p.x + nx * off, p.z + nz * off)) - p.y
				local cl = (baseHeight(p.x - nx * off, p.z - nz * off)) - p.y
				p.cutR, p.cutL = cr, cl
				p.wallR = C.walls and cr > 4.5 and cl < 3
				p.wallL = C.walls and cl > 4.5 and cr < 3
			end
			indexCorridor(C, C.w / 2 + 200)
			table.insert(roads, C)
		end
	end
end

-- ближайшая точка коридора C к (x, z): расстояние, номер отрезка, доля вдоль него
function M.nearest(C, x, z)
	local list = hash[hkey(floor(x / HC), floor(z / HC))]
	if not list then return math.huge end
	local S = C.samples
	local bd, bk, bu = math.huge, nil, 0
	for e = 1, #list do
		local it = list[e]
		if it[1] == C then
			local k = it[2]
			local a, b = S[k], S[k + 1]
			local vx, vz = b.x - a.x, b.z - a.z
			local L2 = vx * vx + vz * vz
			local u = L2 > 0 and clamp01(((x - a.x) * vx + (z - a.z) * vz) / L2) or 0
			local px, pz = a.x + vx * u - x, a.z + vz * u - z
			local d = px * px + pz * pz
			if d < bd then bd, bk, bu = d, k, u end
		end
	end
	return sqrt(bd), bk, bu
end

-- высота настила моста для обычной дороги над рекой (или nil)
function M.riverDeck(x, z)
	for _, C in ipairs(rivers) do
		local list = hash[hkey(floor(x / HC), floor(z / HC))]
		if list then
			for e = 1, #list do
				local it = list[e]
				if it[1] == C then
					local a, b = C.samples[it[2]], C.samples[it[2] + 1]
					local vx, vz = b.x - a.x, b.z - a.z
					local L2 = vx * vx + vz * vz
					local u = L2 > 0 and clamp01(((x - a.x) * vx + (z - a.z) * vz) / L2) or 0
					local px, pz = a.x + vx * u - x, a.z + vz * u - z
					if px * px + pz * pz < (C.w / 2 + 16) ^ 2 then
						return a.level + (b.level - a.level) * u + 6, C
					end
				end
			end
		end
	end
	return nil
end

---------------------------------------------------------------- МАТЕРИАЛЫ
local FM = { Mat.LeafyGrass, Mat.Limestone, Mat.Sandstone, Mat.Grass, Mat.Mud, Mat.Ground }
local function surfaceMat(x, z, h, slope, water, zone, shore)
	if water and h < water - 0.5 then
		if zone == 2 then return (h > water - 4) and Mat.Sand or Mat.Mud end
		return (h > water - 9) and Mat.Sand or Mat.Mud
	end
	if zone == 1 and h < WL + 7 then return Mat.Sand end
	if zone == 2 and h < shore + 2.2 then return (slope > 0.6) and Mat.Rock or Mat.Sand end
	if zone == 3 then return Mat.Grass end
	if h > 380 + 140 * noise(x / 300, z / 300, 85.5) and slope < 1.1 then return Mat.Snow end
	if slope > 0.8 then return (h > 260) and Mat.Slate or Mat.Rock end
	if h > 300 + 120 * noise(x / 300, z / 300, 85.5) and slope > 0.5 then return Mat.Slate end
	if slope > 0.55 then return Mat.Ground end
	local f = fieldAt(x, z)
	if f > 0 and slope < 0.35 then return FM[f] end
	if noise(x / 170, z / 170, 83.3) * 2.2 + 0.5 * noise(x / 45, z / 45, 84.4) > 0.95 then return Mat.Ground end
	if noise(x / 260, z / 260, 81.1) * 2.2 + 0.4 * noise(x / 60, z / 60, 82.2) > 0.35 then return Mat.LeafyGrass end
	return Mat.Grass
end

---------------------------------------------------------------- КУСОК 64 × 64
local AIR, WATER = Mat.Air, Mat.Water
-- высоту считаем через 8 studs и интерполируем на воксели 4 studs: в 4 раза меньше шума
local CS = 8
local CN = CH * RES / CS + 3            -- точки от x0-8 до x0+72
local N = CH + 2                         -- колонки 0..17 (с рамкой для уклона)
M.TUNNEL_CELLS = 0
local function buildChunk(x0, z0)
	local CHh, CW, CZn, CSh = tcreate(CN * CN), {}, {}, {}
	local fmin = math.huge
	for a = 0, CN - 1 do
		local x = x0 + (a - 1) * CS
		for b = 0, CN - 1 do
			local h, w, zn, sh, fl = height(x, z0 + (b - 1) * CS)
			if fl and fl < fmin then fmin = fl end
			local k = a * CN + b + 1
			CHh[k], CW[k], CZn[k], CSh[k] = h, w, zn, sh
		end
	end
	local H, Wt, Zn, Sh = tcreate(N * N), {}, {}, {}
	local hmin, hmax, wmax = math.huge, -math.huge, nil
	for i = 0, N - 1 do
		local fx = ((i - 0.5) * RES + CS) / CS
		local a = floor(fx)
		local tx = fx - a
		for j = 0, N - 1 do
			local fz = ((j - 0.5) * RES + CS) / CS
			local b = floor(fz)
			local tz = fz - b
			local k = a * CN + b + 1
			local h = (CHh[k] * (1 - tz) + CHh[k + 1] * tz) * (1 - tx) + (CHh[k + CN] * (1 - tz) + CHh[k + CN + 1] * tz) * tx
			local n = k
			if tx >= 0.5 then n = n + CN end
			if tz >= 0.5 then n = n + 1 end
			local kk = i * N + j + 1
			H[kk], Wt[kk], Zn[kk], Sh[kk] = h, CW[n], CZn[n], CSh[n]
			if i > 0 and i <= CH and j > 0 and j <= CH then
				if h < hmin then hmin = h end
				if h > hmax then hmax = h end
				local w = CW[n]
				if w and w > h and (not wmax or w > wmax) then wmax = w end
			end
		end
	end
	local y0 = floor((min(hmin, fmin) - 16) / RES) * RES
	local top = hmax
	if wmax and wmax > top then top = wmax end
	local y1 = ceil((top + 2) / RES) * RES
	local ny = (y1 - y0) / RES
	local mats, occs = tcreate(CH), tcreate(CH)
	for i = 1, CH do
		local mi, oi = tcreate(ny), tcreate(ny)
		for y = 1, ny do mi[y] = tcreate(CH) oi[y] = tcreate(CH) end
		mats[i], occs[i] = mi, oi
		local x = x0 + (i - 0.5) * RES
		for j = 1, CH do
			local z = z0 + (j - 0.5) * RES
			local k = i * N + j + 1
			local h, w = H[k], Wt[k]
			local gx = (H[k + N] - H[k - N]) / (2 * RES)
			local gz = (H[k + 1] - H[k - 1]) / (2 * RES)
			local slope = sqrt(gx * gx + gz * gz)
			local sm = surfaceMat(x, z, h, slope, w, Zn[k], Sh[k])
			local deep = (h > 60) and Mat.Rock or Mat.Ground
			local ty = (fmin < math.huge) and tunnelAt(x, z) or nil
			for y = 1, ny do
				local cb = y0 + (y - 1) * RES
				local s = clamp01((h - cb) / RES)
				local wf = w and clamp01((w - cb) / RES) or 0
				local m, o = AIR, 0
				if s > 0 and (s >= 0.5 or wf <= s) then
					m, o = (cb < h - 14) and deep or sm, s
				elseif wf > 0 then
					m, o = WATER, wf
				end
				-- полость тоннеля: от дороги до свода, гора над +15 остаётся крышей
				if ty and cb + RES > ty - 0.5 and cb < ty + 15 then
					local floorOcc = clamp01((ty - 0.3 - cb) / RES)
					if floorOcc > 0 and m ~= AIR then o = min(o, floorOcc) else m, o = AIR, 0 end
				end
				mi[y][j], oi[y][j] = m, o
			end
		end
	end
	local region = Region3.new(Vector3.new(x0, y0, z0), Vector3.new(x0 + CH * RES, y1, z0 + CH * RES))
	Terrain:WriteVoxels(region, RES, mats, occs)
	if fmin < math.huge then M.TUNNEL_CELLS = M.TUNNEL_CELLS + 1 end
	return CH * CH * ny
end

M._buildChunk = buildChunk

---------------------------------------------------------------- ДЕРЕВЬЯ НА ЗЕМЛЮ
function M.alignVegetation()
	local veg = workspace:FindFirstChild("Vegetation")
	if not veg then return 0 end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { Terrain }
	rp.IgnoreWater = true
	local function ground(x, z)
		local hit = workspace:Raycast(Vector3.new(x, 1200, z), Vector3.new(0, -1400, 0), rp)
		return hit and hit.Position.Y
	end
	local trunks, others, cell = {}, {}, {}
	for _, p in ipairs(veg:GetDescendants()) do
		if p:IsA("BasePart") then
			if p.Name == "Trunk" then table.insert(trunks, p) else table.insert(others, p) end
		end
	end
	local function key(x, z) return floor(x / 16) .. ":" .. floor(z / 16) end
	local delta = {}
	for _, t in ipairs(trunks) do
		local pos = t.Position
		local g = ground(pos.X, pos.Z)
		if g then
			local bottom = pos.Y - t.Size.Y / 2
			delta[t] = g - 0.4 - bottom
			local kk = key(pos.X, pos.Z)
			cell[kk] = cell[kk] or {}
			table.insert(cell[kk], t)
		end
	end
	local moved = 0
	for _, p in ipairs(others) do
		local pos = p.Position
		local best, bd = nil, 12 * 12
		local cx, cz = floor(pos.X / 16), floor(pos.Z / 16)
		for a = -1, 1 do
			for b = -1, 1 do
				local list = cell[(cx + a) .. ":" .. (cz + b)]
				if list then
					for _, t in ipairs(list) do
						local tp = t.Position
						local d = (tp.X - pos.X) ^ 2 + (tp.Z - pos.Z) ^ 2
						if d < bd then best, bd = t, d end
					end
				end
			end
		end
		local dy
		if best then dy = delta[best]
		else
			local g = ground(pos.X, pos.Z)
			if g then dy = g - 0.3 - (pos.Y - p.Size.Y / 2) end
		end
		if dy and abs(dy) > 0.05 then p.CFrame = p.CFrame + Vector3.new(0, dy, 0) moved = moved + 1 end
	end
	for t, dy in pairs(delta) do
		if abs(dy) > 0.05 then t.CFrame = t.CFrame + Vector3.new(0, dy, 0) moved = moved + 1 end
	end
	return moved
end

---------------------------------------------------------------- СБОРКА
local FIELDS -- задана внизу файла (длинная строка)

M.done = false
local prepared = false
function M.prepare(opts)
	if prepared then return end
	opts = opts or {}
	M.nPads = collectPads(opts)
	buildFields(FIELDS)
	computeLakeLevels()
	prepareCorridors()
	prepared = true
end

function M.waitDone()
	while not M.done do task.wait(0.5) end
end

function M.build(opts)
	opts = opts or {}
	local t0 = os.clock()
	M.prepare(opts)
	if not opts.force and Terrain:GetAttribute("NaturalTerrain") == M.VERSION then
		print("NaturalTerrain: ландшафт уже запечён в месте — не перестраиваю")
		local moved = M.alignVegetation()
		if moved > 0 then print(("NaturalTerrain: деревьев подвинуто: %d"):format(moved)) end
		M.done = true
		return
	end
	Terrain:Clear()

	-- всё, что дальше полосы воксельного рельефа: ровное море с песчаным дном
	for x = WX1, SEA_X1 - 1, 2048 do
		for z = WZ0, WZ1 - 1, 2048 do
			local w = min(2048 + 64, SEA_X1 + 64 - x)
			local d = 2048 + 64
			Terrain:FillBlock(CFrame.new(x + w / 2, -38, z + d / 2), Vector3.new(w, 12, d), Mat.Sand)
			Terrain:FillBlock(CFrame.new(x + w / 2, -14, z + d / 2), Vector3.new(w, 32, d), WATER)
		end
	end

	-- куски: сначала середина карты (аэропорт, поля, берег, остров), потом дикая окраина
	local first, later = {}, {}
	local step = CH * RES
	for x = WX0, WX1 - step, step do
		for z = WZ0, WZ1 - step, step do
			local cx, cz = x + step / 2, z + step / 2
			local item = { x, z, (cx + 200) ^ 2 + cz * cz }
			if cx > -2800 and abs(cz) < 2800 then table.insert(first, item) else table.insert(later, item) end
		end
	end
	table.sort(first, function(a, b) return a[3] < b[3] end)
	table.sort(later, function(a, b) return a[3] < b[3] end)

	local cells, budget = 0, os.clock()
	local function run(list)
		for _, c in ipairs(list) do
			cells = cells + buildChunk(c[1], c[2])
			if os.clock() - budget > 0.12 then
				task.wait()
				budget = os.clock()
			end
		end
	end
	run(first)
	-- за краем воксельного рельефа земли не было совсем: у военной базы зиял сухой ров в сотни метров
	for _, r in ipairs({ { -3680, -2800, -3760, 3760 }, { -2800, -1300, -3760, -2816 }, { -2800, 300, 2816, 3760 } }) do
		for x = r[1], r[2] - 1, 1000 do
			for z = r[3], r[4] - 1, 1000 do
				local x1, z1 = min(x + 1000, r[2]), min(z + 1000, r[4])
				Terrain:FillBlock(CFrame.new((x + x1) / 2, -8, (z + z1) / 2), Vector3.new(x1 - x, 16, z1 - z), Mat.Grass)
			end
		end
	end
	print(("NaturalTerrain: середина карты готова за %.1f с (площадок %d)"):format(os.clock() - t0, M.nPads))
	local function finish()
		-- M.done ставим в самом конце: тоннели и леса (MapFeatures) ждут, пока достроятся горы у серпантина
		if opts.full then
			run(later)
		else
			local TILE = 1920
			local function tile(x0, x1, z0, z1)
				local x = x0
				while x < x1 do
					local w = min(TILE, x1 - x)
					local z = z0
					while z < z1 do
						local d = min(TILE, z1 - z)
						if w > 32 and d > 32 then
							Terrain:FillBlock(CFrame.new(x + w / 2, -6, z + d / 2), Vector3.new(w + 32, 14, d + 32), Mat.Grass)
						end
						z += d
				end
					x += w
				end
			end
			tile(WX0, -3648, WZ0, WZ1)
			tile(-3648, WX1, WZ0, -3728)
			tile(-3648, WX1, 3728, WZ1)
			print("NaturalTerrain: окраина плитами, без полной заливки")
			-- горы, через которые идёт серпантин с тоннелем к северу от города: без них дорога висела в чистом поле
			local hills = {}
			for _, c in ipairs(later) do
				local cx, cz = c[1] + step / 2, c[2] + step / 2
				if cx > -3000 and cx < -1050 and cz > 3420 and cz < 4950 then table.insert(hills, c) end
			end
			run(hills)
			print(("NaturalTerrain: горы у серпантина достроены: кусков %d"):format(#hills))
		end
		if opts.bake then Terrain:SetAttribute("NaturalTerrain", M.VERSION) end
		M.done = true
		print(("NaturalTerrain: готово за %.1f с, вокселей %d, кусков с тоннелем %d"):format(os.clock() - t0, cells, M.TUNNEL_CELLS))
	end
	if opts.bake or opts.sync then finish() else task.spawn(finish) end
	local moved = M.alignVegetation()
	print(("NaturalTerrain: деревья посажены на рельеф: %d"):format(moved))
end

FIELDS = "-1718,-1119,171,143,LeafyGrass;-1323,-318,168,139,LeafyGrass;-2479,-2239,169,150,Limestone;-1327,-799,169,140,Sandstone;-197,-2230,171,141,LeafyGrass;755,154,168,142,Sandstone;-942,790,173,143,Grass;767,1443,174,147,LeafyGrass;-2477,153,175,152,Sandstone;766,964,169,148,Grass;-2664,319,174,138,Grass;-1707,962,174,141,Mud;564,2399,173,142,Limestone;-2286,-2245,176,140,Grass;2465,2393,180,139,Sandstone;-2660,-3040,174,139,Sandstone;957,1274,175,149,Sandstone;1140,-810,179,149,Limestone;194,-1752,180,152,Limestone;-1337,2406,175,146,LeafyGrass;752,-2890,182,148,Grass;2479,1432,181,137,Limestone;1325,-490,176,141,Limestone;1701,795,169,148,Sandstone;-2854,-1594,169,143,Ground;1894,2230,182,148,Grass;370,-1750,171,146,Ground;-2087,2408,172,138,LeafyGrass;-1521,-1110,169,146,Ground;768,473,170,152,Limestone;941,-472,179,143,Limestone;-2469,2874,172,151,Mud;1321,485,171,139,Mud;2467,2567,181,144,Limestone;-2480,1605,168,146,Mud;-1147,3041,180,145,Ground;-1143,-2395,179,142,Ground;-3,3035,170,141,LeafyGrass;2273,1283,178,136,Sandstone;-1339,3032,175,152,Sandstone;-1712,2076,172,146,Grass;-2271,330,166,137,Sandstone;-1326,-1437,176,139,Sandstone;1716,-2720,167,138,Mud;-1323,-3034,170,147,Mud;2286,2567,179,144,Limestone;-2461,-479,172,144,Limestone;568,-1441,166,146,Grass;954,-2713,180,138,Mud;573,803,182,136,Mud;1340,-1130,173,146,Mud;-1702,0,166,145,Ground;1522,-2724,173,137,LeafyGrass;-2670,-1601,177,146,Sandstone;-2271,-1919,175,145,Grass;1131,-1116,174,136,Ground;-2479,-1763,166,149,Mud;-1706,-2073,166,149,Ground;2288,-790,174,139,Limestone;-6,-1755,172,136,Limestone;-388,-956,179,149,Mud;-383,-10,175,150,Limestone;1323,-646,174,138,Sandstone;-1131,2714,179,142,Limestone;-1530,2724,179,137,Grass;1131,315,172,149,Ground;-2274,-1115,180,141,Sandstone;-2081,-155,180,140,Sandstone;2082,637,168,143,Limestone;-2275,1283,180,145,Limestone;-2095,-2720,177,152,Limestone;-1893,-2557,171,144,Limestone;1528,-2888,177,139,Limestone;-1719,-1926,174,148,Sandstone;-2470,-1437,168,147,Grass;752,-969,182,151,LeafyGrass;-2277,-2408,175,152,LeafyGrass;-1523,808,171,142,LeafyGrass;2083,-805,181,138,Limestone;-1516,-166,168,141,Sandstone;-1523,473,169,150,Mud;-1900,-968,174,141,Limestone;2100,1754,168,140,Mud;-1510,-2885,166,137,Limestone;-189,2074,168,148,Grass;941,-1277,174,147,Grass;2480,-1113,175,140,Mud;1515,-2400,171,142,Limestone;-2843,1115,180,141,Mud;-945,-1121,172,137,Mud;-2653,-1924,181,152,Ground;2463,-3039,175,136,Limestone;-2091,330,174,138,Limestone;-383,1277,167,148,Mud;565,-2390,169,143,LeafyGrass;2479,1926,181,150,Limestone;2272,1123,171,144,Ground;-2471,-639,169,149,Sandstone;-1524,-1604,168,152,Sandstone;1322,-2407,172,148,Mud;2083,962,171,136,Limestone;-561,2562,182,149,Sandstone;-1338,-1122,172,136,Limestone;-2461,-1127,168,136,Mud;1706,1751,172,140,Limestone;568,2885,170,143,Sandstone;569,-639,171,152,Limestone;-2849,1756,178,136,Mud;574,1599,169,152,Sandstone;577,-482,166,136,Sandstone;-1135,-1763,174,143,Ground;1910,-2880,173,144,Limestone;-1901,-2077,169,142,Mud;571,-150,177,142,Grass;-2472,-1926,174,142,Mud;-2082,-799,170,141,Limestone;1527,-312,179,137,Sandstone;-2847,2716,182,138,Ground;-2285,1450,172,151,Mud;181,1606,168,141,Ground;1141,-650,181,141,Sandstone;1330,1285,168,150,LeafyGrass;2282,963,176,140,Sandstone;941,-1441,176,152,LeafyGrass;1336,-964,167,147,Limestone;-2096,2724,177,152,LeafyGrass;-1717,793,174,138,LeafyGrass;-2848,-1448,168,140,Limestone;578,-1911,181,141,Sandstone;2276,-2727,177,150,LeafyGrass;-2275,-636,177,141,Limestone;-2659,2246,167,137,Mud;769,2,177,149,Limestone;2475,-2390,167,151,Limestone;-5,2556,182,145,Ground;-185,-1752,173,145,Limestone;-1132,1590,175,140,Grass;-1518,-1432,170,152,LeafyGrass;561,960,175,142,Sandstone;-577,-2390,173,141,Mud;1530,2557,178,145,Mud;1320,2726,176,151,Sandstone;-579,-1117,174,149,Limestone;-957,1123,178,149,Sandstone;940,-316,170,141,Limestone;-2660,1116,178,148,Limestone;-2860,-1286,167,145,Mud;1335,2396,181,149,Sandstone;940,963,172,137,Sandstone;2084,2721,181,143,Grass;-1529,2242,167,149,LeafyGrass;-1905,156,172,149,LeafyGrass;-2089,-2557,181,140,Sandstone;1909,-1119,167,138,Sandstone;-2841,2881,182,151,Sandstone;1904,2074,170,139,LeafyGrass;1144,2554,171,138,Sandstone;1320,1,182,144,LeafyGrass;940,1114,171,147,Sandstone;-2287,1914,182,151,Limestone;2460,2088,168,147,Limestone;1898,1441,175,142,Sandstone;-2090,-1435,178,137,LeafyGrass;-2476,2722,181,152,Ground;-381,-478,170,140,Mud;1138,2724,178,142,Limestone;-946,-2888,171,147,LeafyGrass;-2279,-793,178,141,Sandstone;2472,-1448,174,140,Grass;191,-1926,177,147,Limestone;1137,-1447,174,147,Grass;-1135,153,182,149,Mud;-2284,1604,172,136,Sandstone;1902,951,174,145,Sandstone;-2283,-159,174,139,Sandstone;-1340,1288,175,137,Grass;-767,3036,179,147,Sandstone;579,-3036,180,150,Mud;-756,1927,179,145,Limestone;-1147,-3033,179,141,Limestone;752,2070,166,149,Mud;-1900,650,176,142,Ground;-377,-1926,182,145,Mud;-2463,471,171,142,Limestone;-181,-1590,179,136,Mud;1134,1274,170,136,Sandstone;-2092,1274,178,143,Limestone;-187,1596,182,139,Sandstone;-1709,1445,166,138,Sandstone;-2100,968,170,140,Ground;1516,-160,166,137,Limestone;-565,969,179,149,Grass;-766,2397,168,148,Sandstone;-769,-330,171,152,Sandstone;-578,-1606,182,140,Sandstone;-957,-630,175,147,Limestone;-2650,-489,168,136,Limestone;-2663,3049,176,149,Mud;-561,640,175,149,Grass;2461,1758,175,143,Ground;-1893,1124,171,148,Limestone;383,-1610,170,150,Ground;-1703,-1610,170,151,Mud;-761,-2232,170,139,Grass;1146,154,175,140,Sandstone;-1719,-2566,166,137,Limestone;-1904,957,170,152,Limestone;380,2390,178,146,Grass;-1140,327,178,141,Limestone;955,-2077,167,146,Limestone;946,472,182,139,Sandstone;578,310,176,149,Sandstone;-1324,-1288,178,139,Sandstone;4,-1930,181,147,Grass;-1525,2885,180,137,LeafyGrass;-954,639,170,137,LeafyGrass;-2664,-1284,181,152,Limestone;2460,-1608,167,147,Grass;-1520,1929,173,136,LeafyGrass;1897,-2230,177,144,Limestone;-2284,2250,167,150,Limestone;-1336,-2725,172,141,Sandstone;-2849,649,179,138,Limestone;-2840,-2554,177,148,Mud;563,1285,168,145,Sandstone;564,646,178,147,Limestone;1900,-1765,176,140,Limestone;1700,474,170,148,LeafyGrass;-3,-2087,175,138,Grass;2088,-2885,178,141,LeafyGrass;1906,-1271,175,138,Grass;-1337,-2558,168,152,Mud;-754,-2870,181,138,LeafyGrass;-753,2,177,148,Mud;-2665,1430,175,149,Mud;1513,321,166,151,Sandstone;1719,2250,167,147,Limestone;2283,-956,167,145,Limestone;-1323,-2401,167,151,LeafyGrass;-2276,3050,166,141,Mud;1719,-2233,179,151,Grass;-8,2400,181,145,LeafyGrass;574,-2723,179,140,Limestone;-1908,-2717,169,151,Mud;-567,-2718,169,146,LeafyGrass;1903,-158,180,145,Grass;2288,7,168,150,Limestone;-2468,-1606,176,139,Grass;-953,2235,178,137,Grass;-2284,955,175,138,LeafyGrass;940,165,176,144,Limestone;-1325,487,182,151,Sandstone;-2477,633,176,144,Sandstone;-1324,-1752,181,151,Limestone;2477,2,173,148,Sandstone;-1895,1,166,145,Grass;-2273,-1604,171,144,Sandstone;2281,-2554,175,143,Sandstone;752,1930,171,139,Ground;1714,1432,172,149,Limestone;1140,-169,174,144,Grass;-2098,-2390,169,150,Sandstone;-1700,162,174,147,Ground;-762,-1283,166,139,Limestone;195,-2242,179,146,Ground;-6,2085,180,149,Limestone;-1899,-322,178,138,Sandstone;-1903,-2237,179,139,Limestone;1899,1930,172,139,LeafyGrass;-571,-809,168,140,LeafyGrass;-1708,-3045,167,144,Ground;-2468,-3040,171,147,Sandstone;200,1760,170,142,Sandstone;-957,1444,177,141,Sandstone;1892,163,167,142,Mud;-752,-2077,178,148,Limestone;-2859,1442,181,139,Ground;2477,962,168,150,Limestone;-2086,804,172,150,LeafyGrass;-2278,1762,180,144,LeafyGrass;767,2881,175,150,Limestone;-1514,1,176,150,LeafyGrass;1701,2721,182,137,Sandstone;-2278,2081,177,140,Grass;-564,1130,170,150,Limestone;1893,-630,175,143,Mud;-2657,650,178,139,Ground;565,-805,170,152,Limestone;-2656,-2080,166,143,LeafyGrass;1522,-2084,167,143,Sandstone;1323,316,182,145,Sandstone;-1518,-795,168,152,Limestone;1328,-1604,176,141,LeafyGrass;-1527,-3041,179,152,LeafyGrass;2465,1278,181,139,Mud;-1337,-471,181,141,Limestone;758,1599,171,146,Limestone;-955,1922,169,148,Mud;766,-647,173,138,Grass;1702,-1928,170,145,Sandstone;751,-1609,169,141,Limestone;1896,3035,172,152,Grass;-1326,-1923,169,142,Sandstone;762,-2719,181,151,Ground;-376,2232,181,143,LeafyGrass;-188,2875,174,137,LeafyGrass;-758,-1446,182,152,Sandstone;-765,1110,177,143,Sandstone;-1320,-159,170,138,Grass;2476,2718,176,142,Limestone;-1148,-323,172,140,Sandstone;1131,960,182,142,Limestone;2467,1602,167,143,Grass;1525,2404,172,142,LeafyGrass;193,-2396,167,149,Mud;578,166,171,152,Ground;764,-2409,178,146,Sandstone;763,-161,173,145,Sandstone;-2653,-2729,168,151,Mud;2471,-327,174,145,Sandstone;2080,2085,181,146,Sandstone;-577,2398,176,139,Mud;1329,1114,182,151,Sandstone;751,1129,169,144,Ground;1339,-2875,167,148,LeafyGrass;-1513,-2074,177,152,Limestone;-2084,2890,168,141,Limestone;-1337,-631,174,148,Limestone;2081,-2249,179,142,LeafyGrass;1335,-1446,167,137,Grass;750,-798,174,143,LeafyGrass;-1905,323,166,149,Sandstone;-2846,-311,174,136,Grass;1520,1437,168,139,Sandstone;2276,-1763,179,146,Limestone;-2650,969,176,140,LeafyGrass;-377,-1608,181,150,Ground;-1130,-2724,173,144,Sandstone;-7,1610,178,142,Limestone;-2096,471,181,138,Ground;-2844,1273,180,136,Limestone;-956,-328,169,152,Ground;-2088,1610,171,144,Limestone;-2860,955,172,152,Sandstone;1525,-1929,169,149,Ground;-386,-163,179,148,Mud;-2276,-484,168,146,Limestone;1907,-1921,173,138,LeafyGrass;-1902,-1282,181,148,Sandstone;-1717,2714,171,148,Sandstone;751,-2242,179,147,Mud;-953,-2729,177,142,Grass;-1892,-161,178,139,Limestone;382,-2080,177,146,Limestone;1134,1125,178,152,Limestone;1908,-2394,172,141,Sandstone;-2088,1126,178,142,Limestone;1511,801,166,137,Limestone;2462,799,175,143,Mud;-576,-314,170,145,Sandstone;-2467,1126,178,141,LeafyGrass;-194,2250,173,151,LeafyGrass;2089,323,178,147,Sandstone;1145,9,174,148,Mud;2468,2886,172,141,LeafyGrass;-568,-8,170,145,Grass;-377,1759,176,149,Sandstone;-756,-2552,180,152,Limestone;-2857,-1115,173,136,Sandstone;-960,1599,179,144,Mud;-1327,2569,166,145,Sandstone;940,1438,175,139,LeafyGrass;-1519,-2563,181,143,Sandstone;2087,-970,172,146,Sandstone;-1526,1448,169,146,Grass;-198,2554,176,142,Grass;1512,635,174,139,Limestone;-2083,-319,170,137,Sandstone;-1339,-2245,181,147,Limestone;-2085,-1920,171,146,Sandstone;1136,-2556,167,138,Ground;-200,2403,171,145,Sandstone;1901,2394,170,139,Sandstone;-1144,-1448,178,141,Ground;1134,-2720,179,145,Sandstone;947,323,174,148,Mud;-1511,1607,167,136,LeafyGrass;2476,-2073,173,151,Sandstone;-2460,8,170,137,Sandstone;-2090,3041,172,136,Mud;-1324,647,167,137,Sandstone;1339,-1758,178,152,Ground;-1150,-470,170,138,LeafyGrass;-2273,477,166,140,Mud;373,-1921,169,138,Grass;-2273,-1281,172,149,Sandstone;-2857,161,180,141,Sandstone;2274,-488,177,151,Limestone;-955,487,176,145,Ground;-2277,-2723,175,142,Mud;-953,1286,175,139,Grass;1529,1765,175,152,Limestone;-383,-2084,168,152,Sandstone;-1898,1769,179,141,LeafyGrass;1714,8,176,145,Mud;-2667,-810,179,149,Mud;-1339,1445,179,151,Sandstone;1324,-2238,174,150,Limestone;-1513,-314,180,142,Limestone;-1715,-2395,170,138,Limestone;-2846,1600,176,142,Mud;1510,-2558,181,148,Mud;1131,1439,177,145,Limestone;2276,2720,175,145,Grass;-2100,166,179,148,LeafyGrass;2272,-317,173,144,Sandstone;569,-1752,179,144,Mud;571,-2874,182,142,Limestone;-561,2726,173,151,Sandstone;-2093,1925,169,137,Sandstone;2091,-2391,169,140,Limestone;1704,3044,181,137,Grass;-764,956,166,147,Sandstone;-2849,329,176,149,Limestone;1524,1917,168,148,Grass;-570,-2243,174,138,Mud;-764,1598,173,138,Ground;-2479,1276,179,145,Limestone;-196,-1917,172,149,LeafyGrass;-1334,314,173,145,Ground;-2847,2235,178,136,Sandstone;4,-2710,179,144,Sandstone;377,-3046,178,147,LeafyGrass;-1700,-1767,174,144,Sandstone;1719,1598,170,140,Ground;-956,-1592,177,152,Grass;-370,967,177,141,Grass;2472,-2236,175,147,Ground;-2472,-800,181,152,Limestone;-2860,-1926,177,145,Limestone;-384,-1126,178,141,LeafyGrass;767,322,181,136,Mud;-1715,-2231,171,150,Ground;371,-2235,170,147,Sandstone;-2657,1602,175,143,Ground;1511,-2243,166,145,Limestone;2474,-960,176,151,Sandstone;-190,3039,176,147,Grass;751,-325,170,147,Ground;-1896,801,169,151,Mud;-2090,1443,179,150,Sandstone;-1,-2872,171,145,Limestone;-2845,473,181,137,Grass;-2844,-2410,168,145,Sandstone;948,2557,171,148,Limestone;-1712,-1274,178,151,Limestone;-945,969,177,150,Sandstone;-763,164,181,150,Mud;-1138,2,176,138,Sandstone;1136,-1919,176,139,Grass;580,2234,167,144,Sandstone;-2855,-2887,167,143,Limestone;-1338,-1598,180,150,Mud;2465,3038,181,145,Limestone;-6,2718,180,138,Limestone;-1716,1912,169,149,Ground;-2668,-2888,171,146,Ground;1708,963,182,142,Limestone;389,2234,180,148,Mud;-1511,-639,178,141,Sandstone;580,-310,168,138,LeafyGrass;-386,635,177,143,Grass;2471,-1764,176,147,Sandstone;5,-1603,180,144,Ground;1530,2729,168,139,Grass;184,-2088,180,149,Sandstone;-1897,1284,168,146,Mud;1146,-3031,179,137,Limestone;-1143,2876,171,150,Limestone;-2846,-10,166,141,LeafyGrass;-373,2876,180,141,Mud;-764,-161,181,149,Grass;-1321,1116,167,147,Grass;1331,-3030,168,138,Mud;1134,-2398,167,148,Sandstone;1149,3036,170,143,Grass;2277,-2233,168,142,Limestone;-2477,2084,168,142,Sandstone;2464,-164,170,146,Sandstone;1130,2390,180,138,LeafyGrass;-1146,1113,173,149,Limestone;2082,-153,176,152,Sandstone;-2858,-1758,174,137,LeafyGrass;-960,325,168,139,Grass;195,2083,174,139,Limestone;-2665,2402,167,145,Limestone;1331,957,169,143,Sandstone;2082,-1594,181,151,LeafyGrass;1910,-482,172,150,Sandstone;200,-2570,175,152,LeafyGrass;-1146,-152,170,144,Ground;374,3031,169,138,Sandstone;566,1755,171,146,Limestone;566,1445,180,136,Sandstone;-2659,793,170,145,Ground;1899,1766,173,146,Sandstone;2081,2405,168,147,Grass;-2281,1125,170,141,Ground;-1334,2725,168,141,Sandstone;-2661,1274,178,142,LeafyGrass;-2085,2087,168,138,Limestone;-2667,-1449,178,139,Sandstone;-1530,-2250,169,146,LeafyGrass;-959,160,179,136,Sandstone;2276,-1444,167,147,Limestone;1514,-1118,166,142,Grass;185,2723,169,136,Grass;946,-1764,181,141,Limestone;-752,2242,169,141,Grass;-2657,2872,175,136,Mud;762,642,171,145,Grass;1321,797,176,144,Ground;-372,796,167,140,Ground;-1134,1278,172,137,Mud;-560,-2553,176,136,LeafyGrass;-2471,-2562,172,143,Ground;1526,1115,177,151,Limestone;-1705,2562,177,139,LeafyGrass;-2841,-481,173,145,Sandstone;-2469,-2720,171,141,Sandstone;-750,480,167,137,Limestone;-1907,2243,168,147,Mud;-1897,-1915,179,145,Sandstone;2285,-631,172,147,Grass;-2465,961,169,150,Grass;-1716,-1441,175,144,LeafyGrass;-1705,-2884,178,136,Mud;-1905,-1446,176,142,Grass;2272,-1596,173,136,Limestone;-2476,-2087,171,137,Mud;757,-1444,166,145,Mud;942,-2881,170,136,Limestone;-1710,2394,169,143,Mud;-944,-485,168,145,Limestone;-1522,1110,168,142,Grass;-570,2074,179,144,LeafyGrass;-2664,-1128,173,152,Sandstone;-384,1110,181,140,Limestone;1321,2550,177,145,Mud;-381,-1761,166,150,Sandstone;1513,-483,173,151,Grass;953,2089,181,151,Sandstone;-1717,474,171,141,Ground;-2270,-1751,172,142,Limestone;-2095,630,172,148,Mud;1902,-2570,176,147,Limestone;-764,323,172,136,LeafyGrass;2090,-2561,170,139,Sandstone;1145,-330,180,138,Limestone;1705,-1280,170,139,Limestone;1896,-2714,169,143,LeafyGrass;2080,2246,180,142,Ground;1902,2884,180,148,LeafyGrass;952,3031,180,140,Mud;1144,2078,167,145,Limestone;769,-3038,173,145,LeafyGrass;945,-1929,169,149,Grass;-1908,-1128,179,144,Ground;1910,-1599,180,149,Ground;-1897,2729,172,141,Mud;2083,-2730,180,152,LeafyGrass;1134,-488,168,138,Limestone;-1513,159,173,149,LeafyGrass;-2842,1924,177,149,Mud;1327,1592,171,138,Ground;-949,-1281,166,147,Grass;-382,-327,172,140,Ground;-945,2887,166,138,Grass;-1139,2398,175,144,Sandstone;-769,1282,168,140,Limestone;-1337,-967,166,148,Grass;-1145,2248,169,140,Sandstone;1716,-2555,172,148,Ground;-1714,646,173,138,Mud;378,1919,181,138,Mud;-954,-2551,172,146,Limestone;958,800,181,143,Ground;-1717,1590,176,137,Sandstone;1512,3047,170,148,LeafyGrass;-573,-648,173,146,Grass;580,-2552,172,138,Mud;-567,1915,179,145,Ground;1132,-1605,179,148,Limestone;373,2076,174,136,Limestone;2091,2887,177,149,Grass;-1898,1590,166,148,Sandstone;-565,2890,178,150,LeafyGrass;-574,-968,173,141,LeafyGrass;-1910,2401,182,140,Limestone;-753,-1607,182,149,Limestone;1899,-7,182,140,LeafyGrass;762,3037,182,152,Sandstone;-960,-797,176,141,Sandstone;2283,1757,168,136,Sandstone;-568,1605,177,150,Limestone;-2288,2711,170,137,Limestone;-1146,-1599,176,149,Sandstone;1907,-3045,169,137,Limestone;-579,3048,182,137,Mud;562,1130,168,138,LeafyGrass;388,-2569,175,148,Sandstone;2280,-166,173,145,Grass;-2464,-969,166,150,Mud;-1511,1283,175,147,Grass;-2476,-1290,176,136,Mud;-2463,-323,171,136,Sandstone;-1334,-2073,167,138,Sandstone;2089,1448,179,152,Grass;1527,1591,182,145,Limestone;-1320,2888,173,137,LeafyGrass;1136,1600,167,143,Limestone;-1147,-954,170,152,Limestone;-751,1445,179,151,Grass;571,-954,170,142,Limestone;-575,2245,179,146,Limestone;-381,2566,178,151,Ground;-959,-2234,174,142,Ground;945,-803,182,150,Ground;-1525,-1751,179,143,Limestone;-2841,2071,177,145,Mud;-378,-1284,179,149,Sandstone;1898,-960,179,138,Ground;-2850,799,173,145,Sandstone;2092,1277,176,147,LeafyGrass;-560,-476,166,149,LeafyGrass;-2670,-648,178,144,Sandstone;1905,-1444,170,151,LeafyGrass;-1525,-2728,176,152,Limestone;2283,-1279,180,143,Sandstone;-2285,2550,172,148,Limestone;2278,162,178,140,Mud;1705,-322,167,148,Limestone;-942,2567,180,150,Sandstone;2469,2234,176,151,Sandstone;570,-1130,178,149,Sandstone;-1147,-1289,173,146,Ground;2288,3035,176,138,Sandstone;954,-3045,179,143,Limestone;-766,1759,171,151,Limestone;-1904,3045,178,149,Grass;-1338,1929,180,142,LeafyGrass;2465,169,177,137,Sandstone;-2852,2407,172,141,Grass;2278,-1117,174,141,LeafyGrass;-2657,487,181,150,Sandstone;2473,480,182,138,Limestone;957,-2396,174,144,Sandstone;4,1766,175,138,Limestone;1523,-791,173,147,Ground;-560,-1438,168,147,Ground;2087,-328,177,144,Grass;-2479,-2410,181,150,Limestone;948,-1130,168,148,Grass;-768,2554,180,152,Ground;2468,-797,181,152,Limestone;-2284,-2882,175,139,Ground;1131,645,176,147,LeafyGrass;-1713,-2710,177,141,LeafyGrass;-1904,2078,172,146,Sandstone;-768,2718,169,141,Sandstone;-1149,2566,173,140,Limestone;759,-1910,180,150,LeafyGrass;-1905,1449,176,145,Mud;1133,-2250,169,143,LeafyGrass;1892,794,170,137,Grass;941,2395,173,140,Ground;-1705,1271,182,152,Mud;2276,793,170,142,LeafyGrass;-1135,-798,166,141,Sandstone;1331,3039,168,136,Grass;-2271,-317,170,141,Limestone;-1512,2080,178,147,Mud;1719,2885,178,148,Limestone;-768,2885,172,141,Grass;-2283,2394,166,137,Ground;-1514,-1278,178,138,Mud;2273,1600,175,138,Ground;954,-634,181,145,Sandstone;-385,-2236,176,144,Mud;-1327,1,178,138,Grass;1147,-964,173,151,LeafyGrass;1719,-3039,181,141,LeafyGrass;1323,2870,169,149,Limestone;-1530,-489,167,136,Mud;1908,485,176,147,Limestone;2285,1922,167,141,Limestone;1706,643,175,137,LeafyGrass;-759,2089,173,144,Limestone;1522,-1281,177,145,Limestone;-1320,-2870,176,147,Sandstone;-371,-638,169,137,Grass;183,2403,168,146,Mud;-2272,-2569,173,138,Sandstone;-200,-2714,174,152,Mud;1894,-2086,166,150,Sandstone;-2084,-1609,174,141,Limestone;-2652,-3,177,144,Grass;570,-2087,182,139,Limestone;2085,-7,168,140,Ground;948,-968,181,149,Sandstone;945,1926,166,146,Limestone;2084,1610,180,149,Sandstone;2284,-1920,177,138,LeafyGrass;1909,1277,176,146,Sandstone;-561,1288,167,152,Mud;-2098,-965,181,146,LeafyGrass;-951,-2390,178,143,Sandstone;-387,-801,173,144,LeafyGrass;1711,-2885,173,149,Ground;-2088,-2886,176,141,Limestone;-1136,1443,168,148,Sandstone;1719,-483,173,138,Limestone;1333,-2563,178,140,Sandstone;2091,151,168,136,Sandstone;1702,2081,182,138,LeafyGrass;2092,-1126,176,145,Sandstone;569,2083,180,143,LeafyGrass;941,-158,176,137,Grass;-1139,-2072,180,146,Mud;-2856,2559,171,137,Sandstone;-196,-2090,177,150,Sandstone;1325,-317,167,147,Mud;-180,1916,176,145,Mud;1530,-637,173,138,Limestone;-1148,-650,182,148,Grass;2098,-648,178,143,Grass;-2090,1755,177,136,Limestone;1136,2870,166,147,Sandstone;-2095,-3042,166,148,Mud;370,-2888,182,138,Ground;-2100,2567,176,152,Limestone;1910,642,175,148,Sandstone;186,-1605,182,148,LeafyGrass;1526,161,168,149,Sandstone;-1716,-962,172,150,Sandstone;2100,-1276,166,143,Limestone;-2843,-2090,168,141,Limestone;2270,-2391,178,143,Grass;1711,2407,167,152,Limestone;953,-1594,175,137,LeafyGrass;1712,1123,182,147,Limestone;-2098,-2242,169,145,Mud;1702,-1124,166,139,Limestone;-2280,2886,166,149,Limestone;2288,2876,174,149,Sandstone;-1150,-2555,172,138,Grass;-953,-167,168,141,LeafyGrass;-199,-2404,178,151,Sandstone;185,3042,173,145,Mud;1512,1287,171,143,Sandstone;1719,-1768,171,152,Sandstone;-380,-1440,168,152,Limestone;-1142,1925,166,136,Sandstone;562,-2249,175,144,Sandstone;-1891,1926,177,147,Grass;2480,-648,177,139,Grass;579,-1289,178,137,Ground;-2662,-2248,173,138,Ground;-2843,3042,170,144,Mud;1327,1430,172,136,Sandstone;-569,-1921,170,150,Grass;-769,-3033,181,145,Limestone;2278,2250,167,152,LeafyGrass;1701,-953,176,138,Limestone;1328,1910,175,142,Limestone;-953,1770,173,142,LeafyGrass;-1328,1606,178,150,Limestone;570,1916,174,136,Limestone;378,1755,174,152,Grass;2469,315,175,149,Sandstone;382,-2730,176,136,Grass;-1333,2243,173,146,Limestone;-2460,2245,167,148,Sandstone;-943,-3045,169,146,Grass;377,-2403,177,140,Mud;946,2877,167,152,Mud;-766,-802,177,150,Sandstone;-2479,-164,178,142,Limestone;-768,-490,177,149,Sandstone;-944,2071,171,145,Sandstone;1130,-1273,169,136,Ground;-1530,964,173,147,Limestone;768,2556,181,139,LeafyGrass;-1907,2877,177,144,Sandstone;-953,-1444,176,145,Grass;9,2883,173,148,Sandstone;-768,805,171,137,Ground;-2281,-1442,174,142,Ground;-183,-3049,177,148,Ground;-374,1595,177,144,LeafyGrass;1713,167,172,149,Grass;-2654,-2401,182,136,Grass;1709,-2077,180,152,Grass;-1144,1760,180,146,Limestone;194,-2728,175,151,Grass;-564,-1770,179,144,Ground;-1897,-804,173,142,Mud;2474,645,172,142,Sandstone;-1899,-2400,172,140,Limestone;-576,-2079,176,145,Sandstone;-8,-3039,172,137,Sandstone;1513,486,168,149,Ground;2,-2240,181,140,Ground;1706,1276,175,139,Grass;1516,-964,174,145,Limestone;-1704,-151,176,144,Grass;1704,-641,181,150,Sandstone;-1703,1762,166,136,Ground;758,2719,176,142,Limestone;-2668,2570,177,143,Grass"

return M
