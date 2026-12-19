-- FlyCrash: сервер — ангар, магазин, свои самолёты у каждого игрока, хаос, крушения
--
-- Самолёты: папка Workspace > Hangar. Любая модель из Toolbox подойдёт.
-- Паспорт самолёта можно задать атрибутами модели (Properties > Add Attribute):
--   Category (string), Description (string), TopSpeed (number, км/ч),
--   Engines (string), FirstFlight (number), Price (number, 0 = бесплатно),
--   NoseYaw (number: 180 / 90 / -90, если самолёт летит хвостом вперёд)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local IS_STUDIO = RunService:IsStudio()
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local pendingBlasts = {}
local DataStoreService = game:GetService("DataStoreService")

local Net = ReplicatedStorage:WaitForChild("FlyCrash")
local ChaosEvent = Net:WaitForChild("Chaos")
local InputEvent = Net:WaitForChild("PilotInput")
local HangarEvent = Net:WaitForChild("Hangar")
local PoseEvent = Net:FindFirstChild("Pose")
if not (PoseEvent and PoseEvent:IsA("UnreliableRemoteEvent")) then
	if PoseEvent then PoseEvent:Destroy() end
	PoseEvent = Instance.new("UnreliableRemoteEvent")
	PoseEvent.Name = "Pose"
	PoseEvent.Parent = Net
end
local DentEvent = Net:FindFirstChild("Dent") or Instance.new("RemoteEvent")
DentEvent.Name = "Dent"
DentEvent.Parent = Net
local Shared = require(ReplicatedStorage:WaitForChild("FlyCrashShared"))
-- сумка игрока и покупки (каталог — ReplicatedStorage/ShopCatalog)
local Shop = require(game:GetService("ServerScriptService"):WaitForChild("ShopService"))

local CFG = {
	FIRE_TIME = 30,         -- секунд горит до взрыва
	CHAOS_COOLDOWN = 1.2,
	LANDING_REWARD = 20,    -- посадка без пассажиров / не в убежище
	FARE = 40,              -- платит каждый спасённый пассажир
	SAFE_RADIUS = 900,      -- радиус убежища вокруг детали SafeZone
	HORDE_FIRST = 40,       -- через сколько секунд стоянки приходит первая орда
	HORDE_EVERY = 30,       -- потом — каждые N секунд, пока стоишь
	HORDE_SIZE = 12,        -- зомби в орде
	ZOMBIE_DPS = 6,         -- % корпуса в секунду от каждого зомби (быстрее к взрыву)
	HULL_EXPLODE_MIN = 15,  -- взрыв рядом с самолётом: минимум % корпуса
	HULL_REPAIR_AIR = 3,    -- % в секунду: в воздухе корпус латают
	HULL_REPAIR_GROUND = 1, -- % в секунду: на земле без зомби рядом
	CHAOS_BONUS = 50,
	PASSENGER_REWARD = 25,
	ZOMBIE_REWARD = 10,
	ZOMBIE_HIT_REWARD = 4,  -- за удар, который ещё не убил
	START_MONEY = 300,
	HARD_LANDING_VY = -50,  -- studs/с; на приборе это -25 м/с (быстрее — крушение)
	CLIMB_DRAG = 20 * 3.75 / Shared.KMH,
	RESPAWN_AFTER_CRASH = 6,
	AUTO_CHAOS_FIRST = 18,   -- через сколько сек в воздухе первое случайное ЧП
	AUTO_CHAOS_MIN = 35,     -- пауза между ЧП
	AUTO_CHAOS_MAX = 75,
}

-- ПРОМОКОДЫ: код = сколько денег даёт. Каждый игрок может активировать код один раз.
-- Добавляй свои строки: ["МОЙКОД"] = 1000,
-- Код из одних цифр (например 1250) даёт ровно столько денег — но только владельцу игры
-- и в Studio, чтобы обычные игроки не накручивали.
local NUMERIC_CODES_FOR_OWNER = true
local CODES = {
	["666"] = 666,
	["FLYCRASH"] = 1000,
	["ZOMBIE"] = 500,
	["GLEBOVIC"] = 2026,
	["МАРК"] = 50000,
	["MAPK"] = 50000, -- латиница похожая на «МАРК»
	["MARK"] = 50000,
}

-- характеристики по классу: 1 лёгкий, 2 средний, 3 тяжёлый
local PERF = {
	{ accel = 0.20, turn = 0.9, pitch = 0.9 },
	{ accel = 0.14, turn = 0.65, pitch = 0.7 },
	{ accel = 0.10, turn = 0.45, pitch = 0.5 },
}

-- справочник известных моделей (ключ ищется в названии модели)
local META = {
	{ key = "cessna", cap = 4, cat = "ЛЁГКИЙ САМОЛЁТ", top = 302, eng = "1 × поршневой", year = 1955, price = 0,
		desc = "Самый массовый самолёт в истории. Медленный, прощает ошибки и складывается как фольга при крушении." },
	{ key = "free fly", cap = 4, cat = "ЛЁГКИЙ САМОЛЁТ", top = 302, eng = "1 × поршневой", year = 1955, price = 0,
		desc = "Подробная Cessna из ангара. Такая же учебная и бесплатная, но уже похожа на настоящую." },
	{ key = "737 max", cap = 70, cat = "УЗКОФЮЗЕЛЯЖНЫЙ ЛАЙНЕР", top = 839, eng = "2 × LEAP-1B", year = 2017, price = 5000,
		desc = "Подробный 737 MAX. Салон больше, разбег длиннее, чем у простой семёрки." },
	{ key = "atr", cap = 30, cat = "ТУРБОВИНТОВОЙ", top = 510, eng = "2 × PW127", year = 1988, price = 1500,
		desc = "Региональный лайнер на 48 мест. Неприхотлив, садится почти куда угодно." },
	{ key = "707", cap = 80, cat = "УЗКОФЮЗЕЛЯЖНЫЙ ЛАЙНЕР", top = 1000, eng = "4 × JT3D", year = 1957, price = 4500,
		desc = "Лайнер, открывший эпоху реактивных путешествий. Тяжёлый, быстрый и требует длинной полосы." },
	{ key = "flycrash", cap = 12, cat = "ЭКСПЕРИМЕНТАЛЬНЫЙ", top = 650, eng = "4 × турбовентиляторный", year = 2026, price = 0,
		desc = "Испытательный борт FlyCrash. Построен, чтобы падать красиво." },
	{ key = "challenger", cap = 10, cat = "БИЗНЕС-ДЖЕТ", top = 870, eng = "2 × CF34-3B", year = 2015, price = 2000,
		desc = "Просторный бизнес-джет с Т-образным хвостом. Быстрый и послушный." },
	{ key = "737", cap = 60, cat = "УЗКОФЮЗЕЛЯЖНЫЙ ЛАЙНЕР", top = 840, eng = "2 × CFM56", year = 1967, price = 4000,
		desc = "Самый продаваемый лайнер в истории. Рабочая лошадка коротких рейсов." },
	{ key = "747", cap = 120, cat = "ДЖАМБО-ДЖЕТ", top = 920, eng = "4 × PW4056", year = 1969, price = 6000,
		desc = "Королева неба с горбом второй палубы. Огромный, тяжёлый, величественный." },
	{ key = "embraer", cap = 6, cat = "БИЗНЕС-ДЖЕТ", top = 722, eng = "2 × PW617F", year = 2007, price = 1500,
		desc = "Лёгкий бизнес-джет: быстрый, послушный, но всего на шесть пассажиров." },
	{ key = "ac-130", cap = 40, cat = "ВОЕННЫЙ ТРАНСПОРТНИК", top = 480, eng = "4 × T56", year = 1990, price = 3000,
		desc = "Тяжёлый четырёхмоторный транспортник. Медленный, но берёт много людей и садится куда угодно." },
	{ key = "jh-7", cap = 2, cat = "ИСТРЕБИТЕЛЬ-БОМБАРДИРОВЩИК", top = 800, eng = "2 × WS-9", year = 1988, price = 0, -- было 1400: ребёнку не управиться
		desc = "Истребитель: пулемёт, бомбы и атомка. Почти без мест.", armed = true },
	{ key = "лайнер", cap = 18, cat = "ПАССАЖИРСКИЙ ЛАЙНЕР", top = 700, eng = "2 × реактивный", year = 1980, price = 900,
		desc = "Простой лайнер на 18 мест — хороший шаг после маленьких самолётов." },
	{ key = "тарый", cap = 1, cat = "КЛАССИКА ROBLOX", top = 260, eng = "1 × винт", year = 2009, price = 0,
		desc = "Самолётик из старого Roblox. Для ностальгии." },
	{ key = "225", cap = 200, cat = "ТЯЖЁЛЫЙ ГРУЗОВОЙ", top = 850, eng = "6 × Д-18Т", year = 1988, price = 9000,
		desc = "Самый большой самолёт из когда-либо построенных. Разгоняется долго, падает эпично." },
	{ key = "b738", cap = 160, cat = "ПАССАЖИРСКИЙ ЛАЙНЕР", top = 840, eng = "2 × CFM56", year = 1997, price = 4000,
		desc = "Boeing 737-800 в зелёной ливрее S7. Быстрый и вместительный." },
	{ key = "a380", cap = 500, cat = "ДВУХПАЛУБНЫЙ ГИГАНТ", top = 900, eng = "4 × Trent 900", year = 2005, price = 8000,
		desc = "Airbus A380 — самый большой пассажирский самолёт. Эвакуирует всех разом." },
	{ key = "jesko", cap = 1, cat = "АВТОМОБИЛЬ", top = 420, eng = "1 × V8 twin-turbo", year = 2021, price = 0,
		desc = "Koenigsegg Jesko. Давит зомби на полном ходу. Один водитель.", car = true },
	{ key = "koenigsegg", cap = 1, cat = "АВТОМОБИЛЬ", top = 420, eng = "1 × V8 twin-turbo", year = 2021, price = 0,
		desc = "Гиперкар. Давит зомби на полном ходу.", car = true },
	{ key = "cybertruck", cap = 2, cat = "АВТОМОБИЛЬ", top = 210, eng = "3 × электро", year = 2024, price = 0,
		desc = "Бронепикап. Давит зомби и лезет на серпантин.", car = true },
	{ key = "jeep", cap = 2, cat = "АВТОМОБИЛЬ", top = 180, eng = "1 × V6", year = 2018, price = 0,
		desc = "Внедорожник для горных дорог. Медленнее, но цепкий.", car = true },
	{ key = "mustang", cap = 1, cat = "АВТОМОБИЛЬ", top = 280, eng = "1 × V8", year = 2020, price = 200,
		desc = "Маслкар: дрифт, следы шин и таран зомби.", car = true },
	{ key = "suv", cap = 4, cat = "АВТОМОБИЛЬ", top = 200, eng = "1 × турбо", year = 2022, price = 150,
		desc = "Семейный SUV. Можно взять пару пассажиров и удрать.", car = true },
}

local runwayParts = {}
local rwObj = workspace:FindFirstChild("Runway")
if rwObj then
	if rwObj:IsA("BasePart") then table.insert(runwayParts, rwObj) end
	for _, d in ipairs(rwObj:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(runwayParts, d) end
	end
end

-- точки старта: все детали с именем, начинающимся на PlaneSpawn (первая — на полосе)
-- Neon-полы оставляем видимыми (референс ангара) — это НЕ GUI «Площадка спавна»
local spawns = {}
for _, p in ipairs(workspace:GetChildren()) do
	if p:IsA("BasePart") and string.sub(p.Name, 1, 10) == "PlaneSpawn" then
		local look = p.CFrame.LookVector
		table.insert(spawns, {
			name = p.Name,
			pos = Vector3.new(p.Position.X, p.Position.Y + p.Size.Y / 2, p.Position.Z),
			yaw = math.atan2(-look.X, -look.Z),
		})
		p.Material = Enum.Material.Neon
		p.Transparency = 0.25
		-- место на самой полосе: взлёт по левой половине (если смотреть из кабины)
		for _, rp in ipairs(runwayParts) do
			local at = rp.CFrame:PointToObjectSpace(p.Position)
			if math.abs(at.X) < rp.Size.X / 8 and math.abs(at.Z) <= rp.Size.Z / 2 then
				p.CFrame = p.CFrame * CFrame.new(-rp.Size.X / 4, 0, 0)
				spawns[#spawns].pos = Vector3.new(p.Position.X, spawns[#spawns].pos.Y, p.Position.Z)
				break
			end
		end
		p.CanCollide = false
		p.CanQuery = false -- маркер, не мешает кликам
		p.CanTouch = false
	end
end
table.sort(spawns, function(a, b) return a.name < b.name end)
if #spawns == 0 then error("FlyCrash: нет детали PlaneSpawn в Workspace") end

---------------------------------------------------------------- ПОДГОТОВКА МОДЕЛЕЙ
local ENGINE_WORDS = { "engine", "prop", "turbine", "nacelle", "motor", "rotor", "fan" }

local function looksLikeEngine(name)
	local n = string.lower(name)
	for _, w in ipairs(ENGINE_WORDS) do
		if string.find(n, w, 1, true) then return true end
	end
	return false
end

local function prepPlane(model)
	-- 1. Убираем чужие скрипты (в бесплатных моделях бывают вирусы) и физику
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("BodyMover") or d:IsA("Constraint")
			or d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("NoCollisionConstraint")
			or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") or d:IsA("Humanoid") then
			d:Destroy()
		end
	end
	for _, n in ipairs({ "Root", "Core" }) do
		local old = model:FindFirstChild(n)
		if old and old:IsA("BasePart") and old.Transparency >= 0.95 then old:Destroy() end
	end

	-- стояночный комплект Cessna (RBF — «снять перед полётом»): колодки под колёсами, грузы на тросах
	-- под крыльями, красные заглушки. В игре самолёт всегда готов к вылету, поэтому снимаем.
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Model") and d.Name == "RBF" then d:Destroy() end
	end

	-- 2. Габариты по видимым деталям
	local parts, visible = {}, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			table.insert(parts, d)
			if d.Transparency < 0.95 then table.insert(visible, d) end
		end
	end
	if #visible == 0 then visible = parts end
	if #visible == 0 then return false end

	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = -minV
	for _, p in ipairs(visible) do
		local h = p.Size / 2
		for sx = -1, 1, 2 do
			for sy = -1, 1, 2 do
				for sz = -1, 1, 2 do
					local w = p.CFrame:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
					minV = minV:Min(w)
					maxV = maxV:Max(w)
				end
			end
		end
	end
	local size = maxV - minV
	local center = (minV + maxV) / 2

	-- 3. Где нос. Модель может стоять под любым углом — направление НЕ округляем.
	local function flat(v)
		local f = Vector3.new(v.X, 0, v.Z)
		return f.Magnitude > 1e-4 and f.Unit or nil
	end
	-- хвост: самые высокие детали (киль) — их смещение от центра
	local topY = minV.Y + size.Y * 0.75
	local sum, wsum = Vector3.zero, 0
	for _, p in ipairs(visible) do
		if p.Position.Y >= topY then
			local w = p.Size.Magnitude
			sum += Vector3.new(p.Position.X, 0, p.Position.Z) * w
			wsum += w
		end
	end
	local tailOff = wsum > 0 and (sum / wsum - Vector3.new(center.X, 0, center.Z)) or Vector3.zero
	local tailOk = tailOff.Magnitude > math.max(size.X, size.Z) * 0.04
	-- кресла почти всегда смотрят вперёд
	local seatSum, seatN = Vector3.zero, 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Seat") or d:IsA("VehicleSeat") then
			local lv = d.CFrame.LookVector
			seatSum += Vector3.new(lv.X, 0, lv.Z)
			seatN += 1
		end
	end
	local seatsOk = seatN > 0 and seatSum.Magnitude > seatN * 0.5
	-- ось фюзеляжа по «массе»: фюзеляж толстый, крылья тонкие
	local mx, mz, W = 0, 0, 0
	local samples = {}
	for _, p in ipairs(visible) do
		local s = p.Size
		local w = math.max(s.X * s.Y * s.Z, 0.01) / 8
		local h = s / 2
		for sx = -1, 1, 2 do
			for sz = -1, 1, 2 do
				for sy = -1, 1, 2 do
					local q = p.CFrame:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
					table.insert(samples, { q.X, q.Z, w })
					mx += q.X * w
					mz += q.Z * w
					W += w
				end
			end
		end
	end
	mx /= W
	mz /= W
	local cxx, czz, cxz = 0, 0, 0
	for _, q in ipairs(samples) do
		local dx, dz = q[1] - mx, q[2] - mz
		cxx += q[3] * dx * dx
		czz += q[3] * dz * dz
		cxz += q[3] * dx * dz
	end
	local th = 0.5 * math.atan2(2 * cxz, cxx - czz)
	local pcaAxis = Vector3.new(math.cos(th), 0, math.sin(th))
	local disc = math.sqrt((cxx - czz) ^ 2 + 4 * cxz * cxz)
	local elong = (cxx + czz + disc) / math.max(1e-6, cxx + czz - disc)

	local nose = Vector3.new(0, 0, -1)
	local function signAlong(ax)
		-- нос — в сторону, противоположную хвосту; иначе — куда смотрят кресла; иначе — где фонарь кабины
		if tailOk and math.abs(tailOff.Unit:Dot(ax)) > 0.3 then
			return tailOff:Dot(ax) > 0 and -1 or 1
		end
		if seatsOk then
			return seatSum:Dot(ax) >= 0 and 1 or -1
		end
		local s = 0
		for _, p in ipairs(visible) do
			local n = string.lower(p.Name)
			if string.find(n, "glass", 1, true) or string.find(n, "canopy", 1, true)
				or string.find(n, "cockpit", 1, true) or string.find(n, "windshield", 1, true) then
				s += (p.Position - center):Dot(ax)
			end
		end
		return s >= 0 and 1 or -1
	end
	local how
	if seatsOk then
		nose = flat(seatSum) or nose
		how = "кресла"
	elseif elong >= 1.6 then
		nose = pcaAxis * signAlong(pcaAxis)
		how = "ось фюзеляжа"
	elseif tailOk then
		nose = -(flat(tailOff) or Vector3.new(0, 0, 1))
		how = "хвост"
	else
		local ax = size.X > size.Z and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
		nose = ax * signAlong(ax)
		how = "габариты"
	end

	-- точный нос по маркеру (у встроенных самолётов он есть)
	local marker = model:FindFirstChild("NoseMarker", true)
	if marker and marker:IsA("BasePart") then
		local dir = Vector3.new(marker.Position.X - center.X, 0, marker.Position.Z - center.Z)
		if dir.Magnitude > 0.1 then
			nose = dir.Unit
			how = "маркер"
		end
	end
	-- у вертолёта без кресла нос часто смотрит в хвост: берём, куда смотрит сам корпус
	if model:GetAttribute("FCHeli") == true then
		local sum, n = Vector3.zero, 0
		for _, p in ipairs(visible) do
			local lv = flat(p.CFrame.LookVector)
			if lv then sum += lv n += 1 end
		end
		if n >= 4 and sum.Magnitude > n * 0.35 then
			local meshNose = sum.Unit
			if not seatsOk or meshNose:Dot(nose) < 0 then
				nose = meshNose
				how = "нос вертолёта"
			end
		end
	end
	local yawAdj = model:GetAttribute("NoseYaw")
	if typeof(yawAdj) == "number" and yawAdj ~= 0 then
		nose = CFrame.Angles(0, math.rad(yawAdj), 0):VectorToWorldSpace(nose)
	end

	local bottom = Vector3.new(center.X, minV.Y, center.Z)
	local rootCF = CFrame.lookAt(bottom, bottom + nose)
	-- длина и размах — по проекциям на нос и на поперечную ось (модель может стоять под углом)
	local rightAx = Vector3.new(-nose.Z, 0, nose.X)
	local lmin, lmax, smin, smax = math.huge, -math.huge, math.huge, -math.huge
	for _, q in ipairs(samples) do
		local v = Vector3.new(q[1], 0, q[2])
		local a, b = v:Dot(nose), v:Dot(rightAx)
		lmin, lmax = math.min(lmin, a), math.max(lmax, a)
		smin, smax = math.min(smin, b), math.max(smax, b)
	end
	local length = lmax - lmin
	local span = smax - smin

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.Anchored = true
	root.CFrame = rootCF
	root.Parent = model
	model.PrimaryPart = root

	local core = Instance.new("Part")
	core.Name = "Core"
	core.Size = Vector3.new(2, 2, 2)
	core.Transparency = 1
	core.CanCollide = false
	core.CanQuery = false
	core.Anchored = true
	core.CFrame = CFrame.lookAt(center, center + nose)
	core.Parent = model

	model:SetAttribute("FCLength", length)
	model:SetAttribute("FCSpan", span)
	model:SetAttribute("FCHeight", size.Y)

	-- 4. Кресла: VehicleSeat или самое переднее кресло становится креслом пилота
	local seatList = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Seat") or d:IsA("VehicleSeat") then table.insert(seatList, d) end
	end
	local pilot
	for _, s in ipairs(seatList) do
		if s:IsA("VehicleSeat") then pilot = s break end
	end
	if not pilot and #seatList > 0 then
		local best, bestZ = nil, math.huge
		for _, s in ipairs(seatList) do
			local z = rootCF:PointToObjectSpace(s.Position).Z
			if z < bestZ then best, bestZ = s, z end
		end
		local v = Instance.new("VehicleSeat")
		v.Size = best.Size
		v.CFrame = best.CFrame
		v.Color = best.Color
		v.Material = best.Material
		v.Transparency = best.Transparency
		v.CanCollide = best.CanCollide
		v.Anchored = true
		v.Parent = best.Parent
		best:Destroy()
		pilot = v
	end
	if not pilot then
		-- кресла нет: одно невидимое место внутри кабины, ближе к носу, а не на крыше
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { model }
		local top = rootCF:PointToWorldSpace(Vector3.new(0, size.Y + 8, -length * 0.28))
		local hit = workspace:Raycast(top, Vector3.new(0, -(size.Y + 24), 0), params)
		local drop = math.clamp(size.Y * 0.14, 1.8, 3.4)
		local y = hit and (hit.Position.Y - drop) or (minV.Y + size.Y * 0.45)
		if y < minV.Y + 1.2 then y = minV.Y + math.max(1.2, size.Y * 0.4) end
		local pos = Vector3.new(top.X, y, top.Z)
		pilot = Instance.new("VehicleSeat")
		pilot.Size = Vector3.new(2, 0.4, 2)
		pilot.Transparency = 1
		pilot.CanCollide = false
		pilot.CastShadow = false
		pilot.CFrame = CFrame.lookAt(pos, pos + nose)
		pilot.Anchored = true
		pilot.Parent = model
	end
	for _, s in ipairs(model:GetDescendants()) do
		if s:IsA("Seat") or s:IsA("VehicleSeat") then
			s.Transparency = 1
			s.CanCollide = false
			s.CastShadow = false
		end
	end
	pilot.Name = "PilotSeat"
	pilot:SetAttribute("FCPilot", true)
	pilot:SetAttribute("FCCam", math.clamp(length * 0.9, 20, 120))

	local okEng, errEng = pcall(function()
	-- 5. Четыре «слота» двигателей на крыльях; помечаем детали, которые оторвутся
	local slotX = { -0.33, -0.18, 0.18, 0.33 }
	local centerLocal = rootCF:PointToObjectSpace(center)
	local slots = {}
	for i = 1, 4 do
		slots[i] = Vector3.new(span * slotX[i], size.Y * 0.3, centerLocal.Z)
	end
	local radius = math.max(3, span * 0.09)
	local bigLimit = span * 0.3
	-- сначала детали с «двигательными» именами — к ближайшему слоту
	local named = { {}, {}, {}, {} }
	for _, p in ipairs(visible) do
		if p ~= pilot and not p:IsA("Seat") and looksLikeEngine(p.Name) then
			local lp = rootCF:PointToObjectSpace(p.Position)
			local bi, bd = 1, math.huge
			for i = 1, 4 do
				local d = math.abs(lp.X - slots[i].X)
				if d < bd then bi, bd = i, d end
			end
			p:SetAttribute("FCEngine", bi)
			table.insert(named[bi], lp)
		end
	end
	local real = {}
	for i = 1, 4 do
		if #named[i] > 0 then
			local s = Vector3.zero
			for _, v in ipairs(named[i]) do s += v end
			slots[i] = s / #named[i]
			table.insert(real, i)
		end
	end
	table.sort(real, function(a, b) return slots[a].X < slots[b].X end)
	local newSlots = {}
	local remap = {}
	if #real == 0 then
		newSlots[1] = Vector3.new(0, size.Y * 0.3, centerLocal.Z)
	else
		for newI, oldI in ipairs(real) do
			remap[oldI] = newI
			newSlots[newI] = slots[oldI]
		end
	end
	local nEng = math.max(1, #real)
	for _, p in ipairs(visible) do
		local e = p:GetAttribute("FCEngine")
		if e ~= nil then p:SetAttribute("FCEngine", remap[e]) end
	end
	-- мелкие детали только у настоящих двигателей, пустые слоты не выдумываем
	if #real > 0 then
		for _, p in ipairs(visible) do
			if p:GetAttribute("FCEngine") == nil and p ~= pilot and not p:IsA("Seat")
				and math.max(p.Size.X, p.Size.Y, p.Size.Z) <= bigLimit then
				local lp = rootCF:PointToObjectSpace(p.Position)
				for i = 1, nEng do
					if (lp - newSlots[i]).Magnitude <= radius then
						p:SetAttribute("FCEngine", i)
						break
					end
				end
			end
		end
	end
	for i = 1, 4 do
		model:SetAttribute("FCSlot" .. i, newSlots[i])
	end
	model:SetAttribute("FCEngineCount", nEng)

	end)
	if not okEng then warn("FlyCrash: " .. model.Name .. " — двигатели не распознаны: " .. tostring(errEng)) end

	local okGear, errGear = pcall(function()
	-- 6а. Шасси: детали (или их родительские модели) с «колёсными» именами
	local function gearName(n)
		n = string.lower(n)
		if string.find(n, "light", 1, true) then return false end
		for _, w in ipairs({ "gear", "wheel", "tire", "tyre", "bogie", "axle", "шасси", "колес" }) do
			if string.find(n, w, 1, true) then return true end
		end
		return string.sub(n, 1, 5) == "strut"
	end
	local gearCount = 0
	for _, p in ipairs(visible) do
		if not p:IsA("Seat") and not p:IsA("VehicleSeat") and p:GetAttribute("FCEngine") == nil then
			local a = p
			while a and a ~= model do
				if gearName(a.Name) then
					p:SetAttribute("FCGear", true)
					gearCount += 1
					break
				end
				a = a.Parent
			end
		end
	end
	if gearCount == 0 then
		-- имён нет: считаем шасси мелкие детали у самого низа самолёта
		local band = minV.Y + size.Y * 0.14
		local low = {}
		for _, p in ipairs(visible) do
			if p:GetAttribute("FCEngine") == nil and not p:IsA("Seat") and not p:IsA("VehicleSeat")
				and p.Position.Y + p.Size.Y / 2 < band and math.max(p.Size.X, p.Size.Y, p.Size.Z) < length * 0.12 then
				table.insert(low, p)
			end
		end
		-- десятки «низких» деталей — это брюхо фюзеляжа, а не колёса: не прячем (иначе дыры в корпусе)
		if #low <= 40 then
			for _, p in ipairs(low) do
				p:SetAttribute("FCGear", true)
				gearCount += 1
			end
		end
	end
	if gearCount == 0 and model:GetAttribute("FCHeli") ~= true and #visible <= 8 then
		-- цельный корпус без колёс (JH-7 и т.п.): стойки из брюха.
		-- AABB меша часто ниже видимого корпуса — поднимаем верх стойки внутрь фюзеляжа.
		local wheelR = math.clamp(size.Y * 0.055, 0.45, 1.25)
		local strutH = math.clamp(size.Y * 0.11, wheelR * 1.3, size.Y * 0.16)
		local belly = math.clamp(size.Y * 0.12, 1.6, 5.0) -- верх стойки выше низа AABB
		local track = math.clamp(span * 0.14, 2.4, 7)
		local rot = rootCF - rootCF.Position
		local function leg(x, z, name)
			-- верх стойки на belly (в корпусе), низ — колесо
			local strutTop = belly + strutH * 0.15
			local strutPos = rootCF:PointToWorldSpace(Vector3.new(x, strutTop - strutH * 0.5, z))
			local strut = Instance.new("Part")
			strut.Name = name .. "Strut"
			strut.Size = Vector3.new(wheelR * 0.32, strutH, wheelR * 0.32)
			strut.CFrame = CFrame.new(strutPos) * rot
			strut.Color = Color3.fromRGB(78, 82, 86)
			strut.Material = Enum.Material.Metal
			strut.Anchored = true
			strut.CanCollide = false
			strut.CanQuery = false
			strut.CastShadow = true
			strut:SetAttribute("FCGear", true)
			strut:SetAttribute("FCGearT", 0)
			strut.Parent = model
			local wheelPos = rootCF:PointToWorldSpace(Vector3.new(x, strutTop - strutH - wheelR * 0.08, z))
			local wheel = Instance.new("Part")
			wheel.Name = name .. "Wheel"
			wheel.Shape = Enum.PartType.Cylinder
			wheel.Size = Vector3.new(wheelR * 0.42, wheelR * 2, wheelR * 2)
			wheel.CFrame = CFrame.new(wheelPos) * rot
			wheel.Color = Color3.fromRGB(28, 28, 30)
			wheel.Material = Enum.Material.SmoothPlastic
			wheel.Anchored = true
			wheel.CanCollide = false
			wheel.CanQuery = false
			wheel.CastShadow = true
			wheel:SetAttribute("FCGear", true)
			wheel:SetAttribute("FCGearT", 0)
			wheel.Parent = model
			gearCount += 2
		end
		leg(0, -length * 0.36, "NoseGear")
		leg(-track, length * 0.08, "MainGearL")
		leg(track, length * 0.08, "MainGearR")
	end
	model:SetAttribute("FCGearCount", gearCount)
	-- на землю ставим колёса (включая только что созданные стойки), а не брюхо AABB
	if gearCount > 0 then
		local gmin = math.huge
		for _, gp in ipairs(model:GetDescendants()) do
			if gp:IsA("BasePart") and gp:GetAttribute("FCGear") then
				local hs = gp.Size / 2
				for sx = -1, 1, 2 do
					for sy = -1, 1, 2 do
						for sz = -1, 1, 2 do
							gmin = math.min(gmin, gp.CFrame:PointToWorldSpace(Vector3.new(hs.X * sx, hs.Y * sy, hs.Z * sz)).Y)
						end
					end
				end
			end
		end
		if gmin < math.huge and math.abs(gmin - minV.Y) > 0.05 and math.abs(gmin - minV.Y) < size.Y * 0.45 then
			local nb = Vector3.new(bottom.X, gmin, bottom.Z)
			root.CFrame = CFrame.lookAt(nb, nb + nose)
		end
	end

	end)
	if not okGear then warn("FlyCrash: " .. model.Name .. " — шасси не распознаны: " .. tostring(errGear)) end

	-- пропеллеры: только детали, которые сами названы винтом/ротором.
	-- Плоский диск воздухозаборника у реактивного давал «два пропеллера из ниоткуда».
	local okProp, errProp = pcall(function()
		local PROP_WORDS = { "prop", "rotor", "spinner", "винт", "лопаст" }
		local function propName(part)
			local a = part
			while a and a ~= model do
				local n = string.lower(a.Name)
				-- вентилятор реактивного двигателя часто зовут Blades и сидит внутри Engine
				local housing = string.find(n, "engine", 1, true) or string.find(n, "intake", 1, true)
					or string.find(n, "nacelle", 1, true) or string.find(n, "exhaust", 1, true)
				if housing and a ~= part then
					a = a.Parent
					continue
				end
				for _, w in ipairs(PROP_WORDS) do
					if string.find(n, w, 1, true) then return true end
				end
				a = a.Parent
			end
			return false
		end
		local function okPart(q)
			return not q:IsA("Seat") and not q:IsA("VehicleSeat") and q ~= pilot
				and not q:GetAttribute("FCGear") and q.Name ~= "Root" and q.Name ~= "Core"
		end
		local nProp, hints = 0, {}
		local function tag(q, key)
			if q:GetAttribute("FCProp") then return end
			q:SetAttribute("FCProp", true)
			if model:GetAttribute("FCHeli") == true then
				local hn = string.lower(q.Name)
				local spin = string.find(hn, "tail", 1, true) and "Z" or "Y"
				q:SetAttribute("FCSpin", spin)
				if not key then key = spin == "Z" and "tail" or "main" end
			end
			if key then q:SetAttribute("FCPropKey", key) end
			nProp += 1
		end
		for _, q in ipairs(parts) do
			if okPart(q) and propName(q) then
				if q.Transparency >= 0.95 then
					table.insert(hints, { pos = q.Position, r = math.max(q.Size.X, q.Size.Y, q.Size.Z) / 2 })
				else
					tag(q)
				end
			end
		end
		-- видимые лопасти вокруг невидимого диска Rotor. Диск большой, сами лопасти тоже,
		-- поэтому радиус и лимит размера — почти весь винт, но не соседний двигатель.
		for hi, h in ipairs(hints) do
			for _, q in ipairs(visible) do
				if okPart(q) and not propName(q) and (q.Position - h.pos).Magnitude <= math.max(2.5, h.r * 0.75)
					and math.max(q.Size.X, q.Size.Y, q.Size.Z) <= h.r * 1.8 then
					local n = string.lower(q.Name)
					local housing = string.find(n, "engine", 1, true) or string.find(n, "intake", 1, true)
						or string.find(n, "nacelle", 1, true) or string.find(n, "exhaust", 1, true)
					if not housing then tag(q, "h" .. hi) end
				end
			end
		end
		-- безымянный вертолёт: самые верхние детали считаем несущим винтом
		if model:GetAttribute("FCHeli") == true and nProp == 0 then
			local minY, top = math.huge, -math.huge
			for _, q in ipairs(parts) do
				minY = math.min(minY, q.Position.Y)
				top = math.max(top, q.Position.Y)
			end
			local cut = minY + math.max(1, top - minY) * 0.82
			for _, q in ipairs(visible) do
				if okPart(q) and q.Position.Y >= cut then tag(q, "main") end
			end
		end
		-- лопасти и кок одного винта — одна группа. Иначе каждая лопасть крутится вокруг
		-- своей середины и выглядит отдельным винтом (так было у Cessna).
		if model:GetAttribute("FCHeli") ~= true then
			local blades = {}
			for _, q in ipairs(parts) do
				if q:GetAttribute("FCProp") and not q:GetAttribute("FCPropKey") then
					local c, s = rootCF:ToObjectSpace(q.CFrame), q.Size / 2
					local ex = math.abs(c.RightVector.X) * s.X + math.abs(c.UpVector.X) * s.Y + math.abs(c.LookVector.X) * s.Z
					local ey = math.abs(c.RightVector.Y) * s.X + math.abs(c.UpVector.Y) * s.Y + math.abs(c.LookVector.Y) * s.Z
					table.insert(blades, { q = q, x = c.X, y = c.Y, z = c.Z, r = math.max(ex, ey) })
				end
			end
			local nGroup = 0
			for _, first in ipairs(blades) do
				if not first.g then
					nGroup += 1
					first.g = nGroup
					local queue = { first }
					while #queue > 0 do
						local a = table.remove(queue)
						for _, b in ipairs(blades) do
							if not b.g and math.abs(a.z - b.z) <= math.max(1.5, math.max(a.r, b.r) * 0.6)
								and math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) <= a.r + b.r then
								b.g = nGroup
								table.insert(queue, b)
							end
						end
					end
				end
			end
			for _, b in ipairs(blades) do b.q:SetAttribute("FCPropKey", "g" .. b.g) end
		end
		model:SetAttribute("FCPropCount", nProp)
	end)
	if not okProp then warn("FlyCrash: " .. model.Name .. " — винты: " .. tostring(errProp)) end

	local okCol, errCol = pcall(function()
	-- 6. Основные цвета (для ливрей): два цвета с наибольшей площадью, не тёмные и не стекло
	local areas = {}
	for _, p in ipairs(visible) do
		if p.Transparency < 0.3 and not p:IsA("Seat") and not p:IsA("VehicleSeat") then
			local c = p.Color
			if (c.R + c.G + c.B) / 3 > 0.15 then
				local s = p.Size
				local key = c:ToHex()
				areas[key] = (areas[key] or 0) + s.X * s.Y + s.Y * s.Z + s.X * s.Z
			end
		end
	end
	local ranked = {}
	for k, a in pairs(areas) do table.insert(ranked, { k = k, a = a }) end
	table.sort(ranked, function(x, y) return x.a > y.a end)
	if ranked[1] then model:SetAttribute("FCPrimary", Color3.fromHex(ranked[1].k)) end
	if ranked[2] then model:SetAttribute("FCSecondary", Color3.fromHex(ranked[2].k)) end

	end)
	if not okCol then warn("FlyCrash: " .. model.Name .. " — цвета для ливрей не найдены: " .. tostring(errCol)) end

	-- 7. Паспорт самолёта: атрибуты модели (можно задать вручную) или справочник
	-- более длинный ключ важнее: «737 max» не должен проигрывать простому «737»
	local meta, bestLen = nil, 0
	local lname = string.lower(model.Name)
	for _, m in ipairs(META) do
		if #m.key > bestLen and string.find(lname, m.key, 1, true) then
			meta, bestLen = m, #m.key
		end
	end
	local class = length < 35 and 1 or (length < 80 and 2 or 3)
	local defaults = {
		{ cat = "ЛЁГКИЙ САМОЛЁТ", top = 320, price = 150, eng = "1 × поршневой" },
		{ cat = "СРЕДНИЙ САМОЛЁТ", top = 600, price = 500, eng = "2 × турбовинтовой" },
		{ cat = "ТЯЖЁЛЫЙ ЛАЙНЕР", top = 900, price = 1500, eng = "4 × реактивный" },
	}
	local d = defaults[class]
	local function attr(name, fallback)
		local v = model:GetAttribute(name)
		if v ~= nil then return v end
		return fallback
	end
	model:SetAttribute("FCClass", class)
	model:SetAttribute("FCCategory", attr("Category", meta and meta.cat or d.cat))
	model:SetAttribute("FCDescription", attr("Description", meta and meta.desc or "Самолёт из ангара FlyCrash."))
	model:SetAttribute("FCTopSpeed", attr("TopSpeed", meta and meta.top or d.top))
	model:SetAttribute("FCEngines", attr("Engines", meta and meta.eng or d.eng))
	model:SetAttribute("FCFirstFlight", attr("FirstFlight", meta and meta.year or "—"))
	model:SetAttribute("FCPrice", attr("Price", meta and meta.price or d.price))
	model:SetAttribute("FCCapacity", attr("Capacity", meta and meta.cap or ({ 4, 20, 60 })[class]))
	model:SetAttribute("FCArmed", (meta and meta.armed) == true)
	model:SetAttribute("FCCar", (meta and meta.car) == true or string.find(lname, "jesko", 1, true) ~= nil or string.find(lname, "koenig", 1, true) ~= nil)
	if #parts > 800 then
		warn(("FlyCrash: «%s» — %d деталей. В ангаре показываю упрощённо, в полёте модель полная и может тормозить."):format(model.Name, #parts))
	end
	print(("FlyCrash: «%s» готов — нос по: %s, длина %d, размах %d, шасси %d, деталей винтов %d"):format(
		model.Name, how or "?", math.floor(length), math.floor(span),
		model:GetAttribute("FCGearCount") or 0, model:GetAttribute("FCPropCount") or 0))
	return true
end

-- взрывы из чужих скриптов (оружие из Toolbox) тоже не должны оставлять ям в земле
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Explosion") then d.ExplosionType = Enum.ExplosionType.NoCraters end
end)

local hangarStore = Instance.new("Folder")
hangarStore.Name = "FlyCrashHangar"
hangarStore.Parent = ReplicatedStorage -- клиенты рисуют самолёты в ангаре

local planeNames = {}
local carNames = {}
local hangar = workspace:FindFirstChild("Hangar")
if not hangar then
	hangar = Instance.new("Folder")
	hangar.Name = "Hangar"
	hangar.Parent = workspace
end
-- самолёты: только Workspace > Hangar (или модель с VehicleSeat / «самолётным» именем).
-- постройки клади в Workspace > Buildings — их в ангар НЕ забираем.
local buildings = workspace:FindFirstChild("Buildings")
if not buildings then
	buildings = Instance.new("Folder")
	buildings.Name = "Buildings"
	buildings.Parent = workspace
end
local SKIP = {
	Hangar = true, HangarBuilding = true, Airport = true, Trees = true, TreeRows = true, Fields = true,
	Villages = true, Roads = true, City = true, Cottages = true, Ground = true, RunwayMarkings = true, Runway = true,
	RunwayLights = true, Taxiways = true, Vegetation = true, Traffic = true,
	Zombies = true, Birds = true, Drones = true, Flights = true, FlyCrashDebris = true, ZombiesLive = true,
	Civilians = true, SafeAirport = true, PassengerGate = true, Buildings = true, Scenery = true, Props = true,
	FlyCrashVisuals = true,
}
local NOT_PLANE = {
	"mcdonald", "макдон", "building", "house", "shop", "store", "restaurant", "кафе", "здание", "hangar building",
	"tower", "terminal", "hospital", "school", "gas station", "декор", "prop",
}
local PLANE_WORDS = {
	"plane", "cessna", "boeing", "airbus", "atr", "jet", "aircraft", "flycrash", "самол", "707", "737", "747",
	"embraer", "phenom", "lockheed", "gunship", "c-130", "ac-130", "antonov", "tupolev", "ilyushin", "sukhoi", "mig",
	"fighter", "bomber", "airliner", "bombardier", "concorde", "douglas", "a320", "a380", "piper", "pilatus", "лайнер",
	"jh-7", "an-225", "225", "jesko", "koenigsegg", "hypercar", "supercar", "летающ",
	"cybertruck", "jeep", "mustang", "suv", "машин",
}
for _, m in ipairs(workspace:GetChildren()) do
	if m:IsA("Model") and not SKIP[m.Name] and not m:FindFirstChildOfClass("Humanoid") then
		if m:GetAttribute("FCIgnore") == true or m:GetAttribute("NotPlane") == true then
			continue
		end
		local n = string.lower(m.Name)
		local banned = false
		for _, w in ipairs(NOT_PLANE) do
			if string.find(n, w, 1, true) then banned = true break end
		end
		if banned then
			-- постройка с креслами (типа McDonald's) — в Buildings, не в ангар
			m.Parent = buildings
			if string.find(n, "mcdonald", 1, true) or string.find(n, "макдон", 1, true) then
				local spot = Vector3.new(-420, 80, 380)
				local hit = workspace:Raycast(spot, Vector3.new(0, -200, 0))
				local y = hit and hit.Position.Y or 2
				m:PivotTo(CFrame.new(-420, y, 380) * CFrame.Angles(0, math.rad(-35), 0))
				print("FlyCrash: McDonald's поставлен как постройка у аэропорта")
			end
			continue
		end
		local hasPilot = m:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil
		local wordHit = false
		for _, w in ipairs(PLANE_WORDS) do
			if string.find(n, w, 1, true) then wordHit = true break end
		end
		-- только кресло пассажира (Seat) без VehicleSeat и без «самолётного» имени — это НЕ самолёт
		if hasPilot or wordHit then
			m.Parent = hangar
		end
	end
end
do
	for _, f in ipairs(hangar:GetChildren()) do
		if f:IsA("Folder") then
			for _, m in ipairs(f:GetChildren()) do
				if m:IsA("Model") then m.Parent = hangar end
			end
			f:Destroy()
		end
	end
	-- самолёты, собранные кодом из кубиков (fleet.py), — убраны: остались только настоящие модели
	local FLEET = { ["Cessna 172"] = true, ["Challenger 650"] = true, ["ATR 72"] = true, ["Boeing 737"] = true,
		["Boeing 747"] = true, ["An-225 Mriya"] = true, ["Ан-225 Мрия"] = true }
	for _, m in ipairs(hangar:GetChildren()) do
		if m:IsA("Model") and FLEET[m.Name] then
			local parts = 0
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then parts += 1 end
			end
			if parts < 200 then m:Destroy() end
		end
	end
	-- «Имя 2» рядом с «Имя» — это случайный дубль из Toolbox, а не второй самолёт
	for _, m in ipairs(hangar:GetChildren()) do
		if m:IsA("Model") then
			local base = string.match(m.Name, "^(.*) 2$")
			if base and hangar:FindFirstChild(base) then
				warn(("FlyCrash: «%s» — копия «%s», в ангар не берём"):format(m.Name, base))
				m:Destroy()
			end
		end
	end
	-- чистим имена и делаем уникальными
	local usedNames = {}
	for _, m in ipairs(hangar:GetChildren()) do
		if m:IsA("Model") then
			local ln0 = string.lower(m.Name)
			-- английские имена вместо кракозябр / кириллицы
			if string.find(ln0, "jesko", 1, true) then
				m.Name = "Koenigsegg Jesko"
			elseif string.find(ln0, "jh-7", 1, true) or string.find(ln0, "jh7", 1, true) then
				m.Name = "JH-7A Flying Leopard"
			elseif string.find(ln0, "225", 1, true) or string.find(ln0, "mriya", 1, true) or string.find(ln0, "мрия", 1, true) then
				m.Name = "An-225 Mriya"
			elseif string.find(ln0, "ac-130", 1, true) or string.find(ln0, "lockheed", 1, true) then
				m.Name = "Lockheed AC-130U"
			elseif string.find(ln0, "challenger", 1, true) then
				m.Name = "Challenger 650"
			elseif string.find(ln0, "phenom", 1, true) or string.find(ln0, "embraer", 1, true) then
				m.Name = "Embraer Phenom 100"
			elseif string.find(ln0, "737 max", 1, true) then
				m.Name = "Boeing 737 MAX-8"
			elseif string.find(ln0, "747", 1, true) then
				m.Name = "Boeing 747-400"
			elseif string.find(ln0, "737", 1, true) then
				m.Name = "Boeing 737-800"
			elseif string.find(ln0, "cessna", 1, true) or string.find(ln0, "free fly", 1, true) then
				m.Name = "Cessna 172"
			elseif string.find(ln0, "atr", 1, true) then
				m.Name = "ATR 72"
			elseif string.find(ln0, "707", 1, true) and not string.find(ln0, "2107", 1, true)
				and not string.find(ln0, "vaz", 1, true) and not string.find(ln0, "lacetti", 1, true) then
				m.Name = "Boeing 707"
			end
			m.Name = (string.gsub(m.Name, "[%/%\\]+", "-"))
			m.Name = (string.gsub(m.Name, "%s+", " "))
			m.Name = (string.gsub(m.Name, "^%s+", ""))
			m.Name = (string.gsub(m.Name, "%s+$", ""))
			-- выкинуть остатки кракозябр (не-ASCII)
			m.Name = (string.gsub(m.Name, "[^\32-\126]", ""))
			m.Name = (string.gsub(m.Name, "%s+", " "))
			m.Name = (string.gsub(m.Name, "^%s+", ""))
			m.Name = (string.gsub(m.Name, "%s+$", ""))
			if #m.Name > 40 then
				m.Name = string.sub(m.Name, 1, 40)
			end
			if m.Name == "" then
				m.Name = "Aircraft"
			end
			local base, n = m.Name, 1
			while usedNames[m.Name] do
				n += 1
				m.Name = base .. " " .. n
			end
			usedNames[m.Name] = true
		end
	end
	local function prepFlyingCar(m)
		-- MeshPart-гиперкары ломаются на полном prepPlane — мягкий паспорт + кресло
		for _, d in ipairs(m:GetDescendants()) do
			-- сварку тоже убираем: скрипт башни БТР успевает на старте намертво приварить её к корпусу,
			-- и поворот башни не работал. Все детали и так закреплены и двигаются вместе с моделью.
			if d:IsA("LuaSourceContainer") or d:IsA("BodyMover") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") or d:IsA("Humanoid")
				or d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Constraint") or d:IsA("NoCollisionConstraint") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		local seat = m:FindFirstChild("DriveSeat", true)
		if not (seat and seat:IsA("Seat") or seat and seat:IsA("VehicleSeat")) then
			seat = m:FindFirstChildWhichIsA("VehicleSeat", true) or m:FindFirstChildWhichIsA("Seat", true)
		end
		-- остальные VehicleSeat — пассажирские места
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("VehicleSeat") and d ~= seat then
				local s = Instance.new("Seat")
				s.Name = "PassengerSeat"
				s.Size, s.CFrame, s.Anchored, s.Transparency = d.Size, d.CFrame, true, d.Transparency
				s.Parent = d.Parent
				d:Destroy()
			end
		end
		if seat and not seat:IsA("VehicleSeat") then
			local v = Instance.new("VehicleSeat")
			v.Size = seat.Size
			v.CFrame = seat.CFrame
			v.Anchored = true
			v.Parent = seat.Parent
			seat:Destroy()
			seat = v
		end
		if not seat then
			seat = Instance.new("VehicleSeat")
			seat.Size = Vector3.new(2, 1, 2)
			seat.Transparency = 1
			seat.Anchored = true
			seat.CanCollide = false
			local boxCF, boxSize = m:GetBoundingBox()
			seat.CFrame = boxCF * CFrame.new(0, boxSize.Y * 0.05, 0)
			seat.Parent = m
		end
		seat.Disabled = false
		seat.Name = "PilotSeat"
		seat:SetAttribute("FCPilot", true)
		seat:SetAttribute("FCCam", 28)
		-- низкая крыша: опускаем кресло, чтобы голова не торчала наружу
		do
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { m }
			params.RespectCanCollide = false
			local hit = workspace:Raycast(seat.Position + Vector3.new(0, 16, 0), Vector3.new(0, -28, 0), params)
			if hit and hit.Instance ~= seat then
				local gap = hit.Position.Y - seat.Position.Y
				if gap > 0.6 and gap < 3.1 then
					local drop = math.min(3.1 - gap, 1.5)
					seat.CFrame = seat.CFrame - Vector3.new(0, drop, 0)
				end
			end
		end
		-- танк: водитель внутри корпуса, башня и ствол помечены отдельно
		local function fitTankSeat()
			-- чистый танк: башня/ствол/катки/траки размечены в модели, координаты — от Root
			if m:GetAttribute("FCClean") == true then
				local rootP = m:FindFirstChild("Root")
				local rcf = (rootP and rootP:IsA("BasePart")) and rootP.CFrame or m:GetPivot()
				local function vec(prefix)
					return Vector3.new(m:GetAttribute(prefix .. "X") or 0, m:GetAttribute(prefix .. "Y") or 0, m:GetAttribute(prefix .. "Z") or 0)
				end
				seat.CFrame = rcf * CFrame.new(vec("FCSeat"))
				seat.Transparency = 1
				seat.CanCollide = false
				seat:SetAttribute("FCHideRider", true)
				seat:SetAttribute("FCCam", 40)
				m:SetAttribute("TurretPivot", vec("FCTP"))
				m:SetAttribute("GunBreech", vec("FCGB"))
				m:SetAttribute("Muzzle", vec("FCMZ"))
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("BasePart") and d:GetAttribute("THubX") ~= nil then
						d:SetAttribute("FCWheelHub", Vector3.new(d:GetAttribute("THubX"), d:GetAttribute("THubY"), d:GetAttribute("THubZ")))
					end
				end
				return
			end
			if m:GetAttribute("FCNoTurret") == true then
				local hull, hullLen = nil, 0
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("BasePart") and d ~= seat then
						local mx = math.max(d.Size.X, d.Size.Y, d.Size.Z)
						if mx > hullLen then hull, hullLen = d, mx end
					end
				end
				local pos = hull and hull.Position or seat.Position
				local fwd = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z)
				if fwd.Magnitude < 0.1 then fwd = Vector3.new(0, 0, -1) else fwd = fwd.Unit end
				seat.CFrame = CFrame.lookAt(pos, pos + fwd)
				seat.Transparency = 1
				seat:SetAttribute("FCHideRider", true)
				seat:SetAttribute("FCCam", 40)
				return
			end
			-- M1 Abrams / Tank 5: Essentials = башня, Head = маска, Cannon = ствол (длинная ось = Y)
			local essentials = m:FindFirstChild("Essentials", true)
			local cannon = m:FindFirstChild("Cannon", true)
			local head = m:FindFirstChild("Head", true)
			if essentials and essentials:IsA("BasePart") and cannon and cannon:IsA("BasePart") then
				essentials:SetAttribute("FCTurret", true)
				cannon:SetAttribute("FCGun", true)
				-- Head — маска: крутится со стволом, но не двигаем (иначе «бугор» торчит)
				if head and head:IsA("BasePart") and head ~= essentials and head.Name == "Head" then
					head:SetAttribute("FCGun", true)
					head:SetAttribute("FCTurret", nil)
				end
				local function longAxis(p)
					local s = p.Size
					if s.X >= s.Y and s.X >= s.Z then return p.CFrame.RightVector, s.X * 0.5 end
					if s.Y >= s.X and s.Y >= s.Z then return p.CFrame.UpVector, s.Y * 0.5 end
					return p.CFrame.LookVector, s.Z * 0.5
				end
				-- не двигаем Head/Cannon: «бугор» появляется от сдвига маски
				local axis, half = longAxis(cannon)
				local toTur = essentials.Position - cannon.Position
				if axis:Dot(toTur) < 0 then axis = -axis end
				local breech = cannon.Position + axis * half
				local muzzle = cannon.Position - axis * half
				breech = Vector3.new(breech.X, cannon.Position.Y, breech.Z)
				muzzle = Vector3.new(muzzle.X, cannon.Position.Y, muzzle.Z)
				-- серая планка у дула (Headlight) — убрать
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("BasePart") and d.Name == "Headlight" then
						d.Transparency = 1
						d.CanCollide = false
						d.CanQuery = false
					end
				end
				local fwdFlat = Vector3.new(muzzle.X - breech.X, 0, muzzle.Z - breech.Z)
				if fwdFlat.Magnitude < 0.2 then
					fwdFlat = Vector3.new(essentials.CFrame.LookVector.X, 0, essentials.CFrame.LookVector.Z)
				end
				if fwdFlat.Magnitude < 0.1 then fwdFlat = Vector3.new(-1, 0, 0) else fwdFlat = fwdFlat.Unit end
				local torso = m:FindFirstChild("Torso", true)
				local pos = (torso and torso:IsA("BasePart")) and torso.Position or essentials.Position + Vector3.new(0, -3, 0)
				seat.CFrame = CFrame.lookAt(pos, pos + fwdFlat)
				seat.Transparency = 1
				seat:SetAttribute("FCHideRider", true)
				seat:SetAttribute("FCCam", 40)
				m:SetAttribute("_tp", essentials.Position)
				m:SetAttribute("_gb", breech)
				m:SetAttribute("_mz", muzzle)
				return
			end
			-- старая прививка Abrams→Tank 6 отключена: в v122 Tank 6 уже с правильной башней/гусеницей
			local aid0 = 0
			pcall(function() aid0 = m.SourceAssetId end)
			if false and aid0 == 6956692409 then
				local donor = nil
				local function findDonor(folder)
					if not folder or donor then return end
					for _, o in ipairs(folder:GetChildren()) do
						local oid = 0
						pcall(function() oid = o.SourceAssetId end)
						if oid == 4459096111 then
							donor = o
							return
						end
					end
				end
				findDonor(m.Parent)
				findDonor(hangarStore)
				findDonor(hangar)
				if donor then
					local dEss = donor:FindFirstChild("Essentials", true)
					local dCan = donor:FindFirstChild("Cannon", true)
					local dHead = donor:FindFirstChild("Head", true)
					if dEss and dCan and dEss:IsA("BasePart") and dCan:IsA("BasePart") then
						local hullTop, hull = -math.huge, nil
						for _, d in ipairs(m:GetDescendants()) do
							if d:IsA("BasePart") then
								local mx = math.max(d.Size.X, d.Size.Y, d.Size.Z)
								if mx > 18 then
									local h = d.Size / 2
									local ey = math.abs(d.CFrame.RightVector.Y) * h.X + math.abs(d.CFrame.UpVector.Y) * h.Y + math.abs(d.CFrame.LookVector.Y) * h.Z
									local top = d.Position.Y + ey
									if top > hullTop then hullTop, hull = top, d end
								end
							end
						end
						-- спрятать старую башню/ствол
						for _, d in ipairs(m:GetDescendants()) do
							if d:IsA("BasePart") and d ~= seat and d.Position.Y > (hullTop - 1.5) then
								local mx = math.max(d.Size.X, d.Size.Y, d.Size.Z)
								local mn = math.min(d.Size.X, d.Size.Y, d.Size.Z)
								if mx > 8 or (mx > 10 and mn < 4) then
									d.Transparency = 1
									d.CanCollide = false
									d.CanQuery = false
								end
							end
						end
						local dest = Vector3.new((hull and hull.Position.X or m:GetPivot().Position.X), hullTop + 4.5, (hull and hull.Position.Z or m:GetPivot().Position.Z))
						local donorFwd = Vector3.new(dCan.Position.X - dEss.Position.X, 0, dCan.Position.Z - dEss.Position.Z)
						if donorFwd.Magnitude < 0.3 then donorFwd = Vector3.new(-1, 0, 0) else donorFwd = donorFwd.Unit end
						local bodyFwd = hull and Vector3.new(hull.CFrame.LookVector.X, 0, hull.CFrame.LookVector.Z) or donorFwd
						if bodyFwd.Magnitude < 0.1 then bodyFwd = donorFwd else bodyFwd = bodyFwd.Unit end
						local align = CFrame.lookAt(Vector3.zero, bodyFwd) * CFrame.lookAt(Vector3.zero, donorFwd):Inverse()
						local function place(src, kind)
							local c = src:Clone()
							c.Name = kind
							local offset = align:VectorToWorldSpace(src.Position - dEss.Position)
							local rot = align * (src.CFrame - src.CFrame.Position)
							c.CFrame = CFrame.new(dest + offset) * rot
							c.Anchored = true
							c.Parent = m
							c:SetAttribute(kind == "Essentials" and "FCTurret" or "FCGun", true)
							return c
						end
						local newE = place(dEss, "Essentials")
						local newC = place(dCan, "Cannon")
						if dHead and dHead:IsA("BasePart") then place(dHead, "Head") end
						local flat = Vector3.new(newC.Position.X - newE.Position.X, 0, newC.Position.Z - newE.Position.Z)
						if flat.Magnitude < 0.3 then flat = bodyFwd else flat = flat.Unit end
						local half = math.max(newC.Size.X, newC.Size.Y, newC.Size.Z) * 0.48
						local breech = newC.Position - flat * half
						local muzzle = newC.Position + flat * half
						seat.CFrame = CFrame.lookAt((hull and hull.Position or dest) + Vector3.new(0, -1, 0), (hull and hull.Position or dest) + flat)
						seat.Transparency = 1
						seat:SetAttribute("FCHideRider", true)
						seat:SetAttribute("FCCam", 40)
						m:SetAttribute("_tp", newE.Position)
						m:SetAttribute("_gb", Vector3.new(breech.X, newC.Position.Y, breech.Z))
						m:SetAttribute("_mz", Vector3.new(muzzle.X, newC.Position.Y, muzzle.Z))
						return
					end
				end
			end
			local namedTurret = nil
			local turretBags = {}
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("Model") then
					local ln = string.lower(d.Name)
					local isTur = ln == "turret" or ln == "customturret"
						or string.find(ln, "turret and weapon", 1, true)
						or ln == "spinningbarrelsassets" or ln == "traverseassets" or ln == "elevationassets"
						or (string.find(ln, "turret", 1, true) and not string.find(ln, "interface", 1, true)
							and not string.find(ln, "gui", 1, true) and not string.find(ln, "name", 1, true))
					if isTur then
						table.insert(turretBags, d)
						if not namedTurret or ln == "customturret" or (ln == "turret" and string.lower(namedTurret.Name) ~= "customturret") then
							if ln == "customturret" or not namedTurret then
								namedTurret = d
							elseif ln == "turret" and string.lower(namedTurret.Name) ~= "customturret" then
								namedTurret = d
							end
						end
					end
				end
			end
			-- предпочесть CustomTurret (у БТР-70 «TURRET» почти пустой)
			for _, d in ipairs(turretBags) do
				if string.lower(d.Name) == "customturret" then namedTurret = d break end
			end
			if namedTurret then
				-- башня-конструктор (CustomTurret: TraverseAssets + ElevationAssets, у БТР-70):
				-- в модели она уже стоит на своём месте — ничего не двигаем, только размечаем.
				-- Скрипт башни на старте успевает переименовать все её детали в CustomObject и вынуть их
				-- из TraverseAssets/ElevationAssets: папки пустые, и поворачивать было нечего.
				do
					local kitPiv, kitEl = m:FindFirstChild("TraversePivot", true), m:FindFirstChild("ElevationPivot", true)
					local kitBul = m:FindFirstChild("BulletCF", true)
					if kitPiv and kitEl and kitBul and kitPiv:IsA("BasePart") and kitEl:IsA("BasePart") and kitBul:IsA("BasePart") then
						local o = kitPiv.Position
						local ahead = Vector3.new(kitBul.Position.X - o.X, 0, kitBul.Position.Z - o.Z)
						ahead = ahead.Magnitude > 0.2 and ahead.Unit or Vector3.new(-1, 0, 0)
						local found = 0
						for _, d in ipairs(m:GetDescendants()) do
							if d:IsA("BasePart") and d.Name == "CustomObject" then
								local p = d.Position - o
								if p:Dot(ahead) > 0.9 and math.abs(d.Position.Y - kitEl.Position.Y) < 0.45 then
									d:SetAttribute("FCGun", true)
								else
									d:SetAttribute("FCTurret", true)
								end
								found += 1
							end
						end
						print("FlyCrash: башня «" .. m.Name .. "»: деталей после скрипта " .. found)
					end
					local trav = m:FindFirstChild("TraverseAssets", true)
					local elev = m:FindFirstChild("ElevationAssets", true)
					local tPiv = m:FindFirstChild("TraversePivot", true)
					if trav and elev and tPiv and tPiv:IsA("BasePart") then
						local kitRoot = tPiv.Parent
						for _, d in ipairs(kitRoot and kitRoot:GetChildren() or {}) do
							local n = d.Name
							if d:IsA("BasePart") and (n == "BarrelSpinOrigin" or n == "Base" or n == "CameraPart"
								or n == "DirectionOrigin" or n == "ElevationPivot" or n == "TraversePivot") then
								d.Transparency = 1
								d.CanCollide = false
								d.CanQuery = false
							end
						end
						local bulletCF = m:FindFirstChild("BulletCF", true)
						if bulletCF and bulletCF:IsA("BasePart") then
							bulletCF.Transparency = 1
							bulletCF.CanCollide = false
							bulletCF.CanQuery = false
						end
						for _, d in ipairs(trav:GetDescendants()) do
							if d:IsA("BasePart") then d:SetAttribute("FCTurret", true) end
						end
						local barrel, barrelLen = nil, 0
						for _, d in ipairs(elev:GetDescendants()) do
							if d:IsA("BasePart") then
								d:SetAttribute("FCGun", true)
								d:SetAttribute("FCTurret", nil)
								local mx = math.max(d.Size.X, d.Size.Y, d.Size.Z)
								local mn = math.min(d.Size.X, d.Size.Y, d.Size.Z)
								if mx > barrelLen and mx / math.max(mn, 0.05) > 4 then barrel, barrelLen = d, mx end
							end
						end
						local pivotW = tPiv.Position
						local ePiv = m:FindFirstChild("ElevationPivot", true)
						local muzzle
						if bulletCF and bulletCF:IsA("BasePart") then
							muzzle = bulletCF.Position
						elseif barrel then
							local away = Vector3.new(barrel.Position.X - pivotW.X, 0, barrel.Position.Z - pivotW.Z)
							muzzle = barrel.Position + (away.Magnitude > 0.1 and away.Unit or Vector3.new(0, 0, -1)) * barrelLen * 0.5
						else
							muzzle = pivotW + Vector3.new(0, 0, -4)
						end
						local dir = Vector3.new(muzzle.X - pivotW.X, 0, muzzle.Z - pivotW.Z)
						if dir.Magnitude < 0.2 then dir = Vector3.new(0, 0, -1) else dir = dir.Unit end
						local breech
						if ePiv and ePiv:IsA("BasePart") then
							-- точка качания — проекция ElevationPivot на линию ствола
							local t = (ePiv.Position - muzzle):Dot(-dir)
							breech = muzzle - dir * math.max(t, 0.5)
						else
							breech = muzzle - dir * math.max(barrelLen, 2)
						end
						breech = Vector3.new(breech.X, muzzle.Y, breech.Z)
						local body = m:FindFirstChild("Body", true)
						local seatPos = seat.Position
						if body and body:IsA("Model") then
							seatPos = body:GetBoundingBox().Position
						elseif body and body:IsA("BasePart") then
							seatPos = body.Position
						end
						seat.CFrame = CFrame.lookAt(seatPos, seatPos + dir)
						seat.Transparency = 1
						seat:SetAttribute("FCHideRider", true)
						seat:SetAttribute("FCCam", 40)
						m:SetAttribute("_tp", pivotW)
						m:SetAttribute("_gb", breech)
						m:SetAttribute("_mz", muzzle)
						return
					end
				end
				local gun, spin = nil, nil
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("Model") and string.lower(d.Name) == "spinningbarrelsassets" then
						spin = d
					elseif d:IsA("BasePart") and string.find(string.lower(d.Name), "barrel", 1, true) then
						if not gun or d.Size.Magnitude > gun.Size.Magnitude then gun = d end
					end
				end
				-- прочие именованные башни (не БТР-kit): только разметка, без сдвига
				local boxCF = namedTurret:GetBoundingBox()
				local body2 = m:FindFirstChild("Body", true)
				local hullCF2 = (body2 and body2:IsA("Model") and select(1, body2:GetBoundingBox()))
					or (body2 and body2:IsA("BasePart") and body2.CFrame)
					or select(1, m:GetBoundingBox())
				local pivotW = boxCF.Position
				local function barrelish(d)
					local mx = math.max(d.Size.X, d.Size.Y, d.Size.Z)
					local mn = math.min(d.Size.X, d.Size.Y, d.Size.Z)
					return mx > 2.5 and mn > 0 and mx / mn > 3
				end
				for _, bag in ipairs(turretBags) do
					for _, d in ipairs(bag:GetDescendants()) do
						if d:IsA("BasePart") and d ~= gun then
							if barrelish(d) then
								d:SetAttribute("FCGun", true)
								if not gun or d.Size.Magnitude > gun.Size.Magnitude then gun = d end
							elseif math.max(d.Size.X, d.Size.Y, d.Size.Z) < 14 then
								d:SetAttribute("FCTurret", true)
							end
						end
					end
				end
				if spin then
					for _, d in ipairs(spin:GetDescendants()) do
						if d:IsA("BasePart") then
							d:SetAttribute("FCGun", true)
							d:SetAttribute("FCTurret", nil)
							if not gun or d.Size.Magnitude > gun.Size.Magnitude then gun = d end
						end
					end
				elseif gun then
					gun:SetAttribute("FCGun", true)
					gun:SetAttribute("FCTurret", nil)
				end
				local breech, muzzle = pivotW, pivotW + Vector3.new(0, 0, -4)
				if gun then
					local toT = pivotW - gun.Position
					local flat = Vector3.new(toT.X, 0, toT.Z)
					local half = math.max(gun.Size.X, gun.Size.Y, gun.Size.Z) * 0.48
					if flat.Magnitude > 0.3 then
						breech = gun.Position + flat.Unit * math.min(half, flat.Magnitude)
						muzzle = gun.Position - flat.Unit * math.min(half, flat.Magnitude)
					end
					breech = Vector3.new(breech.X, gun.Position.Y, breech.Z)
					muzzle = Vector3.new(muzzle.X, gun.Position.Y, muzzle.Z)
				end
				local fwdSeat = Vector3.new(muzzle.X - breech.X, 0, muzzle.Z - breech.Z)
				if fwdSeat.Magnitude < 0.3 then
					fwdSeat = Vector3.new(hullCF2.LookVector.X, 0, hullCF2.LookVector.Z)
				end
				if fwdSeat.Magnitude < 0.1 then fwdSeat = Vector3.new(0, 0, -1) else fwdSeat = fwdSeat.Unit end
				local bodySeat = m:FindFirstChild("Body", true) or m:FindFirstChild("Torso", true) or m:FindFirstChild("HULL", true)
				local seatPos = seat.Position
				if bodySeat and bodySeat:IsA("BasePart") then
					seatPos = bodySeat.Position
				elseif bodySeat and bodySeat:IsA("Model") then
					seatPos = bodySeat:GetBoundingBox().Position
				elseif hullCF2 then
					seatPos = hullCF2.Position
				end
				seat.CFrame = CFrame.lookAt(seatPos, seatPos + fwdSeat)
				seat.Transparency = 1
				seat:SetAttribute("FCHideRider", true)
				seat:SetAttribute("FCCam", 40)
				m:SetAttribute("_tp", pivotW)
				m:SetAttribute("_gb", breech)
				m:SetAttribute("_mz", muzzle)
				return
			end
			local aid = 0
			pcall(function() aid = m.SourceAssetId end)
			local turret, gun, hull, topY, hullLen = nil, nil, nil, -math.huge, 0
			local smallTurret, smallY, anyTurret, anyY = nil, -math.huge, nil, -math.huge
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") and d ~= seat then
					local s = d.Size
					local mx = math.max(s.X, s.Y, s.Z)
					local mn = math.min(s.X, s.Y, s.Z)
					local mid = s.X + s.Y + s.Z - mx - mn
					local chunky = mx > 5.5 and mx < 22 and mn > 2.2 and (hullLen == 0 or mx < hullLen - 1)
					-- для 03 башня — кусок ~18 студов; для 78 — маленькая высокая
					if chunky and d.Position.Y > anyY then
						anyTurret, anyY = d, d.Position.Y
					end
					if chunky and mx < 10 and d.Position.Y > smallY then
						smallTurret, smallY = d, d.Position.Y
					end
					-- ствол горизонтальный: длинный и не вертикальная антенна
					local flatish = mid >= mn * 0.7 or (s.Y < mx * 0.55)
					local barrel = flatish and ((mx > 12 and mn < 4 and mx / math.max(mn, 0.05) > 4)
						or (mx > 7 and mn < 1.2 and mx / math.max(mn, 0.05) > 5))
					if barrel and (not gun or mx > math.max(gun.Size.X, gun.Size.Y, gun.Size.Z)) then
						gun = d
					end
					if mx > hullLen and mn > 2 then
						hull, hullLen = d, mx
					end
				end
			end
			-- 78 (зелёный БТР): маленькая башня; 03/a2/807: самая высокая кучастая
			if aid == 104864064299726 and smallTurret then
				turret, topY = smallTurret, smallY
			elseif aid == 1207349073 and anyTurret then
				turret, topY = anyTurret, anyY
			elseif smallTurret and smallY > anyY - 1.0 and anyTurret
				and math.max(anyTurret.Size.X, anyTurret.Size.Y, anyTurret.Size.Z) < 10 then
				turret, topY = smallTurret, smallY
			else
				turret, topY = anyTurret, anyY
			end
			-- a2: посадить ствол в маску башни (не оторвать в сторону)
			if gun and turret then
				local toGun = gun.Position - turret.Position
				local flat = Vector3.new(toGun.X, 0, toGun.Z)
				local half = math.max(gun.Size.X, gun.Size.Y, gun.Size.Z) * 0.48
				local face = math.min(turret.Size.X, turret.Size.Y, turret.Size.Z) * 0.35
				local faceY = turret.Position.Y - math.min(turret.Size.Y, turret.Size.X, turret.Size.Z) * 0.08
				if flat.Magnitude < 0.4 then flat = Vector3.new(0, 0, -1) else flat = flat.Unit end
				local wantBreech = turret.Position + flat * face
				wantBreech = Vector3.new(wantBreech.X, faceY, wantBreech.Z)
				local nowBreech = gun.Position - flat * half
				gun.CFrame = gun.CFrame + (wantBreech - nowBreech)
			end
			local fwd = Vector3.new(0, 0, -1)
			if gun and turret then
				local rel = gun.Position - turret.Position
				fwd = Vector3.new(rel.X, 0, rel.Z)
			end
			if fwd.Magnitude < 1 then fwd = Vector3.new(0, 0, -1) end
			fwd = fwd.Unit
			local pos = seat.Position
			if hull then
				pos = hull.Position + Vector3.new(0, -hull.Size.Y * 0.05, 0)
				if turret then
					local toT = turret.Position - hull.Position
					toT = Vector3.new(toT.X, 0, toT.Z)
					if toT.Magnitude > 1 then
						pos = pos + toT.Unit * math.min(4, toT.Magnitude * 0.25)
					end
				end
			end
			seat.CFrame = CFrame.lookAt(pos, pos + fwd)
			seat.Transparency = 1
			seat:SetAttribute("FCHideRider", true)
			seat:SetAttribute("FCCam", 40)
			if not turret then return end
			local hullTop = hull and (hull.Position.Y + hull.Size.Y * 0.35) or (turret.Position.Y - turret.Size.Y * 0.45)
			local pivotW = Vector3.new(turret.Position.X, hullTop, turret.Position.Z)
			local breech = turret.Position
			if gun then
				local toT = turret.Position - gun.Position
				local flat = Vector3.new(toT.X, 0, toT.Z)
				local half = math.max(gun.Size.X, gun.Size.Y, gun.Size.Z) * 0.46
				if flat.Magnitude > 0.5 then
					breech = gun.Position + flat.Unit * math.min(half, flat.Magnitude)
				else
					breech = gun.Position
				end
				breech = Vector3.new(breech.X, gun.Position.Y, breech.Z)
			end
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") and d ~= seat and d ~= hull and d.Name ~= "Root" and d.Name ~= "Core" then
					local s = d.Size
					local mx = math.max(s.X, s.Y, s.Z)
					local flat = Vector3.new(d.Position.X - turret.Position.X, 0, d.Position.Z - turret.Position.Z).Magnitude
					local nearGun = gun and d ~= turret and (d.Position - gun.Position).Magnitude < 1.0 and mx < 4
					if d == gun or nearGun then
						d:SetAttribute("FCGun", true)
					elseif d == turret or (mx < 6.5 and flat < 6 and d.Position.Y > turret.Position.Y - 1.2) then
						d:SetAttribute("FCTurret", true)
					end
				end
			end
			m:SetAttribute("_tp", pivotW)
			m:SetAttribute("_gb", breech)
			local muzzle = gun and (gun.Position + (gun.Position - breech)) or breech
			m:SetAttribute("_mz", Vector3.new(muzzle.X, gun and gun.Position.Y or breech.Y, muzzle.Z))
		end
		if m:GetAttribute("FCTank") == true then
			fitTankSeat()
		end
		if not m.PrimaryPart then
			local rp0 = m:FindFirstChild("Root") -- у Танка 6 и Брэдли первой деталью шёл меш, а не Root
			local pp = (rp0 and rp0:IsA("BasePart")) and rp0 or m:FindFirstChildWhichIsA("BasePart", true)
			if pp then m.PrimaryPart = pp end
		end
		local core = m:FindFirstChild("Core")
		if not core and m.PrimaryPart then
			core = Instance.new("Part")
			core.Name = "Core"
			core.Size = Vector3.new(2, 2, 2)
			core.Transparency = 1
			core.Anchored = true
			core.CanCollide = false
			core.CanQuery = false
			core.CFrame = m:GetPivot()
			core.Parent = m
		end
		local root = m:FindFirstChild("Root")
		if not root and m.PrimaryPart then
			root = Instance.new("Part")
			root.Name = "Root"
			root.Size = Vector3.new(1, 1, 1)
			root.Transparency = 1
			root.Anchored = true
			root.CanCollide = false
			root.CanQuery = false
			-- перёд машины = куда смотрит водительское кресло; корень — внизу колёс,
			-- как у самолётов: сервер ставит корень ровно на землю
			local pv = m:GetBoundingBox().Position
			local minY = math.huge
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") and d.Transparency < 1 then
					local h = d.Size / 2
					local cf = d.CFrame
					local ey = math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z
					minY = math.min(minY, d.Position.Y - ey)
				end
			end
			if minY < math.huge then pv = Vector3.new(pv.X, minY, pv.Z) end
			local look = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z)
			local yawFix = m:GetAttribute("FCYawFix")
			if typeof(yawFix) == "number" and yawFix ~= 0 and look.Magnitude > 0.1 then
				look = CFrame.Angles(0, math.rad(yawFix), 0):VectorToWorldSpace(look.Unit)
			end
			if look.Magnitude > 0.1 then
				root.CFrame = CFrame.lookAt(pv, pv + look.Unit)
			else
				root.CFrame = m:GetPivot()
			end
			root.Parent = m
			m.PrimaryPart = root
		end
		if m:GetAttribute("FCTank") == true then
			local pv = m:GetPivot()
			local tp = m:GetAttribute("_tp")
			local gb = m:GetAttribute("_gb")
			if typeof(tp) == "Vector3" then
				m:SetAttribute("TurretPivot", pv:PointToObjectSpace(tp))
			end
			if typeof(gb) == "Vector3" then
				m:SetAttribute("GunBreech", pv:PointToObjectSpace(gb))
			end
			local mz = m:GetAttribute("_mz")
			if typeof(mz) == "Vector3" then
				m:SetAttribute("Muzzle", pv:PointToObjectSpace(mz))
			end
			m:SetAttribute("_tp", nil)
			m:SetAttribute("_gb", nil)
			m:SetAttribute("_mz", nil)
		end
		-- колёса: группа деталей + ось (в системе машины) — клиент их крутит
		pcall(function()
			-- чёрные шайбы-заглушки (не путать с RoadWheelTire у Т-90)
			for _, d in ipairs(m:GetDescendants()) do
				if d.Name == "RoadWheel" or d.Name == "TrackShoe" then d:Destroy() end
			end
			-- чистый танк: колёса и траки уже размечены, эвристики не нужны
			if m:GetAttribute("FCClean") == true then return end
			local rootCf = m:GetPivot()
			local groups, order = {}, {}
			local function groupOf(p)
				local a = p
				while a and a ~= m do
					if a.Parent and a.Parent.Name == "Wheels" then return a end
					a = a.Parent
				end
				-- слово целиком: «Trim» и «SteeringWheel» — это кузов и руль, не колёса
				local n = string.lower(p.Name)
				if string.find(n, "%f[%a]wheel") or string.find(n, "%f[%a]tire") or string.find(n, "%f[%a]tyre")
					or string.find(n, "%f[%a]rim") or string.find(n, "колес", 1, true) then
					local par = p.Parent
					local pn = par and string.lower(par.Name) or ""
					if par ~= m and par:IsA("Model") and (string.find(pn, "wheel", 1, true) or string.find(pn, "tire", 1, true)) then
						return par
					end
					return p
				end
				return nil
			end
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") and d ~= seat and d.Name ~= "Root" then
					local g = groupOf(d)
					if g then
						if not groups[g] then
							groups[g] = {}
							table.insert(order, g)
						end
						table.insert(groups[g], d)
					end
				end
			end
			-- танк: катки не называются wheel, их узнаём по размеру
			if #order == 0 and m:GetAttribute("FCTank") == true then
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("BasePart") and d ~= seat and d.Name ~= "Root" and d.Name ~= "Core" then
						local s = d.Size
						local mx = math.max(s.X, s.Y, s.Z)
						local mn = math.min(s.X, s.Y, s.Z)
						local mid = s.X + s.Y + s.Z - mx - mn
						local ball = mx >= 2.2 and mx <= 3.8 and mn > 0.5 and mx / mn < 1.35
						local disc = mx >= 3 and mx <= 6.5 and mn >= 0.4 and mn <= 2.4 and mx / math.max(mid, 0.05) < 1.45
						if ball or disc then
							groups[d] = { d }
							table.insert(order, d)
						end
					end
				end
			end
			-- отдельные детали-колёса, стоящие рядом, — одно колесо
			local wheels = {}
			for _, g in ipairs(order) do
				local lo, hi = Vector3.new(math.huge, math.huge, math.huge), -Vector3.new(math.huge, math.huge, math.huge)
				for _, p in ipairs(groups[g]) do
					local rel = rootCf:ToObjectSpace(p.CFrame)
					local h = p.Size / 2
					local ext = rel.RightVector:Abs() * h.X + rel.UpVector:Abs() * h.Y + rel.LookVector:Abs() * h.Z
					lo = lo:Min(rel.Position - ext)
					hi = hi:Max(rel.Position + ext)
				end
				local c = (lo + hi) / 2
				local merged = false
				for _, w in ipairs(wheels) do
					if (w.c - c).Magnitude < 1.5 then
						for _, p in ipairs(groups[g]) do table.insert(w.parts, p) end
						merged = true
						break
					end
				end
				if not merged then
					table.insert(wheels, { c = c, r = math.max(0.8, (hi.Y - lo.Y) / 2), parts = table.clone(groups[g]) })
				end
			end
			-- ось колеса = центр самой крупной детали (шина); крутим только соосные детали,
			-- подвеска и пружины остаются на месте
			local count = 0
			for _, w in ipairs(wheels) do
				local big, bigV = nil, -1
				for _, p in ipairs(w.parts) do
					local v = p.Size.X * p.Size.Y * p.Size.Z
					if v > bigV then big, bigV = p, v end
				end
				if not big then continue end
				local hub = rootCf:PointToObjectSpace(big.Position)
				local r = math.max(0.8, math.max(big.Size.X, big.Size.Y, big.Size.Z) / 2)
				-- колесо должно быть внизу машины, а не на крыше (запаска, мигалки)
				if hub.Y > r * 2.5 then continue end
				count += 1
				for _, p in ipairs(w.parts) do
					local pn = string.lower(p.Name)
					local plate = string.find(pn, "plate", 1, true) or string.find(pn, "license", 1, true)
						or string.find(pn, "номер", 1, true) or string.find(pn, "kenteken", 1, true)
						or string.find(pn, "numplate", 1, true)
					local thin = math.min(p.Size.X, p.Size.Y, p.Size.Z)
					local span = math.max(p.Size.X, p.Size.Y, p.Size.Z)
					local named = string.find(pn, "wheel", 1, true) or string.find(pn, "tire", 1, true)
						or string.find(pn, "tyre", 1, true) or string.find(pn, "колес", 1, true)
						or string.find(pn, "%f[%a]rim%f[%A]")
					-- большое отдельное колесо (монстр-трак АС6, шина 9 студов) крутим.
					-- общая сетка всех колёс сидит в центре и её не трогаем
					local disc = thin > 0.2 and span / thin < 3.2 and span <= 16
					local centered = math.abs(hub.X) < 3 and math.abs(hub.Z) < 4
					if plate or thin < 0.16 then continue end
					if span > 7 and not (named and disc and not centered) then continue end
					local d = rootCf:PointToObjectSpace(p.Position) - hub
					local coaxial = Vector2.new(d.Y, d.Z).Magnitude < r * 0.55 and math.abs(d.X) < r * 2
					if named or coaxial then
						p:SetAttribute("FCWheel", count)
						p:SetAttribute("FCWheelHub", hub)
						p:SetAttribute("FCWheelR", r)
					end
				end
			end
			-- БТР-70: его колёса — сетки, вложенные в невидимые детали, и на экран они не приходили.
			-- Ставим колёса из обычных деталей прямо в модель, сетки (если загрузятся) лягут поверх
			if string.find(string.lower(m.Name), "btr-70", 1, true) then
				local hull, big = nil, 0
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("BasePart") and d.Transparency < 0.5 and not d:GetAttribute("FCWheel") and d.Size.Magnitude > big then
						hull, big = d, d.Size.Magnitude
					end
				end
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("MeshPart") and d:GetAttribute("FCWheel") then d.Parent = m end -- из невидимых деталей наружу
				end
				if hull and big > 25 then
					local mid = rootCf:PointToObjectSpace(hull.Position)
					for _, z in ipairs({ -9.61, -3.61, 4.17, 10.17 }) do
						for _, side in ipairs({ -1, 1 }) do
							local hub = Vector3.new(mid.X + side * 4.92, mid.Y - 2.88, mid.Z + z)
							local id
							for _, d in ipairs(m:GetDescendants()) do
								local h = d:GetAttribute("FCWheelHub")
								if typeof(h) == "Vector3" and (h - hub).Magnitude < 1.6 then
									id, hub = d:GetAttribute("FCWheel"), h -- та же ось, что у родного колеса
									break
								end
							end
							if not id then
								count += 1
								id = count
							end
							local function disc(name, wide, dia, color, mat)
								local p = Instance.new("Part")
								p.Name, p.Shape = name, Enum.PartType.Cylinder -- ось цилиндра — X, поперёк машины
								p.Size, p.Color, p.Material = Vector3.new(wide, dia, dia), color, mat
								p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
								p.CFrame = rootCf * CFrame.new(hub)
								p.Parent = m
								return p
							end
							local set = {
								disc("BtrTyre", 1.64, 4.62, Color3.fromRGB(26, 26, 28), Enum.Material.SmoothPlastic),
								disc("BtrRim", 1.74, 2.7, Color3.fromRGB(74, 84, 52), Enum.Material.Metal),
								disc("BtrHub", 1.95, 1.1, Color3.fromRGB(50, 56, 38), Enum.Material.Metal),
							}
							for k = 1, 6 do -- болты по кругу: видно, что колесо крутится
								local bolt = disc("BtrBolt", 1.86, 0.34, Color3.fromRGB(34, 38, 28), Enum.Material.Metal)
								local a = k / 6 * math.pi * 2
								bolt.CFrame = rootCf * CFrame.new(hub) * CFrame.new(0, math.cos(a) * 0.92, math.sin(a) * 0.92)
								table.insert(set, bolt)
							end
							for _, p in ipairs(set) do
								p:SetAttribute("FCWheel", id)
								p:SetAttribute("FCWheelHub", hub)
								p:SetAttribute("FCWheelR", 2.35)
							end
						end
					end
					print("FlyCrash: БТР-70 — колёса из деталей поставлены")
				else
					warn("FlyCrash: БТР-70 — не нашёл корпус, колёса не поставлены")
				end
			end
			m:SetAttribute("FCWheelCount", count)
			-- чёрные катки-заглушки только если своих колёс/траков нет (не Tank 6 / Bradley)
			local needTrack = false
			if m:GetAttribute("FCTank") == true then
				local tid = 0
				pcall(function() tid = m.SourceAssetId end)
				local hasSide = m:FindFirstChild("LeftSideWheels", true) or m:FindFirstChild("RightSideWheels", true)
				local hasLink = m:FindFirstChild("TrackLink", true) ~= nil
				needTrack = count < 4 and tid ~= 6956692409 and tid ~= 76055078503396 and not hasSide and not hasLink
			end
			-- Tank 6 / Bradley: катки-шары без имени MeshPart — добить теги, если фильтр срезал
			do
				local tid = 0
				pcall(function() tid = m.SourceAssetId end)
				if (tid == 6956692409 or tid == 76055078503396) and count < 8 then
					for _, d in ipairs(m:GetDescendants()) do
						if d:IsA("BasePart") and not d:GetAttribute("FCWheel") then
							local s = d.Size
							local mx = math.max(s.X, s.Y, s.Z)
							local mn = math.min(s.X, s.Y, s.Z)
							local n = string.lower(d.Name)
							if d.Name == "TrackLink" then continue end
							local named = string.find(n, "wheel", 1, true) or string.find(n, "roller", 1, true)
								or string.find(n, "sprocket", 1, true)
							if named or (mx >= 2.5 and mx <= 4.2 and mn >= 2.2 and mx / mn < 1.4 and d.Position.Y < rootCf.Position.Y + 8) then
								count += 1
								local hub = rootCf:PointToObjectSpace(d.Position)
								d:SetAttribute("FCWheel", count)
								d:SetAttribute("FCWheelHub", hub)
								d:SetAttribute("FCWheelR", mx * 0.5)
							end
						end
					end
					m:SetAttribute("FCWheelCount", count)
				end
				-- гусеничные звенья TrackLink → бегущая гусеница (если ещё не размечены)
				if tid == 6956692409 or tid == 76055078503396 then
					local links = {}
					for _, d in ipairs(m:GetDescendants()) do
						if d:IsA("BasePart") and d.Name == "TrackLink" then
							table.insert(links, d)
						end
					end
					if #links > 0 and links[1]:GetAttribute("FCTrack") ~= true then
						local byX = {}
						for _, d in ipairs(links) do
							local o = rootCf:PointToObjectSpace(d.Position)
							local key = math.floor(o.X + 0.5)
							byX[key] = byX[key] or {}
							table.insert(byX[key], { d = d, o = o })
						end
						for _, side in pairs(byX) do
							if #side < 4 then continue end
							table.sort(side, function(a, b) return a.o.Z < b.o.Z end)
							local z0, z1 = side[1].o.Z, side[#side].o.Z
							local yAvg = 0
							for _, e in ipairs(side) do yAvg += e.o.Y end
							yAvg /= #side
							local xAvg = 0
							for _, e in ipairs(side) do xAvg += e.o.X end
							xAvg /= #side
							for _, e in ipairs(side) do
								local d = e.d
								d:SetAttribute("FCTrack", true)
								d:SetAttribute("FCTrackX", xAvg)
								d:SetAttribute("FCTrackY", yAvg)
								d:SetAttribute("FCTrackZ", e.o.Z)
								d:SetAttribute("FCTrackMin", z0)
								d:SetAttribute("FCTrackMax", z1)
							end
						end
					end
				end
			end
			if needTrack then
				local minV, maxV = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("BasePart") and d.Name ~= "Root" and d.Name ~= "Core" and not d:GetAttribute("FCGun") and not d:GetAttribute("FCTurret") then
						local h = d.Size / 2
						local c = d.CFrame
						for _, sx in ipairs({ -1, 1 }) do
							for _, sy in ipairs({ -1, 1 }) do
								for _, sz in ipairs({ -1, 1 }) do
									local o = rootCf:PointToObjectSpace(c:PointToWorldSpace(Vector3.new(sx * h.X, sy * h.Y, sz * h.Z)))
									minV = minV:Min(o)
									maxV = maxV:Max(o)
								end
							end
						end
					end
				end
				if minV.X < maxV.X and maxV.Z - minV.Z > 8 then
					local radius = 1.15
					local y = minV.Y + radius
					local z0, z1 = minV.Z + 2.2, maxV.Z - 2.2
					local span = math.max(4, z1 - z0)
					local nW, nS = 6, 14
					local function axle(x, z, wid)
						local p = Instance.new("Part")
						p.Name = "RoadWheel"
						p.Shape = Enum.PartType.Cylinder
						p.Size = Vector3.new(wid, radius * 2, radius * 2)
						p.Color = Color3.fromRGB(42, 40, 36)
						p.Material = Enum.Material.Metal
						p.Anchored = true
						p.CanCollide = false
						p.CanQuery = false
						p.CanTouch = false
						p.CFrame = rootCf * CFrame.new(x, y, z)
						p.Parent = m
						count += 1
						p:SetAttribute("FCWheel", count)
						p:SetAttribute("FCWheelHub", Vector3.new(x, y, z))
						p:SetAttribute("FCWheelR", radius)
					end
					local function shoe(x, z)
						local p = Instance.new("Part")
						p.Name = "TrackShoe"
						p.Size = Vector3.new(0.28, 0.55, span / nS * 0.82)
						p.Color = Color3.fromRGB(58, 54, 46)
						p.Material = Enum.Material.Metal
						p.Anchored = true
						p.CanCollide = false
						p.CanQuery = false
						p.CanTouch = false
						p.CFrame = rootCf * CFrame.new(x, minV.Y + 0.32, z)
						p.Parent = m
						p:SetAttribute("FCTrack", true)
						p:SetAttribute("FCTrackX", x)
						p:SetAttribute("FCTrackY", minV.Y + 0.32)
						p:SetAttribute("FCTrackZ", z)
						p:SetAttribute("FCTrackMin", z0)
						p:SetAttribute("FCTrackMax", z1)
					end
					for side = -1, 1, 2 do
						local x = (side < 0) and (minV.X - 0.15) or (maxV.X + 0.15)
						for i = 1, nW do
							axle(x, z0 + (i - 0.5) / nW * span, 0.7)
						end
						for i = 1, nS do
							shoe(x, z0 + (i - 0.5) / nS * span)
						end
					end
					m:SetAttribute("FCWheelCount", count)
				end
			end
		end)
		local lnCar = string.lower(m.Name)
		local function hasWord(words)
			for _, w in ipairs(words) do
				if string.find(lnCar, w, 1, true) then return true end
			end
			return false
		end
		local SPORT = { "jesko", "koenig", "ferrari", "lambo", "porsche", "mclaren", "bugatti", "mustang", "corvette", "supra", "gtr", "sport", "hyper", "huracan", "aventador", "camaro", "viper", "senna" }
		local POLICE = { "politie", "police", "полиц", "sheriff", "polizei", "cop", "interceptor", "skoda" } -- Skoda в гараже — польская POLICJA
		local EMERG = { "brandweer", "fire", "пожар", "feuerwehr", "ambu", "скор", "rescue", "medic" }
		local SLOW = { "jeep", "truck", "cyber", "suv", "van", "bus", "btr" }
		local tier, carLabel = 200, "АВТОМОБИЛЬ"
		if hasWord(SPORT) then
			tier, carLabel = 440, "АВТОМОБИЛЬ · СПОРТ"
		elseif hasWord(POLICE) then
			tier, carLabel = 310, "АВТОМОБИЛЬ · ПОЛИЦИЯ"
		elseif hasWord(EMERG) then
			tier, carLabel = 230, "АВТОМОБИЛЬ · СЛУЖБА"
		elseif string.find(lnCar, "btr", 1, true) then
			tier, carLabel = 140, "БТР"
		elseif m:GetAttribute("FCTank") == true or string.find(lnCar, "tank", 1, true) or string.find(lnCar, "танк", 1, true) then
			tier, carLabel = 120, "ТАНК"
		elseif hasWord(SLOW) or string.find(lnCar, "pickup", 1, true) or string.find(lnCar, "пикап", 1, true) then
			tier, carLabel = 170, "АВТОМОБИЛЬ"
		end
		local eng, siren = "CarRoad", nil
		if hasWord(SPORT) then
			eng = "CarSport"
		elseif hasWord(POLICE) then
			eng, siren = "CarRoad", "SirenPolice"
		elseif hasWord(EMERG) then
			eng, siren = "CarTruck", "SirenMedic"
		elseif string.find(lnCar, "pickup", 1, true) or string.find(lnCar, "пикап", 1, true) then
			eng = "CarPickup"
		elseif hasWord(SLOW) or string.find(lnCar, "btr", 1, true) or m:GetAttribute("FCTank") == true then
			eng = "CarTruck"
		end
		m:SetAttribute("FCEngineSound", eng)
		if siren then m:SetAttribute("FCSirenSound", siren) end
		local topSpeed = math.clamp(tier + (string.len(m.Name) * 13) % 17 - 8, 150, 470)
		local lightN = 0
		local beaconN = 0
		local function markBeacon(p)
			lightN += 1
			beaconN += 1
			local col = (beaconN % 2 == 0) and Color3.fromRGB(255, 30, 40) or Color3.fromRGB(30, 80, 255)
			p:SetAttribute("FCBeacon", true)
			local lamp = p:FindFirstChildOfClass("PointLight")
			if not lamp then
				lamp = Instance.new("PointLight")
				lamp.Parent = p
			end
			lamp.Brightness = 5
			lamp.Range = 26
			lamp.Color = col
			lamp.Enabled = false
		end
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "Root" and d.Name ~= "Core" then
				local dn = string.lower(d.Name)
				local pn = d.Parent and string.lower(d.Parent.Name) or ""
				if string.find(dn, "lightbar", 1, true) or string.find(dn, "beacon", 1, true) or string.find(dn, "siren", 1, true)
					or string.find(dn, "strobe", 1, true) or string.find(dn, "мигал", 1, true)
					or string.find(pn, "lightbar", 1, true) or string.find(pn, "beacon", 1, true) or string.find(pn, "siren", 1, true) then
					markBeacon(d)
				end
			elseif d:IsA("Sound") then
				local sn = string.lower(d.Name)
				if string.find(sn, "siren", 1, true) or string.find(sn, "wail", 1, true) or string.find(sn, "yelp", 1, true) then
					d.Name = "FCSiren"
					d.Looped = true
					d.RollOffMaxDistance = 280
					lightN += 1
				end
			end
		end
		if (hasWord(POLICE) or hasWord(EMERG)) and not m:FindFirstChild("Lightbar", true) then
			local boxCF, boxSize = m:GetBoundingBox()
			local roof = boxCF * CFrame.new(0, boxSize.Y * 0.5 + 0.35, 0)
			for i, color in ipairs({ Color3.fromRGB(40, 90, 255), Color3.fromRGB(255, 40, 40) }) do
				local bar = Instance.new("Part")
				bar.Name = "Lightbar"
				bar.Size = Vector3.new(0.85, 0.4, 1.1)
				bar.Material = Enum.Material.Neon
				bar.Color = color
				bar.Anchored = true
				bar.CanCollide = false
				bar.CanQuery = false
				bar.CanTouch = false
				bar.CFrame = roof * CFrame.new((i == 1 and -1 or 1) * 0.95, 0, 0)
				bar.Parent = m
				markBeacon(bar)
			end
		end
		local areas = {}
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") and p.Transparency < 0.35 and not p:GetAttribute("FCWheel") and not p:GetAttribute("FCBeacon")
				and p.Name ~= "Root" and p.Name ~= "Core" and not p:IsA("Seat") and not p:IsA("VehicleSeat") then
				local c = p.Color
				if (c.R + c.G + c.B) / 3 > 0.02 then
					local s = p.Size
					local key = c:ToHex()
					areas[key] = (areas[key] or 0) + s.X * s.Y + s.Y * s.Z + s.X * s.Z
				end
			end
		end
		local ranked = {}
		for k, a in pairs(areas) do table.insert(ranked, { k = k, a = a }) end
		table.sort(ranked, function(x, y) return x.a > y.a end)
		if ranked[1] then m:SetAttribute("FCPrimary", Color3.fromHex(ranked[1].k)) end
		if ranked[2] then m:SetAttribute("FCSecondary", Color3.fromHex(ranked[2].k)) end
		m:SetAttribute("FCHasLights", beaconN > 0 or hasWord(POLICE) or hasWord(EMERG))
		m:SetAttribute("FCClass", 1)
		local tank = m:GetAttribute("FCTank") == true
		-- цена в гараже: две простые машины бесплатно, остальное — за заработанное или угнать
		local carPrice = 400
		if string.find(lnCar, "lacetti", 1, true) or string.find(lnCar, "vaz", 1, true) or string.find(lnCar, "2107", 1, true) then
			carPrice = 0
		elseif string.find(lnCar, "jesko", 1, true) or string.find(lnCar, "koenig", 1, true) then
			carPrice = 5000
		elseif string.find(lnCar, "btr", 1, true) then
			carPrice = 4000
		elseif tank then
			carPrice = 6000
		elseif hasWord(SPORT) then
			carPrice = 2500
		elseif hasWord(POLICE) and not string.find(lnCar, "skoda", 1, true) then
			carPrice = 1200
		elseif hasWord(EMERG) then
			carPrice = 1000
		elseif hasWord(SLOW) then
			carPrice = 700
		end
		local routeBus = (string.find(lnCar, "sprinter", 1, true) or string.find(lnCar, "маршрут", 1, true)
			or string.find(lnCar, "газел", 1, true) or (string.find(lnCar, "bus", 1, true) and not string.find(lnCar, "airbus", 1, true)))
			and not hasWord(POLICE)
		local taxiCab = not routeBus and not hasWord(POLICE) and not hasWord(EMERG) and not tank
		if routeBus then
			carLabel = "МАРШРУТКА"
		elseif taxiCab then
			carLabel = "ТАКСИ"
		end
		m:SetAttribute("FCPolice", (hasWord(POLICE) or string.find(lnCar, "rijkswaterstaat", 1, true) ~= nil) or nil)
		m:SetAttribute("FCCategory", carLabel)
		m:SetAttribute("FCTaxi", routeBus and "route" or (taxiCab and "cab" or nil))
		m:SetAttribute("FCDescription", routeBus and "Маршрутка. Катайся по городу и дави зомби. S / LT — тормоз и задний ход, A — выйти."
			or ((tank and string.find(lnCar, "btr", 1, true)) and "БТР. Едет как машина. Правый стик крутит только башню. На планшете вверх — дуло вверх. Выстрел — кнопка ОГОНЬ или правый курок."
			or (tank and "Танк. Едет как машина. Правый стик крутит башню вместе со стволом. На планшете вверх — дуло вверх, вниз — вниз. Выстрел — кнопка ОГОНЬ или правый курок."
			or (string.find(lnCar, "btr", 1, true) and "Бронетранспортёр. Стоит на военной базе: угони из-под зомби."
			or (taxiCab and "Такси. Катайся по городу и дави зомби. S / LT — тормоз и задний ход, A — выйти."
			or "Давит зомби. S / LT — тормоз и задний ход. LB — мигалка, A — выйти.")))))
		m:SetAttribute("FCTopSpeed", topSpeed)
		m:SetAttribute("FCEngines", "1 × V8 twin-turbo")
		m:SetAttribute("FCFirstFlight", 2021)
		m:SetAttribute("FCPrice", carPrice)
		m:SetAttribute("FCCapacity", 1)
		m:SetAttribute("FCCar", true)
		m:SetAttribute("FCArmed", false)
		local ext = m:GetExtentsSize()
		m:SetAttribute("FCLength", math.max(8, math.max(ext.X, ext.Z)))
		m:SetAttribute("FCSpan", math.max(4, math.min(ext.X, ext.Z)))
		m:SetAttribute("FCHeight", math.max(3, ext.Y))
		m:SetAttribute("FCGearCount", 0)
		m:SetAttribute("FCPropCount", 0)
		if m:GetAttribute("FCCarHint") and not string.find(string.lower(m.Name), "jesko", 1, true) then
			local seats = 0
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("Seat") or d:IsA("VehicleSeat") then seats += 1 end
			end
			m:SetAttribute("FCEngines", "1 × ДВС")
			local cap = math.max(1, seats - 1)
			if routeBus then cap = math.max(cap, 10) end
			if taxiCab then cap = math.clamp(math.max(cap, 3), 3, 4) end
			m:SetAttribute("FCCapacity", cap)
		end
		-- в каждой машине минимум два места: если пассажирского нет, ставим рядом с водителем
		do
			local pilot = m:FindFirstChild("PilotSeat", true)
			local spare = false
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("Seat") and d ~= pilot then
					spare = true
					d.Disabled = false
				end
			end
			if pilot and not spare then
				local mid = pilot.CFrame:PointToObjectSpace(m:GetBoundingBox().Position).X
				local shift = math.clamp(math.abs(mid) * 2, 2.2, 4) * (mid < 0 and -1 or 1)
				local s = Instance.new("Seat")
				s.Name = "PassengerSeat"
				s.Size = Vector3.new(1.6, 0.4, 1.6)
				s.Transparency = 1
				s.Anchored = true
				s.CanCollide = false
				s.CastShadow = false
				s.CFrame = pilot.CFrame * CFrame.new(shift, 0, 0)
				s.Parent = pilot.Parent
			end
		end
		print("FlyCrash: «" .. m.Name .. "» готов как машина")
		return true
	end

	-- машины и самолёты, брошенные прямо в Workspace, забираем в ангар
	local WORLD = {
		Buildings = true, PassengerGate = true, SafeAirport = true, Hangar = true, Runway = true, RunwayMarkings = true,
		RunwayLights = true, Taxiways = true, Airport = true, HangarBuilding = true, Roads = true, Vegetation = true,
		Villages = true, City = true, Cottages = true, Zombies = true, Birds = true, Drones = true, Flights = true, WorldBounds = true,
		Traffic = true, ZombiesLive = true, TireTracks = true, Boats = true, CityAirport = true, MilitaryBase = true, MilitaryPark = true,
	}
	local DROP_WORDS = { "crown by carpenter", "school bus", "schoolbus", "cobalt", "chevrolet", "littlebird",
		"bmw m3" } -- BMW убрана из гаража, вместо неё Lacetti
	local SKIP_WORDS = { "boat", "катер", "лодк", "rocket", "ракет", "ship" }
	local PLANE_HINT = { "b738", "a380", "airbus", "boeing", "cessna", "embraer", "aircraft", "plane", "самол", "jet",
		"challenger", "atr 72", "atr72", "an-225", "mriya", "antonov", "phenom", "lockheed", "ac-130", "jh-7", "leopard",
		"737", "747", "free fly", "мрия" }
	local CAR_KEYS = { "lacetti", "vaz", "2107", "ford", " ka", "ka2", "btr-70", "military car" }
	local function nameIsHeli(lname)
		if string.find(lname, "helipad", 1, true) or string.find(lname, "littlebird", 1, true) then return false end
		return string.find(lname, "heli", 1, true) or string.find(lname, "chopper", 1, true)
			or string.find(lname, "вертол", 1, true)
	end
	local function looksLikeCar(model)
		return model:FindFirstChild("Wheels", true) ~= nil
			or model:FindFirstChild("DriveSeat", true) ~= nil
			or model:FindFirstChild("A-Chassis Tune", true) ~= nil
	end
	local function heliModel(model, lname)
		if nameIsHeli(lname) then return true end
		-- тормозной диск «Rotor» у машины — не вертолёт
		if looksLikeCar(model) then return false end
		for _, d in ipairs(model:GetDescendants()) do
			local n = string.lower(d.Name)
			if string.find(n, "rotor", 1, true) and not string.find(n, "brake", 1, true) then return true end
		end
		return false
	end
	local function namedCar(lname)
		for _, w in ipairs(CAR_KEYS) do
			if string.find(lname, w, 1, true) then return true end
		end
		return false
	end
	-- броня по SourceAssetId + новые модели из Studio
	local ARMOR_IDS = {
		[6956692409] = true, -- Tank 6
		[76055078503396] = true, -- Tank Bradley
		[7955949210] = true, -- БТР-152
		[104864064299726] = true, -- БТР-80
	}
	local DROP_ARMOR = {
		[16081024589] = true,
		[14269070888] = true,
		[1486640801] = true, -- EE-T2
		[1207349073] = true, -- старый мусор
		[4459096111] = true, -- Abrams / старый Tank 5 — заменён Т-90
	}
	-- рабочие: Tank 6, Bradley + FCClean (Т-90); остальное выкидываем
	local KEEP_ARMOR = {
		[6956692409] = true, -- Tank 6
		[76055078503396] = true, -- Tank Bradley
		[7955949210] = true, -- БТР-152
		[104864064299726] = true, -- БТР-80
	}
	local NO_TURRET = {}
	local function looksLikeTank(model)
		-- чистый танк из деталей (TankBuilder): всё размечено заранее
		if model:GetAttribute("FCClean") == true then return true end
		local id = 0
		pcall(function() id = model.SourceAssetId end)
		-- известные ассеты — танк даже если внутри есть Seat/VehicleSeat
		if ARMOR_IDS[id] then return true end
		local n = string.lower(model.Name)
		if string.find(n, "tank", 1, true) or string.find(n, "танк", 1, true)
			or string.find(n, "bradley", 1, true) or string.find(n, "abrams", 1, true)
			or string.find(n, "btr-152", 1, true) or string.find(n, "btr-80", 1, true) then
			return true
		end
		-- безымянная «Model» с креслом — скорее машина, не танк
		if model:FindFirstChildWhichIsA("VehicleSeat", true) or model:FindFirstChildWhichIsA("Seat", true) then
			return false
		end
		if n ~= "model" then return false end
		local rounds, discs, parts = 0, 0, 0
		local long, gun, turret = false, false, false
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				parts += 1
				local s = d.Size
				local mx = math.max(s.X, s.Y, s.Z)
				local mn = math.min(s.X, s.Y, s.Z)
				local mid = s.X + s.Y + s.Z - mx - mn
				if mx >= 2.2 and mx <= 3.8 and mn > 0.5 and mx / mn < 1.35 then
					rounds += 1
				end
				if mx >= 3 and mx <= 6.5 and mn >= 0.4 and mn <= 2.4 and mx / math.max(mid, 0.05) < 1.45 then
					discs += 1
				end
				if mx > 18 and mn > 2 then long = true end
				if (mx > 12 and mn < 4 and mx / math.max(mn, 0.05) > 4) or (mx > 6 and mn < 0.8 and mx / math.max(mn, 0.05) > 6) then
					gun = true
				end
				if mx > 6 and mx < 22 and mn > 2.5 then turret = true end
			end
		end
		if long and rounds >= 10 then return true end
		if long and discs >= 6 and parts < 220 then return true end
		if long and gun and turret and parts < 40 then return true end
		return false
	end
	local function cleanName(n)
		n = string.gsub(n, "[^\32-\126]", "")
		n = string.gsub(n, "[|/\\]+", " ")
		n = string.gsub(n, "%s+", " ")
		n = string.gsub(n, "^%s+", "")
		n = string.gsub(n, "%s+$", "")
		if #n > 32 then n = string.sub(n, 1, 32) end
		n = string.gsub(n, "%s+$", "")
		if n == "" or n == "Model" then n = "Car" end
		local base, k = n, 1
		while hangar:FindFirstChild(n) do
			k += 1
			n = base .. " " .. k
		end
		return n
	end
	local function carRoot(seat, top)
		local a = seat.Parent
		while a and a ~= top do
			if a:IsA("Model") and (a:FindFirstChild("Wheels") or a:FindFirstChild("Body") or a:FindFirstChild("A-Chassis Tune")) then
				return a
			end
			a = a.Parent
		end
		-- несколько машин в одной модели (скорая + пожарка) — каждая своя
		local best = nil
		local c = seat
		while c and c ~= top do
			local par = c.Parent
			if c:IsA("Model") and par then
				local seated = 0
				for _, ch in ipairs(par:GetChildren()) do
					if ch:IsA("Model") and ch:FindFirstChildWhichIsA("VehicleSeat", true) then seated += 1 end
				end
				if seated > 1 then best = c end
			end
			c = par
		end
		return best or top
	end
	-- и корень Workspace, и папка Hangar (машины туда могли положить руками)
	local candidates = {}
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and not WORLD[m.Name] then
			local ln0 = string.lower(m.Name)
			local planeish = false
			for _, w in ipairs(PLANE_HINT) do
				if string.find(ln0, w, 1, true) then planeish = true break end
			end
			if planeish or ln0 == "planekit" or ln0 == "paper planes" then
				-- пилоты-Humanoid мешали убрать самолёт с полосы
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("Humanoid") then d:Destroy() end
				end
				table.insert(candidates, { m, false })
			elseif not m:FindFirstChildOfClass("Humanoid") or looksLikeCar(m) then
				-- у Lacetti и Jesko внутри лежит служебный Humanoid «Shadow»: раньше из-за него
				-- машину принимали за персонажа и не забирали в гараж
				for _, d in ipairs(m:GetChildren()) do
					if d:IsA("Humanoid") then d:Destroy() end
				end
				table.insert(candidates, { m, false })
			end
		end
	end
	for _, m in ipairs(hangar:GetChildren()) do
		if m:IsA("Model") then table.insert(candidates, { m, true }) end
	end
	local stored = game:GetService("ServerStorage")
	for _, m in ipairs(stored:GetChildren()) do
		if m:IsA("Model") then
			local sn = string.lower(m.Name)
			if heliModel(m, sn) or namedCar(sn) then
				table.insert(candidates, { m, false })
			end
		end
	end
	for _, cand in ipairs(candidates) do
		local m, inHangar = cand[1], cand[2]
		if not m.Parent then continue end
		local ln = string.lower(m.Name)
		local skip = false
		for _, w in ipairs(DROP_WORDS) do
			if string.find(ln, w, 1, true) then skip = true break end
		end
		if skip then
			print("FlyCrash: убираю " .. m.Name)
			m:Destroy()
			continue
		end
		for _, w in ipairs(SKIP_WORDS) do
			if string.find(ln, w, 1, true) then skip = true break end
		end
		if skip or m:FindFirstChild("Boat", true) then continue end
		-- синие стрелки-маркеры A-Chassis (у фар) и прочие ручки редактора — в игре не нужны
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("HandleAdornment") or d:IsA("SelectionBox") or d:IsA("Handles") or d:IsA("ArcHandles") then
				d:Destroy()
			end
		end
		-- AC-130: пушки ганшипа торчат сбоку от фюзеляжа, «Regen» — кнопка-подставка из Toolbox
		if string.find(ln, "ac-130", 1, true) or string.find(ln, "lockheed", 1, true) then
			for _, d in ipairs(m:GetDescendants()) do
				if d.Parent and ((d.Name == "Ac130" and d:IsA("Model")) or (d.Name == "Regen" and d:IsA("BasePart"))) then
					d:Destroy()
				end
			end
		end
		do
			local id = 0
			pcall(function() id = m.SourceAssetId end)
			if DROP_ARMOR[id] then
				print("FlyCrash: убираю лишнюю броню " .. m.Name)
				m:Destroy()
				continue
			end
			-- грузовики: едут как авто, без крутящейся «башни»
			if id == 5928029766 then
				m.Name = "Army Truck"
				m:SetAttribute("FCCarHint", true)
			elseif id == 136525548432073 then
				m.Name = "Military Car"
				m:SetAttribute("FCCarHint", true)
			end
		end
		if looksLikeTank(m) then
			local id = 0
			pcall(function() id = m.SourceAssetId end)
			local clean = m:GetAttribute("FCClean") == true
			if not clean and not KEEP_ARMOR[id] then
				print("FlyCrash: убираю лишний танк «" .. m.Name .. "» id=" .. tostring(id))
				m:Destroy()
				continue
			end
			if clean then -- Т-90 / FCClean — имя как в файле
			elseif id == 76055078503396 then m.Name = "Tank Bradley"
			elseif id == 6956692409 then m.Name = "Tank 6"
			elseif id == 104864064299726 then m.Name = "BTR-80"
			elseif id == 7955949210 then m.Name = "BTR-152"
			else m.Name = "Tank" end
			m:SetAttribute("FCTank", true)
			m:SetAttribute("FCCarHint", true)
			if id == 76055078503396 then m:SetAttribute("FCYawFix", 90) end
			if NO_TURRET[id] then m:SetAttribute("FCNoTurret", true) end
			if not inHangar then
				m.Name = cleanName(m.Name)
				m.Parent = hangar
				print("FlyCrash: танк «" .. m.Name .. "» → ангар")
			end
			continue
		end
		local isPlane = false
		for _, w in ipairs(PLANE_HINT) do
			if string.find(ln, w, 1, true) then isPlane = true break end
		end
		if isPlane then
			-- плоская полупрозрачная подложка под моделью — не часть самолёта
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("Part") and d.Size.Y <= 1.2 and d.Size.X > 25 and d.Size.Z > 25 and d.Transparency >= 0.3 then
					d:Destroy()
				end
			end
			if string.find(ln, "a380", 1, true) and m:GetAttribute("NoseYaw") == nil then
				m:SetAttribute("NoseYaw", 180)
			end
			if not inHangar then
				m.Name = cleanName(m.Name)
				m.Parent = hangar
				print("FlyCrash: самолёт «" .. m.Name .. "» из Workspace → ангар")
			end
			continue
		end
		if heliModel(m, ln) then
			m:SetAttribute("FCHeli", true)
			if not inHangar then
				m.Name = cleanName(m.Name)
				m.Parent = hangar
				print("FlyCrash: вертолёт «" .. m.Name .. "» из Workspace → ангар")
			end
			continue
		end
		if namedCar(ln) then
			m:SetAttribute("FCCarHint", true)
			if string.find(ln, "btr-70", 1, true) then
				m:SetAttribute("FCTank", true)
			end
			if not inHangar then
				m.Name = cleanName(m.Name)
				m.Parent = hangar
				print("FlyCrash: машина «" .. m.Name .. "» → ангар")
			end
			continue
		end
		if inHangar then
			local ln2 = ln
			if string.find(ln2, "jesko", 1, true) or string.find(ln2, "koenig", 1, true) then continue end
			if not m:FindFirstChildWhichIsA("VehicleSeat", true) then continue end
			local namedPolice = string.find(ln2, "politie", 1, true) or string.find(ln2, "police", 1, true)
				or string.find(ln2, "полиц", 1, true) or string.find(ln2, "sheriff", 1, true)
				or string.find(ln2, "polizei", 1, true)
			local carish = namedPolice or m:FindFirstChild("A-Chassis Tune", true) ~= nil or m:FindFirstChild("DriveSeat", true) ~= nil
			if not carish then
				local ext = m:GetExtentsSize()
				carish = math.max(ext.X, ext.Z) < 70
			end
			if not carish then continue end
		end
		local roots, seen = {}, {}
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("VehicleSeat") then
				local r = carRoot(d, m)
				if not seen[r] then
					seen[r] = true
					table.insert(roots, r)
				end
			end
		end
		for _, r in ipairs(roots) do
			-- вложенные корни (машина внутри машины) не дробим
			local inner = false
			for _, o in ipairs(roots) do
				if o ~= r and r:IsDescendantOf(o) then inner = true break end
			end
			if not inner then
				r.Parent = nil
				r.Name = cleanName(r.Name)
				r:SetAttribute("FCCarHint", true)
				r.Parent = hangar
				print("FlyCrash: машина «" .. r.Name .. "» → ангар")
			end
		end
		-- в ангаре от «сборной» модели (скорая+пожарка, заправка с машиной) остаётся пустышка
		if inHangar and m.Parent == hangar and not m:GetAttribute("FCCarHint") then
			m:Destroy()
		end
	end
	for _, m in ipairs(buildings:GetChildren()) do
		if m:IsA("Model") then
			local ln = string.lower(m.Name)
			if string.find(ln, "jesko", 1, true) or string.find(ln, "koenig", 1, true) then
				m.Parent = hangar
				print("FlyCrash: вернул «" .. m.Name .. "» из Buildings в ангар")
			end
		end
	end

	for _, m in ipairs(hangar:GetChildren()) do
		if m:IsA("Model") then
			local ln = string.lower(m.Name)
			if string.find(ln, "старый", 1, true) then
				warn(("FlyCrash: «%s» убран из ангара"):format(m.Name))
				m:Destroy()
				continue
			end
			local banned = m:GetAttribute("FCIgnore") == true or m:GetAttribute("NotPlane") == true
			if not banned then
				for _, w in ipairs(NOT_PLANE) do
					if string.find(ln, w, 1, true) then banned = true break end
				end
			end
			if banned then
				warn(("FlyCrash: «%s» — это постройка, переношу в Buildings"):format(m.Name))
				m.Parent = buildings
				if string.find(ln, "mcdonald", 1, true) or string.find(ln, "макдон", 1, true) then
					local spot = Vector3.new(-420, 80, 380)
					local hit = workspace:Raycast(spot, Vector3.new(0, -200, 0))
					local y = hit and hit.Position.Y or 2
					m:PivotTo(CFrame.new(-420, y, 380) * CFrame.Angles(0, math.rad(-35), 0))
				end
				continue
			end
			if not nameIsHeli(ln) and looksLikeCar(m) then
				m:SetAttribute("FCHeli", nil)
			end
			local isHeli = m:GetAttribute("FCHeli") == true
			local isCar = not isHeli and (m:GetAttribute("FCCarHint") == true
				or string.find(ln, "lacetti", 1, true) or string.find(ln, "vaz", 1, true)
				or string.find(ln, "2107", 1, true) or string.find(ln, "ford", 1, true)
				or string.find(ln, "jesko", 1, true) or string.find(ln, "koenig", 1, true)
				or string.find(ln, "hypercar", 1, true) or string.find(ln, "supercar", 1, true)
				or string.find(ln, "cyber", 1, true) or string.find(ln, "jeep", 1, true)
				or string.find(ln, "mustang", 1, true) or string.find(ln, "suv", 1, true)
				or string.find(ln, "машин", 1, true)
				or string.find(ln, "politie", 1, true) or string.find(ln, "police", 1, true)
				or string.find(ln, "полиц", 1, true) or string.find(ln, "sheriff", 1, true)
				or string.find(ln, "polizei", 1, true) or string.find(ln, "%f[%a]cop%f[%A]"))
			local ok, res
			if isCar then
				ok, res = pcall(prepFlyingCar, m)
			else
				ok, res = pcall(prepPlane, m)
			end
			if (not ok or not res) and isCar then
				warn("FlyCrash: car prep failed (" .. tostring(res) .. "), last soft retry")
				ok, res = pcall(prepFlyingCar, m)
			end
			if ok and res then
				if m:GetAttribute("FCHeli") == true then
					m:SetAttribute("FCCategory", "ВЕРТОЛЁТ")
					m:SetAttribute("FCDescription", "Вертолёт: из ангара аэропорта или с военной базы.")
					m:SetAttribute("FCTopSpeed", 180)
					m:SetAttribute("FCPrice", 2500)
					m:SetAttribute("FCClass", 1)
					m:SetAttribute("FCCar", false)
					m:SetAttribute("FCBaseOnly", nil)
				end
				local lnPrep = string.lower(m.Name)
				if string.find(lnPrep, "jh-7", 1, true) or string.find(lnPrep, "flying leopard", 1, true)
					or (m:GetAttribute("FCArmed") == true and m:GetAttribute("FCCar") ~= true and m:GetAttribute("FCTank") ~= true) then
					m:SetAttribute("FCBaseOnly", true)
					m:SetAttribute("FCDescription", "На военной базе. Угони с площадки.")
				end
				m.Parent = hangarStore
				table.insert(planeNames, m.Name)
				if m:GetAttribute("FCCar") == true then table.insert(carNames, m.Name) end
			else
				warn("FlyCrash: не удалось подготовить модель " .. m.Name .. ": " .. tostring(res))
				m.Parent = buildings
			end
		elseif m:IsA("LuaSourceContainer") then
			m:Destroy()
		end
	end
	hangar:Destroy()
end
if #planeNames == 0 then error("FlyCrash: в папке Workspace > Hangar нет ни одной модели самолёта") end

-- если танк/БТР/JH-7 упали в Buildings из‑за prep — вернуть в ангар для военной базы
do
	local buildings = workspace:FindFirstChild("Buildings")
	if buildings then
		for _, m in ipairs(buildings:GetChildren()) do
			if m:IsA("Model") then
				local n = string.lower(m.Name)
				local want = m:GetAttribute("FCClean") == true or m:GetAttribute("FCTank") == true
					or string.find(n, "tank", 1, true) or string.find(n, "танк", 1, true)
					or string.find(n, "bradley", 1, true) or string.find(n, "btr", 1, true)
					or string.find(n, "jh-7", 1, true) or string.find(n, "helikopter", 1, true)
					or string.find(n, "heli", 1, true)
				if want and not hangarStore:FindFirstChild(m.Name) then
					m.Parent = hangarStore
					table.insert(planeNames, m.Name)
					if m:GetAttribute("FCCar") == true then table.insert(carNames, m.Name) end
					print("FlyCrash: спас для базы «" .. m.Name .. "» из Buildings")
				end
			end
		end
	end
end

-- убрать мусор из ангара; оставляем Т-90 (FCClean), Tank 6, Bradley, БТР
do
	local keepName = {
		["Tank 6"] = true, ["Tank Bradley"] = true,
		["Tank T-90"] = true, ["Tank T-90 Desert"] = true,
		["BTR-70"] = true, ["BTR-80"] = true, ["BTR-152"] = true,
	}
	for _, m in ipairs(hangarStore:GetChildren()) do
		local n = m.Name
		if m:GetAttribute("FCClean") == true then continue end
		local drop = n == "Tank 18" or n == "Tank 22" or n == "Tank 2" or n == "Tank 5" or n == "Abrams"
			or n == "M1 Abrams" or string.find(n, "EE-T2", 1, true)
			or (m:GetAttribute("FCTank") == true and m:GetAttribute("FCCar") ~= true and not keepName[n]
				and not string.find(string.lower(n), "btr", 1, true)
				and not string.find(string.lower(n), "t-90", 1, true)
				and not string.find(string.lower(n), "bradley", 1, true))
		if drop then
			print("FlyCrash: выкинул из ангара «" .. n .. "»")
			for i = #planeNames, 1, -1 do
				if planeNames[i] == n then table.remove(planeNames, i) end
			end
			for i = #carNames, 1, -1 do
				if carNames[i] == n then table.remove(carNames, i) end
			end
			m:Destroy()
		end
	end
end

-- подчистить полосу: самолёты/PlaneKit, которые не ушли в ангар
do
	local RW = { absX = 400, z0 = -50, z1 = 650 }
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") then
			local ln = string.lower(m.Name)
			local hit = ln == "planekit" or ln == "paper planes" or ln == "plane"
			if not hit then
				for _, w in ipairs({ "boeing", "airbus", "cessna", "embraer", "jh-7", "leopard", "b738", "a380", "phenom", "737", "747" }) do
					if string.find(ln, w, 1, true) then hit = true break end
				end
			end
			if hit then
				local ok, cf = pcall(function() return m:GetPivot() end)
				if ok and cf and math.abs(cf.Position.X) < RW.absX and cf.Position.Z > RW.z0 and cf.Position.Z < RW.z1 then
					print("FlyCrash: убираю с полосы «" .. m.Name .. "»")
					m:Destroy()
				end
			end
		end
	end
end

-- порядок в ленте: от дешёвых к дорогим
table.sort(planeNames, function(a, b)
	local pa = hangarStore[a]:GetAttribute("FCPrice") or 0
	local pb = hangarStore[b]:GetAttribute("FCPrice") or 0
	if pa == pb then
		local la, lb = string.find(string.lower(a), "lacetti", 1, true) ~= nil, string.find(string.lower(b), "lacetti", 1, true) ~= nil
		if la ~= lb then return la end -- Lacetti первая в списке машин
		return a < b
	end
	return pa < pb
end)
Net:SetAttribute("Planes", table.concat(planeNames, "|"))
Net:SetAttribute("Cars", table.concat(carNames, "|"))
do
	local found = false
	for _, n in ipairs(carNames) do if string.find(string.lower(n), "lacetti", 1, true) then found = true end end
	if found then print("FlyCrash: Lacetti в гараже") else warn("FlyCrash: Lacetti не попала в гараж — причина в предупреждениях выше") end
end
print(("FlyCrash: в ангаре самолётов %d, машин %d"):format(#planeNames - #carNames, #carNames))
Net:SetAttribute("SafeVS", math.floor(CFG.HARD_LANDING_VY * Shared.ALT * 0.8)) -- с запасом

local function priceOf(name)
	local m = hangarStore:FindFirstChild(name)
	return m and (m:GetAttribute("FCPrice") or 0) or math.huge
end

---------------------------------------------------------------- ПТИЦЫ И ДРОНЫ (свои модели)
local function prepProps(folderName, targetSize)
	local list = {}
	local f = workspace:FindFirstChild(folderName)
	if not f then return list end
	for _, m in ipairs(f:GetChildren()) do
		if m:IsA("Model") or m:IsA("BasePart") then
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("LuaSourceContainer") then d:Destroy() end
			end
			local parts = {}
			if m:IsA("BasePart") then table.insert(parts, m) end
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then table.insert(parts, d) end
			end
			for _, p in ipairs(parts) do
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
			end
			if m:IsA("Model") then
				local ext = m:GetExtentsSize()
				local mx = math.max(ext.X, ext.Y, ext.Z)
				if mx > 0 then
					pcall(function() m:ScaleTo(m:GetScale() * targetSize / mx) end)
				end
			end
			m.Parent = ServerStorage
			table.insert(list, m)
		end
	end
	f:Destroy()
	return list
end
local birdModels = prepProps("Birds", 5)
local droneModels = prepProps("Drones", 5)

---------------------------------------------------------------- ДЕНЬГИ И СОХРАНЕНИЯ
local store = nil
pcall(function() store = DataStoreService:GetDataStore("FlyCrash_v1") end)
local topStore = nil
pcall(function() topStore = DataStoreService:GetOrderedDataStore("FlyCrash_TopRescued_v1") end)
local pdata = {} -- [player] = { owned = { [name] = true } }
local saveBusy, saveAgain = {}, {} -- [userId]: идёт запись / нужна ещё одна после неё

-- OutbreakServer выводит пассажиров из самолёта к терминалу убежища
local disembarkEvent = Instance.new("BindableEvent")
disembarkEvent.Name = "FlyCrashDisembark"
disembarkEvent.Parent = ServerStorage
-- события для NPC-трафика: ("PlaneCrash", позиция)
local gameEvents = Instance.new("BindableEvent")
gameEvents.Name = "GameEvents"
gameEvents.Parent = ServerStorage

local function moneyValue(p)
	local ls = p:FindFirstChild("leaderstats")
	return ls and ls:FindFirstChild("Деньги")
end

local function addMoney(p, amount, reason)
	local m = p and moneyValue(p)
	if not m then return end
	m.Value += amount
	-- клиент покажет крупное «+$» с монетками
	if amount > 0 and reason and p.Parent then
		HangarEvent:FireClient(p, "reward", amount, reason)
	end
end

local function showSpend(p, amount, reason)
	amount = math.floor(tonumber(amount) or 0)
	if amount > 0 and p and p.Parent then
		HangarEvent:FireClient(p, "spend", amount, reason or "Покупка")
	end
end

local function addZombieKills(p, n)
	local ls = p and p:FindFirstChild("leaderstats")
	local zk = ls and ls:FindFirstChild("Зомби")
	if zk and n > 0 then zk.Value += n end
end

do
	local boatKills = Instance.new("BindableEvent")
	boatKills.Name = "FlyCrashBoatKill"
	boatKills.Parent = ServerStorage
	boatKills.Event:Connect(function(p, n)
		n = math.floor(tonumber(n) or 0)
		if n < 1 or typeof(p) ~= "Instance" or not p:IsA("Player") then return end
		addZombieKills(p, n)
		addMoney(p, CFG.ZOMBIE_REWARD * n, "Катер")
	end)
end

local function publishOwned(p)
	local d = pdata[p]
	if not d then return end
	local list = {}
	for n in pairs(d.owned) do table.insert(list, n) end
	p:SetAttribute("Owned", table.concat(list, "|"))
end

-- Замок сессии: пока игрок на сервере A, в записи лежит lk = { j = JobId, t = время }.
-- Сервер B при входе ждёт, пока A допишет и снимет замок, иначе прочитал бы старую сумку и деньги.
local SAVE_LOCK = { STALE = 300, WAIT = 16 } -- замок старше STALE сек — сервер умер; дольше WAIT сек не ждём
local function readSave(p)
	local key, uid = "p_" .. p.UserId, p.UserId
	local t0 = os.clock()
	while saveBusy[uid] and os.clock() - t0 < 15 do task.wait(0.2) end -- перезашёл на этот же сервер: дождаться записи при выходе
	for try = 1, 30 do
		local seen, busy = nil, false
		local force = os.clock() - t0 > SAVE_LOCK.WAIT
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old)
				seen, busy = old, false
				if type(old) ~= "table" then return nil end -- новый игрок: записи нет, создаст первое сохранение
				local lk = type(old.lk) == "table" and old.lk or nil
				if lk and lk.j ~= game.JobId and os.time() - (tonumber(lk.t) or 0) < SAVE_LOCK.STALE and not force then
					busy = true
					return nil
				end
				old.lk = { j = game.JobId, t = os.time() }
				return old
			end)
		end)
		if ok and not busy then return true, type(seen) == "table" and seen or nil end
		if not ok then warn("FlyCrash: чтение сохранения " .. p.Name .. ": " .. tostring(err)) end
		if not p.Parent then return false end
		if not ok and try >= 4 then return false end
		task.wait(ok and 2 or try)
	end
	return false
end

local function loadPlayer(p)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = p
	local m = Instance.new("IntValue")
	m.Name = "Деньги"
	m.Parent = ls

	local saved = nil
	local noSave = store ~= nil -- сохранение не прочиталось: не затираем его пустым
	if store then
		local ok, res = readSave(p)
		if ok then
			saved = res
			noSave = false
		end
		if ok and not p.Parent then -- ушёл, пока читали: снять свой замок, иначе следующий вход будет ждать
			pcall(function()
				store:UpdateAsync("p_" .. p.UserId, function(old)
					if type(old) ~= "table" or type(old.lk) ~= "table" or old.lk.j ~= game.JobId then return nil end
					old.lk = nil
					return old
				end)
			end)
			return
		end
	end
	local rescued = Instance.new("IntValue")
	rescued.Name = "Спасено"
	rescued.Value = (saved and saved.rescued) or 0
	rescued.Parent = ls
	local zk = Instance.new("IntValue")
	zk.Name = "Зомби"
	zk.Value = (saved and saved.zombies) or 0
	zk.Parent = ls
	m.Value = (saved and saved.money) or CFG.START_MONEY
	local owned = {}
	if saved and saved.owned then
		for _, n in ipairs(saved.owned) do owned[n] = true end
	end
	for _, n in ipairs(planeNames) do
		if priceOf(n) <= 0 then owned[n] = true end
	end
	local used = {}
	if saved and saved.codes then
		for _, c in ipairs(saved.codes) do used[c] = true end
	end
	-- дома: { l = этажей, lot = участок, cars = машины }. В старых сохранениях был один дом
	local homes = {}
	local list = saved and saved.homes
	if type(list) ~= "table" or #list == 0 then
		list = saved and tonumber(saved.house) and { { l = saved.house, lot = saved.lot, cars = saved.cars } } or {}
	end
	for _, h in ipairs(list) do
		if type(h) == "table" and #homes < 4 then
			local cars = {}
			for _, c in ipairs(type(h.cars) == "table" and h.cars or {}) do
				if type(c) == "table" and type(c.n) == "string" and #cars < 3 then table.insert(cars, c) end
			end
			table.insert(homes, { l = tonumber(h.l) or 2, lot = tonumber(h.lot), shut = h.shut == true or nil, cars = cars })
		end
	end
	local mupIn = type(saved) == "table" and type(saved.mup) == "table" and saved.mup or {}
	pdata[p] = { owned = owned, used = used, homes = homes, permits = math.clamp(saved and tonumber(saved.permits) or 0, 0, 2), bank = math.max(0, math.floor(saved and tonumber(saved.bank) or 0)), noSave = noSave,
		mup = {
			res = math.max(0, math.floor(tonumber(mupIn.res) or 0)),
			citizen = mupIn.citizen == true,
			passport = mupIn.passport == true,
			nudged = mupIn.nudged == true or nil,
		} }
	publishOwned(p)
	if p.Parent then Shop.load(p, saved and saved.inv) end -- старые сохранения без inv: пустая сумка
end

-- Поля, которые пишет этот сервер. Всё остальное в записи (например, поля будущих версий) сохраняется как было.
local SAVE_FIELDS = { "money", "owned", "rescued", "zombies", "codes", "homes", "permits", "bank", "house", "lot", "cars", "mup" }
local function writeSave(p, final)
	local d = pdata[p]
	local m = moneyValue(p)
	if not store or not d or not m or d.noSave then return end
	local list = {}
	for n in pairs(d.owned) do table.insert(list, n) end
	local r = p:FindFirstChild("leaderstats") and p.leaderstats:FindFirstChild("Спасено")
	local zk = p:FindFirstChild("leaderstats") and p.leaderstats:FindFirstChild("Зомби")
	local codes = {}
	for c in pairs(d.used or {}) do table.insert(codes, c) end
	local h1 = d.homes[1] or {} -- первый дом пишем и по-старому: его поймут ещё не обновлённые серверы
	-- снимок берём сразу и целиком: деньги и сумка всегда из одного и того же мгновения
	local data = { money = m.Value, owned = list, rescued = r and r.Value or 0,
		zombies = zk and zk.Value or 0, codes = codes, homes = d.homes, permits = d.permits, bank = d.bank,
		house = h1.l, lot = h1.lot, cars = h1.cars, mup = d.mup }
	local inv = Shop.dump(p) -- nil: сумка не загрузилась, старое поле inv не трогаем
	local ok, err = pcall(function()
		store:UpdateAsync("p_" .. p.UserId, function(old)
			old = type(old) == "table" and old or {}
			local lk = type(old.lk) == "table" and old.lk or nil
			if lk and lk.j ~= game.JobId and os.time() - (tonumber(lk.t) or 0) < SAVE_LOCK.STALE then
				return nil -- игрока уже ведёт другой сервер: его данные новее, не затираем
			end
			for _, k in ipairs(SAVE_FIELDS) do old[k] = data[k] end
			if inv then old.inv = inv end
			old.lk = not final and { j = game.JobId, t = os.time() } or nil -- при выходе замок снимаем
			return old
		end)
	end)
	if not ok then warn("FlyCrash: сохранение " .. p.Name .. " не записалось: " .. tostring(err)) end
	if topStore and r and r.Value > 0 then
		pcall(function() topStore:SetAsync(tostring(p.UserId), r.Value) end)
	end
end

-- final = true: игрок уходит или сервер закрывается (дождаться текущей записи и снять замок)
local function savePlayer(p, final)
	local uid = p.UserId
	if saveBusy[uid] then
		if not final then saveAgain[uid] = true return end
		while saveBusy[uid] do task.wait(0.1) end
	end
	saveBusy[uid] = true
	repeat
		saveAgain[uid] = nil
		writeSave(p, final == true)
	until final or not saveAgain[uid]
	saveBusy[uid] = nil
end

Shop.bind({
	money = moneyValue,
	save = function(p) savePlayer(p) end,
	toast = function(p, text) HangarEvent:FireClient(p, "toast", text) end,
	spend = function(p, amount, reason) showSpend(p, amount, reason) end,
	cart = function(p, name, extra) HangarEvent:FireClient(p, "cart", name, extra) end,
})

---------------------------------------------------------------- ЛУЧШИЕ ПИЛОТЫ
-- общий рейтинг по спасённым пассажирам. В Studio без доступа к API видно только тех, кто на сервере.
local topSaved = {} -- [userId] = спасено (из OrderedDataStore)
local nameCache = {}
local function nameOf(uid)
	local p = Players:GetPlayerByUserId(uid)
	if p then return p.DisplayName end
	if nameCache[uid] then return nameCache[uid] end
	local ok, n = pcall(function() return Players:GetNameFromUserIdAsync(uid) end)
	nameCache[uid] = ok and n or ("Пилот " .. uid)
	return nameCache[uid]
end
local function refreshTop(fetch)
	if fetch and topStore then
		local ok, page = pcall(function()
			return topStore:GetSortedAsync(false, 10):GetCurrentPage()
		end)
		if ok and page then
			topSaved = {}
			for _, row in ipairs(page) do
				local uid = tonumber(row.key)
				if uid then topSaved[uid] = row.value end
			end
		end
	end
	local merged = {}
	for uid, v in pairs(topSaved) do merged[uid] = v end
	for _, p in ipairs(Players:GetPlayers()) do
		local r = p:FindFirstChild("leaderstats") and p.leaderstats:FindFirstChild("Спасено")
		if r and r.Value > 0 then merged[p.UserId] = math.max(merged[p.UserId] or 0, r.Value) end
	end
	local rows = {}
	for uid, v in pairs(merged) do table.insert(rows, { uid = uid, v = v }) end
	table.sort(rows, function(a, b) return a.v > b.v end)
	local lines = {}
	for i = 1, math.min(10, #rows) do
		local name = string.gsub(nameOf(rows[i].uid), "[\t\n]", " ")
		table.insert(lines, name .. "\t" .. rows[i].v)
	end
	Net:SetAttribute("TopPilots", table.concat(lines, "\n"))
end
task.spawn(function()
	task.wait(5)
	while true do
		refreshTop(true)
		task.wait(60)
	end
end)

---------------------------------------------------------------- ЗВУКИ
-- ID проставляет tools/upload_sounds.py после загрузки mp3 на аккаунт Roblox.
-- Пустая строка = звука нет, игра просто молчит в этом месте.
local SOUND_IDS = {
	Stewardess = "rbxassetid://121784571097085", -- голос стюардессы, пока садятся пассажиры
	EngineJet = "rbxassetid://133347328290092", -- airbus-a340, летящий реактивный
	EngineSmall = "rbxassetid://111912954034768", -- маленький винтовой в полёте
	EngineMed = "rbxassetid://94932454969876", -- средний винтовой в полёте
	TakeoffJet = "rbxassetid://75997057137897",
	TakeoffSmall = "rbxassetid://128625232873915",
	TakeoffMed = "rbxassetid://136235727980961",
	EngineStart = "rbxassetid://137116720999737",
	Zombies = "rbxassetid://140621423643354",
	PullUp = "rbxassetid://101982921757187",
	Pilots = "rbxassetid://112418237793900",
	Geese = "rbxassetid://99737111781406",
	Drone = "rbxassetid://101467757543907",
	EngineFail = "rbxassetid://115477595198682",
	Landing = "rbxassetid://101810991514557",
	Music = "rbxassetid://0",
	Music2 = "rbxassetid://0",
	Music3 = "rbxassetid://0",
	Music4 = "rbxassetid://0",
	Music5 = "rbxassetid://0",
	Music6 = "rbxassetid://102851972467915", -- Orque Te Vas
	Music7 = "rbxassetid://106077155793244", -- taxi
	Music8 = "rbxassetid://76204783132845", -- sad
	Music9 = "rbxassetid://87186363684265", -- Игла, минус
	Music10 = "rbxassetid://74940010540350", -- Новые люди, минус
	Music11 = "rbxassetid://0",
	Music12 = "rbxassetid://0",
	Music13 = "rbxassetid://0",
	Music14 = "rbxassetid://0",
	Music15 = "rbxassetid://0",
	Music16 = "rbxassetid://0",
	Music17 = "rbxassetid://0",
	Music18 = "rbxassetid://0",
	Music19 = "rbxassetid://0",
	Music20 = "rbxassetid://0",
	Music21 = "rbxassetid://0",
	CarRoad = "rbxassetid://91167514599303", -- шум машины по трассе
	CarSport = "rbxassetid://108779976442469", -- supra
	CarTruck = "rbxassetid://139563651855275", -- грузовик
	CarPickup = "rbxassetid://126633963863237", -- пикап
	SirenPolice = "rbxassetid://101412813528600", -- своя сирена WTS_police_siren (старая заблокирована модерацией)
	SirenMedic = "rbxassetid://75312158102717", -- своя двухтонка WTS_ambulance_siren (старая заблокирована модерацией)
}

local SoundLib = ReplicatedStorage:FindFirstChild("FlyCrashSounds")
for name, id in pairs(SOUND_IDS) do
	if id ~= "" then
		local s = SoundLib and SoundLib:FindFirstChild(name)
		if not s and SoundLib then
			s = Instance.new("Sound")
			s.Name = name
			s.Volume = 0.85
			s.Parent = SoundLib
		end
		if s then
			s.SoundId = id
			-- фон вполовину тише игровых звуков (0.85 → 0.425)
			if string.sub(name, 1, 5) == "Music" then
				s.Volume = 0.425
				s.Looped = true
			end
		end
	end
end

-- Звуки не качаются при входе: настоящие номера лежат на сервере, а в ReplicatedStorage — пустышки
-- с атрибутом SndId. Файл скачивается, только когда звук действительно включили.
local function muteUntilUsed(s)
	if s:IsA("Sound") and s.SoundId ~= "" then
		s:SetAttribute("SndId", s.SoundId)
		s.SoundId = ""
	end
end
local SoundBank = Instance.new("Folder")
SoundBank.Name = "FlyCrashSoundBank"
SoundBank.Parent = ServerStorage
if SoundLib then
	local tower = SoundLib:FindFirstChild("Tower") -- запись диспетчеров убрана совсем
	if tower then tower:Destroy() end
	for _, s in ipairs(SoundLib:GetChildren()) do
		s:Clone().Parent = SoundBank
		muteUntilUsed(s)
	end
end
local function muteModel(m)
	for _, d in ipairs(m:GetDescendants()) do muteUntilUsed(d) end
end
for _, m in ipairs(hangarStore:GetChildren()) do muteModel(m) end
hangarStore.ChildAdded:Connect(function(m) task.defer(muteModel, m) end)

local function getSound(name)
	local snd = SoundBank:FindFirstChild(name)
	if snd and snd:IsA("Sound") and snd.SoundId ~= "" and snd.SoundId ~= "rbxassetid://0" then return snd end
	return nil
end

-- jet / small / med: винты есть только у винтовых; класс 1 — маленький
local function planeVoice(plane)
	local props = plane:GetAttribute("FCPropCount") or 0
	local class = plane:GetAttribute("FCClass") or 2
	local eng = string.lower(tostring(plane:GetAttribute("FCEngines") or ""))
	local prop = props > 0 or string.find(eng, "винт", 1, true) or string.find(eng, "порш", 1, true)
	if not prop then return "Jet" end
	if class <= 1 then return "Small" end
	return "Med"
end

local function playSound(name, parent, looped)
	local snd = getSound(name)
	if not snd or not parent then return nil end
	local c = snd:Clone()
	c.RollOffMinDistance = math.max(c.RollOffMinDistance, 40)
	c.Looped = looped == true
	c.Parent = parent
	c:Play()
	if not looped then
		c.Ended:Connect(function()
			if c.Parent then c:Destroy() end
		end)
		Debris:AddItem(c, 90)
	end
	return c
end

local debrisFolder = Instance.new("Folder")
debrisFolder.Name = "FlyCrashDebris"
debrisFolder.Parent = workspace

local flightsFolder = Instance.new("Folder")
flightsFolder.Name = "Flights"
flightsFolder.Parent = workspace

local function playSoundAt(name, pos)
	if not getSound(name) then return end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = pos
	p.Parent = debrisFolder
	playSound(name, p)
	Debris:AddItem(p, 15)
end

local function boom(pos, size)
	playSoundAt("Explosion", pos)
	local ex = Instance.new("Explosion")
	ex.ExplosionType = Enum.ExplosionType.NoCraters -- землю не рвём
	ex.Position = pos
	ex.BlastRadius = size or 8
	ex.BlastPressure = 0
	ex.DestroyJointRadiusPercent = 0
	ex.Parent = workspace
end

---------------------------------------------------------------- ПОГОДА
local savedLighting = {
	ClockTime = Lighting.ClockTime,
	Brightness = Lighting.Brightness,
	FogEnd = Lighting.FogEnd,
	FogStart = Lighting.FogStart,
	FogColor = Lighting.FogColor,
}
local weatherToken = 0
local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
local savedAtmo = atmo and { Density = atmo.Density, Haze = atmo.Haze, Color = atmo.Color } or nil
local function restoreWeather()
	workspace:SetAttribute("FCStorm", nil)
	for k, v in pairs(savedLighting) do
		Lighting[k] = v
	end
	atmo = atmo or Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo and savedAtmo then
		for k, v in pairs(savedAtmo) do atmo[k] = v end
	end
end

---------------------------------------------------------------- ДЕНЬ И НОЧЬ: день 12 минут, ночь 3
-- Время лежит в savedLighting: гроза на время красит небо по-своему и потом возвращает отсюда.
task.spawn(function()
	local DAY, NIGHT = 12 * 60, 3 * 60 -- секунд от рассвета (6:00) до заката (18:00) и обратно
	local function mix(a, b, k) return a:Lerp(b, k) end
	local t = 13 -- игра начинается днём
	while not savedAtmo and os.clock() < 20 do
		atmo = atmo or Lighting:FindFirstChildOfClass("Atmosphere")
		savedAtmo = atmo and { Density = atmo.Density, Haze = atmo.Haze, Color = atmo.Color } or nil
		task.wait(0.5)
	end
	local dayColor, dayDecay = savedAtmo and savedAtmo.Color, atmo and atmo.Decay
	local dayFog, dayBright, dayOut = savedLighting.FogColor, savedLighting.Brightness, Lighting.OutdoorAmbient
	local last, shown, warned = os.clock(), nil, false
	while true do
		task.wait(0.25)
		local now = os.clock()
		local light = t >= 6 and t < 18
		t = (t + (now - last) * 12 / (light and DAY or NIGHT)) % 24
		last = now
		-- k: 0 — день, 1 — ночь, между ними сумерки
		local k = t > 12 and math.clamp((t - 17.4) / 1.2, 0, 1) or math.clamp((6.6 - t) / 1.2, 0, 1)
		savedLighting.ClockTime = t
		savedLighting.Brightness = dayBright + (1.4 - dayBright) * k
		savedLighting.FogColor = mix(dayFog, Color3.fromRGB(26, 34, 58), k)
		savedLighting.OutdoorAmbient = mix(dayOut, Color3.fromRGB(84, 92, 126), k)
		if savedAtmo then savedAtmo.Color = mix(dayColor, Color3.fromRGB(34, 42, 70), k) end
		if atmo and dayDecay then atmo.Decay = mix(dayDecay, Color3.fromRGB(22, 28, 50), k) end
		if workspace:GetAttribute("FCStorm") ~= true then
			for _, n in ipairs({ "ClockTime", "Brightness", "FogColor", "OutdoorAmbient" }) do Lighting[n] = savedLighting[n] end
			if atmo and savedAtmo then atmo.Color = savedAtmo.Color end
		end
		local night = k >= 0.5
		if workspace:GetAttribute("FCNight") ~= night then workspace:SetAttribute("FCNight", night) end -- с первого шага: днём зомби нет
		-- для часов на экране: время суток и сколько секунд до заката или рассвета
		local left = light and (18 - t) * DAY / 12 or (6 - t) % 24 * NIGHT / 12
		if math.ceil(left) ~= shown then
			shown = math.ceil(left)
			workspace:SetAttribute("FCTime", t)
			workspace:SetAttribute("FCTimeLeft", shown)
		end
		if light and left <= 60 and not warned then
			warned = true
			workspace:SetAttribute("FCDusk", (workspace:GetAttribute("FCDusk") or 0) + 1)
		elseif not light then
			warned = false
		end
	end
end)

---------------------------------------------------------------- ПОЛЁТЫ
local flights = {} -- [player] = flight
-- машины: числа для езды и общие функции ударов (ими пользуются и самолёты, поэтому объявлено здесь)
local CAR = { ACCEL = 13, BRAKE = 46, COAST = 4, REV_MAX = 12, REV_ACCEL = 10, GRAVITY = 90 }
local hazards = {}

local function flightPlayers(f)
	local list = {}
	local seen = {}
	if f.owner and f.owner.Parent then
		table.insert(list, f.owner)
		seen[f.owner] = true
	end
	for _, s in ipairs(f.seats) do
		if s.Parent and s.Occupant then
			local p = Players:GetPlayerFromCharacter(s.Occupant.Parent)
			if p and not seen[p] then
				table.insert(list, p)
				seen[p] = true
			end
		end
	end
	return list
end

local function msg(f, text)
	for _, p in ipairs(flightPlayers(f)) do
		p:SetAttribute("FCMessage", text)
		p:SetAttribute("FCMessageT", os.clock())
	end
end

local function getPilot(f)
	if f.pilotSeat and f.pilotSeat.Parent and f.pilotSeat.Occupant then
		return Players:GetPlayerFromCharacter(f.pilotSeat.Occupant.Parent)
	end
	return nil
end

local function engineCounts(f)
	local n = f.engineN or 1
	local d = f.engineDead
	local alive, left, right = 0, 0, 0
	local mid = (n + 1) / 2
	for i = 1, n do
		if not d[i] then
			alive += 1
			if i < mid then left += 1 elseif i > mid then right += 1 end
		end
	end
	return alive, left, right
end

local function onRunway(pos)
	if #runwayParts == 0 then return true end
	for _, rp in ipairs(runwayParts) do
		local p = rp.CFrame:PointToObjectSpace(pos)
		if math.abs(p.X) <= rp.Size.X / 2 + 10 and math.abs(p.Z) <= rp.Size.Z / 2 + 30 then return true end
	end
	-- рулёжки тоже считаем полосой
	local tw = workspace:FindFirstChild("Taxiways")
	if tw then
		for _, rp in ipairs(tw:GetChildren()) do
			if rp:IsA("BasePart") and rp.Name == "Taxiway" then
				local p = rp.CFrame:PointToObjectSpace(pos)
				if math.abs(p.X) <= rp.Size.X / 2 + 5 and math.abs(p.Z) <= rp.Size.Z / 2 + 10 then return true end
			end
		end
	end
	local ca = workspace:FindFirstChild("CityAirport")
	if ca then
		for _, rp in ipairs(ca:GetChildren()) do
			if rp:IsA("BasePart") and (rp.Name == "CityRunwaySeg" or rp.Name == "CityApron") then
				local p = rp.CFrame:PointToObjectSpace(pos)
				if math.abs(p.X) <= rp.Size.X / 2 + 10 and math.abs(p.Z) <= rp.Size.Z / 2 + 30 then return true end
			end
		end
	end
	return false
end

-- где стоит самолёт: «island» (убежище), «city» (городской аэропорт), «airport» (главный), nil — в поле
local function zoneOf(pos)
	local safe = workspace:FindFirstChild("SafeZone", true)
	if safe and Vector3.new(pos.X - safe.Position.X, 0, pos.Z - safe.Position.Z).Magnitude < CFG.SAFE_RADIUS then
		return "island"
	end
	local ct = workspace:FindFirstChild("CityAirport")
	ct = ct and ct:FindFirstChild("CityTerminal")
	if ct and Vector3.new(pos.X - ct.Position.X, 0, pos.Z - ct.Position.Z).Magnitude < 900 then
		return "city", ct.Position
	end
	if math.abs(pos.X) < 700 and math.abs(pos.Z) < 1600 then return "airport" end
	return nil
end

local function pickSpawn(ignore)
	for _, sp in ipairs(spawns) do
		local free = true
		for _, f in pairs(flights) do
			if f ~= ignore and f.core and f.core.Parent and not f.state.crashed then
				local dist = (Vector3.new(f.state.pos.X, sp.pos.Y, f.state.pos.Z) - sp.pos).Magnitude
				if dist < f.length * 0.6 + 40 then
					free = false
					break
				end
			end
		end
		if free then return sp end
	end
	return spawns[1]
end

local destroyFlight, spawnFlight, bindCarZombieTouch -- объявлены ниже

---------------------------------------------------------------- КРУШЕНИЕ
-- зрелищный разнос модели (парк / патруль / крушение): вспышка, огонь, дым, обломки
local function explodeWreck(model, pos, opts)
	opts = opts or {}
	if not model or not model.Parent then return end
	pos = pos or model:GetPivot().Position
	local radius = opts.radius or 36
	playSoundAt("Explosion", pos)
	playSoundAt("Crash", pos)
	local ex = Instance.new("Explosion")
	ex.ExplosionType = Enum.ExplosionType.NoCraters -- землю не рвём
	ex.Position = pos
	ex.BlastRadius = radius
	ex.BlastPressure = opts.pressure or 180000
	ex.DestroyJointRadiusPercent = 0
	ex.Parent = workspace
	do
		local TS = game:GetService("TweenService")
		local fx = Instance.new("Folder")
		fx.Name = "WreckFx"
		fx.Parent = workspace
		Debris:AddItem(fx, 10)
		local function ball(size, color, cf)
			local b = Instance.new("Part")
			b.Shape = Enum.PartType.Ball
			b.Size = size
			b.Color = color
			b.Material = Enum.Material.Neon
			b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch, b.CastShadow = true, false, false, false, false
			b.CFrame = cf
			b.Parent = fx
			return b
		end
		local flash = ball(Vector3.new(8, 8, 8), Color3.fromRGB(255, 240, 180), CFrame.new(pos + Vector3.new(0, 4, 0)))
		local light = Instance.new("PointLight")
		light.Brightness, light.Range, light.Color = 12, 48, Color3.fromRGB(255, 160, 60)
		light.Parent = flash
		TS:Create(flash, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(70, 70, 70), Transparency = 1,
		}):Play()
		local fireball = ball(Vector3.new(14, 14, 14), Color3.fromRGB(255, 120, 30), CFrame.new(pos + Vector3.new(0, 3, 0)))
		TS:Create(fireball, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(48, 48, 48), Color = Color3.fromRGB(90, 40, 20), Transparency = 0.85,
		}):Play()
		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(1.2, 10, 10)
		ring.Color = Color3.fromRGB(255, 200, 120)
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.25
		ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch = true, false, false, false
		ring.CFrame = CFrame.new(pos + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Parent = fx
		TS:Create(ring, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(1.2, 90, 90), Transparency = 1,
		}):Play()
	end
	local sites = workspace:FindFirstChild("CrashSites")
	if not sites then
		sites = Instance.new("Folder")
		sites.Name = "CrashSites"
		sites.Parent = workspace
	end
	local site = Instance.new("Part")
	site.Name = "WreckFire"
	site.Size = Vector3.new(8, 1, 8)
	site.Anchored, site.CanCollide, site.CanQuery, site.CanTouch = true, false, false, false
	site.Transparency = 1
	site.Position = pos + Vector3.new(0, 1, 0)
	local fire = Instance.new("Fire")
	fire.Size = 22
	fire.Heat = 18
	fire.Parent = site
	local smoke = Instance.new("Smoke")
	smoke.Size = 36
	smoke.RiseVelocity = 10
	smoke.Opacity = 0.4
	smoke.Color = Color3.fromRGB(40, 40, 40)
	smoke.Parent = site
	site.Parent = sites
	Debris:AddItem(site, 90)
	local nFire = 0
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = false
			if p.Transparency < 0.95 then p.CanCollide = true end
			p.AssemblyLinearVelocity = Vector3.new(math.random(-55, 55), math.random(30, 85), math.random(-55, 55))
			p.AssemblyAngularVelocity = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10))
			if nFire < 18 and p.Transparency < 0.9 and math.random() < 0.35 then
				nFire += 1
				local pf = Instance.new("Fire")
				pf.Size = 9
				pf.Parent = p
			end
		elseif p:IsA("ProximityPrompt") or p:IsA("Weld") or p:IsA("WeldConstraint") or p:IsA("Motor6D") then
			p:Destroy()
		end
	end
	model:SetAttribute("FCWrecked", true)
	Debris:AddItem(model, opts.life or 14)
end

local function crash(f, reason)
	local st = f.state
	if st.crashed then return end
	st.crashed = true
	if f.plane then f.plane:SetAttribute("FCcf", nil) end
	local token = f.token
	if f.engineSound then f.engineSound:Stop() end
	if f.fireSound then f.fireSound:Stop() end
	playSoundAt("Crash", f.core.Position)
	playSoundAt("Explosion", f.core.Position)

	local ex = Instance.new("Explosion")
	ex.ExplosionType = Enum.ExplosionType.NoCraters -- землю не рвём
	ex.Position = f.core.Position
	ex.BlastRadius = math.max(30, f.length * 0.5)
	ex.BlastPressure = 150000
	ex.DestroyJointRadiusPercent = 0
	ex.Parent = workspace

	-- очаг на месте крушения горит, пока не приедут пожарные (обломки убираются раньше)
	do
		local sites = workspace:FindFirstChild("CrashSites")
		if not sites then
			sites = Instance.new("Folder")
			sites.Name = "CrashSites"
			sites.Parent = workspace
		end
		local site = Instance.new("Part")
		site.Name = "CrashFire"
		site.Size = Vector3.new(6, 1, 6)
		site.Anchored, site.CanCollide, site.CanQuery, site.CanTouch = true, false, false, false
		site.Transparency = 1
		site.Position = Vector3.new(f.core.Position.X, math.max(f.state.groundY or 0, 0) + 2, f.core.Position.Z)
		local fire = Instance.new("Fire")
		fire.Size = 25
		fire.Heat = 20
		fire.Parent = site
		local smoke = Instance.new("Smoke")
		smoke.Size = 40
		smoke.RiseVelocity = 12
		smoke.Opacity = 0.35
		smoke.Parent = site
		site.Parent = sites
		game:GetService("Debris"):AddItem(site, 150)
		gameEvents:Fire("PlaneCrash", site.Position)
	end

	f.plane:SetAttribute("EngineOn", false)
	f.plane:SetAttribute("State", "КРУШЕНИЕ")
	local riders = flightPlayers(f)
	for _, s in ipairs(f.seats) do
		local w = s:FindFirstChild("SeatWeld")
		if w then w:Destroy() end
	end
	local prompt = f.plane:FindFirstChild("BoardPrompt", true)
	if prompt then prompt:Destroy() end

	local fires = 0
	for _, p in ipairs(f.plane:GetDescendants()) do
		if p:IsA("BasePart") and p ~= f.plane.PrimaryPart and p ~= f.core then
			p.Anchored = false
			if p.Transparency < 0.95 then p.CanCollide = true end
			p.AssemblyLinearVelocity = st.vel * 0.5
				+ Vector3.new(math.random(-50, 50), math.random(20, 60), math.random(-50, 50))
			p.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8))
			if fires < 25 and p.Transparency < 0.95 and math.random() < 0.3 then
				fires += 1
				local fire = Instance.new("Fire")
				fire.Size = 10
				fire.Parent = p
			end
		end
	end

	if f.passengers > 0 then
		reason = reason .. ". Погибло пассажиров: " .. f.passengers
		f.passengers = 0
	end
	for _, p in ipairs(riders) do
		p:SetAttribute("FCMessage", "КРУШЕНИЕ: " .. reason)
		p:SetAttribute("FCMessageT", os.clock())
		HangarEvent:FireClient(p, "crashed", reason)
	end
	task.delay(CFG.RESPAWN_AFTER_CRASH, function()
		if f.token == token and flights[f.owner] == f then
			destroyFlight(f.owner)
			-- ангар НЕ открываем сам: можно гулять / сесть пассажиром / открыть САМОЛЁТЫ
			if f.owner.Parent then
				HangarEvent:FireClient(f.owner, "toast", "Борт потерян. Жми АНГАР внизу — или садись пассажиром.")
			end
		end
	end)
end

---------------------------------------------------------------- ДВИГАТЕЛИ
local function detachEngine(f, i)
	if f.engineDead[i] then return false end
	f.engineDead[i] = true
	playSound("EngineFail", f.core)
	local slot = f.plane:GetAttribute("FCSlot" .. i)
	local effectPos = slot and f.plane.PrimaryPart.CFrame:PointToWorldSpace(slot) or f.core.Position
	local pieces = {}
	for _, p in ipairs(f.plane:GetDescendants()) do
		if p:IsA("BasePart") and p:GetAttribute("FCEngine") == i then
			table.insert(pieces, p)
		end
	end
	if #pieces == 0 then
		local chunk = Instance.new("Part")
		chunk.Size = Vector3.new(3, 2.5, 4)
		chunk.Color = Color3.fromRGB(60, 60, 65)
		chunk.Material = Enum.Material.Metal
		chunk.CFrame = CFrame.new(effectPos)
		chunk.Anchored = true
		chunk.Parent = f.plane
		table.insert(pieces, chunk)
	end
	for k, p in ipairs(pieces) do
		p.Parent = debrisFolder
		p.Anchored = false
		p.CanCollide = true
		p.AssemblyLinearVelocity = f.state.vel * 0.6 + Vector3.new(math.random(-15, 15), -10, math.random(-15, 15))
		p.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6))
		if k <= 3 then
			Instance.new("Fire", p).Size = 8
			Instance.new("Smoke", p).RiseVelocity = 4
		end
		Debris:AddItem(p, 20)
	end
	boom(effectPos, 10)
	local alive = engineCounts(f)
	if alive == 0 then
		msg(f, "ВСЕ ДВИГАТЕЛИ ПОТЕРЯНЫ! Планируй и садись.")
	else
		msg(f, ("Двигатель %d оторван! Осталось: %d. Самолёт тянет в сторону."):format(i, alive))
	end
	return true
end

local function detachRandomEngine(f)
	local list = {}
	for i = 1, (f.engineN or 1) do
		if not f.engineDead[i] then table.insert(list, i) end
	end
	if #list == 0 then return false end
	return detachEngine(f, list[math.random(#list)])
end

---------------------------------------------------------------- УГРОЗЫ
local function makePart(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		p[k] = v
	end
	return p
end

local function addHazard(f, obj, startPos, speed, radius, lifetime, onHit)
	local dir = f.core.Position - startPos
	if dir.Magnitude < 1 then dir = Vector3.new(0, 0, 1) end
	dir = dir.Unit
	obj.Parent = debrisFolder
	obj:PivotTo(CFrame.lookAt(startPos, startPos + dir))
	table.insert(hazards, {
		f = f, obj = obj, vel = dir * speed, radius = math.max(radius, f.length * 0.4),
		expires = os.clock() + lifetime, onHit = onHit,
	})
end

local function updateHazards(dt, now)
	for i = #hazards, 1, -1 do
		local h = hazards[i]
		if not h.obj.Parent or now > h.expires then
			h.obj:Destroy()
			table.remove(hazards, i)
		else
			h.obj:PivotTo(h.obj:GetPivot() + h.vel * dt)
			local f = h.f
			if flights[f.owner] == f and not f.state.crashed and f.core.Parent
				and (h.obj:GetPivot().Position - f.core.Position).Magnitude < h.radius then
				h.obj:Destroy()
				table.remove(hazards, i)
				h.onHit(f)
			end
		end
	end
end

local function ahead(f, minDist)
	local cf = CFrame.Angles(0, f.state.yaw, 0)
	local dist = math.max(minDist, f.state.speed * 3.5)
	return f.core.Position + cf.LookVector * dist, cf.RightVector
end

---------------------------------------------------------------- ШАССИ
local function setGear(f, down)
	if not f.hasGear or f.gearDown == down then return end
	f.gearDown = down
	for _, p in ipairs(f.gearParts) do
		if p.Parent then
			if down then
				p.Transparency = p:GetAttribute("FCGearT") or 0
				p.CanCollide = p:GetAttribute("FCGearC") == true
			else
				p:SetAttribute("FCGearT", p.Transparency)
				p:SetAttribute("FCGearC", p.CanCollide)
				p.Transparency = 1
				p.CanCollide = false
			end
		end
	end
	playSound("Gear", f.core)
end

local CHAOS = {}

CHAOS.wheels = function(f, arg)
	if not f.isCar or not f.plane then return false end
	local want = math.clamp(math.floor(tonumber(arg) or 1), 1, 4)
	f.lostWheels = f.lostWheels or {}
	local have = {}
	for _, d in ipairs(f.plane:GetDescendants()) do
		local id = d:GetAttribute("FCWheel")
		if type(id) == "number" and not f.lostWheels[id] then have[id] = true end
	end
	local ids = {}
	for id in pairs(have) do table.insert(ids, id) end
	if #ids == 0 then
		msg(f, next(f.lostWheels) and "Колёс больше нет." or "У этой машины не нашлось отдельных колёс.")
		return false
	end
	for i = #ids, 2, -1 do
		local j = math.random(i)
		ids[i], ids[j] = ids[j], ids[i]
	end
	local n = math.min(want, #ids)
	local bias = f.wheelBias or 0
	for i = 1, n do
		f.lostWheels[ids[i]] = true
		bias += (i % 2 == 0) and 0.4 or -0.4
	end
	f.wheelBias = math.clamp(bias, -1.2, 1.2)
	local list = {}
	for id in pairs(f.lostWheels) do table.insert(list, tostring(id)) end
	table.sort(list)
	f.plane:SetAttribute("FCLostWheels", table.concat(list, ","))
	playSound("Alarm", f.core)
	msg(f, n == 1 and "ОТВАЛИЛОСЬ КОЛЕСО! Машину тянет в сторону." or ("ОТВАЛИЛОСЬ КОЛЁС: %d!"):format(n))
	return true
end

CHAOS.gear = function(f)
	if not f.hasGear then return false end
	f.gearJamUntil = os.clock() + 20
	if not f.state.onGround then setGear(f, false) end
	playSound("Alarm", f.core)
	msg(f, "ШАССИ ЗАКЛИНИЛО! 20 секунд их не выпустить — не садись!")
	return true
end

CHAOS.engine = function(f, arg)
	local i = tonumber(arg)
	if not i or i < 1 or i > (f.engineN or 1) then return false end
	return detachEngine(f, i)
end

CHAOS.fire = function(f)
	if f.state.fireStart then return false end
	f.state.fireStart = os.clock()
	local fire = Instance.new("Fire")
	fire.Name = "CabinFire"
	fire.Size = math.clamp(f.length * 0.25, 8, 25)
	fire.Heat = 15
	fire.Parent = f.core
	local s = Instance.new("Smoke")
	s.Name = "CabinSmoke"
	s.Size = 6
	s.Opacity = 0.4
	s.Parent = f.core
	f.fireSound = playSound("Fire", f.core, true)
	playSound("Alarm", f.core)
	msg(f, f.isCar and ("ПОЖАР В МОТОРЕ! Остановись за %d сек, иначе взорвёшься!"):format(CFG.FIRE_TIME)
		or ("ПОЖАР В САЛОНЕ! Посади самолёт и остановись за %d сек!"):format(CFG.FIRE_TIME))
	return true
end

CHAOS.fall = function(f)
	f.state.lostControlUntil = os.clock() + 4
	playSound("Alarm", f.core)
	msg(f, "ПОТЕРЯ КОНТРОЛЯ! Штурвал не слушается 4 секунды!")
	return true
end

CHAOS.explosion = function(f)
	f.hull = 0
	if f.plane then f.plane:SetAttribute("Hull", 0) end
	crash(f, "Взрыв на борту")
	return true
end

CHAOS.geese = function(f)
	local center, right = ahead(f, 260)
	for _ = 1, 9 do
		local g
		if #birdModels > 0 then
			g = birdModels[math.random(#birdModels)]:Clone()
		else
			g = makePart({
				Name = "Goose", Shape = Enum.PartType.Ball,
				Size = Vector3.new(2.5, 2.5, 2.5), Color = Color3.fromRGB(235, 235, 225),
			})
		end
		local offset = right * math.random(-18, 18) + Vector3.new(0, math.random(-6, 6), math.random(-10, 10))
		addHazard(f, g, center + offset, 45, 16, 12, function(ff)
			if math.random() < 0.4 then
				if not detachRandomEngine(ff) then msg(ff, "Гуси бьются о фюзеляж!") end
			else
				msg(ff, "Удар птицы! Держи курс.")
			end
		end)
	end
	playSound("Geese", f.core)
	msg(f, "ГУСИ! Стая прямо по курсу — уходи вверх или в сторону!")
	return true
end

CHAOS.drone = function(f)
	local pos = ahead(f, 220) + Vector3.new(0, 2, 0)
	local m
	if #droneModels > 0 then
		m = droneModels[math.random(#droneModels)]:Clone()
	else
		m = Instance.new("Model")
		m.Name = "Drone"
		local body = makePart({ Name = "Body", Size = Vector3.new(3, 1, 3), Color = Color3.fromRGB(30, 30, 35) })
		body.Parent = m
		for _, off in ipairs({ Vector3.new(2, 0.4, 2), Vector3.new(-2, 0.4, 2), Vector3.new(2, 0.4, -2), Vector3.new(-2, 0.4, -2) }) do
			makePart({
				Size = Vector3.new(2.4, 0.2, 2.4), CFrame = CFrame.new(off),
				Color = Color3.fromRGB(255, 60, 60), Material = Enum.Material.Neon,
			}).Parent = m
		end
		m.PrimaryPart = body
	end
	local dp = m:IsA("BasePart") and m or m:FindFirstChildWhichIsA("BasePart", true)
	if dp then playSound("Drone", dp, true) end
	addHazard(f, m, pos, 60, 18, 12, function(ff)
		boom(ff.core.Position, 12)
		if not detachRandomEngine(ff) then msg(ff, "Дрон врезался в корпус!") end
	end)
	msg(f, "ДРОН на курсе! Манёвр уклонения!")
	return true
end

CHAOS.plane = function(f)
	local startPos = ahead(f, 800) + Vector3.new(0, math.random(-4, 4), 0)
	local others = {}
	for _, n in ipairs(planeNames) do
		if n ~= f.name then table.insert(others, n) end
	end
	local m
	if #others > 0 then
		m = hangarStore:FindFirstChild(others[math.random(#others)]):Clone()
		m.PrimaryPart = m:FindFirstChild("Root")
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CanCollide = false
				d.CanQuery = false
			end
		end
		startPos -= Vector3.new(0, (m:GetAttribute("FCHeight") or 10) * 0.4, 0)
	else
		local red, white = Color3.fromRGB(200, 40, 40), Color3.fromRGB(230, 230, 230)
		m = Instance.new("Model")
		local b = makePart({ Name = "Body", Size = Vector3.new(6, 6, 46), Color = red, CFrame = CFrame.new() })
		b.Parent = m
		makePart({ Size = Vector3.new(52, 1, 10), Color = white, CFrame = CFrame.new(0, -1, 0) }).Parent = m
		makePart({ Size = Vector3.new(1, 8, 6), Color = red, CFrame = CFrame.new(0, 5, 20) }).Parent = m
		m.PrimaryPart = b
	end
	m.Name = "OncomingPlane"
	-- встречный летит со скоростью своей модели, в том же масштабе, что и прибор
	local oncoming = math.clamp((m:GetAttribute("FCTopSpeed") or 500) * 0.7 / Shared.KMH, 40, 120)
	addHazard(f, m, startPos, oncoming, 32, 14, function(ff)
		crash(ff, "Столкновение со встречным бортом")
	end)
	playSound("Alarm", f.core)
	msg(f, "ВСТРЕЧНЫЙ БОРТ! Немедленно уходи с курса!")
	return true
end

CHAOS.weather = function(f)
	f.state.turbulenceUntil = os.clock() + 15
	return true
end

---------------------------------------------------------------- ГРАНИЦА МИРА: ПВО
-- Самолёт у края карты: предупреждение по радио, затем истребитель сопровождения, затем ракета.
-- Развернулся вглубь карты — истребитель уходит. Машины не трогаем (их держат стены WorldBuilder).
local BORDER = {
	X0 = -6100, X1 = 9800, EDGE = 6100, -- те же края, что у невидимых стен в WorldBuilder
	WARN = 1400,          -- за сколько studs до края начинается закрытая зона
	HARD = 250,           -- ближе этого к краю — ракета сразу
	WARN_TIME = 6,        -- секунд на разворот после предупреждения
	ESCORT_TIME = 8,      -- сколько истребитель летит рядом перед пуском
	MISSILE_SPEED = 380,  -- минимум; ракета всегда быстрее самолёта
	CHECK = 0.25,
}
local borderState = {} -- [flight] = { stage, t, side, jet, missile }

local function borderDist(pos)
	return math.min(pos.X - BORDER.X0, BORDER.X1 - pos.X, BORDER.EDGE - math.abs(pos.Z))
end

local function makeEscortJet()
	local src
	for _, m in ipairs(hangarStore:GetChildren()) do
		local ln = string.lower(m.Name)
		if string.find(ln, "jh-7", 1, true) or string.find(ln, "jh7", 1, true) or string.find(ln, "leopard", 1, true) then
			src = m
			break
		end
	end
	local m
	if src then
		m = src:Clone()
		m.PrimaryPart = m:FindFirstChild("Root") or m.PrimaryPart
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("Seat") or d:IsA("VehicleSeat") or d:IsA("ProximityPrompt") or d:IsA("BaseScript") or d:IsA("Sound") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
	end
	if not m or not m.PrimaryPart then
		if m then m:Destroy() end
		local grey = Color3.fromRGB(110, 120, 130)
		m = Instance.new("Model")
		local b = makePart({ Name = "Body", Size = Vector3.new(4, 3, 30), Color = grey, CFrame = CFrame.new() })
		b.Parent = m
		makePart({ Size = Vector3.new(26, 0.6, 9), Color = grey, CFrame = CFrame.new(0, -0.5, 3) }).Parent = m
		makePart({ Size = Vector3.new(0.6, 6, 5), Color = grey, CFrame = CFrame.new(0, 3.5, 12) }).Parent = m
		makePart({ Size = Vector3.new(2.6, 1.4, 5), Color = Color3.fromRGB(40, 60, 80), Material = Enum.Material.Glass,
			CFrame = CFrame.new(0, 1.8, -7) }).Parent = m
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false end
		end
		m.PrimaryPart = b
	end
	m.Name = "EscortFighter"
	return m
end

local function makeMissile(pos, dir)
	local r = makePart({ Name = "Missile", Size = Vector3.new(0.8, 0.8, 7), Color = Color3.fromRGB(235, 235, 235) })
	r.Anchored, r.CanCollide, r.CanQuery, r.CanTouch = true, false, false, false
	r.CFrame = CFrame.lookAt(pos, pos + dir)
	local fire = Instance.new("Fire")
	fire.Size = 3
	fire.Heat = 0
	fire.Parent = r
	local smoke = Instance.new("Smoke")
	smoke.RiseVelocity = 0
	smoke.Size = 2
	smoke.Opacity = 0.35
	smoke.Parent = r
	r.Parent = debrisFolder
	return r
end

local function borderCleanup(f, flyAway)
	local b = borderState[f]
	if not b then return end
	borderState[f] = nil
	if b.missile then b.missile:Destroy() end
	if b.jet and b.jet.Parent then
		if flyAway then
			local jet = b.jet
			local cf = jet:GetPivot()
			task.spawn(function()
				for _ = 1, 60 do
					if not jet.Parent then return end
					cf = cf * CFrame.Angles(0.01, 0, 0) + cf.LookVector * 9 + Vector3.new(0, 2, 0)
					jet:PivotTo(cf)
					task.wait(1 / 30)
				end
				jet:Destroy()
			end)
		else
			b.jet:Destroy()
		end
	end
end

local function escortCF(f, side, t)
	local st = f.state
	local yawCF = CFrame.Angles(0, st.yaw, 0)
	local pos = f.core.Position + yawCF.RightVector * side * ((f.span or 20) * 0.5 + 35)
		+ Vector3.new(0, 8, 0) - yawCF.LookVector * 6
	return CFrame.new(pos) * yawCF * CFrame.Angles(0, 0, math.sin(t * 5) * 0.35) -- качает крыльями
end

local borderAcc = 0
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	local now = os.clock()
	-- плавное движение истребителей и ракет — каждый кадр
	for f, b in pairs(borderState) do
		if flights[f.owner] ~= f or f.state.crashed or not f.core.Parent then
			borderCleanup(f, true)
		else
			if b.jet and b.jet.Parent and b.stage == 2 then
				local target = escortCF(f, b.side, now)
				b.jet:PivotTo(b.jet:GetPivot():Lerp(target, math.min(1, dt * 2.5)))
			end
			if b.missile then
				local mp = b.missile.Position
				local to = f.core.Position - mp
				local spd = math.max(BORDER.MISSILE_SPEED, f.state.speed * 1.7)
				if to.Magnitude < math.max(14, f.length * 0.4) or now - b.t > 12 then
					boom(f.core.Position, 20)
					b.missile:Destroy()
					b.missile = nil
					crash(f, "Сбит истребителем ПВО: полёт в закрытой зоне")
					borderCleanup(f, true)
				else
					local np = mp + to.Unit * math.min(spd * dt, to.Magnitude)
					b.missile.CFrame = CFrame.lookAt(np, np + to.Unit)
				end
			end
		end
	end
	-- проверка зоны — несколько раз в секунду
	borderAcc += dt
	if borderAcc < BORDER.CHECK then return end
	borderAcc = 0
	for _, f in pairs(flights) do
		local st = f.state
		if f.isCar or st.crashed or not f.core.Parent then continue end
		local b = borderState[f]
		if b and b.stage == 3 then continue end -- ракета уже в пути
		local d = borderDist(f.core.Position)
		if st.onGround or d >= BORDER.WARN then
			if b then
				msg(f, "Борт, спасибо. Сопровождение окончено.")
				borderCleanup(f, true)
			end
			continue
		end
		if not b then
			b = { stage = 1, t = now, side = math.random() < 0.5 and -1 or 1 }
			borderState[f] = b
			playSound("Alarm", f.core)
			msg(f, "ВНИМАНИЕ, БОРТ! Закрытая зона, там зараза. Немедленно разворачивайтесь!")
		end
		local fire = d < BORDER.HARD
		if b.stage == 1 and (now - b.t > BORDER.WARN_TIME or fire) then
			b.stage, b.t = 2, now
			b.jet = makeEscortJet()
			b.jet.Parent = debrisFolder
			local start = escortCF(f, b.side, now)
			b.jet:PivotTo(start - CFrame.Angles(0, st.yaw, 0).LookVector * 250)
			msg(f, "Вас сопровождает истребитель ПВО. Разворот, или будете сбиты!")
		elseif b.stage == 2 and (now - b.t > BORDER.ESCORT_TIME or fire) then
			b.stage, b.t = 3, now
			local jp = b.jet and b.jet.Parent and b.jet:GetPivot().Position or (f.core.Position - Vector3.new(0, 0, 300))
			b.missile = makeMissile(jp, f.core.Position - jp)
			playSound("Alarm", f.core)
			msg(f, "РАКЕТА! Пуск по вашему борту!")
		end
	end
end)

---------------------------------------------------------------- СОЗДАНИЕ / УДАЛЕНИЕ ПОЛЁТА
local function dropHazards(f)
	for i = #hazards, 1, -1 do
		if hazards[i].f == f then
			hazards[i].obj:Destroy()
			table.remove(hazards, i)
		end
	end
end
destroyFlight = function(owner)
	local f = flights[owner]
	if not f then return end
	f.token += 1
	flights[owner] = nil
	if f.plane then f.plane:Destroy() end
	dropHazards(f)
end

---------------------------------------------------------------- СТОЯНКА: прежний транспорт не пропадает
-- У игрока один «живой» транспорт. Раньше, когда он брал новый (ангар, такси, угон, гараж), старый удалялся:
-- сел на вертолёте, вызвал такси — вертолёт исчез. Теперь целый и стоящий на земле транспорт остаётся
-- на месте в Workspace/ParkedVehicles с кнопкой «Сесть». У одного игрока до PARK_MAX штук, при выходе из игры убираются.
local PARK_MAX = 3
local parkedFolder = Instance.new("Folder")
parkedFolder.Name = "ParkedVehicles"
parkedFolder.Parent = workspace
local parkedBy = {} -- [userId] = { модель, … } — от старых к новым
CAR.noPark = false -- «R — заново»: прежний не оставляем, а пересоздаём
local function unpark(uid, m)
	local list = parkedBy[uid]
	local i = list and table.find(list, m)
	if i then table.remove(list, i) end
end
local function parkFlight(owner)
	local f = flights[owner]
	if not f or CAR.noPark then return false end
	local pl = f.plane
	if not pl or not pl.Parent or f.state.crashed or f.noSit or f.dealt or f.taxi then return false end
	if not f.isCar and not f.state.onGround then return false end -- в воздухе бросить нельзя
	do -- на точках появления транспорта ничего не оставляем: там встаёт следующий
		local at = pl:GetPivot().Position
		for _, sp in ipairs(spawns) do
			if Vector3.new(at.X - sp.pos.X, 0, at.Z - sp.pos.Z).Magnitude < math.max(60, (f.length or 20) * 0.6 + 40) then return false end
		end
	end
	f.token += 1
	flights[owner] = nil
	dropHazards(f)
	for _, seat in ipairs(f.seats or {}) do
		if seat.Occupant then seat.Occupant.Sit = false end
		seat.Disabled = true -- в стоящую модель не садятся: «Сесть» создаёт её заново
	end
	for _, d in ipairs(pl:GetDescendants()) do
		if d:IsA("Sound") then d:Stop() end
	end
	pl:SetAttribute("EngineOn", false)
	pl:SetAttribute("Speed", 0)
	pl:SetAttribute("Throttle", 0)
	pl:SetAttribute("ParkedOwner", owner.UserId)
	pl.Name = "Parked_" .. owner.Name
	pl.Parent = parkedFolder
	local uid, name, livery = owner.UserId, f.name, f.livery
	local host = pl.PrimaryPart or f.core or pl:FindFirstChildWhichIsA("BasePart", true)
	if host then
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "ParkedPrompt"
		pr.ObjectText, pr.ActionText = name, "Сесть"
		pr.MaxActivationDistance = math.clamp(math.max(f.length or 14, f.span or 14) / 2 + 6, 10, 60)
		pr.RequiresLineOfSight, pr.HoldDuration = false, 0.25
		pr.Parent = host
		pr.Triggered:Connect(function(p)
			if not pl.Parent then return end
			if p.UserId ~= uid then
				HangarEvent:FireClient(p, "toast", "Это транспорт игрока " .. owner.DisplayName)
				return
			end
			local ch = p.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health <= 0 or hum.SeatPart then return end
			local cf = pl:GetPivot()
			unpark(uid, pl)
			pl:Destroy()
			spawnFlight(p, name, livery, cf) -- то, на чём он сейчас, само встанет на стоянку
		end)
	end
	local list = parkedBy[uid] or {}
	parkedBy[uid] = list
	table.insert(list, pl)
	while #list > PARK_MAX do
		local old = table.remove(list, 1)
		if old then old:Destroy() end
	end
	return true
end
CAR.parkedAt = function(p) -- последний оставленный транспорт: для метки «Моя машина»
	local list = parkedBy[p.UserId]
	local m = list and list[#list]
	return m and m.Parent and m:GetPivot().Position or nil
end
CAR.clearParked = function(p)
	for _, m in ipairs(parkedBy[p.UserId] or {}) do m:Destroy() end
	parkedBy[p.UserId] = nil
end

local function newState(sp)
	return {
		pos = sp.pos, yaw = sp.yaw, pitch = 0, roll = 0,
		speed = 0, throttle = 0, onGround = true, crashed = false,
		lostControlUntil = 0, turbulenceUntil = 0, fireStart = nil,
		airborneTime = 0, flew = false, chaosCount = 0, vel = Vector3.zero, groundY = sp.pos.Y,
	}
end

-- кресло без крыши над головой (сиденье на кабине): клиенты прячут того, кто в нём сидит
local function roofParts(model)
	local parts = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.95 and not d:IsA("Seat") and not d:IsA("VehicleSeat")
			and d.Name ~= "Root" and d.Name ~= "Core" then
			table.insert(parts, d)
		end
	end
	return parts
end

local function seatCovered(all, seat)
	local up = seat.CFrame.UpVector
	local base = seat.Position + up * 2.6
	local parts = {}
	for _, d in ipairs(all) do
		local r = d.Size.Magnitude / 2 + 1
		local o = d.Position - base
		if (o - up * o:Dot(up)).Magnitude <= r then table.insert(parts, d) end
	end
	for k = 0, 24 do
		local p = base + up * (k * 0.25)
		for _, d in ipairs(parts) do
			local l = d.CFrame:PointToObjectSpace(p)
			local h = d.Size / 2
			if math.abs(l.X) <= h.X and math.abs(l.Y) <= h.Y and math.abs(l.Z) <= h.Z then return true end
		end
	end
	return false
end

-- свободное место рядом с машиной: слева, справа, сзади, спереди; если всё занято — на крышу
local function stepOut(char, plane, inAir, seatPos)
	local cf = plane:GetPivot()
	local _, yaw = cf:ToOrientation()
	local base = CFrame.new(cf.Position) * CFrame.Angles(0, yaw, 0)
	local box, size = plane:GetBoundingBox()
	-- габариты корпуса без винтов: иначе из вертолёта выбрасывало бы за край лопастей
	local x0, x1, z0, z1, y1 = math.huge, -math.huge, math.huge, -math.huge, -math.huge
	for _, d in ipairs(plane:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide and not d:GetAttribute("FCProp") and d.Transparency < 0.95 then
			local c, s = base:ToObjectSpace(d.CFrame), d.Size / 2
			local e = c.RightVector:Abs() * s.X + c.UpVector:Abs() * s.Y + c.LookVector:Abs() * s.Z
			x0, x1 = math.min(x0, c.X - e.X), math.max(x1, c.X + e.X)
			z0, z1 = math.min(z0, c.Z - e.Z), math.max(z1, c.Z + e.Z)
			y1 = math.max(y1, c.Y + e.Y)
		end
	end
	if x0 > x1 then -- у модели нет твёрдых деталей: берём общий габарит
		local c = base:PointToObjectSpace(box.Position)
		x0, x1, z0, z1, y1 = c.X - 4, c.X + 4, c.Z - 8, c.Z + 8, c.Y + size.Y / 2
	end
	local mid = Vector3.new((x0 + x1) / 2, 0, (z0 + z1) / 2)
	local hw, hl = (x1 - x0) / 2 + 3.5, (z1 - z0) / 2 + 3.5
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = { plane, char }
	ray.RespectCanCollide = true
	local near = OverlapParams.new()
	near.FilterType = Enum.RaycastFilterType.Exclude
	near.FilterDescendantsInstances = { plane, char }
	near.RespectCanCollide = true
	if seatPos then -- самолёт: не за конец крыла, а на землю рядом с кабиной, где уже нет фюзеляжа, стоек и шасси
		if inAir then -- на лету — ниже и позади хвоста, чтобы не задеть свой же самолёт
			local p = base * Vector3.new(mid.X, 0, mid.Z + hl + 4)
			local hit = workspace:Raycast(p, Vector3.new(0, -14, 0), ray)
			char:PivotTo(CFrame.new(p.X, hit and hit.Position.Y + 3.4 or p.Y - 8, p.Z) * CFrame.Angles(0, yaw, 0))
			return
		end
		local clear = OverlapParams.new()
		clear.FilterType = Enum.RaycastFilterType.Exclude
		clear.FilterDescendantsInstances = { char }
		clear.RespectCanCollide = true
		local seat = base:PointToObjectSpace(seatPos)
		for off = 4, hw, 2 do
			for _, dz in ipairs({ 0, -3, 3 }) do
				for _, side in ipairs({ -1, 1 }) do
					local p = base * Vector3.new(seat.X + side * off, 8, seat.Z + dz)
					local hit = workspace:Raycast(p, Vector3.new(0, -18, 0), ray)
					if hit and hit.Material ~= Enum.Material.Water then
						local spot = hit.Position + Vector3.new(0, 3.4, 0)
						if #workspace:GetPartBoundsInBox(CFrame.new(spot + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, yaw, 0), Vector3.new(3, 4.5, 3), clear) == 0 then
							char:PivotTo(CFrame.new(spot) * CFrame.Angles(0, yaw, 0))
							return
						end
					end
				end
			end
		end
	end
	if inAir then -- выпрыгнул из летящего вертолёта: сбоку и ниже винта, а не внутри кабины
		char:PivotTo(base * CFrame.new(mid.X - hw - 2, 0, mid.Z))
		return
	end
	for _, o in ipairs({ { -hw, 0 }, { hw, 0 }, { 0, hl }, { 0, -hl } }) do
		local p = base * Vector3.new(mid.X + o[1], 8, mid.Z + o[2])
		local hit = workspace:Raycast(p, Vector3.new(0, -18, 0), ray)
		if hit and hit.Material ~= Enum.Material.Water then
			local spot = hit.Position + Vector3.new(0, 3.4, 0)
			-- место свободно и между машиной и этим местом нет стены
			local wall = workspace:Raycast(cf.Position + Vector3.new(0, 4, 0), spot - cf.Position - Vector3.new(0, 4, 0), ray)
			if not wall and #workspace:GetPartBoundsInBox(CFrame.new(spot + Vector3.new(0, 0.4, 0)), Vector3.new(3, 4.5, 3), near) == 0 then
				char:PivotTo(CFrame.new(spot) * CFrame.Angles(0, yaw, 0))
				return
			end
		end
	end
	char:PivotTo(base * CFrame.new(mid.X, y1 + 4, mid.Z))
end

spawnFlight = function(owner, planeName, livery, at)
	local tmpl = hangarStore:FindFirstChild(planeName)
	if not tmpl then return end
	local prev = flights[owner]
	local token = prev and prev.token + 1 or 1
	if not parkFlight(owner) then destroyFlight(owner) end -- целый транспорт на земле остаётся стоять

	local f = {
		owner = owner, name = planeName, livery = livery, token = token,
		input = { pitch = 0, steer = 0, vert = 0 }, engineDead = {}, publishT = 0, passengers = 0,
		noSit = CAR.noSit, -- такси: за рулём водитель, хозяин садится пассажиром сам
	}
	local plane = tmpl:Clone()
	plane.Name = owner.Name
	plane.PrimaryPart = plane:FindFirstChild("Root")
	Shared.applyLivery(plane, livery)
	f.plane = plane
	f.core = plane:FindFirstChild("Core")
	f.length = plane:GetAttribute("FCLength") or 60
	f.span = plane:GetAttribute("FCSpan") or 70
	local h = plane:GetAttribute("FCHeight") or 14
	local class = plane:GetAttribute("FCClass") or 2
	local perf = PERF[class]
	local top = (plane:GetAttribute("FCTopSpeed") or 600) / Shared.KMH
	f.perf = {
		max = top, accel = top * perf.accel, turn = perf.turn, pitch = perf.pitch,
		takeoff = top * 0.3, stall = top * 0.24,
	}
	f.probes = {
		{ name = "Нос", offset = Vector3.new(0, h * 0.35, -f.length / 2) },
		{ name = "Левое крыло", offset = Vector3.new(-f.span / 2, h * 0.3, 0) },
		{ name = "Правое крыло", offset = Vector3.new(f.span / 2, h * 0.3, 0) },
		{ name = "Хвост", offset = Vector3.new(0, h * 0.6, f.length / 2) },
	}
	local sp
	local keepY = typeof(at) == "CFrame"
	if keepY then
		local look = at.LookVector
		sp = { name = "место", pos = at.Position, yaw = math.atan2(-look.X, -look.Z) }
	else
		sp = pickSpawn(nil)
	end
	if not keepY then
		local t0 = os.clock()
		while not workspace:GetAttribute("WorldReady") and os.clock() - t0 < 25 do
			task.wait(0.1)
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.RespectCanCollide = true
		local originY = math.max(sp.pos.Y + 80, 80)
		local hit = workspace:Raycast(Vector3.new(sp.pos.X, originY, sp.pos.Z), Vector3.new(0, -250, 0), params)
		-- яма глубже стоянки — это выеденный пол, на неё не садимся
		local y = (hit and hit.Position.Y > sp.pos.Y - 6) and hit.Position.Y or (sp.pos.Y + 2)
		print(("FlyCrash: стоянка %s (%.0f, %.0f) — под колёсами %s, высота %.2f"):format(
			sp.name, sp.pos.X, sp.pos.Z, hit and hit.Instance:GetFullName() or "пусто", y))
		sp = { name = sp.name, pos = Vector3.new(sp.pos.X, y, sp.pos.Z), yaw = sp.yaw }
	end
	-- корень стоит по низу корпуса, полозья ниже — приподнимаем, чтобы на асфальте были они
	if plane:GetAttribute("FCHeli") == true then
		sp = { name = sp.name, pos = sp.pos + Vector3.new(0, 2, 0), yaw = sp.yaw }
	end
	f.state = newState(sp)
	plane:PivotTo(CFrame.new(sp.pos) * CFrame.Angles(0, sp.yaw, 0))
	plane:SetAttribute("FCOwner", owner.UserId)
	plane:SetAttribute("PlaneName", planeName)
	plane:SetAttribute("TakeoffKmh", math.floor(f.perf.takeoff * Shared.KMH))
	plane:SetAttribute("StallKmh", math.floor(f.perf.stall * Shared.KMH))
	f.capacity = plane:GetAttribute("FCCapacity") or 10
	plane:SetAttribute("Passengers", 0)
	plane:SetAttribute("Capacity", f.capacity)
	plane:SetAttribute("FCArmed", plane:GetAttribute("FCArmed") == true)
	local isCar = plane:GetAttribute("FCCar") == true
		or string.find(string.lower(planeName), "jesko", 1, true) ~= nil
		or string.find(string.lower(planeName), "koenig", 1, true) ~= nil
		or string.find(string.lower(planeName), "cyber", 1, true) ~= nil
		or string.find(string.lower(planeName), "jeep", 1, true) ~= nil
		or string.find(string.lower(planeName), "mustang", 1, true) ~= nil
		or string.find(string.lower(planeName), "suv", 1, true) ~= nil
		or string.find(string.lower(plane:GetAttribute("FCCategory") or ""), "машин", 1, true) ~= nil
	plane:SetAttribute("FCCar", isCar)
	f.isCar = isCar
	f.armed = plane:GetAttribute("FCArmed") == true
	f.gunCd, f.bombCd, f.nukeCd = 0, 0, 0
	f.driftT = 0
	-- машины не летают: своя физика в stepCar
	if isCar then
		f.perf.max = math.min(plane:GetAttribute("FCTopSpeed") or 600, 480) / Shared.CAR_KMH
		f.perf.takeoff = math.huge
		f.perf.stall = 0
		f.carAccel = math.clamp(f.perf.max / 30, 0.8, 1.8)
		f.state.fwd = 0
		f.state.vy = 0
		f.state.steerSm = 0
		f.carDist = 0
		plane:SetAttribute("TakeoffKmh", 0)
		plane:SetAttribute("StallKmh", 0)
	end
	f.isHeli = plane:GetAttribute("FCHeli") == true and not f.isCar
	if f.isHeli then
		f.perf.max = 420 / Shared.KMH -- км/ч на приборе
		f.perf.accel = f.perf.max * 0.45
		f.perf.takeoff = 0
		f.perf.stall = 0
		plane:SetAttribute("TakeoffKmh", 0)
		plane:SetAttribute("StallKmh", 0)
		plane:SetAttribute("FCCar", false)
		f.isCar = false
	end
	-- модель приходит к игроку целиком, а не по деталям: иначе копия на экране выходила без колёс
	pcall(function() plane.ModelStreamingMode = Enum.ModelStreamingMode.Atomic end)
	plane.Parent = flightsFolder
	flights[owner] = f

	f.pilotSeat = plane:FindFirstChild("PilotSeat", true)
	f.pilotSeat.HeadsUpDisplay = false
	f.pilotSeat.MaxSpeed = 0
	f.pilotSeat.Torque = 0
	f.seats = {}
	for _, d in ipairs(plane:GetDescendants()) do
		if d:IsA("Seat") or d:IsA("VehicleSeat") then
			d.Disabled = false
			table.insert(f.seats, d)
		end
	end
	if (f.isCar or f.isHeli) and #f.seats < 2 then -- у танков и вертолёта своих кресел нет: второе место рядом с пилотом
		local s = Instance.new("Seat")
		s.Name = "PassengerSeat"
		s.Size = Vector3.new(1.6, 0.4, 1.6)
		s.Transparency = 1
		s.Anchored, s.CanCollide, s.CastShadow = true, false, false
		s.CFrame = f.pilotSeat.CFrame * CFrame.new(2.4, 0, 0)
		s.Parent = f.pilotSeat.Parent
		table.insert(f.seats, s)
	end
	local roof = roofParts(plane)
	for _, s in ipairs(f.seats) do
		local ok, covered = pcall(seatCovered, roof, s)
		s:SetAttribute("FCHideRider", ok and not covered)
	end
	if f.isCar then
		task.defer(function() bindCarZombieTouch(f) end)
	end

	f.gearParts = {}
	for _, d in ipairs(plane:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("FCGear") then table.insert(f.gearParts, d) end
	end
	f.hasGear = #f.gearParts > 0
	f.gearDown = true
	f.gearJamUntil = 0
	f.hordeAt = os.clock() + CFG.HORDE_FIRST
	f.overrunT = 0

	-- пропеллеры: группы по двигателям. Каждой лопасти записываем, как она стоит относительно
	-- самолёта и где её втулка — клиент по этим данным крутит винты плавно у себя.
	do
		local rootCF = plane.PrimaryPart.CFrame
		local groups, order = {}, {}
		for _, d in ipairs(plane:GetDescendants()) do
			if d:IsA("BasePart") and d:GetAttribute("FCProp") then
				if f.isHeli and d:GetAttribute("FCSpin") == nil then
					local n = string.lower(d.Name)
					d:SetAttribute("FCSpin", string.find(n, "tail", 1, true) and "Z" or "Y")
				end
				local pk = d:GetAttribute("FCPropKey")
				local slot = d:GetAttribute("FCEngine")
				local key = pk or (slot and ("s" .. slot)) or ("p" .. #order + 1)
				if not groups[key] then
					groups[key] = { key = key, parts = {} }
					table.insert(order, groups[key])
				end
				table.insert(groups[key].parts, d)
			end
		end
		-- вертолёт: один несущий винт вокруг мачты и хвостовой в своей плоскости.
		-- Длинные лопасти далеко друг от друга, их нельзя сажать на разные втулки.
		if f.isHeli then
			local pool = {}
			for _, d in ipairs(plane:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "Root" and d.Name ~= "Core"
					and not d:IsA("Seat") and not d:IsA("VehicleSeat") and not d:GetAttribute("FCGear") then
					local axes = {
						{ d.Size.X, d.CFrame.RightVector },
						{ d.Size.Y, d.CFrame.UpVector },
						{ d.Size.Z, d.CFrame.LookVector },
					}
					table.sort(axes, function(a, b) return a[1] < b[1] end)
					table.insert(pool, {
						p = d, thin = axes[1][1], mid = axes[2][1], long = axes[3][1],
						thinAxis = axes[1][2], lp = rootCF:PointToObjectSpace(d.Position),
					})
				end
			end
			local blades, topY = {}, -math.huge
			for _, c in ipairs(pool) do
				if c.long > 10 and c.thin < 0.5 and c.mid < 2.5 then
					table.insert(blades, c)
					topY = math.max(topY, c.lp.Y)
				end
			end
			local mainParts, hub = {}, Vector3.zero
			for _, c in ipairs(blades) do
				if c.lp.Y >= topY - 1.5 then
					table.insert(mainParts, c.p)
					hub += c.lp
				end
			end
			if #mainParts > 0 then hub /= #mainParts end
			local function spinOf(worldAxis)
				local ax = worldAxis.Magnitude > 0.05 and worldAxis.Unit or rootCF.RightVector
				local rx = math.abs(rootCF.RightVector:Dot(ax))
				local ry = math.abs(rootCF.UpVector:Dot(ax))
				local rz = math.abs(rootCF.LookVector:Dot(ax))
				if ry >= rx and ry >= rz then return "Y" end
				if rz >= rx then return "Z" end
				return "X"
			end
			local tailParts, tailSum, tailAxis = {}, Vector3.zero, Vector3.zero
			for _, c in ipairs(pool) do
				local away = (Vector3.new(c.lp.X - hub.X, 0, c.lp.Z - hub.Z)).Magnitude
				local plate = c.thin < 0.25 and c.long > 2 and c.long < 9 and c.mid > 0.3
				local inMain = false
				for _, m in ipairs(mainParts) do
					if m == c.p then inMain = true break end
				end
				if plate and not inMain and (#mainParts == 0 or away > 10) then
					table.insert(tailParts, c.p)
					tailSum += c.lp
					tailAxis += c.thinAxis
				end
			end
			if #mainParts > 0 then
				order = { { key = "main", parts = mainParts, hub = hub, axis = "Y" } }
				if #tailParts > 0 then
					table.insert(order, {
						key = "tail", parts = tailParts, hub = tailSum / #tailParts, axis = spinOf(tailAxis),
					})
				end
			end
		end
		for _, g in ipairs(order) do
			local hub = g.hub
			if not hub then
				local s = Vector3.zero
				for _, p in ipairs(g.parts) do s += rootCF:PointToObjectSpace(p.Position) end
				hub = s / #g.parts
			end
			for _, p in ipairs(g.parts) do
				p:SetAttribute("FCBase", rootCF:ToObjectSpace(p.CFrame))
				p:SetAttribute("FCHub", hub)
				p:SetAttribute("FCGroup", g.key)
				if f.isHeli and g.axis then p:SetAttribute("FCSpin", g.axis) end
			end
		end
		print(("FlyCrash: «%s» — винтов: %d"):format(planeName, #order))
	end

	f.engineStarted = false
	f.engineN = math.max(1, plane:GetAttribute("FCEngineCount") or 1)
	if f.isCar then
		local eng = plane:GetAttribute("FCEngineSound") or "CarRoad"
		f.voice = "Car"
		f.engineSound = playSound(eng, f.core, true)
		local sk = plane:GetAttribute("FCSirenSound")
		if sk then
			for _, d in ipairs(plane:GetDescendants()) do
				if d:IsA("Sound") and d.Name == "FCSiren" then d:Destroy() end
			end
			local s = playSound(sk, f.core, true)
			if s then
				s.Name = "FCSiren"
				s.Looped = true
				s.Volume = 0.75
				s.RollOffMaxDistance = 320
				s:Stop()
			end
		end
		print(("FlyCrash: «%s» — звук машины: %s"):format(planeName, eng))
	else
		f.voice = planeVoice(plane)
		f.engineSound = playSound("Engine" .. f.voice, f.core, true)
		if not f.engineSound then f.engineSound = playSound("EngineLoop", f.core, true) end
		print(("FlyCrash: «%s» — звук: %s"):format(planeName, f.voice))
	end
	if f.engineSound then f.engineSound.Volume = 0 end

	-- другие игроки могут сесть пассажирами
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BoardPrompt"
	-- вертолёт: и пилот, и пассажир. Подпись общая, посадка по-прежнему выбирает свободное кресло
	prompt.ActionText = f.isHeli and "Сесть" or "Сесть пассажиром"
	prompt.ObjectText = planeName .. " (" .. owner.Name .. ")"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = math.max(40, f.length * 0.6 + 25)
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = f.core
	f.prompt = prompt
	prompt.Triggered:Connect(function(p)
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 or hum.SeatPart then return end
		if p == owner and not f.noSit and not f.pilotSeat.Occupant then
			f.pilotSeat.Disabled = false -- после выхода кресло выключено на секунду
			f.input.pitch, f.input.steer, f.input.vert = 0, 0, 0
			f.state.steerSm = 0
			f.pilotSeat:Sit(hum)
			return
		end
		for _, s in ipairs(f.seats) do
			if s ~= f.pilotSeat and not s.Occupant then
				s:Sit(hum)
				return
			end
		end
	end)

	f.pilotSeat:GetPropertyChangedSignal("Occupant"):Connect(function()
		if not f.pilotSeat.Occupant then
			f.input.pitch, f.input.steer, f.input.vert = 0, 0, 0
			if f.state.onGround then f.state.throttle = 0 end
		end
	end)
	-- вышел из любой техники, в том числе из самолёта: ставим рядом, иначе игрок остаётся внутри корпуса и не может выбраться
	do
		for _, seat in ipairs(f.seats) do
			local rider = seat.Occupant
			seat:GetPropertyChangedSignal("Occupant"):Connect(function()
				local left = rider
				rider = seat.Occupant
				if rider or not left or not left.Parent then return end
				seat.Disabled = true -- чтобы кресло сразу не усадило обратно
				task.delay(1.2, function() if seat.Parent then seat.Disabled = false end end)
				task.wait(0.1)
				local char = left.Parent
				if not char or not plane.Parent or left.Health <= 0 or left.SeatPart then return end
				-- игрока уже перенесли в другое место (лобби, возрождение): назад не тащим
				if (char:GetPivot().Position - plane:GetPivot().Position).Magnitude > f.length + f.span + 60 then return end
				stepOut(char, plane, not f.isCar and not f.state.onGround, not (f.isCar or f.isHeli) and seat.Position or nil)
			end)
		end
	end

	-- сразу сажаем владельца пилотом. Кресло иногда не берёт с первого раза,
	-- и игрок остаётся стоять на полосе, хотя самолёт уже создан.
	task.spawn(function()
		for _ = 1, 10 do
			if flights[owner] ~= f or f.noSit or not f.pilotSeat or not f.pilotSeat.Parent then return end
			local char = owner.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				if hum.SeatPart == f.pilotSeat then return end
				if hum.SeatPart then hum.Sit = false end
				f.pilotSeat:Sit(hum)
			end
			task.wait(0.2)
		end
	end)
	if f.noSit then
		f.plane:SetAttribute("TaxiCab", true)
	elseif f.isCar then
		msg(f, planeName .. " заведена. RT / W — газ, LT / S — тормоз и задний ход.")
	else
		msg(f, planeName .. " на стоянке. Пассажиры бегут к тебе — подожди их и лети на остров-убежище!")
	end
end

-- сесть в стоящую или чужую NPC-машину: игрок должен быть пешком
local function takeVehicle(p, planeName, cf, livery)
	if typeof(planeName) ~= "string" or typeof(cf) ~= "CFrame" then return false end
	local tmpl = hangarStore:FindFirstChild(planeName)
	if not tmpl then return false end
	local char = p.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum.SeatPart then
		HangarEvent:FireClient(p, "toast", "Сначала выйди на землю")
		return false
	end
	spawnFlight(p, planeName, Shared.LIVERIES[livery] and livery or 1, cf)
	local f = flights[p]
	if f and f.isCar then -- угнал: можно сдать барыге или оставить себе
		f.stolen = true
		f.stolenId = os.clock()
		if f.plane:GetAttribute("FCPolice") ~= true then p:SetAttribute("FCCrime", workspace:GetServerTimeNow() + 180) end
		f.plane:SetAttribute("Stolen", true)
		msg(f, "Угнал! Вези к барыге в гараж через дорогу от аэродрома — или просто катайся.")
	end
	return f ~= nil
end

---------------------------------------------------------------- СЕТЕВЫЕ СОБЫТИЯ
local function flightOfPlayer(p)
	local char = p.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if seat then
		for _, f in pairs(flights) do
			if seat:IsDescendantOf(f.plane) then return f end
		end
	end
	return nil
end

HangarEvent.OnServerEvent:Connect(function(p, action, name, livery)
	if action == "deal" then
		if CAR.deal then CAR.deal(p, name) end
	elseif action == "buy" then
		if typeof(name) ~= "string" or not hangarStore:FindFirstChild(name) then return end
		local d = pdata[p]
		local m = moneyValue(p)
		if not d or not m or d.owned[name] then return end
		local price = priceOf(name)
		if m.Value < price then
			HangarEvent:FireClient(p, "toast", "Не хватает денег: нужно $" .. price)
			return
		end
		m.Value -= price
		d.owned[name] = true
		publishOwned(p)
		showSpend(p, price, name)
		HangarEvent:FireClient(p, "toast", name .. " куплен!")
		task.spawn(savePlayer, p)
	elseif action == "fly" then
		if typeof(name) ~= "string" then return end
		local tmplFly = hangarStore:FindFirstChild(name)
		if tmplFly and tmplFly:GetAttribute("FCBaseOnly") == true then
			HangarEvent:FireClient(p, "toast", "На военной базе — угони с площадки")
			return
		end
		local d = pdata[p]
		if not d or not d.owned[name] then
			HangarEvent:FireClient(p, "toast", "Сначала купи этот самолёт")
			return
		end
		local idx = tonumber(livery) or 1
		if not Shared.LIVERIES[idx] then idx = 1 end
		spawnFlight(p, name, idx)
	elseif action == "code" then
		if typeof(name) ~= "string" then return end
		local raw = string.lower((string.gsub(name, "%s", "")))
		-- нормализуем «марк» в любом алфавите
		local codeKey = string.upper(raw)
		if raw == "марк" or raw == "mark" or raw == "mapk" then
			codeKey = "MARK"
		end
		local d = pdata[p]
		if NUMERIC_CODES_FOR_OWNER and string.match(codeKey, "^%d+$") then
			if IS_STUDIO or p.UserId == game.CreatorId then
				local sum = math.clamp(tonumber(codeKey) or 0, 1, 10000000)
				addMoney(p, sum, "Код владельца")
				task.spawn(savePlayer, p)
			else
				HangarEvent:FireClient(p, "toast", "Коды-суммы работают только у владельца игры")
			end
			return
		end
		local amount = CODES[codeKey] or CODES[string.upper(raw)]
		if not d or not amount then
			HangarEvent:FireClient(p, "toast", "Такого кода нет")
			return
		end
		local usedKey = (codeKey == "MARK" or codeKey == "МАРК" or codeKey == "MAPK") and "MARK" or codeKey
		if d.used[usedKey] then
			HangarEvent:FireClient(p, "toast", "Этот код ты уже активировал")
			return
		end
		d.used[usedKey] = true
		addMoney(p, amount, "Промокод " .. usedKey)
		HangarEvent:FireClient(p, "toast", ("Код активирован: +$%d"):format(amount))
		task.spawn(savePlayer, p)
	elseif action == "lights" or (action == "gear" and flights[p] and flights[p].isCar) then
		local f = flightOfPlayer(p) or flights[p]
		if not f or getPilot(f) ~= p or not f.isCar then return end
		local on = f.plane:GetAttribute("Siren") ~= true
		f.plane:SetAttribute("Siren", on)
		f.plane:SetAttribute("FCHasLights", true)
		msg(f, on and "Мигалка включена." or "Мигалка выключена.")
	elseif action == "headlights" then -- фары: левый стик на геймпаде, L на клавиатуре
		local f = flightOfPlayer(p) or flights[p]
		if not f or getPilot(f) ~= p or not f.isCar then return end
		local on = f.plane:GetAttribute("FCHeadlights") ~= true
		f.plane:SetAttribute("FCHeadlights", on)
		msg(f, on and "Фары включены." or "Фары выключены.")
	elseif action == "nitro" then
		local f = flightOfPlayer(p) or flights[p]
		if not f or getPilot(f) ~= p or not f.isCar or f.state.crashed then return end
		local now = os.clock()
		if now < (f.nitroReady or 0) then
			msg(f, ("Нитро через %d с."):format(math.max(1, math.ceil((f.nitroReady or now) - now))))
			return
		end
		f.nitroUntil = now + 1.7
		f.nitroReady = now + 6.7
		f.plane:SetAttribute("Nitro", "on")
		f.plane:SetAttribute("NitroLeft", 2)
		msg(f, "НИТРО!")
	elseif action == "gear" then
		for _, f in pairs(flights) do
			if getPilot(f) == p then
				if f.isCar then return end
				if not f.hasGear then
					msg(f, "У этой модели шасси не убираются.")
				elseif os.clock() < (f.gearJamUntil or 0) then
					msg(f, "Шасси заклинило! Подожди.")
				elseif f.state.onGround and f.gearDown then
					msg(f, "На земле шасси не убрать — сначала взлети.")
				else
					setGear(f, not f.gearDown)
					msg(f, f.gearDown and "Шасси выпущены." or "Шасси убраны. +12% к скорости.")
				end
				return
			end
		end
	elseif action == "respawn" then
		local f = flights[p]
		if f then
			CAR.noPark = true -- «заново»: старый не оставляем на стоянке
			pcall(spawnFlight, p, f.name, f.livery)
			CAR.noPark = false
		end
	elseif action == "leave" then
		destroyFlight(p)
	elseif action == "weapon" then
		local kind = name
		if typeof(kind) ~= "string" then return end
		local f = flightOfPlayer(p) or flights[p]
		if kind == "shell" then
			if not f or f.state.crashed or getPilot(f) ~= p then return end
			if f.plane:GetAttribute("FCTank") ~= true then return end
			local nowS = os.clock()
			if nowS < (f.shellCd or 0) then return end
			f.shellCd = nowS + 1.05
			local yawS = f.input.turretYaw or 0
			local pitchS = f.input.turretPitch or 0
			local pivotS = f.plane:GetPivot()
			local paramsS = RaycastParams.new()
			paramsS.FilterType = Enum.RaycastFilterType.Exclude
			paramsS.FilterDescendantsInstances = { f.plane, p.Character }
			local muzzle, dirS = Shared.tankShot(f.plane, pivotS, yawS, pitchS, paramsS) -- тот же расчёт рисует прицел
			-- вспышка у дула: видно, что выстрел был
			do
				local flash = Instance.new("Part")
				flash.Name = "MuzzleFlash"
				flash.Shape = Enum.PartType.Ball
				flash.Size = Vector3.new(4, 4, 4)
				flash.Color = Color3.fromRGB(255, 225, 130)
				flash.Material = Enum.Material.Neon
				flash.Anchored, flash.CanCollide, flash.CanQuery, flash.CanTouch, flash.CastShadow = true, false, false, false, false
				flash.CFrame = CFrame.new(muzzle)
				flash.Parent = workspace
				game:GetService("TweenService"):Create(flash, TweenInfo.new(0.18), { Size = Vector3.new(9, 9, 9), Transparency = 1 }):Play()
				Debris:AddItem(flash, 0.25)
			end
			local shell = Instance.new("Part")
			shell.Name = "TankShell"
			shell.Shape = Enum.PartType.Ball
			shell.Size = Vector3.new(1.6, 1.6, 1.6)
			shell.Color = Color3.fromRGB(255, 150, 40)
			shell.Material = Enum.Material.Neon
			shell.Anchored = true
			shell.CanCollide = false
			shell.CanQuery = false
			shell.CanTouch = false
			shell.CFrame = CFrame.new(muzzle)
			shell.Parent = workspace
			local who = p
			local flyDir = dirS
			task.spawn(function()
				local pos = muzzle
				local vel = flyDir * Shared.SHELL_SPEED
				local t0 = os.clock()
				while shell.Parent and os.clock() - t0 < Shared.SHELL_LIFE do
					local dt = task.wait()
					vel = vel + Vector3.new(0, -Shared.SHELL_DROP, 0) * dt
					local nxt = pos + vel * dt
					local step = nxt - pos
					local hit = workspace:Raycast(pos, step, paramsS)
					if hit and (hit.Position - muzzle).Magnitude > 6 then
						pos = hit.Position
						break
					end
					pos = nxt
					shell.CFrame = CFrame.new(pos)
				end
				if shell.Parent then shell:Destroy() end
				table.insert(pendingBlasts, { pos = pos, dir = flyDir, player = who })
			end)
			return
		end
		if not f or f.state.crashed or not f.armed or getPilot(f) ~= p then return end
		local now = os.clock()
		local pivot = f.plane:GetPivot()
		local nose = pivot.LookVector
		local drop = pivot.Position + nose * (f.length * 0.35) - Vector3.new(0, 2, 0)
		if kind == "gun" then
			if now < (f.gunCd or 0) then return end
			f.gunCd = now + 0.08
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { f.plane, p.Character }
			local hit = workspace:Raycast(drop, nose * 600, params)
			local att0 = Instance.new("Attachment")
			att0.WorldPosition = drop
			att0.Parent = workspace.Terrain
			local att1 = Instance.new("Attachment")
			att1.WorldPosition = hit and hit.Position or (drop + nose * 400)
			att1.Parent = workspace.Terrain
			local beam = Instance.new("Beam")
			beam.Attachment0 = att0
			beam.Attachment1 = att1
			beam.Width0, beam.Width1 = 0.35, 0.05
			beam.Color = ColorSequence.new(Color3.fromRGB(255, 220, 80))
			beam.FaceCamera = true
			beam.Parent = workspace.Terrain
			game:GetService("Debris"):AddItem(att0, 0.08)
			game:GetService("Debris"):AddItem(att1, 0.08)
			game:GetService("Debris"):AddItem(beam, 0.08)
			local zf = workspace:FindFirstChild("ZombiesLive")
			if zf then
				local aim = hit and hit.Position or (drop + nose * 250)
				for _, z in ipairs(zf:GetChildren()) do
					local h = z:FindFirstChildOfClass("Humanoid")
					local root = z:FindFirstChild("HumanoidRootPart") or z.PrimaryPart
					if h and root and h.Health > 0 and (root.Position - aim).Magnitude < 18 then
						h:TakeDamage(55)
						if h.Health <= 0 then
							addZombieKills(p, 1)
							addMoney(p, CFG.ZOMBIE_REWARD, "Пулемёт")
						end
					end
				end
			end
			-- пулемёт по чужим танкам на базе / патрулю
			if hit then
				local node = hit.Instance
				while node and node ~= workspace do
					if node:IsA("Model") and node:GetAttribute("FCWrecked") ~= true
						and (node:GetAttribute("FCChaseTank") == true
							or (node.Parent and node.Parent.Name == "MilitaryPark"
								and (node:GetAttribute("FCTank") == true
									or string.find(string.lower(node.Name), "tank", 1, true)
									or string.find(string.lower(node.Name), "танк", 1, true)
									or string.find(string.lower(node.Name), "bradley", 1, true)
									or string.find(string.lower(node.Name), "btr", 1, true)))) then
						local hull = math.max(0, (node:GetAttribute("Hull") or 100) - 4)
						node:SetAttribute("Hull", hull)
						if hull <= 0 then
							explodeWreck(node, hit.Position, { radius = 40 })
						end
						break
					end
					node = node.Parent
				end
			end
		elseif kind == "bomb" or kind == "nuke" then
			local cdKey = kind == "nuke" and "nukeCd" or "bombCd"
			local wait = kind == "nuke" and 12 or 2.5
			if now < (f[cdKey] or 0) then
				msg(f, kind == "nuke" and "Атомка перезаряжается..." or "Бомба перезаряжается...")
				return
			end
			f[cdKey] = now + wait
			local bomb = Instance.new("Part")
			bomb.Name = kind == "nuke" and "Nuke" or "Bomb"
			bomb.Shape = Enum.PartType.Ball
			bomb.Size = kind == "nuke" and Vector3.new(4, 4, 4) or Vector3.new(2, 2, 2)
			bomb.Color = kind == "nuke" and Color3.fromRGB(40, 200, 80) or Color3.fromRGB(40, 40, 40)
			bomb.Material = Enum.Material.Neon
			bomb.Anchored = true
			bomb.CanCollide = false
			bomb.CanQuery = false
			bomb.CanTouch = false
			-- под брюхом, а не внутри корпуса
			local under = pivot.Position - pivot.UpVector * (f.height or 6) * 0.6 - Vector3.new(0, 3, 0)
			bomb.CFrame = CFrame.new(under)
			bomb.Parent = workspace
			local radius = kind == "nuke" and 120 or 28
			local pressure = kind == "nuke" and 500000 or 80000
			local done = false
			local function boom()
				if done or not bomb.Parent then return end
				done = true
				local pos = bomb.Position
				bomb:Destroy()
				local ex = Instance.new("Explosion")
				ex.ExplosionType = Enum.ExplosionType.NoCraters -- землю не рвём
				ex.Position = pos
				ex.BlastRadius = radius
				ex.BlastPressure = pressure
				ex.DestroyJointRadiusPercent = 0
				ex.Parent = workspace
				playSoundAt("Explosion", pos)
				pcall(CAR.blastProps, pos, kind == "nuke" and 120 or 28)
				pcall(CAR.blastFuel, pos, kind == "nuke" and 120 or 20)
				pcall(CAR.blastSites, pos, kind == "nuke" and 120 or 16, kind == "nuke" and 1000 or 100)
				if kind == "nuke" then
					task.spawn(function()
						local TS = game:GetService("TweenService")
						local fx = Instance.new("Model")
						fx.Name = "NukeFx"
						fx.Parent = workspace
						Debris:AddItem(fx, 16)
						local function ball(name, size, color, mat, cf, shape)
							local b = Instance.new("Part")
							b.Name = name
							b.Shape = shape or Enum.PartType.Ball
							b.Size = size
							b.Color = color
							b.Material = mat
							b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch, b.CastShadow = true, false, false, false, false
							b.CFrame = cf
							b.Parent = fx
							return b
						end
						local function tw(o, t, props, style)
							TS:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
						end
						-- вспышка
						local flash = ball("Flash", Vector3.new(10, 10, 10), Color3.fromRGB(255, 255, 230), Enum.Material.Neon, CFrame.new(pos))
						local light = Instance.new("PointLight")
						light.Brightness, light.Range, light.Color = 40, 60, Color3.fromRGB(255, 220, 150)
						light.Parent = flash
						tw(flash, 1.2, { Size = Vector3.new(320, 320, 320), Transparency = 1 })
						-- огненный шар
						local fire = ball("Fireball", Vector3.new(20, 20, 20), Color3.fromRGB(255, 140, 30), Enum.Material.Neon, CFrame.new(pos))
						tw(fire, 2, { Size = Vector3.new(190, 190, 190), Color = Color3.fromRGB(255, 80, 20) })
						-- ударная волна по земле
						local ring = ball("Shockwave", Vector3.new(2, 20, 20), Color3.fromRGB(255, 230, 200), Enum.Material.Neon,
							CFrame.new(pos + Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
						ring.Transparency = 0.3
						tw(ring, 2.5, { Size = Vector3.new(2, 900, 900), Transparency = 1 })
						-- взрывы по кругу: волна сносит зомби и незакреплённое
						for i = 1, 8 do
							local a = i / 8 * math.pi * 2
							local e = Instance.new("Explosion")
							e.ExplosionType = Enum.ExplosionType.NoCraters -- землю не рвём
							e.Position = pos + Vector3.new(math.cos(a) * 60, 4, math.sin(a) * 60)
							e.BlastRadius = 60
							e.BlastPressure = 300000
							e.DestroyJointRadiusPercent = 0
							e.Parent = workspace
						end
						task.wait(1.6)
						-- гриб: ножка и шляпа поднимаются
						local stem = ball("Stem", Vector3.new(10, 40, 40), Color3.fromRGB(200, 110, 60), Enum.Material.SmoothPlastic,
							CFrame.new(pos + Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
						tw(stem, 5, { Size = Vector3.new(260, 55, 55),
							CFrame = CFrame.new(pos + Vector3.new(0, 130, 0)) * CFrame.Angles(0, 0, math.rad(90)) }, Enum.EasingStyle.Sine)
						tw(fire, 5, { Size = Vector3.new(240, 110, 240), CFrame = CFrame.new(pos + Vector3.new(0, 270, 0)),
							Color = Color3.fromRGB(150, 70, 40) }, Enum.EasingStyle.Sine)
						local cap = ball("Cap", Vector3.new(120, 60, 120), Color3.fromRGB(120, 100, 90), Enum.Material.SmoothPlastic,
							CFrame.new(pos + Vector3.new(0, 60, 0)))
						cap.Transparency = 0.2
						tw(cap, 5, { Size = Vector3.new(320, 140, 320), CFrame = CFrame.new(pos + Vector3.new(0, 290, 0)) }, Enum.EasingStyle.Sine)
						for _, s in ipairs({ 0.6, 1.4 }) do
							task.delay(s, function() playSoundAt("Explosion", pos + Vector3.new(0, 40, 0)) end)
						end
						task.wait(5.5)
						for _, part in ipairs({ stem, fire, cap }) do
							tw(part, 8, { Transparency = 1, Color = Color3.fromRGB(90, 90, 90) }, Enum.EasingStyle.Linear)
						end
					end)
				end
				local zf = workspace:FindFirstChild("ZombiesLive")
				if zf then
					local killed = 0
					for _, z in ipairs(zf:GetChildren()) do
						local h = z:FindFirstChildOfClass("Humanoid")
						local root = z:FindFirstChild("HumanoidRootPart") or z.PrimaryPart
						if h and root and h.Health > 0 and (root.Position - pos).Magnitude < radius then
							h.Health = 0
							killed += 1
						end
					end
					if killed > 0 then
						addZombieKills(p, killed)
						addMoney(p, CFG.ZOMBIE_REWARD * killed, kind == "nuke" and "Атомка" or "Бомба")
						msg(f, ("Взрыв: %d зомби. +$%d"):format(killed, CFG.ZOMBIE_REWARD * killed))
					end
				end
				local civF = workspace:FindFirstChild("Civilians")
				if civF then
					for _, c in ipairs(civF:GetChildren()) do
						local h = c:FindFirstChildOfClass("Humanoid")
						local root = c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart
						if h and root and h.Health > 0 and (root.Position - pos).Magnitude < radius then
							h.Health = 0
						end
					end
				end
				-- взрыв бьёт по другим бортам: минимум HULL_EXPLODE_MIN %
				for _, other in pairs(flights) do
					if other ~= f and other.plane and other.core and other.core.Parent and not other.state.crashed then
						local d = (other.core.Position - pos).Magnitude
						if d < radius then
							local dmg = math.max(CFG.HULL_EXPLODE_MIN, (1 - d / radius) * (kind == "nuke" and 80 or 35))
							local hull = math.max(0, (other.hull or 100) - dmg)
							other.hull = hull
							other.plane:SetAttribute("Hull", math.floor(hull + 0.5))
							if hull <= 0 then
								crash(other, "Взрывная волна")
							else
								msg(other, ("Взрывная волна! Корпус %d%%"):format(math.floor(hull)))
							end
						end
					end
				end
			end
			-- баллистика вручную: луч от прошлой точки до новой, взрыв там, куда упала
			local exclude = { f.plane, bomb }
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl.Character then table.insert(exclude, pl.Character) end
			end
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = exclude
			rp.IgnoreWater = false
			local bpos = under
			local bvel = f.state.vel + Vector3.new(0, -20, 0)
			local t0 = os.clock()
			local conn
			conn = RunService.Heartbeat:Connect(function(dt)
				if done then conn:Disconnect() return end
				dt = math.min(dt, 0.1)
				bvel += Vector3.new(0, -workspace.Gravity, 0) * dt
				local step = bvel * dt
				local hit = workspace:Raycast(bpos, step, rp)
				-- невидимые зоны и стёкла-пустышки не останавливают бомбу
				for _ = 1, 6 do
					if not hit or hit.Instance == workspace.Terrain then break end
					local inst = hit.Instance
					if inst.CanCollide and inst.Transparency < 0.95 then break end
					table.insert(exclude, inst)
					rp.FilterDescendantsInstances = exclude
					hit = workspace:Raycast(bpos, step, rp)
				end
				if hit then
					bpos = hit.Position
					if bomb.Parent then bomb.CFrame = CFrame.new(bpos) end
					conn:Disconnect()
					boom()
					return
				end
				bpos += step
				if bomb.Parent then bomb.CFrame = CFrame.new(bpos) end
				if bpos.Y < -90 or os.clock() - t0 > 15 then
					conn:Disconnect()
					boom()
				end
			end)
			msg(f, kind == "nuke" and "АТОМНАЯ бомба сброшена!" or "Бомба сброшена!")
		end
	end
end)

local function startStorm(sec)
	sec = sec or 15
	weatherToken += 1
	local tok = weatherToken
	workspace:SetAttribute("FCStorm", true) -- смена дня и ночи ждёт конца грозы
	Lighting.ClockTime = 19.2
	Lighting.Brightness = 0.6
	Lighting.FogColor = Color3.fromRGB(90, 95, 105)
	Lighting.FogStart = 40
	Lighting.FogEnd = 500
	atmo = atmo or Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		if not savedAtmo then savedAtmo = { Density = atmo.Density, Haze = atmo.Haze, Color = atmo.Color } end
		atmo.Density = 0.65
		atmo.Haze = 3
		atmo.Color = Color3.fromRGB(110, 115, 125)
	end
	task.delay(sec, function()
		if weatherToken == tok then restoreWeather() end
	end)
end

local PLANE_CHAOS = {
	gear = true, engine = true, fall = true, explosion = true,
	geese = true, drone = true, plane = true,
}

local function applyChaos(f, kind, arg, silentStorm)
	if not f or f.state.crashed then return false end
	if f.isCar and PLANE_CHAOS[kind] then return false end
	if not f.isCar and kind == "wheels" then return false end
	if kind == "weather" then
		if not silentStorm then startStorm(15) end
		msg(f, "ГРОЗОВОЙ ФРОНТ! Сильная турбулентность 15 секунд.")
	end
	local handler = CHAOS[kind]
	if not handler then return false end
	if handler(f, arg) and not f.state.crashed then
		f.state.chaosCount += 1
		return true
	end
	return false
end

local function pickAutoChaos(f)
	local pool = { "geese", "drone", "weather" }
	-- отказ двигателя только если есть живой
	local alive = {}
	for i = 1, (f.engineN or 1) do
		if not f.engineDead[i] then table.insert(alive, i) end
	end
	if #alive > 0 then table.insert(pool, "engine") end
	local kind = pool[math.random(#pool)]
	local arg = (kind == "engine") and alive[math.random(#alive)] or nil
	return kind, arg
end

local lastChaos = {}
ChaosEvent.OnServerEvent:Connect(function(p, kind, arg)
	if typeof(kind) ~= "string" then return end
	local now = os.clock()
	if now - (lastChaos[p] or 0) < CFG.CHAOS_COOLDOWN then return end
	lastChaos[p] = now

	-- цель: свой самолёт (если сидишь в нём), иначе — все самолёты в небе
	local targets = {}
	local mine = flightOfPlayer(p) or flights[p]
	if mine and not mine.state.crashed then
		targets = { mine }
	else
		for _, f in pairs(flights) do
			if not f.state.crashed then table.insert(targets, f) end
		end
	end

	if kind == "sound" then
		local allowed = { EngineStart = true, Pilots = true, Stewardess = true, Alarm = true, PullUp = true }
		if typeof(arg) == "string" and allowed[arg] then
			for _, f in ipairs(targets) do playSound(arg, f.core) end
		end
		return
	end
	if kind == "weather" then
		startStorm(15)
	end
	for _, f in ipairs(targets) do
		applyChaos(f, kind, arg, kind == "weather")
	end
end)

InputEvent.OnServerEvent:Connect(function(p, pitch, steer, throttle, vert, tYaw, tPitch)
	if typeof(pitch) ~= "number" or typeof(steer) ~= "number" or typeof(throttle) ~= "number" then return end
	if pitch ~= pitch or steer ~= steer or throttle ~= throttle then return end
	for _, f in pairs(flights) do
		if getPilot(f) == p then
			f.input.pitch = math.clamp(pitch, -1, 1)
			f.input.steer = math.clamp(steer, -1, 1)
			f.state.throttle = math.clamp(throttle, 0, 1)
			local v = (typeof(vert) == "number" and vert == vert) and vert or 0
			f.input.vert = math.clamp(v, -1, 1)
			if typeof(tYaw) == "number" and tYaw == tYaw then
				f.input.turretYaw = tYaw
			end
			if typeof(tPitch) == "number" and tPitch == tPitch then
				f.input.turretPitch = math.clamp(tPitch, -0.5, 0.7)
			end
			return
		end
	end
end)

---------------------------------------------------------------- ФИЗИКА (аркадная)
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local function setFilter(f)
	local list = { debrisFolder, f.plane }
	local zf = workspace:FindFirstChild("ZombiesLive")
	if zf then table.insert(list, zf) end
	local cf = workspace:FindFirstChild("Civilians")
	if cf then table.insert(list, cf) end
	-- деревья не препятствие: их сносит smashTrees, а не они — самолёт
	for _, n in ipairs({ "Vegetation", "FelledTrees" }) do
		local v = workspace:FindFirstChild(n)
		if v then table.insert(list, v) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(list, p.Character) end
	end
	rayParams.FilterDescendantsInstances = list
end

local function groundBelow(pos, fromY)
	local hit = workspace:Raycast(Vector3.new(pos.X, fromY, pos.Z), Vector3.new(0, -3000, 0), rayParams)
	return hit and hit.Position.Y or -math.huge
end

local function killZombieHit(f, z)
	if not z or not z.Parent then return false end
	local h = z:FindFirstChildOfClass("Humanoid")
	local root = z:FindFirstChild("HumanoidRootPart") or z:FindFirstChild("Torso") or z.PrimaryPart
	if not (h and root and h.Health > 0) then return false end
	h.Health = 0
	pcall(function()
		root.AssemblyLinearVelocity = (f.state and f.state.vel or Vector3.zero) * 0.9 + Vector3.new(0, 70, 0)
	end)
	local pilot = getPilot(f)
	if pilot then
		addZombieKills(pilot, 1)
		addMoney(pilot, CFG.ZOMBIE_REWARD, "Сбит зомби")
		msg(f, "Сбит зомби! +$" .. CFG.ZOMBIE_REWARD)
	end
	return true
end

local function modelInZombies(inst, zf)
	local a = inst
	while a and a ~= workspace do
		if a.Parent == zf and a:IsA("Model") then return a end
		a = a.Parent
	end
	return nil
end

local function hitWalkers(f)
	local isCar = f.isCar or (f.plane and f.plane:GetAttribute("FCCar") == true)
	local minSpd = isCar and 2 or 15
	if f.state.speed < minSpd then return end
	local zf = workspace:FindFirstChild("ZombiesLive")
	if not zf or #zf:GetChildren() == 0 then return end
	local center = (f.core and f.core.Parent and f.core.Position)
		or (f.plane and f.plane:GetPivot().Position)
		or f.state.pos
	local r = isCar and math.max(28, (f.length or 12) * 1.6, (f.span or 6) + 10) or math.max(10, f.length * 0.45)
	local maxDy = isCar and 14 or 40
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { zf }
	local hitParts = workspace:GetPartBoundsInRadius(center, r, params)
	local seen = {}
	for _, p in ipairs(hitParts) do
		local z = modelInZombies(p, zf)
		if z and not seen[z] then
			seen[z] = true
			local root = z:FindFirstChild("HumanoidRootPart") or z:FindFirstChild("Torso") or z.PrimaryPart
			if root and math.abs(root.Position.Y - center.Y) <= maxDy then
				killZombieHit(f, z)
			end
		end
	end
	for _, z in ipairs(zf:GetChildren()) do
		if not seen[z] then
			local root = z:FindFirstChild("HumanoidRootPart") or z:FindFirstChild("Torso") or z.PrimaryPart
			if root then
				local d = root.Position - center
				if Vector3.new(d.X, 0, d.Z).Magnitude < r and math.abs(d.Y) <= maxDy then
					killZombieHit(f, z)
				end
			end
		end
	end
end

bindCarZombieTouch = function(f)
	if not f.isCar or not f.plane then return end
	for _, p in ipairs(f.plane:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 0.95 then
			p.Touched:Connect(function(hit)
				if not f.state or f.state.speed < 1.5 or f.state.crashed then return end
				local zf = workspace:FindFirstChild("ZombiesLive")
				local m = modelInZombies(hit, zf) or hit:FindFirstAncestorOfClass("Model")
				if not m then return end
				if zf and m.Parent == zf then
					killZombieHit(f, m)
				elseif m:FindFirstChildOfClass("Humanoid") and string.find(string.lower(m.Name), "zombi", 1, true) then
					killZombieHit(f, m)
				end
			end)
		end
	end
end

local function spawnDriftMarks(f, dt)
	if not f.isCar or not f.state.onGround or f.state.speed < 12 then return end
	local steer = math.abs(f.input.steer or 0)
	if steer < 0.35 and f.state.speed < f.perf.max * 0.55 then return end
	-- дрифт: сильный руль или резкий поворот на скорости
	local drift = steer > 0.45 or (steer > 0.25 and f.state.speed > f.perf.max * 0.4)
	if not drift then return end
	f.driftT = (f.driftT or 0) + dt
	if f.driftT < 0.07 then return end
	f.driftT = 0
	local pivot = f.plane:GetPivot()
	local folder = workspace:FindFirstChild("TireTracks")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "TireTracks"
		folder.Parent = workspace
	end
	for _, side in ipairs({ -1, 1 }) do
		local mark = Instance.new("Part")
		mark.Name = "Skid"
		mark.Size = Vector3.new(0.9, 0.12, 3.2)
		mark.Anchored = true
		mark.CanCollide = false
		mark.CanQuery = false
		mark.CanTouch = false
		mark.Material = Enum.Material.SmoothPlastic
		mark.Color = Color3.fromRGB(18, 18, 18)
		mark.Transparency = 0.15
		local off = pivot * CFrame.new(side * ((f.span or 6) * 0.35), 0.08, (f.length or 10) * 0.15)
		mark.CFrame = CFrame.new(off.Position) * CFrame.Angles(0, f.state.yaw + (-f.input.steer) * 0.35, 0)
		mark.Parent = folder
		game:GetService("Debris"):AddItem(mark, 12)
	end
end

local function settleLanding(f)
	local st = f.state
	if st.onGround and st.flew and st.speed < 1.5 then
		st.flew = false
		st.airborneTime = 0
		local pilot = getPilot(f)
		local zone, zoneGoal = zoneOf(st.pos)
		local atSafe = zone == "island"
		local bonus
		local delivered = 0
		local deliver = f.passengers > 0 and zone and (atSafe or zone ~= f.pickupZone)
		-- машина: награда только за довезённых людей, просто остановка ничего не даёт
		if f.isCar and not deliver then return end
		-- доставка: в убежище всегда, в город/аэропорт — если люди сели в другом месте
		if deliver then
			delivered = f.passengers
			bonus = delivered * CFG.FARE + st.chaosCount * CFG.CHAOS_BONUS
			f.passengers = 0
			f.announced = false
			f.plane:SetAttribute("Passengers", 0)
			local r = pilot and pilot:FindFirstChild("leaderstats") and pilot.leaderstats:FindFirstChild("Спасено")
			if r then r.Value += delivered end
			-- люди выходят через дверь слева от носа и идут к терминалу
			local cf = f.plane.PrimaryPart.CFrame
			local door = cf:PointToWorldSpace(Vector3.new(-(math.min(f.span, f.length) * 0.08 + 7), 0, -f.length * 0.28))
			disembarkEvent:Fire(door, math.min(delivered, 16), -cf.RightVector, zoneGoal)
			f.pickupZone = nil
			task.spawn(refreshTop, false)
		else
			bonus = CFG.LANDING_REWARD + st.chaosCount * CFG.CHAOS_BONUS
		end
		addMoney(pilot, bonus, delivered > 0 and ("Спасено пассажиров: " .. delivered) or "Мягкая посадка")
		for _, s in ipairs(f.seats) do
			if s ~= f.pilotSeat and s.Occupant then
				addMoney(Players:GetPlayerFromCharacter(s.Occupant.Parent), CFG.PASSENGER_REWARD, "Долетел пассажиром")
			end
		end
		if st.fireStart then
			st.fireStart = nil
			if f.fireSound then f.fireSound:Destroy() f.fireSound = nil end
			for _, n in ipairs({ "CabinFire", "CabinSmoke" }) do
				local o = f.core:FindFirstChild(n)
				if o then o:Destroy() end
			end
		end
		if delivered > 0 then
			local where = atSafe and "УБЕЖИЩЕ!" or (zone == "city" and "ГОРОД!" or "АЭРОПОРТ!")
			msg(f, ("%s Доставлено пассажиров: %d. Пилот +$%d. Лети за новыми!"):format(where, delivered, bonus))
		elseif f.passengers > 0 and zone then
			msg(f, ("Мягкая посадка! +$%d. Пассажиров везут в другое место: в город, аэропорт или на остров."):format(bonus))
		elseif atSafe then
			msg(f, ("Сел в убежище, но без пассажиров. +$%d. Возвращайся в аэропорт за людьми."):format(bonus))
		else
			msg(f, ("Мягкая посадка! +$%d. Пережито ЧП: %d"):format(bonus, st.chaosCount))
		end
		st.chaosCount = 0
		if pilot then task.spawn(savePlayer, pilot) end
	end
end

local function stepHeli(f, dt, now)
	local st = f.state
	local pitchIn, steerIn = f.input.pitch, f.input.steer
	if not f.engineStarted and st.throttle > 0.02 then
		f.engineStarted = true
		playSound("EngineStart", f.core)
	end
	if f.engineSound then
		f.engineSound.Volume = f.engineStarted and (0.4 + st.throttle * 0.5) or 0
		f.engineSound.PlaybackSpeed = 0.9 + st.throttle * 0.35
	end
	-- стик — только ход вперёд и назад на той же высоте, нос наклоняется чуть-чуть для вида.
	-- высоту меняют только курки: правый вверх, левый вниз
	local axis = math.clamp(pitchIn, -1, 1)
	local vert = math.clamp(f.input.vert or 0, -1, 1)
	local wantPitch = -axis * 0.16
	st.pitch += (wantPitch - st.pitch) * math.min(dt * 2.4, 1)
	st.yaw -= steerIn * 1.15 * dt
	-- влево крен влево, вправо вправо
	st.roll += ((-steerIn * 0.55) - st.roll) * math.min(dt * 3.5, 1)
	local want = (math.abs(axis) > 0.05 and st.throttle > 0.05) and (axis * f.perf.max) or 0
	local follow = (math.abs(axis) > 0.05) and 1.15 or 2.4
	st.speed += (want - st.speed) * math.min(dt * follow, 1)
	st.speed = math.clamp(st.speed, -f.perf.max * 0.72, f.perf.max)
	local targetClimb
	if not f.engineStarted and math.abs(vert) < 0.05 and math.abs(axis) < 0.05 then
		targetClimb = -8
	elseif math.abs(vert) < 0.05 then
		targetClimb = 0
	else
		targetClimb = vert * 36
	end
	st.climb = st.climb or 0
	st.climb += (targetClimb - st.climb) * math.min(dt * 1.05, 1)
	local climb = st.climb
	local rot = CFrame.Angles(0, st.yaw, 0) * CFrame.Angles(st.pitch, 0, 0)
	local vel = CFrame.Angles(0, st.yaw, 0).LookVector * st.speed + Vector3.new(0, climb, 0)
	st.vel = vel
	local oldPos = st.pos
	local newPos = oldPos + vel * dt
	setFilter(f)
	local gY = groundBelow(newPos, math.max(oldPos.Y, newPos.Y) + 8)
	st.groundY = gY
	local pad = 2
	if gY > -500 and newPos.Y < gY + pad then
		newPos = Vector3.new(newPos.X, gY + pad, newPos.Z)
		vel = Vector3.new(vel.X, math.max(vel.Y, 0), vel.Z)
		st.vel = vel
		st.onGround = climb < 6
	elseif gY > -500 and newPos.Y > gY + pad + 1.2 then
		st.onGround = false
	end
	if math.abs(st.speed) > 22 and f.plane.PrimaryPart then
		local newCF = CFrame.new(newPos) * rot
		local oldCF = f.plane.PrimaryPart.CFrame
		for _, probe in ipairs(f.probes) do
			local a = oldCF:PointToWorldSpace(probe.offset)
			local b = newCF:PointToWorldSpace(probe.offset)
			local d = b - a
			if d.Magnitude > 0.2 then
				local hit = workspace:Raycast(a, d, rayParams)
				if hit and hit.Normal.Y < 0.45 then
					st.pos = newPos
					for _, other in pairs(flights) do
						if other ~= f and hit.Instance:IsDescendantOf(other.plane) then
							crash(other, "В тебя врезался " .. f.owner.Name)
						end
					end
					CAR.blowParked(hit.Instance, vel * 0.3)
					crash(f, probe.name .. " врезался")
					return
				end
			end
		end
	end
	if newPos.Y < -25 then
		st.pos = newPos
		crash(f, "Провал за край мира")
		return
	end
	if not st.onGround then
		st.airborneTime += dt
		if st.airborneTime > 2 then st.flew = true end
	end
	st.pos = newPos
	local planeCF = CFrame.new(newPos) * rot * CFrame.Angles(0, 0, st.roll)
	f.plane:PivotTo(planeCF)
	PoseEvent:FireAllClients(f.plane, planeCF, st.vel)
	f.plane:SetAttribute("EngineOn", f.engineStarted == true)
	settleLanding(f)
end

local function stepFlight(f, dt, now)
	if f.isHeli then
		stepHeli(f, dt, now)
		return
	end
	local st, perf = f.state, f.perf
	local pitchIn, steerIn = f.input.pitch, f.input.steer
	if now < st.lostControlUntil then
		pitchIn = -1
		steerIn = math.sin(now * 2.5)
	end

	local alive, left, right = engineCounts(f)
	if not f.engineStarted and st.throttle > 0.02 then
		f.engineStarted = true
		playSound("EngineStart", f.core)
	end
	if f.engineSound then
		f.engineSound.Volume = f.engineStarted and (0.35 + st.throttle * 0.65) * (alive / math.max(1, f.engineN or 1)) or 0
		local base = (f.voice == "Small") and 1.05 or ((f.voice == "Med") and 0.92 or 0.8)
		f.engineSound.PlaybackSpeed = base + st.throttle * 0.28 + (st.speed / perf.max) * 0.18
	end

	-- автоматические звуки по ходу полёта
	if st.onGround then
		if not f.rollSound and st.throttle > 0.45 and st.speed > perf.takeoff * 0.22 then
			f.rollSound = true
			playSound("Takeoff" .. (f.voice or "Jet"), f.core)
		end
	else
		f.rollSound = false
		local altM = (st.pos.Y - (st.groundY or 0)) * Shared.ALT
		local vsM = st.vel.Y * Shared.ALT
		-- «PULL UP»: низко и быстро снижаешься
		if altM < 80 and vsM < -12 and now - (f.lastPullUp or 0) > 3 then
			f.lastPullUp = now
			playSound("PullUp", f.core)
		end
		-- переговоры пилотов в спокойном полёте
		if st.airborneTime > 20 and now - (f.lastChatter or 0) > 75 then
			f.lastChatter = now
			playSound("Pilots", f.core)
		end
	end
	local target = st.throttle * perf.max * (alive / math.max(1, f.engineN or 1)) * ((f.hasGear and not f.gearDown) and 1.12 or 1)
	local diff = target - st.speed
	-- разгон быстрее, снижение плавное: газ − не обнуляет скорость мгновенно
	local rate = (diff > 0) and perf.accel or (st.onGround and perf.accel * 0.55 or perf.accel * 0.22)
	st.speed += math.clamp(diff, -rate * dt, rate * dt)
	if not st.onGround then
		st.speed -= math.sin(st.pitch) * CFG.CLIMB_DRAG * dt
	elseif st.throttle < 0.05 then
		st.speed -= perf.accel * 1.2 * dt -- тормоза на земле только при газе 0
	end
	st.speed = math.clamp(st.speed, 0, perf.max * 1.3)

	local targetRoll = 0
	if st.onGround then
		if st.speed >= perf.takeoff then
			st.pitch = math.clamp(st.pitch + pitchIn * perf.pitch * dt, 0, 0.45)
		else
			st.pitch = 0
		end
		st.yaw -= steerIn * 0.6 * dt * math.clamp(st.speed / 15, 0, 1)
	else
		st.pitch = math.clamp(st.pitch + pitchIn * perf.pitch * dt, -1.2, 1.0)
		st.yaw -= steerIn * perf.turn * dt
		st.yaw += (right - left) * 0.06 * dt
		targetRoll = -steerIn * 0.7 + (right - left) * 0.08
		if st.speed < perf.stall then
			st.pitch -= 0.6 * dt
		end
		if now < st.turbulenceUntil then
			st.pitch += math.noise(now * 1.7, 3.1) * 1.2 * dt
			targetRoll += math.noise(now * 2.3, 7.7) * 0.6
		end
	end
	st.roll += (targetRoll - st.roll) * math.min(dt * 3, 1)

	local rot = CFrame.Angles(0, st.yaw, 0) * CFrame.Angles(st.pitch, 0, 0)
	local vel = rot.LookVector * st.speed
	if not st.onGround and st.speed < perf.stall then
		vel += Vector3.new(0, -(perf.stall - st.speed) * 0.8, 0)
	end
	st.vel = vel

	local oldPos = st.pos
	local newPos = oldPos + vel * dt
	local newCF = CFrame.new(newPos) * rot * CFrame.Angles(0, 0, st.roll)

	setFilter(f)
	local gY = groundBelow(newPos, math.max(oldPos.Y, newPos.Y) + 3)
	st.groundY = gY
	if gY == -math.huge and newPos.Y < -300 then
		crash(f, "Упал в пустоту")
		return
	end

	if st.speed > 5 then
		local oldCF = f.plane.PrimaryPart.CFrame
		for _, probe in ipairs(f.probes) do
			local a = oldCF:PointToWorldSpace(probe.offset)
			local b = newCF:PointToWorldSpace(probe.offset)
			local d = b - a
			if d.Magnitude > 0.01 then
				local hit = workspace:Raycast(a, d + d.Unit * 2, rayParams)
				if hit then
					local wall = hit.Normal.Y < 0.7
					local hard = vel.Y < CFG.HARD_LANDING_VY or st.pitch < -0.45
					if wall or hard then
						st.pos = newPos
						local what = hit.Instance.Name
						if hit.Instance == workspace.Terrain then
							what = hit.Material == Enum.Material.Water and "воду" or "гору"
						end
						-- врезался в чужой самолёт — разбиваются оба
						for _, other in pairs(flights) do
							if other ~= f and hit.Instance:IsDescendantOf(other.plane) then
								what = "самолёт " .. other.owner.Name
								crash(other, "В тебя врезался " .. f.owner.Name)
							end
						end
						CAR.blowParked(hit.Instance, vel * 0.3)
						crash(f, probe.name .. " врезался в " .. what)
						return
					end
				end
			end
		end
	end

	if newPos.Y <= gY then
		if not st.onGround then
			if f.hasGear and not f.gearDown then
				st.pos = newPos
				crash(f, "Посадка без шасси")
				return
			end
			if vel.Y < CFG.HARD_LANDING_VY or st.pitch < -0.45 or math.abs(st.roll) > 0.8 then
				st.pos = newPos
				crash(f, "Жёсткая посадка")
				return
			end
			if not onRunway(newPos) and st.speed > perf.takeoff * 1.8 then
				st.pos = newPos
				crash(f, "Посадка мимо полосы")
				return
			end
			st.onGround = true
			f.hordeAt = os.clock() + CFG.HORDE_FIRST
			f.overrunT = 0
			playSound("Landing", f.core)
			msg(f, "Касание! Сбрось газ (S) и остановись.")
		end
		newPos = Vector3.new(newPos.X, gY, newPos.Z)
		if st.pitch < 0 then st.pitch = 0 end
	elseif st.onGround and gY > -500 and newPos.Y > gY + 2 and newPos.Y - gY < 12 then
		if st.speed >= perf.takeoff * 0.9 then
			st.onGround = false
			msg(f, "Взлёт! Набирай высоту.")
		else
			newPos = Vector3.new(newPos.X, math.max(gY, newPos.Y - 40 * dt), newPos.Z)
		end
	elseif st.onGround then
		newPos = Vector3.new(newPos.X, math.max(gY, newPos.Y), newPos.Z)
	end

	hitWalkers(f)
	spawnDriftMarks(f, dt)

	-- защита от провала в бездну (вода/край карты)
	if newPos.Y < -25 then
		st.pos = newPos
		crash(f, "Провал за край мира")
		return
	end

	if not st.onGround then
		st.airborneTime += dt
		if st.airborneTime > 5 then st.flew = true end
	end

	st.pos = newPos
	local planeCF = CFrame.new(newPos) * rot * CFrame.Angles(0, 0, st.roll)
	f.plane:PivotTo(planeCF)
	-- поза уходит UnreliableRemote (атрибуты CFrame режутся сетью и дают «пинг»)
	PoseEvent:FireAllClients(f.plane, planeCF, st.vel)
	-- пропеллеры крутит клиент (плавно, каждый кадр); сервер только сообщает, что двигатель запущен
	f.plane:SetAttribute("EngineOn", f.engineStarted == true)

	-- случайные ЧП в полёте: гуси / дрон / отказ двигателя / погода
	if not st.onGround and not st.crashed and st.airborneTime >= CFG.AUTO_CHAOS_FIRST then
		if not f.nextAutoChaos then
			f.nextAutoChaos = now + CFG.AUTO_CHAOS_FIRST + math.random() * 12
		elseif now >= f.nextAutoChaos then
			f.nextAutoChaos = now + CFG.AUTO_CHAOS_MIN + math.random() * (CFG.AUTO_CHAOS_MAX - CFG.AUTO_CHAOS_MIN)
			local kind, arg = pickAutoChaos(f)
			if kind == "weather" then startStorm(15) end
			applyChaos(f, kind, arg, kind == "weather")
		end
	elseif st.onGround then
		f.nextAutoChaos = nil
	end

	if st.fireStart and now - st.fireStart > CFG.FIRE_TIME then
		crash(f, "Пожар уничтожил самолёт")
		return
	end

	settleLanding(f)
end

---------------------------------------------------------------- МАШИНЫ: только по земле
local carRay = RaycastParams.new()
carRay.FilterType = Enum.RaycastFilterType.Exclude
carRay.RespectCanCollide = true

-- машина въехала в самолёт: обычная взрывается, танк теряет 40% брони
CAR.ram = function(f, why)
	if f.state.crashed then return end
	if f.plane:GetAttribute("FCTank") == true then
		f.hull = math.max(0, (f.hull or 100) - 40)
		f.plane:SetAttribute("Hull", math.floor(f.hull + 0.5))
		if f.hull > 0 then
			msg(f, ("Снёс самолёт! Броня %d%%"):format(math.floor(f.hull)))
			return
		end
	end
	crash(f, why)
end
-- стоящий на базе самолёт, в который въехали: взрыв, через минуту на площадке появится новый
CAR.blowParked = function(inst, vel)
	local park = workspace:FindFirstChild("MilitaryPark")
	if not park or not inst:IsDescendantOf(park) then return false end
	local m = inst
	while m.Parent ~= park do m = m.Parent end
	if not m:IsA("Model") or m:GetAttribute("FCTank") == true or m:GetAttribute("FCCar") == true or m:GetAttribute("FCBlown") then return false end
	m:SetAttribute("FCBlown", true)
	local prompt = m:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then prompt:Destroy() end
	CAR.wreck(m, vel)
	return true
end

-- удар машины: клиенты мнут кузов у места удара, взрыва нет
local function carDent(f, point, strength)
	local now = os.clock()
	if now - (f.lastDent or 0) < 0.35 or not f.plane.Parent then return end
	f.lastDent = now
	f.bumps = (f.bumps or 0) + 1 -- мятую барыга берёт дешевле
	DentEvent:FireAllClients(f.plane, f.plane:GetPivot():PointToObjectSpace(point), math.clamp(strength / 25, 0.25, 1.5))
end

local function carGround(p, fromY)
	local hit = workspace:Raycast(Vector3.new(p.X, fromY, p.Z), Vector3.new(0, -400, 0), carRay)
	if not hit then return -math.huge, nil end
	-- крыша тоннеля — не дорога: ищем асфальт под ней
	if hit.Instance.Name == "Ceiling" and hit.Instance.Parent and hit.Instance.Parent.Name == "BaseTunnel" then
		local under = workspace:Raycast(Vector3.new(p.X, hit.Position.Y - 4, p.Z), Vector3.new(0, -60, 0), carRay)
		if under then return under.Position.Y, under.Material end
	end
	return hit.Position.Y, hit.Material
end

local function stepCar(f, dt, now)
	if f.taxi then CAR.stepTaxi(f, dt, now) return end
	if f.noSit then return end -- такси ещё выезжает
	local st, perf = f.state, f.perf
	local drive = f.input.pitch -- у машины клиент шлёт педаль: + газ, − тормоз / задний ход
	local fwd = st.fwd or 0
	local vmax = perf.max
	local lostN = 0
	if f.lostWheels then
		for _ in pairs(f.lostWheels) do lostN += 1 end
	end
	if lostN > 0 then vmax = vmax * math.max(0.18, 1 - 0.22 * lostN) end
	st.steerSm = st.steerSm or 0
	if not f.engineStarted and math.abs(drive) > 0.05 then
		f.engineStarted = true
	end
	st.throttle = math.max(drive, 0)
	if f.engineSound then
		f.engineSound.Volume = f.engineStarted and (0.28 + math.abs(drive) * 0.55) or 0
		f.engineSound.PlaybackSpeed = 0.82 + math.clamp(math.abs(fwd) / math.max(vmax, 1), 0, 1) * 0.38
	end

	local boosting = f.nitroUntil and now < f.nitroUntil
	if boosting and drive >= -0.05 then
		vmax = vmax * 1.45
	end
	local onGround = st.onGround ~= false
	if onGround then
		if drive > 0.05 or (boosting and drive >= -0.05) then
			if fwd < -0.5 then
				fwd = math.min(0, fwd + CAR.BRAKE * dt)
			else
				local tgt = vmax * math.max(drive, boosting and 1 or 0)
				local kick = boosting and 2.6 or 1
				if fwd < tgt then
					fwd = math.min(tgt, fwd + CAR.ACCEL * (f.carAccel or 1) * kick * (1 - 0.35 * math.max(fwd, 0) / vmax) * dt)
				else
					fwd = math.max(tgt, fwd - CAR.COAST * dt)
				end
			end
		elseif drive < -0.05 then
			if fwd > 0.5 then
				fwd = math.max(0, fwd - CAR.BRAKE * math.max(0.6, -drive) * dt)
			else
				fwd = math.max(-CAR.REV_MAX * -drive, fwd - CAR.REV_ACCEL * dt)
			end
		else
			local c = (CAR.COAST + math.abs(fwd) * 0.05) * dt
			fwd = (math.abs(fwd) <= c) and 0 or fwd - math.sign(fwd) * c
		end
		-- руль плавный; на скорости мягче, задним ходом машина поворачивает как настоящая
		st.steerSm += (f.input.steer - st.steerSm) * math.min(1, dt * 7)
		local k = math.clamp(math.abs(fwd) / vmax, 0, 1)
		local rate = (2.1 - 1.3 * k) * math.clamp(math.abs(fwd) / 5, 0, 1)
		if boosting and drive >= -0.05 and fwd >= 0 then
			fwd = math.min(vmax, fwd + 20 * dt)
		end
		st.yaw -= st.steerSm * rate * math.sign(fwd) * dt
		if lostN > 0 then
			st.yaw += (f.wheelBias or 0) * math.clamp(math.abs(fwd) / 18, 0, 1) * dt
		end
	end
	local mode, left = "", 0
	if f.nitroUntil and now < f.nitroUntil then
		mode, left = "on", math.ceil(f.nitroUntil - now)
		if f.engineSound then f.engineSound.PlaybackSpeed = math.max(f.engineSound.PlaybackSpeed, 1.28) end
	elseif f.nitroReady and now < f.nitroReady then
		mode, left = "cd", math.ceil(f.nitroReady - now)
	end
	local tag = mode .. left
	if f.nitroShow ~= tag then
		f.nitroShow = tag
		f.plane:SetAttribute("Nitro", mode)
		f.plane:SetAttribute("NitroLeft", left)
	end

	local yawCF = CFrame.Angles(0, st.yaw, 0)
	local look = yawCF.LookVector
	local pos = st.pos
	local moveLen = fwd * dt
	setFilter(f)

	-- стены, дома, чужие машины и самолёты: отскок и вмятина
	if math.abs(fwd) > 0.3 then
		local cur = f.plane:GetPivot()
		local dirW = cur.LookVector * math.sign(fwd)
		local reach = f.length * 0.5 + math.abs(moveLen) + 0.6
		local hH = f.plane:GetAttribute("FCHeight") or 4
		for _, hgt in ipairs({ 1.6, math.max(2.4, hH * 0.55) }) do
			local hit = workspace:Raycast(cur:PointToWorldSpace(Vector3.new(0, hgt, 0)), dirW * reach, rayParams)
			-- стена тоннеля: не отскакиваем, а скользим вдоль неё
			if hit and hit.Instance.Name == "Wall" and hit.Instance.Parent and hit.Instance.Parent.Name == "BaseTunnel" then
				local nrm = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
				local along = Vector3.new(dirW.X, 0, dirW.Z)
				along -= nrm * along:Dot(nrm)
				if nrm.Magnitude > 0.5 and along.Magnitude > 0.3 then
					local way = (along.Unit + nrm * 0.12).Unit * math.sign(fwd)
					st.yaw = math.atan2(-way.X, -way.Z)
					yawCF = CFrame.Angles(0, st.yaw, 0)
					look = yawCF.LookVector
					pos += nrm * 0.8
					fwd *= 0.93
					moveLen = fwd * dt
					break
				end
			end
			-- фонарь или забор: сносим и едем дальше, без отскока
			local prop = hit and CAR.groupOf and CAR.groupOf[hit.Instance]
			if prop and (not prop.wall or math.abs(fwd) > 8) then
				CAR.knock(prop, Vector3.new(dirW.X, 0, dirW.Z), math.abs(fwd))
				local tank = f.plane:GetAttribute("FCTank") == true
				if prop.wall and not tank then carDent(f, hit.Position, math.abs(fwd)) end
				fwd *= (prop.wall and not tank) and 0.6 or 0.9
				hit = nil
			end
			-- терминал, вышка, Макдоналдс: танк проламывает, машина мнётся и рушит с нескольких ударов
			local site = hit and CAR.siteOf and CAR.siteOf[hit.Instance]
			if site and math.abs(fwd) > 6 then
				local tank = f.plane:GetAttribute("FCTank") == true or site.light
				if (tank or math.abs(fwd) > 22) and CAR.hitSite(site, tank and 100 or 40, hit.Position, dirW) then
					if not tank then carDent(f, hit.Position, math.abs(fwd)) end
					fwd *= tank and 0.8 or 0.5
					hit = nil
				end
			end
			if hit and math.abs(fwd) > 6 then -- самолёт: живого игрока или стоящий на базе
				local rammed = CAR.blowParked(hit.Instance, look * fwd * 0.5)
				for _, other in pairs(flights) do
					if other ~= f and not other.isCar and other.plane and hit.Instance:IsDescendantOf(other.plane) then
						crash(other, "Столкновение с машиной: " .. f.owner.Name)
						rammed = true
						break
					end
				end
				if rammed then
					CAR.ram(f, "Врезался в самолёт")
					if f.state.crashed then return end
					hit = nil
				end
			end
			if hit and hit.Normal.Y < 0.6 and hit.Material ~= Enum.Material.Water then
				local strength = math.abs(fwd)
				local meTank = f.plane:GetAttribute("FCTank") == true
				local rammedCar, rammedTank = false, false
				local function chipTank(tankF)
					local hull = math.max(0, (tankF.hull or 100) - 4)
					tankF.hull = hull
					if tankF.plane then tankF.plane:SetAttribute("Hull", math.floor(hull + 0.5)) end
					if hull <= 0 then
						crash(tankF, "Танк разбит")
					elseif now - (tankF.lastTankChip or 0) > 2 then
						tankF.lastTankChip = now
						msg(tankF, "Машина ударила в броню. Корпус " .. math.floor(hull) .. "%")
					end
				end
				for _, other in pairs(flights) do
					if other ~= f and other.plane and hit.Instance:IsDescendantOf(other.plane) and other.isCar then
						local themTank = other.plane:GetAttribute("FCTank") == true
						if meTank and themTank then
							-- танк по танку: оба получают урон
							local function heavyChip(tf)
								local hull = math.max(0, (tf.hull or 100) - math.max(8, strength * 0.35))
								tf.hull = hull
								if tf.plane then tf.plane:SetAttribute("Hull", math.floor(hull + 0.5)) end
								if hull <= 0 then crash(tf, "Танк разбит") end
							end
							heavyChip(f)
							heavyChip(other)
							fwd = -fwd * 0.35
							moveLen = 0
							rammedTank = true
						elseif meTank and not themTank then
							chipTank(f)
							crash(other, "Танк раздавил машину")
							rammedCar = true
						elseif themTank and not meTank then
							chipTank(other)
							rammedTank = true
						else
							carDent(other, hit.Position, strength)
							local oLook = other.plane:GetPivot().LookVector
							other.state.fwd = (other.state.fwd or 0) + fwd * 0.5 * look:Dot(oLook)
						end
					end
				end
				if rammedTank then
					crash(f, "Врезался в танк")
					return
				end
				if not rammedCar and not meTank then
					local node = hit.Instance
					while node and node ~= workspace do
						if node:IsA("Model") and node:GetAttribute("FCTank") == true then
							local hull = math.max(0, (node:GetAttribute("Hull") or 100) - 4)
							node:SetAttribute("Hull", hull)
							crash(f, "Врезался в танк")
							return
						end
						node = node.Parent
					end
				end
				carDent(f, hit.Position, strength)
				if strength > 25 and now - (f.lastBumpMsg or 0) > 3 then
					f.lastBumpMsg = now
					msg(f, "Бах! Машина помята.")
				end
				fwd = -fwd * 0.25
				moveLen = 0
				break
			end
		end
	end

	local newPos = pos + look * moveLen
	-- задавить жителей и зомби колёсами (танк / любая машина)
	if math.abs(fwd) > 4 then
		local crushR = math.max(6, (f.length or 10) * 0.35)
		local pilot = getPilot(f)
		local function crushFolder(folder, asZombie)
			if not folder then return end
			for _, m in ipairs(folder:GetChildren()) do
				local h = m:FindFirstChildOfClass("Humanoid")
				local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
				if h and root and h.Health > 0 then
					local flat = Vector3.new(root.Position.X - newPos.X, 0, root.Position.Z - newPos.Z)
					if flat.Magnitude < crushR and math.abs(root.Position.Y - newPos.Y) < 8 then
						h.Health = 0
						if pilot then
							if asZombie then
								addZombieKills(pilot, 1)
								addMoney(pilot, CFG.ZOMBIE_REWARD, "Наехал")
							else
								addMoney(pilot, 5, "Житель")
							end
						end
					end
				end
			end
		end
		crushFolder(workspace:FindFirstChild("ZombiesLive"), true)
		crushFolder(workspace:FindFirstChild("Civilians"), false)
	end
	carRay.FilterDescendantsInstances = rayParams.FilterDescendantsInstances
	carRay:AddToFilter(flightsFolder)
	local hl = math.max(2, f.length * 0.35)
	local from = pos.Y + 6
	local gC, matC = carGround(newPos, from)
	local gF = carGround(newPos + look * hl, from)
	local gB = carGround(newPos - look * hl, from)
	if gF == -math.huge then gF = gC end
	if gB == -math.huge then gB = gC end
	-- нос или корма над обрывом/за стеной тоннеля: такая точка не должна задирать машину
	if math.abs(gF - gC) > hl * 1.2 then gF = gC end
	if math.abs(gB - gC) > hl * 1.2 then gB = gC end
	local surf = math.max(gC, (gF + gB) / 2)
	local pitch = st.pitch or 0
	local y = pos.Y
	if onGround then
		if surf < pos.Y - 3 then
			onGround = false
			st.vy = 0
		elseif surf > pos.Y + 3.2 then
			-- ступенька выше бампера — упор, а не заезд на крышу
			carDent(f, newPos + look * hl * math.sign(fwd), math.abs(fwd))
			newPos = pos
			fwd = -fwd * 0.25
		else
			y = surf
			pitch = math.clamp(math.atan2(gF - gB, hl * 2), -0.7, 0.7)
		end
	end
	if not onGround then
		st.vy = (st.vy or 0) - CAR.GRAVITY * dt
		y = pos.Y + st.vy * dt
		pitch += (math.clamp(st.vy * 0.004, -0.35, 0.1) - pitch) * math.min(1, dt * 2)
		if surf > -math.huge and y <= surf then
			local impact = -st.vy
			y = surf
			onGround = true
			st.vy = 0
			if impact > 110 then
				st.pos = Vector3.new(newPos.X, y, newPos.Z)
				crash(f, "Машина разбилась при падении")
				return
			elseif impact > 40 then
				carDent(f, newPos, impact * 0.6)
			end
		end
	end
	if onGround and matC == Enum.Material.Water then
		st.pos = Vector3.new(newPos.X, y, newPos.Z)
		crash(f, "Машина утонула")
		return
	end

	st.fwd = fwd
	st.speed = math.abs(fwd)
	st.onGround = onGround
	st.groundY = surf
	st.pitch = pitch
	local lean = -st.steerSm * math.clamp(math.abs(fwd) / vmax, 0, 1) * 0.06
	st.roll += (lean - st.roll) * math.min(1, dt * 4)
	st.vel = look * fwd + Vector3.new(0, onGround and 0 or st.vy, 0)
	newPos = Vector3.new(newPos.X, y, newPos.Z)

	hitWalkers(f)
	spawnDriftMarks(f, dt)
	if newPos.Y < -60 then -- тоннель на базу идёт на глубине около -23
		st.pos = newPos
		crash(f, "Провал за край мира")
		return
	end
	-- пассажиров довёз, если проехал с ними хоть немного
	if f.passengers > 0 and f.plane:GetAttribute("FCTaxi") == nil then
		f.carDist = (f.carDist or 0) + st.speed * dt
		if f.carDist > 300 then st.flew = true end
	else
		f.carDist = 0
	end

	st.pos = newPos
	local cf = CFrame.new(newPos) * yawCF * CFrame.Angles(pitch, 0, 0) * CFrame.Angles(0, 0, st.roll)
	f.plane:PivotTo(cf)
	if f.plane:GetAttribute("FCTank") == true then
		f.plane:SetAttribute("TurretYaw", f.input.turretYaw or 0)
		f.plane:SetAttribute("TurretPitch", f.input.turretPitch or 0)
	end
	PoseEvent:FireAllClients(f.plane, cf, st.vel)
	f.plane:SetAttribute("EngineOn", f.engineStarted == true)
	f.plane:SetAttribute("Reverse", fwd < -0.3)
	if st.fireStart then
		if onGround and st.speed < 2 then
			st.fireStart = nil
			if f.fireSound then f.fireSound:Destroy() f.fireSound = nil end
			for _, n in ipairs({ "CabinFire", "CabinSmoke" }) do
				local o = f.core and f.core:FindFirstChild(n)
				if o then o:Destroy() end
			end
			msg(f, "Остановился — пожар потух.")
		elseif now - st.fireStart > CFG.FIRE_TIME then
			crash(f, "Пожар уничтожил машину")
			return
		end
	end
	settleLanding(f)
end

-- машина игрока въехала в NPC-машину (вызывает TrafficServer)
local function carBump(uid, point, strength)
	for owner, f in pairs(flights) do
		if owner.UserId == uid and f.isCar and not f.state.crashed then
			carDent(f, point, strength)
			local away = f.state.pos - point
			local look = CFrame.Angles(0, f.state.yaw, 0).LookVector
			-- отскок только если едем на NPC
			if (f.state.fwd or 0) * look:Dot(-away) > 0 then
				f.state.fwd = -(f.state.fwd or 0) * 0.25
			end
			return
		end
	end
end

local function publish(f)
	local st = f.state
	local alive = engineCounts(f)
	local text
	if st.crashed then
		text = "КРУШЕНИЕ"
	elseif st.onGround then
		text = "НА ЗЕМЛЕ"
	elseif st.speed < f.perf.stall then
		text = "СВАЛИВАНИЕ"
	else
		text = "В ВОЗДУХЕ"
	end
	local gY = st.groundY
	if gY == -math.huge then gY = 0 end
	local pl = f.plane
	pl:SetAttribute("Speed", math.floor(st.speed * (f.isCar and Shared.CAR_KMH or Shared.KMH) + 0.5))
	pl:SetAttribute("Altitude", math.max(0, math.floor((st.pos.Y - gY) * Shared.ALT)))
	pl:SetAttribute("Throttle", math.floor(st.throttle * 100 + 0.5))
	pl:SetAttribute("Pitch", math.floor(math.deg(st.pitch) * 10) / 10)
	pl:SetAttribute("VSpeed", math.floor(st.vel.Y * Shared.ALT * 10 + 0.5) / 10)
	pl:SetAttribute("State", text)
	pl:SetAttribute("Engines", alive)
	pl:SetAttribute("Flew", st.flew)
	pl:SetAttribute("Gear", not f.hasGear and "NONE" or (f.gearDown and "DOWN" or "UP"))
	pl:SetAttribute("GearJam", os.clock() < (f.gearJamUntil or 0))
	-- садиться можно только в стоящий самолёт
	if f.prompt and f.prompt.Parent then
		f.prompt.Enabled = st.onGround and st.speed < 5 and not st.crashed
	end
end

-- самолёт бота разбился: вспышка, огонь и разлетающиеся куски, как у самолёта игрока
local function wreckBot(model, vel)
	if typeof(model) ~= "Instance" or not model.Parent then return end
	vel = typeof(vel) == "Vector3" and vel or Vector3.zero
	local pos = model:GetPivot().Position
	playSoundAt("Crash", pos)
	playSoundAt("Explosion", pos)
	local ex = Instance.new("Explosion")
	ex.ExplosionType = Enum.ExplosionType.NoCraters -- землю не рвём
	ex.Position = pos
	ex.BlastRadius = 30
	ex.BlastPressure = 0
	ex.DestroyJointRadiusPercent = 0
	ex.Parent = workspace
	model:SetAttribute("EngineOn", false)
	model:SetAttribute("State", "КРУШЕНИЕ") -- клиент убирает плавную копию и показывает обломки
	local pilot = model:FindFirstChild("Pilot")
	if pilot then pilot:Destroy() end
	local parts = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BillboardGui") then
			d:Destroy()
		elseif d:IsA("BasePart") and d.Name ~= "Root" and d.Name ~= "Core" then
			table.insert(parts, d)
		end
	end
	table.sort(parts, function(a, b) return a.Size.Magnitude > b.Size.Magnitude end)
	for i, p in ipairs(parts) do
		if i > 60 then -- мелочь убираем сразу, чтобы взрыв не тормозил игру
			p:Destroy()
		else
			p.Anchored = false
			p.CanCollide = p.Transparency < 0.95
			p.AssemblyLinearVelocity = vel * 0.5 + Vector3.new(math.random(-50, 50), math.random(20, 60), math.random(-50, 50))
			p.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8))
			if i <= 14 then
				local fire = Instance.new("Fire")
				fire.Size = 10
				fire.Parent = p
			end
		end
	end
	Debris:AddItem(model, 9)
end

CAR.wreck = wreckBot

---------------------------------------------------------------- ПАССАЖИРЫ (API для OutbreakServer)
local api = Instance.new("BindableFunction")
api.Name = "FlyCrashAPI"
api.Parent = ServerStorage
-- ПОЛИЦИЯ: кто за рулём полицейской машины или ехал в ней — полицейский, пока машина цела и он не пересел
local function copFlight(p)
	local owner = p and Players:GetPlayerByUserId(p:GetAttribute("FCCop") or 0)
	local f = owner and flights[owner]
	return f and f.plane:GetAttribute("FCPolice") == true and not f.state.crashed and f or nil, owner
end
task.spawn(function()
	while true do
		task.wait(0.5)
		for owner, f in pairs(flights) do
			if f.plane.Parent and not f.state.crashed and not f.dealt then
				local police = f.plane:GetAttribute("FCPolice") == true and not f.wanted
				if police then owner:SetAttribute("FCCop", owner.UserId) end
				for _, s in ipairs(f.seats) do
					local rider = s.Occupant and Players:GetPlayerFromCharacter(s.Occupant.Parent)
					if rider then
						if police then
							rider:SetAttribute("FCCop", owner.UserId)
						elseif rider:GetAttribute("FCCop") then
							rider:SetAttribute("FCCop", nil)
						end
					end
				end
			end
		end
		for _, p in ipairs(Players:GetPlayers()) do
			if p:GetAttribute("FCCop") and not copFlight(p) then p:SetAttribute("FCCop", nil) end
		end
	end
end)
-- арест другого игрока. Нарушителя (угнал машину, дрался) — в камеру участка на 20 секунд,
-- обычного игрока можно только остановить на проверку документов: 5 секунд, не чаще раза в полторы минуты
CAR.checked = setmetatable({}, { __mode = "k" })
CAR.heist = {} -- [игрок] = ограбление банка: { id, t0, loot }
CAR.jail = function(who, text) -- в камеру участка на 20 секунд
	local function tell(p, t) if p.Parent then HangarEvent:FireClient(p, "toast", t) end end
	who:SetAttribute("FCCrime", nil)
	who:SetAttribute("FCJailed", true)
	local station = workspace:FindFirstChild("PoliceStation")
	local pad = station and station:FindFirstChild("StationPad")
	tell(who, text)
	local cell = pad and pad.CFrame * CFrame.new(-11, 3.6, 34) -- за решёткой, лицом к дороге
	local r = who.Character and who.Character:FindFirstChild("HumanoidRootPart")
	if not cell and r then r.Anchored = true end
	task.spawn(function()
		local t0 = os.clock()
		while who.Parent and os.clock() - t0 < 20 do
			local body = who.Character
			local hum, root = body and body:FindFirstChildOfClass("Humanoid"), body and body:FindFirstChild("HumanoidRootPart")
			if cell and hum and root and hum.Health > 0 and ((root.Position - cell.Position) * Vector3.new(1, 0, 1)).Magnitude > 21 then
				hum.Sit = false
				task.wait(0.1)
				if body.Parent then body:PivotTo(cell) end
			end
			task.wait(0.4)
		end
		if r and r.Parent then r.Anchored = false end
		if not who.Parent then return end
		who:SetAttribute("FCJailed", nil)
		local body = who.Character
		local root = body and body:FindFirstChild("HumanoidRootPart")
		if cell and root and (root.Position - cell.Position).Magnitude < 40 then body:PivotTo(pad.CFrame * CFrame.new(0, 3.6, 0)) end
		tell(who, "Свободен. Больше не нарушай!")
	end)
end
local function arrestPlayer(cop, who)
	local now = workspace:GetServerTimeNow()
	if not copFlight(cop) or not who or who == cop or who:GetAttribute("FCCop") or who:GetAttribute("FCInLobby") == true or who:GetAttribute("FCJailed") then return false end
	local function tell(p, text) if p.Parent then HangarEvent:FireClient(p, "toast", text) end end
	local wanted = (who:GetAttribute("FCCrime") or 0) > now
	local cr = cop.Character and cop.Character:FindFirstChild("HumanoidRootPart")
	local ch = who.Character
	local h, r = ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
	if not cr or not h or not r or h.Health <= 0 or r.Anchored or (cr.Position - r.Position).Magnitude > 18 then return false end
	if not wanted then
		if h.SeatPart then return false end
		if os.clock() - (CAR.checked[who] or -999) < 90 then
			tell(cop, who.DisplayName .. ": документы уже проверены")
			return false
		end
		CAR.checked[who] = os.clock()
		r.Anchored = true
		tell(who, "Полиция! Проверка документов, стой на месте")
		tell(cop, "Проверяем документы: " .. who.DisplayName)
		task.delay(5, function()
			if r.Parent then r.Anchored = false end
			tell(who, "Всё в порядке, можешь идти")
			tell(cop, who.DisplayName .. " ничего не нарушал. Отпустили")
		end)
		return true
	end
	local tf = flights[who]
	if h.SeatPart then
		if not tf or not tf.isCar or math.abs(tf.state.fwd or 0) > 12 then
			tell(cop, "Сначала заставь его остановиться!")
			return false
		end
		h.Sit = false
		task.wait(0.5)
	end
	if tf and tf.isCar and flights[who] == tf then destroyFlight(who) end -- угнанное возвращают хозяину
	addMoney(cop, 60, "Арест")
	tell(cop, "Арестован: " .. who.DisplayName .. ". Он в камере")
	CAR.jail(who, "Ты арестован! Полицейский: " .. cop.DisplayName .. ". Отпустят через 20 секунд")
	return true
end
api.OnInvoke = function(action, id, a, b)
	if action == "copCar" then -- машина полицейского: где стоит и кто в экипаже
		local f, owner = copFlight(Players:GetPlayerByUserId(id))
		if not f then return nil end
		return { owner = owner.UserId, token = f.token, pos = f.plane:GetPivot().Position, radius = (f.length or 14) / 2, speed = math.abs(f.state.fwd or 0) }
	elseif action == "copJail" then -- сколько задержанных в машине
		local owner = Players:GetPlayerByUserId(id)
		local f = owner and flights[owner]
		if f then f.plane:SetAttribute("FCJail", a > 0 and a or nil) end
		return true
	elseif action == "copEarn" then
		local p = Players:GetPlayerByUserId(id)
		local sum = math.clamp(math.floor(tonumber(a) or 0), 0, 500)
		if p and sum > 0 then addMoney(p, sum, tostring(b)) end
		return true
	elseif action == "copPlayer" then
		return arrestPlayer(Players:GetPlayerByUserId(id), Players:GetPlayerByUserId(a))
	end
	if action == "zombiePunch" then -- a: зомби убит этим ударом
		local p = Players:GetPlayerByUserId(id)
		if not p then return false end
		if a then addZombieKills(p, 1) end
		addMoney(p, a and CFG.ZOMBIE_REWARD or CFG.ZOMBIE_HIT_REWARD, a and "Зомби убит" or "Удар")
		return true
	elseif action == "steal" then -- угнал самолёт у бота: a = { name, cf, livery, pax }
		local p = Players:GetPlayerByUserId(id)
		if not p or type(a) ~= "table" or not takeVehicle(p, a.name, a.cf, a.livery) then return false end
		local f = flights[p]
		f.passengers = math.clamp(math.floor(tonumber(a.pax) or 0), 0, f.capacity)
		f.plane:SetAttribute("Passengers", f.passengers)
		if f.passengers > 0 then
			f.pickupZone = zoneOf(a.cf.Position) or "field"
			f.plane:SetAttribute("PickupZone", f.pickupZone)
		end
		msg(f, "Самолёт твой! Газ на полную, пока хозяин не опомнился!")
		return true
	elseif action == "cafePay" then -- покупка еды: a — цена
		local p = Players:GetPlayerByUserId(id)
		local m = p and moneyValue(p)
		local price = math.clamp(math.floor(tonumber(a) or 0), 1, 1000)
		if not m then return false end
		if m.Value < price then
			HangarEvent:FireClient(p, "toast", "Не хватает денег: нужно $" .. price)
			return false
		end
		m.Value -= price
		showSpend(p, price, "Еда")
		return true
	elseif action == "cafeEarn" then -- смена кассира
		local p = Players:GetPlayerByUserId(id)
		local sum = math.clamp(math.floor(tonumber(a) or 0), 0, 100)
		if p and sum > 0 then addMoney(p, sum, b == "Повар" and "Повар" or "Смена на кассе") end
		return true
	elseif action == "cafeToast" then
		local p = Players:GetPlayerByUserId(id)
		if p then HangarEvent:FireClient(p, "toast", tostring(a)) end
		return true
	elseif action == "coins" then -- подобрал монеты, выпавшие из прохожего
		local p = Players:GetPlayerByUserId(id)
		local sum = math.clamp(math.floor(tonumber(a) or 0), 0, 100)
		if p and sum > 0 then addMoney(p, sum, "Монеты") end
		return true
	elseif action == "wreck" then
		wreckBot(a, b)
		return true
	elseif action == "crash" then
		local p = Players:GetPlayerByUserId(id)
		local f = p and flights[p]
		if f and not f.state.crashed then crash(f, type(a) == "string" and a or "Столкновение") end
		return true
	elseif action == "ram" then -- машина въехала в самолёт: машина взрывается, танк теряет часть брони
		local p = Players:GetPlayerByUserId(id)
		local f = p and flights[p]
		if f then CAR.ram(f, type(a) == "string" and a or "Врезался в самолёт") end
		return true
	elseif action == "bump" then
		if typeof(a) == "Vector3" and type(b) == "number" then carBump(id, a, b) end
		return true
	elseif action == "takeParked" then -- техника на военной базе
		local p = Players:GetPlayerByUserId(id)
		local grab = CAR.takers and CAR.takers[a]
		return p and grab and grab(p) or false
	elseif action == "wanted" then -- a: сколько секунд ещё ловят (nil — погони нет), b: насколько уже поймали, 0–1
		local p = Players:GetPlayerByUserId(id)
		local f = p and flights[p]
		if f and f.plane.Parent then
			if a and not f.wanted then msg(f, "Полиция! Жми на газ и не останавливайся.") end
			f.wanted = a
			f.plane:SetAttribute("Wanted", a)
			f.plane:SetAttribute("Busting", b or 0)
		end
		return true
	elseif action == "escaped" then
		local p = Players:GetPlayerByUserId(id)
		if p and CAR.heist[p] then
			CAR.heistEnd(p, "won")
			return true
		end
		if p then addMoney(p, 50, "Ушёл от полиции") end
		return true
	elseif action == "busted" then -- a: за рулём был водитель
		local p = Players:GetPlayerByUserId(id)
		local f = p and flights[p]
		if p and CAR.heist[p] then
			if f and f.isCar and not f.noSit then destroyFlight(p) end
			return CAR.heistBusted(p)
		end
		if not f or not f.stolen then return false end
		f.dealt = true
		if a then
			local m = moneyValue(p)
			local fine = m and math.min(50, math.max(0, m.Value)) or 0
			if m then m.Value -= fine end
			HangarEvent:FireClient(p, "toast", "Поймали! Машину забрали, штраф $" .. fine)
		else
			HangarEvent:FireClient(p, "toast", "Полиция забрала брошенную машину")
		end
		for _, s in ipairs(f.seats) do
			if s.Occupant then s.Occupant.Sit = false end
		end
		task.delay(0.6, function()
			if flights[p] == f then destroyFlight(p) end
		end)
		return true
	elseif action == "take" then
		local p = Players:GetPlayerByUserId(id)
		return p and takeVehicle(p, a, b) or false
	elseif action == "boardable" then
		local list = {}
		for owner, f in pairs(flights) do
			local st = f.state
			if not f.isCar and not st.crashed and st.onGround and st.speed < 8 and f.passengers < f.capacity and f.core.Parent then
				table.insert(list, { id = owner.UserId, pos = f.core.Position, radius = f.length * 0.5 + 10 })
			end
		end
		return list
	elseif action == "vehicles" then
		-- для NPC-трафика: кто может протаранить машину на дороге
		local list = {}
		for owner, f in pairs(flights) do
			local st = f.state
			if not st.crashed and f.core.Parent then
				local pv = f.plane:GetPivot()
				table.insert(list, {
					pos = pv.Position, vel = st.vel, speed = st.speed, look = pv.LookVector,
					radius = math.max(f.span or 6, f.length or 10) * 0.45,
					car = f.isCar == true, uid = owner.UserId, span = f.span or 6, height = f.plane:GetAttribute("FCHeight") or 12, len = f.length or 10, width = f.span or 6,
					kind = f.plane:GetAttribute("FCTaxi"), cap = f.capacity,
					-- за угнанной машиной гонится полиция; с танком не связывается
					stolen = CAR.heist[owner] and getPilot(f) == owner and CAR.heist[owner].id
						or not CAR.heist[owner] and f.stolen and not f.dealt and f.plane:GetAttribute("FCTank") ~= true and f.stolenId or nil,
					heist = CAR.heist[owner] ~= nil or nil,
					driver = getPilot(f) ~= nil, taxi = f.taxi ~= nil or nil,
				})
			end
		end
		for p, h in pairs(CAR.heist) do -- грабитель банка пешком: погоня едет и за ним
			local ch = p.Character
			local hum, r = ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
			local f = flights[p]
			if hum and r and hum.Health > 0 and not (f and getPilot(f) == p) then
				table.insert(list, { pos = r.Position - Vector3.new(0, 3, 0), vel = r.AssemblyLinearVelocity, speed = 0, look = r.CFrame.LookVector, radius = 2, car = true,
					walker = true, heist = true, uid = p.UserId, span = 3, width = 3, height = 5, len = 3, stolen = h.id, driver = true })
			end
		end
		return list
	elseif action == "groundPlanes" then
		local list = {}
		for _, f in pairs(flights) do
			local st = f.state
			if not st.crashed and st.onGround and f.core.Parent then
				table.insert(list, { pos = f.core.Position, radius = f.length * 0.5 })
			end
		end
		return list
	elseif action == "board" then
		for owner, f in pairs(flights) do
			if owner.UserId == id and not f.isCar and f.passengers < f.capacity and not f.state.crashed and f.state.onGround then
				f.passengers += 1
				f.plane:SetAttribute("Passengers", f.passengers)
				if f.passengers == 1 or not f.pickupZone then
					f.pickupZone = zoneOf(f.core.Position) or "field"
					f.plane:SetAttribute("PickupZone", f.pickupZone)
				end
				-- стюардесса говорит, пока люди ещё садятся, а не в момент отрыва
				if f.passengers == 1 and not f.cabinCall then
					f.cabinCall = true
					playSound("Stewardess", f.core)
				end
				if f.passengers >= f.capacity then
					f.announced = true
				end
				if f.passengers >= f.capacity then
					msg(f, ("Салон полон: %d / %d! Лети на остров-убежище (восток) или в другой аэропорт."):format(f.passengers, f.capacity))
				else
					msg(f, ("Пассажир на борту: %d / %d"):format(f.passengers, f.capacity))
				end
				return true
			end
		end
		return false
	elseif action == "taxiSet" then
		local p = Players:GetPlayerByUserId(id)
		local f = p and flights[p]
		if not f or not f.isCar then return false end
		f.passengers = math.max(0, math.floor(tonumber(a) or 0))
		f.plane:SetAttribute("Passengers", f.passengers)
		f.plane:SetAttribute("TaxiWhere", (type(b) == "string") and b or "")
		return true
	elseif action == "taxiFlag" then
		local p = Players:GetPlayerByUserId(id)
		local f = p and flights[p]
		if not f or not f.plane then return false end
		f.plane:SetAttribute("TaxiChase", a == true)
		return true
	elseif action == "taxiPay" then
		local p = Players:GetPlayerByUserId(id)
		local sum = math.floor(tonumber(a) or 0)
		if p and sum ~= 0 then
			addMoney(p, sum, (type(b) == "string" and b) or "Такси")
			local f = flights[p]
			if f and sum < 0 and type(b) == "string" then msg(f, b) end
		end
		return true
	elseif action == "taxiMsg" then
		local p = Players:GetPlayerByUserId(id)
		local f = p and flights[p]
		if f and type(a) == "string" then msg(f, a) end
		return true
	end
	return nil
end

local hordeEvent = Instance.new("BindableEvent")
hordeEvent.Name = "FlyCrashHorde"
hordeEvent.Parent = ServerStorage

local function atSafeZone(pos)
	local safe = workspace:FindFirstChild("SafeZone", true)
	return safe and Vector3.new(pos.X - safe.Position.X, 0, pos.Z - safe.Position.Z).Magnitude < CFG.SAFE_RADIUS
end

-- зомби у стоящего самолёта съедают пассажиров, а толпой — захватывают самолёт
local function zombiesAttackPlanes()
	local zf = workspace:FindFirstChild("ZombiesLive")
	if not zf then return end
	for _, f in pairs(flights) do
		local st = f.state
		if not f.isCar and f.passengers > 0 and not st.crashed and st.onGround and st.speed < 15 and f.core.Parent then
			local c = f.core.Position
			local r = f.length * 0.5 + 6
			local eaten = 0
			for _, z in ipairs(zf:GetChildren()) do
				local root = z:FindFirstChild("HumanoidRootPart") or z:FindFirstChild("Torso")
				local h = z:FindFirstChildOfClass("Humanoid")
				if root and h and h.Health > 0 and Vector3.new(root.Position.X - c.X, 0, root.Position.Z - c.Z).Magnitude < r then
					eaten += 1
				end
			end
			f.zombiesNear = eaten
			-- один зомби в салоне — один пассажир в секунду, а не вся толпа разом
			if eaten > 0 and f.passengers > 0 then
				f.passengers -= 1
				f.plane:SetAttribute("Passengers", f.passengers)
				local nowEat = os.clock()
				if nowEat - (f.lastEatMsg or 0) > 2.5 then
					f.lastEatMsg = nowEat
					msg(f, ("Зомби в салоне! Пассажиров: %d / %d. Взлетай!"):format(f.passengers, f.capacity))
				end
			end
		end
	end
end

---------------------------------------------------------------- ИГРОКИ
Players.PlayerAdded:Connect(loadPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(loadPlayer, p)
end
Players.PlayerRemoving:Connect(function(p)
	destroyFlight(p)
	CAR.clearParked(p)
	savePlayer(p, true)
	Shop.drop(p)
	pdata[p] = nil
	lastChaos[p] = nil
end)
game:BindToClose(function()
	local left = 0
	for _, p in ipairs(Players:GetPlayers()) do
		left += 1
		task.spawn(function()
			savePlayer(p, true)
			left -= 1
		end)
	end
	local t0 = os.clock()
	while left > 0 and os.clock() - t0 < 25 do task.wait(0.2) end
end)
task.spawn(function()
	while true do
		task.wait(120)
		for _, p in ipairs(Players:GetPlayers()) do
			savePlayer(p)
		end
	end
end)

---------------------------------------------------------------- ГЛАВНЫЙ ЦИКЛ
-- орды и захват самолёта
local function hordesAndOverrun()
	local zf = workspace:FindFirstChild("ZombiesLive")
	local now = os.clock()
	for _, f in pairs(flights) do
		local st = f.state
		if not st.crashed and f.core.Parent then
			-- сколько зомби у самолёта (даже если пассажиров нет)
			local near = 0
			if zf then
				local c = f.core.Position
				local r = f.length * 0.5 + 8
				for _, z in ipairs(zf:GetChildren()) do
					local root = z:FindFirstChild("HumanoidRootPart") or z:FindFirstChild("Torso")
					local h = z:FindFirstChildOfClass("Humanoid")
					if root and h and h.Health > 0 and Vector3.new(root.Position.X - c.X, 0, root.Position.Z - c.Z).Magnitude < r then
						near += 1
					end
				end
			end
			f.plane:SetAttribute("ZombiesNear", near)
			-- корпус: каждый зомби у стоящего самолёта отнимает прочность, в воздухе — понемногу чинится
			local hull = f.hull or 100
			if st.onGround and st.speed < 15 and not atSafeZone(st.pos) and near > 0 then
				local before = hull
				hull = math.max(0, hull - near * CFG.ZOMBIE_DPS)
				if hull <= 0 then
					f.hull = 0
					f.plane:SetAttribute("Hull", 0)
					crash(f, "Зомби разнесли самолёт")
					continue
				end
				if before >= 50 and hull < 50 then
					msg(f, "КОРПУС НАПОЛОВИНУ РАЗБИТ! Взлетай, пока зомби не разнесли самолёт!")
				elseif before >= 25 and hull < 25 then
					msg(f, "КОРПУС ПОЧТИ РАЗБИТ! Ещё немного — и взрыв!")
				elseif now - (f.lastHullMsg or 0) > 4 then
					f.lastHullMsg = now
					msg(f, ("Зомби ломают самолёт: %d рядом. Корпус %d%%"):format(near, math.floor(hull)))
				end
			elseif not st.onGround then
				hull = math.min(100, hull + CFG.HULL_REPAIR_AIR)
			elseif near == 0 then
				hull = math.min(100, hull + CFG.HULL_REPAIR_GROUND)
			end
			f.hull = hull
			f.plane:SetAttribute("Hull", math.floor(hull + 0.5))
			if Net:GetAttribute("EnemyMode") == "off" then
				f.hordeAt = now + CFG.HORDE_FIRST -- враги выключены: ни орды, ни отсчёта, ни тревоги
				f.plane:SetAttribute("HordeIn", -1)
			elseif st.onGround and st.speed < 15 and not atSafeZone(st.pos) then
				if now >= (f.hordeAt or math.huge) then
					f.hordeAt = now + CFG.HORDE_EVERY
					hordeEvent:Fire(f.core.Position, CFG.HORDE_SIZE)
					playSound("Alarm", f.core)
					msg(f, "ОРДА ИДЁТ! Толпа зомби бежит к самолёту — взлетай, пока не поздно!")
				end
				f.plane:SetAttribute("HordeIn", math.max(0, math.ceil((f.hordeAt or now) - now)))
			else
				f.overrunT = 0
				f.plane:SetAttribute("HordeIn", -1)
			end
		end
	end
end

---------------------------------------------------------------- ДЕРЕВЬЯ: самолёт или машина сносит их на ходу
local treeParams = OverlapParams.new()
treeParams.FilterType = Enum.RaycastFilterType.Include
local TREE_PART = { Trunk = true, Leaves = true, Bush = true }
local felledFolder = Instance.new("Folder")
felledFolder.Name = "FelledTrees"
felledFolder.Parent = workspace

local function fellTree(veg, hit, dir, speed)
	local group = { hit }
	if hit.Name ~= "Bush" then
		-- всё дерево — детали в столбе над стволом
		local p = hit.Position
		local column = workspace:GetPartBoundsInBox(CFrame.new(p.X, 30, p.Z), Vector3.new(16, 60, 16), treeParams)
		local trunk, best = nil, math.huge
		for _, q in ipairs(column) do
			if q.Name == "Trunk" and q.Parent == veg then
				local d = Vector2.new(q.Position.X - p.X, q.Position.Z - p.Z).Magnitude
				if d < best then trunk, best = q, d end
			end
		end
		if trunk then
			group = { trunk }
			local tp = trunk.Position
			for _, q in ipairs(workspace:GetPartBoundsInBox(CFrame.new(tp.X, 30, tp.Z), Vector3.new(12, 60, 12), treeParams)) do
				if q ~= trunk and q.Parent == veg and q.Name == "Leaves"
					and Vector2.new(q.Position.X - tp.X, q.Position.Z - tp.Z).Magnitude < 6 then
					table.insert(group, q)
				end
			end
		end
	end
	local base = group[1]
	local saved = {}
	for _, q in ipairs(group) do
		table.insert(saved, q:Clone())
		q.Parent = felledFolder
	end
	for i, q in ipairs(group) do
		if i > 1 then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = base, q
			w.Parent = base
			q.CanCollide = false
		end
		q.CanQuery = false
	end
	for _, q in ipairs(group) do q.Anchored = false end
	pcall(function() base:SetNetworkOwner(nil) end)
	local push = math.clamp(speed * 0.35, 12, 70)
	base.AssemblyLinearVelocity = dir * push + Vector3.new(0, 12, 0)
	base.AssemblyAngularVelocity = Vector3.yAxis:Cross(dir) * 2.5
	task.delay(6, function()
		for _, q in ipairs(group) do
			if q.Parent then q:Destroy() end
		end
	end)
	-- через пару минут дерево вырастает на месте
	task.delay(120, function()
		if veg.Parent then
			for _, q in ipairs(saved) do q.Parent = veg end
		end
	end)
end

local BUILD_FOLDER = { Villages = true, City = true, Buildings = true, MapCity = true }
local houseParams = OverlapParams.new()
houseParams.FilterType = Enum.RaycastFilterType.Include
local felledHouses = Instance.new("Folder")
felledHouses.Name = "FelledHouses"
felledHouses.Parent = workspace
local houseSmashed = {}

local function buildingFolder(part)
	if CAR.siteOf and CAR.siteOf[part] then return nil end -- крупные здания рушатся по-своему (CAR.hitSite)
	local a = part
	while a and a ~= workspace do
		if BUILD_FOLDER[a.Name] then return a end
		a = a.Parent
	end
	return nil
end

local function fellHouse(folder, hit, dir, speed, flight)
	local unit = hit.Parent and hit.Parent.Name == "HouseUnit" and hit.Parent or nil -- дом с комнатой падает целиком
	local near = unit and unit:GetDescendants() or workspace:GetPartBoundsInRadius(hit.Position, 14, houseParams)
	local group = {}
	for _, q in ipairs(near) do
		if q:IsA("BasePart") and q.Anchored and not houseSmashed[q] and buildingFolder(q) == folder then
			local big = math.max(q.Size.X, q.Size.Y, q.Size.Z)
			if big < 64 and big > 0.3 then
				houseSmashed[q] = true
				table.insert(group, q)
			end
		end
	end
	if #group == 0 then return end
	if #group > 36 and not unit then
		table.sort(group, function(a, b)
			return (a.Position - hit.Position).Magnitude < (b.Position - hit.Position).Magnitude
		end)
		for i = 37, #group do houseSmashed[group[i]] = nil end
		local trimmed = {}
		for i = 1, 36 do trimmed[i] = group[i] end
		group = trimmed
	end
	local base, bestV = group[1], 0
	for _, q in ipairs(group) do
		local v = q.Size.X * q.Size.Y * q.Size.Z
		if v > bestV then base, bestV = q, v end
	end
	local saved, parents = {}, {}
	for _, q in ipairs(group) do
		table.insert(saved, q:Clone())
		table.insert(parents, q.Parent)
		q.Parent = felledHouses
	end
	for _, q in ipairs(group) do
		if q ~= base then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = base, q
			w.Parent = base
			q.CanCollide = false
		end
		q.CanQuery = false
		q.CanTouch = false
	end
	for _, q in ipairs(group) do q.Anchored = false end
	pcall(function() base:SetNetworkOwner(nil) end)
	local push = math.clamp(speed * 0.4, 18, 80)
	base.AssemblyLinearVelocity = dir * push + Vector3.new(0, 14, 0)
	base.AssemblyAngularVelocity = Vector3.yAxis:Cross(dir) * 1.8
	if flight then
		carDent(flight, hit.Position, speed * 0.4)
		flight.state.fwd = (flight.state.fwd or 0) * 0.55
	end
	task.delay(8, function()
		for _, q in ipairs(group) do
			if q.Parent then q:Destroy() end
			houseSmashed[q] = nil
		end
	end)
	task.delay(120, function()
		for i, q in ipairs(saved) do
			local par = parents[i]
			if par and par.Parent then q.Parent = par end
		end
	end)
end

local function smashBuildings()
	local folders = {}
	for _, n in ipairs({ "Villages", "City", "Buildings", "MapCity" }) do
		local m = workspace:FindFirstChild(n)
		if m then table.insert(folders, m) end
	end
	if #folders == 0 then return end
	houseParams.FilterDescendantsInstances = folders
	for _, f in pairs(flights) do
		local st = f.state
		if f.isCar and not f.taxi and not st.crashed and st.speed > 14 and f.plane.Parent and f.plane.PrimaryPart then
			local cf = f.plane:GetPivot()
			local h = f.plane:GetAttribute("FCHeight") or 5
			local hits = workspace:GetPartBoundsInBox(
				cf * CFrame.new(0, h * 0.35, -((f.length or 8) * 0.05)),
				Vector3.new(math.max(f.span or 6, 6) + 2, h + 4, math.max(f.length or 8, 8) + 4),
				houseParams)
			local flat = Vector3.new(st.vel.X, 0, st.vel.Z)
			local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
			local dir = flat.Magnitude > 1 and flat.Unit or (look.Magnitude > 0.1 and look.Unit or Vector3.new(0, 0, -1))
			local n = 0
			for _, hit in ipairs(hits) do
				if n >= 1 then break end
				if hit:IsA("BasePart") and hit.Anchored and not houseSmashed[hit] then
					local big = math.max(hit.Size.X, hit.Size.Y, hit.Size.Z)
					local folder = buildingFolder(hit)
					if folder and big < 64 and big > 0.3 then
						fellHouse(folder, hit, dir, st.speed, f)
						n += 1
					end
				end
			end
		end
	end
end

local function smashTrees()
	local veg = workspace:FindFirstChild("Vegetation")
	if not veg then return end
	treeParams.FilterDescendantsInstances = { veg }
	for _, f in pairs(flights) do
		local st = f.state
		if not f.taxi and not st.crashed and st.speed > 8 and f.plane.Parent and f.plane.PrimaryPart then
			local cf = f.plane:GetPivot()
			if cf.Position.Y < 90 then
				local h = f.plane:GetAttribute("FCHeight") or 14
				local hits = workspace:GetPartBoundsInBox(cf * CFrame.new(0, h / 2, 0),
					Vector3.new(math.max(f.span * 0.9, 4), h, math.max(f.length, 6)), treeParams)
				local flat = Vector3.new(st.vel.X, 0, st.vel.Z)
				local dir = flat.Magnitude > 1 and flat.Unit or Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z).Unit
				local n = 0
				for _, hit in ipairs(hits) do
					if n >= 12 then break end
					if hit.Parent == veg and TREE_PART[hit.Name] then
						fellTree(veg, hit, dir, st.speed)
						n += 1
					end
				end
			end
		end
	end
end

---------------------------------------------------------------- НЕФТЕХРАНИЛИЩЕ: баки взрываются от снаряда, бомбы и упавшего самолёта
do
	local tanks = {}
	local EXTRA = { TankBand = true, TankRoof = true, TankLadder = true }
	local function scan(box)
		local cur
		for _, q in ipairs(box:GetChildren()) do
			if q:IsA("BasePart") and (q.Name == "FuelTank" or q.Name == "Fuel") then
				cur = { parts = { q }, home = box, pos = q.Position, r = math.min(q.Size.Y, q.Size.Z) / 2, big = q.Size.Y > 20 }
				table.insert(tanks, cur)
			elseif cur and EXTRA[q.Name] then
				table.insert(cur.parts, q) -- пояс, крыша и лестница стоят в папке сразу за своим баком
			else
				cur = nil
				if q:IsA("Folder") or q:IsA("Model") then scan(q) end
			end
		end
	end
	task.spawn(function()
		while not workspace:GetAttribute("MapDone") do task.wait(1) end
		for _, o in ipairs(workspace:GetChildren()) do
			if o.Name == "MapFeatures" or o.Name == "MilitaryBase" or o.Name == "SafeAirport" then scan(o) end
		end
		print("FlyCrash: баков с топливом, которые взрываются: " .. #tanks)
	end)

	local function explode(t)
		if t.down then return end
		t.down = true
		local at, size = t.pos, t.big and 1 or 0.65
		local TS = game:GetService("TweenService")
		playSoundAt("Explosion", at)
		local ex = Instance.new("Explosion")
		ex.ExplosionType = Enum.ExplosionType.NoCraters -- землю не рвём
		ex.Position, ex.BlastRadius, ex.BlastPressure, ex.DestroyJointRadiusPercent = at, 50 * size, 0, 0
		ex.Parent = workspace
		for k, w in ipairs({ { 110, Color3.fromRGB(255, 130, 30), 0.9 }, { 64, Color3.fromRGB(255, 235, 150), 0.55 } }) do
			local ball = Instance.new("Part")
			ball.Name, ball.Shape, ball.Size = "FuelBoom", Enum.PartType.Ball, Vector3.new(12, 12, 12)
			ball.Material, ball.Color, ball.Transparency = Enum.Material.Neon, w[2], 0.1 * k
			ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch, ball.CastShadow = true, false, false, false, false
			ball.Position = at
			ball.Parent = debrisFolder
			TS:Create(ball, TweenInfo.new(w[3], Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = Vector3.new(w[1], w[1], w[1]) * size, Position = at + Vector3.new(0, 18 * size, 0), Transparency = 1 }):Play()
			Debris:AddItem(ball, w[3] + 0.2)
		end
		-- стенки разлетаются, крышу подбрасывает
		for k = 1, 10 do
			local a = k / 10 * math.pi * 2
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local q = Instance.new("Part")
			q.Name = "FuelChunk"
			q.Size = Vector3.new(7, 9, 0.6) * size
			q.Color = k % 3 == 0 and Color3.fromRGB(60, 56, 54) or t.parts[1].Color
			q.Material = Enum.Material.Metal
			q.CFrame = CFrame.lookAt(at + out * t.r, at + out * (t.r + 5))
			q.CanQuery = false
			q.Parent = felledFolder
			q.AssemblyLinearVelocity = out * math.random(35, 70) + Vector3.new(0, math.random(40, 85), 0)
			q.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8))
			Debris:AddItem(q, 9)
		end
		for _, q in ipairs(t.parts) do q.Parent = nil end
		-- пожар на месте бака
		local burn = Instance.new("Part")
		burn.Name, burn.Size, burn.Transparency = "FuelFire", Vector3.new(12, 1, 12), 1
		burn.Anchored, burn.CanCollide, burn.CanQuery = true, false, false
		burn.Position = Vector3.new(at.X, at.Y - t.parts[1].Size.X / 2 + 2, at.Z)
		if not t.big then burn.Position = at - Vector3.new(0, 5, 0) end
		burn.Parent = debrisFolder
		local fire = Instance.new("Fire")
		fire.Size, fire.Heat = 30, 25
		fire.Parent = burn
		local smoke = Instance.new("Smoke")
		smoke.Size, smoke.Opacity, smoke.RiseVelocity, smoke.Color = 45, 0.45, 18, Color3.fromRGB(35, 33, 32)
		smoke.Parent = burn
		local glow = Instance.new("PointLight")
		glow.Range, glow.Brightness, glow.Color = 60, 6, Color3.fromRGB(255, 140, 50)
		glow.Parent = burn
		Debris:AddItem(burn, 40)
		-- кто рядом
		pcall(CAR.blastProps, at, 45 * size)
		local near = 55 * size
		for _, n in ipairs({ "ZombiesLive", "Civilians" }) do
			local box = workspace:FindFirstChild(n)
			for _, z in ipairs(box and box:GetChildren() or {}) do
				local h = z:FindFirstChildWhichIsA("Humanoid", true)
				local r = z:FindFirstChild("HumanoidRootPart", true)
				if h and r and (r.Position - at).Magnitude < near then h:TakeDamage(500) end
			end
		end
		for _, p in ipairs(Players:GetPlayers()) do
			local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if r and h and not h.SeatPart and (r.Position - at).Magnitude < near then h:TakeDamage(60) end
		end
		for _, f in pairs(flights) do
			if not f.state.crashed and f.plane.Parent and (f.plane:GetPivot().Position - at).Magnitude < near then
				if f.plane:GetAttribute("FCTank") == true then -- танк выдержит, но не бесконечно
					f.hull = math.max(0, (f.hull or 100) - 20)
					f.plane:SetAttribute("Hull", math.floor(f.hull + 0.5))
					if f.hull <= 0 then crash(f, "Взорвался бак с топливом") end
				else
					crash(f, "Взорвался бак с топливом")
				end
			end
		end
		-- соседние баки рвутся следом
		for _, o in ipairs(tanks) do
			if o ~= t and not o.down and (o.pos - at).Magnitude - t.r - o.r < 30 then
				task.delay(0.5 + math.random() * 0.5, function() explode(o) end)
			end
		end
		task.delay(90, function() -- через полторы минуты хранилище отстроят
			for _, q in ipairs(t.parts) do
				if t.home.Parent then q.Parent = t.home end
			end
			t.down = false
		end)
	end

	-- взрыв в точке pos: все баки, до стенки которых ближе reach
	CAR.blastFuel = function(pos, reach)
		local any = false
		for _, t in ipairs(tanks) do
			if not t.down then
				local d = t.parts[1].CFrame:PointToObjectSpace(pos) -- ось цилиндра — X
				local along = math.max(0, math.abs(d.X) - t.parts[1].Size.X / 2)
				local across = math.max(0, math.sqrt(d.Y * d.Y + d.Z * d.Z) - t.r)
				if math.max(along, across) < reach then
					explode(t)
					any = true
				end
			end
		end
		if any then gameEvents:Fire("FuelFire", pos) end
	end
	gameEvents.Event:Connect(function(name, pos)
		if name == "PlaneCrash" and typeof(pos) == "Vector3" then CAR.blastFuel(pos, 18) end
	end)
end

---------------------------------------------------------------- ЗДАНИЯ АЭРОДРОМА: терминал, вышка, ангары напротив, Макдоналдс, пожарная часть
do
	local sites = {}
	local REBUILD = 120
	CAR.siteOf = {}

	-- hp 50 — хватает одного снаряда, 100 — двух; fall — не рассыпается, а падает целиком
	local function addSite(name, parts, hp, opt)
		if #parts == 0 then return nil end
		local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
		local s = { name = name, parts = {}, hp = hp, full = hp, fall = opt and opt.fall, model = opt and opt.model, light = opt and opt.light, tints = {} }
		for _, q in ipairs(parts) do
			local cf, z = q.CFrame, q.Size / 2
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local e = Vector3.new(
				math.abs(r.X) * z.X + math.abs(u.X) * z.Y + math.abs(l.X) * z.Z,
				math.abs(r.Y) * z.X + math.abs(u.Y) * z.Y + math.abs(l.Y) * z.Z,
				math.abs(r.Z) * z.X + math.abs(u.Z) * z.Y + math.abs(l.Z) * z.Z)
			lo = Vector3.new(math.min(lo.X, cf.X - e.X), math.min(lo.Y, cf.Y - e.Y), math.min(lo.Z, cf.Z - e.Z))
			hi = Vector3.new(math.max(hi.X, cf.X + e.X), math.max(hi.Y, cf.Y + e.Y), math.max(hi.Z, cf.Z + e.Z))
			table.insert(s.parts, { q, q.Parent })
			if #s.tints < 12 and q.Transparency < 0.3 and q.Size.Magnitude > 4 then table.insert(s.tints, { q.Color, q.Material }) end
			CAR.siteOf[q] = s
			if not s.model then q:SetAttribute("FCBreak", true) end -- прицел на нём краснеет
		end
		if #s.tints == 0 then s.tints[1] = { Color3.fromRGB(150, 148, 144), Enum.Material.Concrete } end
		s.lo, s.hi, s.mid = lo, hi, (lo + hi) / 2
		table.insert(sites, s)
		return s
	end
	local function gap(s, p) -- от точки до коробки здания
		local q = Vector3.new(math.clamp(p.X, s.lo.X, s.hi.X), math.clamp(p.Y, s.lo.Y, s.hi.Y), math.clamp(p.Z, s.lo.Z, s.hi.Z))
		return (q - p).Magnitude
	end

	local function chunks(s, at, n, size, spread)
		for _ = 1, n do
			local tint = s.tints[math.random(#s.tints)]
			local q = Instance.new("Part")
			q.Name = "BuildingChunk"
			q.Size = Vector3.new(math.random(4, 10), math.random(2, 7), math.random(1, 3)) * size
			q.Color, q.Material = tint[1], tint[2]
			q.CFrame = CFrame.new(at + Vector3.new((math.random() - 0.5) * spread.X, (math.random() - 0.3) * spread.Y, (math.random() - 0.5) * spread.Z))
				* CFrame.Angles(math.random() * 6, math.random() * 6, 0)
			q.Parent = felledFolder
			local out = q.Position - at
			out = Vector3.new(out.X, 0, out.Z)
			out = out.Magnitude > 1 and out.Unit or Vector3.new(1, 0, 0)
			q.AssemblyLinearVelocity = out * math.random(15, 45) + Vector3.new(0, math.random(20, 55), 0)
			q.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6))
			Debris:AddItem(q, math.random(6, 9))
		end
	end
	local function cloud(at, size, life, burn)
		local q = Instance.new("Part")
		q.Name, q.Size, q.Transparency = "BuildingDust", Vector3.new(6, 1, 6), 1
		q.Anchored, q.CanCollide, q.CanQuery = true, false, false
		q.Position = at
		q.Parent = debrisFolder
		local sm = Instance.new("Smoke")
		sm.Size, sm.Opacity, sm.RiseVelocity, sm.Color = size, 0.5, 8, Color3.fromRGB(150, 142, 130)
		sm.Parent = q
		if burn then
			local fire = Instance.new("Fire")
			fire.Size, fire.Heat = 22, 14
			fire.Parent = q
		end
		task.delay(life * 0.7, function() sm.Enabled = false end)
		Debris:AddItem(q, life + 4)
	end

	local hitAround
	-- вышка падает целиком: основание скользит мало, верх описывает дугу
	local function topple(s, dir)
		local base, all = nil, {}
		for _, e in ipairs(s.parts) do
			local q = e[1]:Clone()
			q:SetAttribute("FCBreak", nil)
			q.Parent = felledFolder
			table.insert(all, q)
			if not base or q.Size.Y > base.Size.Y then base = q end
		end
		for _, q in ipairs(all) do
			if q ~= base then
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = base, q
				weld.Parent = base
			end
		end
		for _, q in ipairs(all) do q.Anchored = false end
		pcall(function() base:SetNetworkOwner(nil) end)
		local h = s.hi.Y - s.lo.Y
		base.AssemblyAngularVelocity = Vector3.yAxis:Cross(dir) * 0.45
		base.AssemblyLinearVelocity = dir * 0.45 * h / 2
		task.delay(3.2, function()
			local foot = Vector3.new(s.mid.X, s.lo.Y + 3, s.mid.Z)
			for _, q in ipairs(all) do q:Destroy() end
			playSoundAt("Crash", foot + dir * h * 0.6)
			for _, k in ipairs({ 0.35, 0.65, 0.95 }) do
				local at = foot + dir * h * k
				cloud(at, 30, 5, k > 0.9)
				chunks(s, at, 5, 1, Vector3.new(14, 4, 14))
				hitAround(at, 8, 100, dir, s)
			end
			for _, f in pairs(flights) do -- кого накрыло
				if f.plane.Parent and not f.state.crashed and f.plane:GetAttribute("FCTank") ~= true then
					local d = f.plane:GetPivot().Position - foot
					local along = d:Dot(dir)
					if along > 4 and along < h + 8 and d.Y < 16 and (Vector3.new(d.X, 0, d.Z) - dir * along).Magnitude < 14 then
						crash(f, "Накрыло упавшей вышкой")
					end
				end
			end
		end)
	end

	local function rebuildLater(s)
		s.again = os.clock() + REBUILD
		if s.waiting then return end
		s.waiting = true
		task.spawn(function()
			while true do
				task.wait(3)
				local free = os.clock() >= s.again
				if free then -- не строим на голове у игрока
					for _, p in ipairs(Players:GetPlayers()) do
						local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
						if r and gap(s, r.Position) < 12 then free = false end
					end
					for _, f in pairs(flights) do
						if f.plane.Parent and gap(s, f.plane:GetPivot().Position) < (f.length or 20) / 2 + 4 then free = false end
					end
				end
				if free then break end
			end
			for _, q in ipairs(s.rubble or {}) do q:Destroy() end
			s.rubble = nil
			for _, e in ipairs(s.parts) do
				if e[1].Parent == nil then e[1].Parent = e[2] end
			end
			if s.model then s.model[1].Parent = s.model[2] end
			s.hp, s.down, s.waiting = s.full, false, false
		end)
	end

	local function raze(s, at, dir)
		s.down = true
		local size = s.hi - s.lo
		local ground = s.lo.Y
		playSoundAt(s.light and "Crash" or "Explosion", at)
		if not s.light then boom(at, 26) end
		if s.fall then topple(s, dir) end
		if s.model then
			s.model[1].Parent = nil -- весь дом одной операцией
		else
			for _, e in ipairs(s.parts) do e[1].Parent = nil end
		end
		if s.light then
			chunks(s, s.mid, 9, 0.5, size * 0.7)
			cloud(Vector3.new(s.mid.X, ground + 1, s.mid.Z), 10, 3, false)
		elseif not s.fall then
			chunks(s, s.mid, 16, 1.2, size * 0.8)
			for k = 0, 2 do
				cloud(Vector3.new(s.lo.X + size.X * (0.2 + 0.3 * k), ground + 2, s.lo.Z + size.Z * (0.8 - 0.3 * k)), 40, 7, k ~= 1)
			end
		end
		-- груда обломков остаётся до восстановления; сквозь неё можно проехать
		s.rubble = {}
		for _ = 1, s.light and 0 or s.fall and 5 or 14 do
			local tint = s.tints[math.random(#s.tints)]
			local q = Instance.new("Part")
			q.Name = "Rubble"
			q.Size = Vector3.new(math.random(7, 15), math.random(2, 4), math.random(5, 11))
			q.Color, q.Material = tint[1]:Lerp(Color3.fromRGB(70, 66, 62), 0.45), Enum.Material.Concrete
			q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch = true, false, false, false
			q.CFrame = CFrame.new(s.lo.X + size.X * (0.1 + 0.8 * math.random()), ground + 0.6, s.lo.Z + size.Z * (0.1 + 0.8 * math.random()))
				* CFrame.Angles((math.random() - 0.5) * 0.7, math.random() * 6, (math.random() - 0.5) * 0.7)
			q.Parent = debrisFolder
			table.insert(s.rubble, q)
		end
		-- люди внутри
		for _, n in ipairs({ "ZombiesLive", "Civilians" }) do
			local box = workspace:FindFirstChild(n)
			for _, z in ipairs(box and box:GetChildren() or {}) do
				local h = z:FindFirstChildWhichIsA("Humanoid", true)
				local r = z:FindFirstChild("HumanoidRootPart", true)
				if h and r and not s.light and gap(s, r.Position) < 3 then h:TakeDamage(500) end
			end
		end
		for _, p in ipairs(Players:GetPlayers()) do
			local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if r and h and not s.light and not h.SeatPart and gap(s, r.Position) < 3 then h:TakeDamage(60) end
		end
		if not s.light then gameEvents:Fire("FuelFire", Vector3.new(s.mid.X, ground, s.mid.Z)) end -- пожарные и полиция
	end

	-- удар по зданию; true — оно рухнуло
	CAR.hitSite = function(s, damage, at, dir)
		if s.down then return false end
		local now = os.clock()
		if damage < 50 and now - (s.hitAt or 0) < 0.7 then return false end
		s.hitAt = now
		s.hp -= damage
		rebuildLater(s)
		dir = dir and Vector3.new(dir.X, 0, dir.Z) or Vector3.zero
		if dir.Magnitude < 0.1 then dir = Vector3.new(s.mid.X - at.X, 0, s.mid.Z - at.Z) end
		dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(1, 0, 0)
		if s.hp <= 0 then
			raze(s, at, dir)
			return true
		end
		-- пролом: ближние детали вылетают
		if s.model then
			for _, e in ipairs(s.parts) do
				local q = e[1]
				if q.Parent and q.Size.Magnitude < 60 then
					local d = q.CFrame:PointToObjectSpace(at)
					local z = q.Size / 2
					local dx, dy, dz = math.max(0, math.abs(d.X) - z.X), math.max(0, math.abs(d.Y) - z.Y), math.max(0, math.abs(d.Z) - z.Z)
					if dx * dx + dy * dy + dz * dz < 100 then q.Parent = nil end
				end
			end
		end
		chunks(s, at, 6, 0.6, Vector3.new(6, 6, 6))
		cloud(at, 14, 4, false)
		return false
	end
	hitAround = function(pos, reach, damage, dir, skip)
		for _, s in ipairs(sites) do
			if s ~= skip and not s.down and gap(s, pos) < reach then CAR.hitSite(s, damage, pos, dir) end
		end
	end
	-- остановки стоят на тонких столбах: луч из середины машины между ними пролетает, поэтому ищем касание кузова
	CAR.smashLight = function()
		for _, f in pairs(flights) do
			local st = f.state
			if f.isCar and not f.taxi and not st.crashed and math.abs(st.fwd or st.speed or 0) > 6 and f.plane.Parent then
				local cf = f.plane:GetPivot()
				for _, s in ipairs(sites) do
					if s.light and not s.down and gap(s, cf.Position) < (f.length or 14) then
						for _, e in ipairs(s.parts) do
							local q = e[1]
							if q.Name ~= "ShelterRoof" and q.Name ~= "GateSign" then
								local o = cf:PointToObjectSpace(Vector3.new(q.Position.X, cf.Position.Y, q.Position.Z))
								local half = q.Name == "Bench" and 4 or 1
								if math.abs(o.X) < (f.span or 6) / 2 + half and math.abs(o.Z) < (f.length or 14) / 2 + half + 1 then
									CAR.hitSite(s, 100, q.Position, cf.LookVector * ((st.fwd or 1) < 0 and -1 or 1))
									break
								end
							end
						end
					end
				end
			end
		end
	end
	CAR.blastSites = function(pos, reach, damage, dir) hitAround(pos, reach, damage, dir, nil) end

	-- Макдоналдс в 1,7 раза больше: двери и потолок под рост игрока. Ставим у перрона, лицом к самолётам
	local MC_SCALE = 1.7
	local function growShop(m)
		for _, q in ipairs(m:GetDescendants()) do
			if q:IsA("LuaSourceContainer") then q:Destroy() end
		end
		local mark = m:FindFirstChildWhichIsA("BasePart", true)
		local was = mark.Position
		m:ScaleTo(m:GetScale() * MC_SCALE)
		for _, q in ipairs(m:GetDescendants()) do
			if q:IsA("BasePart") then
				q.Anchored = true
				-- дверные рамы и створки не держат: вход свободный
				local a = q.Parent
				while a and a ~= m do
					local ln = string.lower(a.Name)
					if ln == "door" or ln == "restroomdoor" then
						if q.Size.Y > 2 then q.CanCollide = false end
						break
					end
					a = a.Parent
				end
			end
		end
		local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
		for _, q in ipairs(m:GetDescendants()) do
			if q:IsA("BasePart") then
				lo = Vector3.new(math.min(lo.X, q.Position.X), math.min(lo.Y, q.Position.Y - q.Size.Y / 2), math.min(lo.Z, q.Position.Z))
				hi = Vector3.new(math.max(hi.X, q.Position.X), math.max(hi.Y, q.Position.Y), math.max(hi.Z, q.Position.Z))
			end
		end
		-- край у x = −256 (перрон начинается с −252), между двумя остановками; пол вровень с землёй
		m:PivotTo(m:GetPivot() + Vector3.new(-256 - hi.X, 0.3 - lo.Y, 40 - (lo.Z + hi.Z) / 2))
		-- для кассы и покупателей (OutbreakServer): как из старых координат модели получить новые
		m:SetAttribute("MapO", mark.Position - was * MC_SCALE)
		m:SetAttribute("MapS", MC_SCALE)
		print(("FlyCrash: Макдоналдс увеличен: %.0f × %.0f, высота %.0f"):format(hi.X - lo.X, hi.Z - lo.Z, hi.Y - lo.Y))
	end
	-- остановки у ангара: навес выше, чтобы под ним ходили и проезжали
	local function raiseShelters(gate)
		for _, q in ipairs(gate:GetChildren()) do
			local p = q:IsA("BasePart") and q.Position
			if q.Name == "ShelterRoof" then
				q.Position = Vector3.new(p.X, 17, p.Z)
			elseif q.Name == "ShelterPost" then
				q.Size = Vector3.new(1, 16.4, 1)
				q.Position = Vector3.new(p.X, 8.3, p.Z)
			elseif q.Name == "GateSign" then
				q.Position = Vector3.new(p.X, 12, p.Z)
				for _, s in ipairs({ -4, 4 }) do
					local leg = Instance.new("Part")
					leg.Name, leg.Size, leg.Position = "GateLeg", Vector3.new(0.6, 9.2, 0.6), Vector3.new(p.X, 4.6, p.Z + s)
					leg.Anchored, leg.Color, leg.Material = true, Color3.fromRGB(120, 124, 130), Enum.Material.Metal
					leg.Parent = gate
				end
			end
		end
	end

	task.spawn(function()
		while not workspace:GetAttribute("MapDone") do task.wait(1) end
		local gate = workspace:FindFirstChild("PassengerGate")
		if gate then
			raiseShelters(gate)
			local groups = {}
			for _, r in ipairs(gate:GetChildren()) do
				if r.Name == "ShelterRoof" then table.insert(groups, { r }) end
			end
			for _, q in ipairs(gate:GetChildren()) do
				if q.Name == "ShelterPost" or q.Name == "Bench" or q.Name == "GateSign" or q.Name == "GateLeg" then
					for _, grp in ipairs(groups) do
						local d = q.Position - grp[1].Position
						if math.abs(d.X) < 30 and math.abs(d.Z) < 32 then table.insert(grp, q) break end
					end
				end
			end
			for _, grp in ipairs(groups) do addSite("Остановка", grp, 20, { light = true }) end
		end
		local ap = workspace:FindFirstChild("Airport")
		if ap then
			-- терминал длиной 300 режем на шесть секций: рушится та, в которую попали
			local N = 6
			local wing = {}
			for k = 1, N do wing[k] = {} end
			local function cut(name)
				local q = ap:FindFirstChild(name)
				if not q then return end
				for k = 1, N do
					local p = q:Clone()
					p.Size = Vector3.new(q.Size.X, q.Size.Y, q.Size.Z / N)
					p.CFrame = q.CFrame * CFrame.new(0, 0, (k - 0.5 - N / 2) * q.Size.Z / N)
					p.Parent = ap
					table.insert(wing[k], p)
				end
				q:Destroy()
			end
			cut("Terminal")
			cut("TerminalGlass")
			cut("TerminalRoof")
			local tower, hangars = {}, {}
			for _, q in ipairs(ap:GetChildren()) do
				if q:IsA("BasePart") then
					if q.Name == "Tower" or q.Name == "TowerCab" or q.Name == "TowerRoof" then
						table.insert(tower, q)
					elseif q.Name == "Jetway" then -- трап падает вместе со своей секцией
						local best, bd = nil, math.huge
						for k = 1, N do
							local d = wing[k][1] and math.abs(wing[k][1].Position.Z - q.Position.Z) or math.huge
							if d < bd then best, bd = k, d end
						end
						if best then table.insert(wing[best], q) end
					elseif q.Name == "MaintHangar" or q.Name == "MaintDoor" then
						local key = math.floor(q.Position.Z + 0.5)
						hangars[key] = hangars[key] or {}
						table.insert(hangars[key], q)
					end
				end
			end
			for k = 1, N do addSite("Терминал", wing[k], 50) end
			addSite("Вышка", tower, 50, { fall = true })
			for _, parts in pairs(hangars) do addSite("Ангар", parts, 50) end
		end
		local shops = workspace:FindFirstChild("Buildings")
		for _, m in ipairs(shops and shops:GetChildren() or {}) do
			local ln = string.lower(m.Name)
			if m:IsA("Model") and (string.find(ln, "mcdonald", 1, true) or string.find(ln, "макдон", 1, true)) then
				local okG, errG = pcall(growShop, m)
				if not okG then warn("FlyCrash: Макдоналдс не увеличился: " .. tostring(errG)) end
				local parts = {}
				for _, q in ipairs(m:GetDescendants()) do
					if q:IsA("BasePart") then table.insert(parts, q) end
				end
				addSite("Макдоналдс", parts, 100, { model = { m, shops } })
			end
		end
		local city = workspace:FindFirstChild("City")
		local pub = city and city:FindFirstChild("BrunoBar", true)
		if pub then
			local parts = {}
			for _, q in ipairs(pub:GetDescendants()) do
				if q:IsA("BasePart") then table.insert(parts, q) end
			end
			addSite("Бруно Бар", parts, 100, { model = { pub, pub.Parent } })
		end
		local mf = workspace:FindFirstChild("MapFeatures")
		local svc = mf and mf:FindFirstChild("AirportServices")
		local station, fireTower = {}, {}
		for _, q in ipairs(svc and svc:GetChildren() or {}) do
			if q.Name == "FireTower" or q.Name == "FireTowerTop" or q.Name == "FireTowerWindow" then
				table.insert(fireTower, q)
			elseif q.Name == "FireStation" or q.Name == "FireStationRoof" or q.Name == "GarageDoor" or q.Name == "DoorWindows" or q.Name == "FireSign" then
				table.insert(station, q)
			end
		end
		addSite("Пожарная часть", station, 50)
		addSite("Вышка пожарных", fireTower, 50, { fall = true })
		print("FlyCrash: зданий аэродрома, которые рушатся: " .. #sites)
	end)
	gameEvents.Event:Connect(function(name, pos)
		if name == "PlaneCrash" and typeof(pos) == "Vector3" then CAR.blastSites(pos, 14, 100) end
	end)
end

---------------------------------------------------------------- ТАКСИ: вызвал с телефона, приехал Мерседес, сам довёз
-- Машина — обычная техника вызвавшего, только за рулём водитель: едет по заранее проложенному пути (CAR.stepTaxi).
do
	local R = 8 -- половина клетки сетки для пути вне дорог
	local CELL = R * 2
	local box, ray = OverlapParams.new(), RaycastParams.new()
	box.FilterType, ray.FilterType = Enum.RaycastFilterType.Exclude, Enum.RaycastFilterType.Exclude
	ray.RespectCanCollide = true
	box.MaxParts = 40
	local function refresh()
		local skip = { flightsFolder }
		for _, n in ipairs({ "Traffic", "TrafficWrecks", "Civilians", "ZombiesLive", "Guests", "NPCVisuals", "TireTracks", "FlyCrashDebris", "WorldBounds", "TaxiStops", "BotPilots" }) do
			local o = workspace:FindFirstChild(n)
			if o then table.insert(skip, o) end
		end
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then table.insert(skip, p.Character) end
		end
		box.FilterDescendantsInstances, ray.FilterDescendantsInstances = skip, skip
	end

	-- путь по земле в обход зданий: A* по клеткам 16 × 16, клетки проверяются по мере надобности
	-- grass — сколько студов можно проехать по траве; дальше останавливаемся на дороге
	local function walk(from, to, grass)
		refresh()
		local x0, z0 = from.X, from.Z
		local top = math.max(from.Y, to.Y) + 10
		local cells = {}
		local function cell(i, j)
			local k = i * 4096 + j
			local c = cells[k]
			if c then return c end
			c = { i = i, j = j, free = false, x = x0 + i * CELL, z = z0 + j * CELL }
			cells[k] = c
			local hit = workspace:Raycast(Vector3.new(c.x, top, c.z), Vector3.new(0, -60, 0), ray)
			if hit and hit.Material ~= Enum.Material.Water and hit.Normal.Y > 0.8 then
				c.y = hit.Position.Y
				c.free = true
				c.wild = hit.Instance == workspace.Terrain -- трава и земля: едем по ним, только если иначе никак
				for _, q in ipairs(workspace:GetPartBoundsInBox(CFrame.new(c.x, c.y + 3.8, c.z), Vector3.new(CELL - 2, 4.8, CELL - 2), box)) do
					if q.CanCollide or q.Name == "Trunk" then c.free = false break end
				end
			end
			return c
		end
		local function near(pos) -- ближайшая свободная клетка
			local ci, cj = math.floor((pos.X - x0) / CELL + 0.5), math.floor((pos.Z - z0) / CELL + 0.5)
			local best, bd
			for r = 0, 4 do
				for i = -r, r do
					for j = -r, r do
						if math.max(math.abs(i), math.abs(j)) == r then
							local c = cell(ci + i, cj + j)
							local d = (c.x - pos.X) ^ 2 + (c.z - pos.Z) ^ 2
							if c.free and (not bd or d < bd) then best, bd = c, d end
						end
					end
				end
				if best then return best end
			end
			return nil
		end
		local a, b = near(from), near(to)
		if not a or not b then return nil end
		local function h(c) return math.sqrt((c.i - b.i) ^ 2 + (c.j - b.j) ^ 2) end
		local heap, n, seen = {}, 0, 0
		local function push(c, f)
			n += 1
			local k = n
			while k > 1 do
				local up = k // 2
				if heap[up][2] <= f then break end
				heap[k] = heap[up]
				k = up
			end
			heap[k] = { c, f }
		end
		local function pop()
			local first, last = heap[1], heap[n]
			heap[n] = nil
			n -= 1
			local k = 1
			while n > 0 do
				local c = k * 2
				if c > n then break end
				if c < n and heap[c + 1][2] < heap[c][2] then c += 1 end
				if heap[c][2] >= last[2] then break end
				heap[k] = heap[c]
				k = c
			end
			if n > 0 then heap[k] = last end
			return first[1]
		end
		a.g = 0
		push(a, h(a))
		while n > 0 do
			local c = pop()
			if c == b then break end
			if not c.done then
				c.done = true
				seen += 1
				if seen > 2600 then return nil end
				if seen % 120 == 0 then task.wait() end
				for di = -1, 1 do
					for dj = -1, 1 do
						if di ~= 0 or dj ~= 0 then
							local o = cell(c.i + di, c.j + dj)
							if o.free and not o.done and math.abs(o.y - c.y) < 3
								and (di == 0 or dj == 0 or (cell(c.i + di, c.j).free and cell(c.i, c.j + dj).free)) then
								local g = c.g + ((di ~= 0 and dj ~= 0) and 1.414 or 1) * (o.wild and 2.5 or 1)
								if not o.g or g < o.g then
									o.g, o.from = g, c
									push(o, g + h(o))
								end
							end
						end
					end
				end
			end
		end
		if not b.g then return nil end
		local list, c = {}, b
		while c do
			table.insert(list, 1, c)
			c = c.from
		end
		if grass then
			local run = 0
			for i = 2, #list do
				if list[i].wild then run += CELL end
				if run > grass then
					for k = #list, i, -1 do list[k] = nil end
					break
				end
			end
			while #list > 1 and list[#list].wild do list[#list] = nil end
			if #list < 2 then return {} end
		end
		-- спрямляем: оставляем только клетки, между которыми нельзя проехать напрямик
		local out, k = { list[1] }, 1
		while k < #list do
			local far = k + 1
			for m = math.min(#list, k + 24), k + 2, -1 do
				local p, q = list[k], list[m]
				local steps = math.ceil(math.max(math.abs(p.x - q.x), math.abs(p.z - q.z)) / (CELL / 2))
				local ok = true
				for s = 1, steps - 1 do
					local x, z = p.x + (q.x - p.x) * s / steps, p.z + (q.z - p.z) * s / steps
					if not cell(math.floor((x - x0) / CELL + 0.5), math.floor((z - z0) / CELL + 0.5)).free then ok = false break end
					if not p.wild and not q.wild and cell(math.floor((x - x0) / CELL + 0.5), math.floor((z - z0) / CELL + 0.5)).wild then ok = false break end
				end
				if ok then far = m break end
			end
			table.insert(out, list[far])
			k = far
		end
		for i, q in ipairs(out) do out[i] = Vector3.new(q.x, 0, q.z) end
		return out
	end
	CAR.walk = walk

	---------------- путь: точки со скоростью на участке после них
	local LANE = 6
	local function rightOf(a, b)
		local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
		return Vector3.new(-d.Z, 0, d.X)
	end
	local function addLeg(way, leg, v)
		for _, p in ipairs(leg) do table.insert(way, { p = Vector3.new(p.X, 0, p.Z), v = v }) end
	end
	local function addRoad(way, pts, v) -- едем по правой полосе
		for i, p in ipairs(pts) do
			local before = i > 1 and rightOf(pts[i - 1], p) or nil
			local after = i < #pts and rightOf(p, pts[i + 1]) or nil
			local off
			if before and after then
				off = before:Dot(after) > 0.7 and after * LANE or (before + after) * LANE
			else
				off = (before or after or Vector3.zero) * LANE
			end
			table.insert(way, { p = Vector3.new(p.X, 0, p.Z) + off, v = v })
		end
	end
	local function build(way) -- скругляем углы и считаем длину
		local clean = {}
		for _, w in ipairs(way) do
			local last = clean[#clean]
			if not last or (last.p - w.p).Magnitude > 2 then table.insert(clean, w) else last.v = w.v end
		end
		local pts = {}
		for i, w in ipairs(clean) do
			local a, b = clean[i - 1], clean[i + 1]
			local cut = a and b and math.min(13, (a.p - w.p).Magnitude * 0.45, (b.p - w.p).Magnitude * 0.45) or 0
			if cut > 1 and (w.p - a.p).Unit:Dot((b.p - w.p).Unit) < 0.97 then
				local s, e = w.p + (a.p - w.p).Unit * cut, w.p + (b.p - w.p).Unit * cut
				for k = 0, 5 do
					local t = k / 5
					table.insert(pts, { p = s:Lerp(w.p, t):Lerp(w.p:Lerp(e, t), t), v = k < 5 and math.min(a.v, w.v) or w.v })
				end
			else
				table.insert(pts, { p = w.p, v = w.v })
			end
		end
		local s = 0
		for i, q in ipairs(pts) do
			if i > 1 then s += (q.p - pts[i - 1].p).Magnitude end
			q.s = s
		end
		return pts, s
	end
	CAR.taxiBuild, CAR.taxiRoad, CAR.taxiLeg = build, addRoad, addLeg
	local function along(t, s)
		local pts = t.way
		s = math.clamp(s, 0, t.len)
		local i = t.i or 1
		while i > 1 and pts[i].s > s do i -= 1 end
		while i < #pts - 1 and pts[i + 1].s <= s do i += 1 end
		local a, b = pts[i], pts[i + 1]
		local d = b.p - a.p
		return a.p + d * ((s - a.s) / math.max(b.s - a.s, 0.01)), d.Unit, a.v, i
	end
	CAR.taxiAlong = along

	-- кто впереди: NPC-машины и техника игроков; shift — сдвиг полосы, которую проверяем
	local function ahead(f, pos, dir, shift, reach, back)
		local right = Vector3.new(-dir.Z, 0, dir.X)
		local best = math.huge
		local function look(at, half)
			local d = Vector3.new(at.X - pos.X, 0, at.Z - pos.Z)
			local a = d:Dot(dir)
			if a > -(back or 0) - half and a < reach + half and math.abs(d:Dot(right) - shift) < 6.5 and math.abs(at.Y - f.state.pos.Y) < 9 and (back or a > 2) then
				best = math.min(best, a - half)
			end
		end
		local tr = workspace:FindFirstChild("Traffic")
		for _, g in ipairs(tr and tr:GetChildren() or {}) do
			if g:IsA("BasePart") then look(g.Position, g.Size.Z / 2) end
		end
		for _, o in pairs(flights) do
			if o ~= f and not o.state.crashed and o.plane.Parent then look(o.state.pos, (o.length or 14) / 2) end
		end
		return best
	end

	CAR.stepTaxi = function(f, dt, now)
		local t, st = f.taxi, f.state
		local moving = t.way ~= nil and not t.hold and t.s < t.len - 0.4
		local want = 0
		local dir
		if t.way then
			local p0, d0, v0, i0 = along(t, t.s)
			t.i, dir = i0, d0
			if moving then
				want = math.min(v0, math.sqrt(2 * 24 * math.max(t.len - t.s, 0)) + 1.5)
				for _, k in ipairs({ 14, 30, 50, 75 }) do -- впереди поворот: тормозим заранее
					local _, dk, vk = along(t, t.s + k)
					local c = dk:Dot(d0)
					if c < 0.95 then want = math.min(want, 13 + k * 0.7 + math.max(c, 0) * 12) end
					want = math.min(want, vk + k * 0.8)
				end
				-- пробка: держим дистанцию, постояли — объезжаем слева, если встречка свободна
				if now > (t.lookAt or 0) then
					t.lookAt = now + 0.1
					local half = (f.length or 16) / 2
					local here = Vector3.new(p0.X, 0, p0.Z)
					local gapA = ahead(f, here, d0, 0, 60, t.side < -3 and 24 or nil) - half
					t.gap = gapA
					if gapA < 24 then t.stuck = (t.stuck or 0) + 0.1 else t.stuck = 0 end
					if t.pass then
						if gapA > 45 or now > t.pass then t.pass = nil end
					elseif v0 > 50 and t.stuck > 1.5 and ahead(f, here, d0, -12, 150, 20) == math.huge then
						t.pass = now + 12
					end
					if t.pass and ahead(f, here, d0, -12, 40) - half < 14 then t.pass = nil end
				end
				if not t.pass and t.stuck and t.stuck < 10 then want = math.min(want, math.max(0, (t.gap - 9) * 1.6)) end
			end
		end
		t.side = (t.side or 0) + math.clamp((t.pass and -12 or 0) - (t.side or 0), -9 * dt, 9 * dt)
		local v = t.v or 0
		local pos = st.pos
		if t.way then
			-- едет как настоящая машина: только вперёд или назад по направлению колёс и с радиусом поворота не меньше 12
			local reach = math.clamp(7 + math.abs(v) * 0.42, 9, 40)
			local aim, aimDir = along(t, math.min(t.len, t.s + reach))
			if t.len - t.s < reach then aim += aimDir * (reach - (t.len - t.s)) end -- у цели держим прямую, а не крутимся
			aim += Vector3.new(-aimDir.Z, 0, aimDir.X) * t.side
			local dx, dz = aim.X - pos.X, aim.Z - pos.Z
			local turn = (math.atan2(-dx, -dz) - st.yaw + math.pi) % (2 * math.pi) - math.pi
			local far = math.max(math.sqrt(dx * dx + dz * dz), 4)
			-- надо в обратную сторону: сдаём назад с вывернутым рулём, потом вперёд
			if moving and not t.back and math.abs(turn) > 1.75 then
				t.back, t.backWay = turn > 0 and 1 or -1, 0
			elseif t.back and (math.abs(turn) < 0.75 or t.backWay > 45 or not moving) then
				t.back = nil
				t.noBack = 25 -- столько едем вперёд, прежде чем снова сдавать
			end
			if t.noBack then
				t.noBack = t.noBack - math.abs(v) * dt
				if t.noBack <= 0 then t.noBack = nil else t.back = nil end
			end
			local curve
			if t.back then
				want = -13
				curve = -t.back / 12
			else
				curve = math.clamp(2 * math.sin(math.clamp(turn, -1.57, 1.57)) / far, -1 / 12, 1 / 12)
				want = math.min(want, math.sqrt(30 / math.max(math.abs(curve), 0.003)))
			end
			if want > v then v = math.min(want, v + 24 * dt) else v = math.max(want, v - (v > 0 and 62 or 24) * dt) end
			t.curve = (t.curve or 0) + math.clamp(curve - (t.curve or 0), -0.35 * dt, 0.35 * dt) -- руль не щёлкает мгновенно
			st.yaw += v * t.curve * dt
			local fwd = CFrame.Angles(0, st.yaw, 0).LookVector
			pos = Vector3.new(pos.X + fwd.X * v * dt, pos.Y, pos.Z + fwd.Z * v * dt)
			if v < 0 then t.backWay += -v * dt end
			-- где мы теперь на пути: ближайшая точка немного впереди
			local best, bd = t.s, math.huge
			local i0 = t.i
			for k = 0, 8 do
				local q = math.min(t.len, t.s + k * (0.4 + math.abs(v) * dt * 0.5))
				local p = along(t, q)
				local d = (p.X - pos.X) ^ 2 + (p.Z - pos.Z) ^ 2
				if d < bd then best, bd = q, d end
			end
			t.i = i0
			t.s = best
			-- срезал или обошёл последний поворот и стоит рядом с целью
			if t.len - t.s < 14 and v < 2 and moving and (t.slow or 0) > 2 then t.s = t.len end
			t.slow = math.abs(v) < 2 and moving and (t.slow or 0) + dt or 0
		else
			v = math.max(0, v - 62 * dt)
		end
		t.v = v
		carRay.FilterDescendantsInstances = rayParams.FilterDescendantsInstances
		carRay:AddToFilter(flightsFolder)
		local look = CFrame.Angles(0, st.yaw, 0).LookVector
		local hl = math.max(2, f.length * 0.35)
		local gC = carGround(pos, pos.Y + 6)
		local gF, gB = carGround(pos + look * hl, pos.Y + 6), carGround(pos - look * hl, pos.Y + 6)
		if gC == -math.huge then gC = pos.Y end
		if math.abs(gF - gC) > hl then gF = gC end
		if math.abs(gB - gC) > hl then gB = gC end
		local surf = math.max(gC, (gF + gB) / 2)
		local y = pos.Y + (surf - pos.Y) * math.min(1, dt * 14)
		st.pitch = (st.pitch or 0) + (math.clamp(math.atan2(gF - gB, hl * 2), -0.6, 0.6) - (st.pitch or 0)) * math.min(1, dt * 10)
		st.roll, st.onGround, st.groundY = 0, true, surf
		st.fwd, st.speed, st.throttle = v, math.abs(v), math.abs(v) > 1 and 0.5 or 0
		st.vel = look * v
		st.pos = Vector3.new(pos.X, y, pos.Z)
		f.plane:SetAttribute("Reverse", v < -0.3)
		f.engineStarted = true
		if f.engineSound then
			f.engineSound.Volume = 0.3
			f.engineSound.PlaybackSpeed = 0.85 + math.clamp(math.abs(v) / 100, 0, 1) * 0.35
		end
		local cf = CFrame.new(st.pos) * CFrame.Angles(0, st.yaw, 0) * CFrame.Angles(st.pitch, 0, 0)
		f.plane:PivotTo(cf)
		PoseEvent:FireAllClients(f.plane, cf, st.vel)
		f.plane:SetAttribute("EngineOn", true)
	end

	---------------- машина: табличка на крыше и водитель
	local function dress(f)
		local plane = f.plane
		local function part(name, size, cf, color, mat, shape)
			local q = Instance.new("Part")
			q.Name, q.Size, q.CFrame, q.Color, q.Material = name, size, cf, color, mat or Enum.Material.SmoothPlastic
			if shape then q.Shape = shape end
			q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch, q.Massless = true, false, false, false, true
			q.Parent = f.pilotSeat.Parent
			return q
		end
		local root = plane:GetPivot()
		local high = 0
		for _, d in ipairs(plane:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 0.9 and not d:IsA("Seat") and not d:IsA("VehicleSeat") then
				local o = root:PointToObjectSpace(d.Position)
				if math.abs(o.X) < 2 and math.abs(o.Z) < 4 then
					local cf, h = root:ToObjectSpace(d.CFrame), d.Size / 2
					high = math.max(high, o.Y + math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z)
				end
			end
		end
		if high > 1 and high < 14 then
			local q = part("TaxiSign", Vector3.new(3.4, 1.1, 1), root * CFrame.new(0, high + 0.5, 0), Color3.fromRGB(255, 205, 40), Enum.Material.Neon)
			for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
				local g = Instance.new("SurfaceGui")
				g.Face, g.SizingMode, g.PixelsPerStud, g.LightInfluence = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 50, 0
				g.Parent = q
				local l = Instance.new("TextLabel")
				l.Size, l.BackgroundTransparency, l.TextScaled = UDim2.fromScale(1, 1), 1, true
				l.Font, l.TextColor3, l.Text = Enum.Font.GothamBlack, Color3.fromRGB(20, 20, 20), "ТАКСИ"
				l.Parent = g
			end
			local bb = Instance.new("BillboardGui") -- издалека видно, где ждёт
			bb.Name = "TaxiMark"
			bb.Size, bb.StudsOffset, bb.MaxDistance, bb.AlwaysOnTop = UDim2.fromOffset(120, 34), Vector3.new(0, 4, 0), 700, true
			bb.Parent = q
			local l = Instance.new("TextLabel")
			l.Size, l.BackgroundTransparency, l.TextScaled = UDim2.fromScale(1, 1), 1, true
			l.Font, l.TextColor3, l.TextStrokeTransparency, l.Text = Enum.Font.GothamBlack, Color3.fromRGB(255, 205, 40), 0.1, "ТАКСИ"
			l.Parent = bb
		end
		local s = f.pilotSeat.CFrame
		part("DriverBody", Vector3.new(1.4, 1.3, 0.8), s * CFrame.new(0, 0.85, 0.2), Color3.fromRGB(30, 32, 40))
		part("DriverHead", Vector3.new(1, 1, 1), s * CFrame.new(0, 1.95, 0.1), Color3.fromRGB(255, 214, 180), nil, Enum.PartType.Ball)
		part("DriverCap", Vector3.new(1.1, 0.35, 1.2), s * CFrame.new(0, 2.4, 0), Color3.fromRGB(20, 20, 24))
	end

	---------------- куда можно поехать
	local function ground(p)
		local ch = p.Character
		local r, h = ch and ch:FindFirstChild("HumanoidRootPart"), ch and ch:FindFirstChildOfClass("Humanoid")
		if not r or not h or h.Health <= 0 then return nil end
		return r.Position, h
	end
	local function places(p)
		local at = ground(p)
		local list = {}
		local function add(id, name, pos)
			if not pos or not at then return end
			local d = Vector3.new(pos.X - at.X, 0, pos.Z - at.Z).Magnitude
			if d > 160 then table.insert(list, { id = id, name = name, pos = pos, price = math.clamp(math.floor(d / 40 / 5 + 0.5) * 5, 20, 150) }) end
		end
		for i, c in ipairs(CAR.homes and CAR.homes(p) or {}) do add("home" .. i, i == 1 and "Мой дом" or ("Мой дом №" .. i), c.street) end
		for _, o in ipairs(Players:GetPlayers()) do
			local op = o ~= p and o:GetAttribute("FCInLobby") ~= true and ground(o)
			if op and op.Y < 40 then add("p" .. o.UserId, "К игроку " .. o.DisplayName, op) end
		end
		add("air", "Аэродром", spawns[1] and spawns[1].pos)
		local mc
		for _, m in ipairs(workspace:FindFirstChild("Buildings") and workspace.Buildings:GetChildren() or {}) do
			local o, s = m:GetAttribute("MapO"), m:GetAttribute("MapS")
			if o and s then mc = o + Vector3.new(-212, 0, 76) * s end
		end
		add("mc", "Макдоналдс", mc)
		add("bar", "Бруно Бар", Vector3.new(-2150, 2.3, 2768))
		add("bank", "Банк", Vector3.new(-2450, 2.3, 2930))
		add("hall", "Мэрия", Vector3.new(-2600, 2.3, 2780)) -- улица между мэрией и центральной площадью
		add("mup", "МУП", Vector3.new(-2600, 2.3, 2930))
		add("deal", "Барыга", CAR.dealerAt)
		local ps = workspace:FindFirstChild("PoliceStation")
		local sp = ps and ps:FindFirstChild("StationPad", true)
		add("cops", "Полиция", sp and sp.Position)
		add("city", "Городской аэропорт", Vector3.new(-1668, 4.2, 2800)) -- стоянка такси у выхода из терминала
		add("base", "Военная база", Vector3.new(-1900, 1.2, -1190))
		return list
	end

	---------------- поездка
	local ev = Instance.new("RemoteEvent")
	ev.Name = "Taxi"
	ev.Parent = Net
	local calls = {} -- [игрок] = { cancel = true? }
	local function tell(p, text) HangarEvent:FireClient(p, "toast", text) end
	local roadFn
	local function road(...)
		roadFn = roadFn or ServerStorage:FindFirstChild("RoadPath")
		if not roadFn then return nil end
		local ok, res = pcall(roadFn.Invoke, roadFn, ...)
		return ok and res or nil
	end
	-- ближайшая дорога, до которой от точки можно доехать: { p, a, b }, путь от дороги к точке
	local function toRoad(pos)
		for _, r in ipairs(road("near", pos, 4) or {}) do
			local d = Vector3.new(r.p.X - pos.X, 0, r.p.Z - pos.Z).Magnitude
			if d < 16 then return r, {} end
			if d < 900 then
				-- у аэродрома ровное поле и подъезда к зданиям нет, там можно; в городе и у трассы — только по дорогам
				local leg = walk(Vector3.new(r.p.X, pos.Y, r.p.Z), pos, zoneOf(pos) ~= "airport" and 40 or nil)
				if leg then return r, leg end
			end
		end
		return nil
	end
	local function flip(list)
		local out = {}
		for i = #list, 1, -1 do table.insert(out, list[i]) end
		return out
	end
	local OFF, FAST = 36, 105
	local function plan(from, to)
		local way = {}
		if Vector3.new(from.X - to.X, 0, from.Z - to.Z).Magnitude < 320 and zoneOf(from) == "airport" and zoneOf(to) == "airport" then
			local leg = walk(from, to)
			if leg then
				addLeg(way, { from }, OFF)
				addLeg(way, leg, OFF)
				return way
			end
		end
		local ra, la = toRoad(from)
		local rb, lb = toRoad(to)
		if not ra or not rb then return nil end
		local mid = road("path", ra, rb)
		if not mid or #mid < 2 then return nil end
		addLeg(way, { from }, OFF)
		addLeg(way, flip(la), OFF)
		addRoad(way, mid, FAST)
		way[#way].v = OFF
		addLeg(way, lb, OFF)
		return way
	end
	CAR.taxiPlan = plan
	local function drive(f, way)
		local t = f.taxi
		local pts, len = build(way)
		if #pts < 2 then return false end
		t.way, t.len, t.s, t.i, t.side, t.pass, t.stuck = pts, len, 0, 1, 0, nil, 0
		return true
	end
	local function anyone(f)
		for _, s in ipairs(f.seats) do
			if s.Parent and s.Occupant then return true end
		end
		return false
	end

	local function ride(p, call, dest)
		local at, hum = ground(p)
		if not at then return "Такси: сначала приди в себя" end
		if hum.SeatPart then return "Такси: сначала выйди из машины" end
		local tmpl
		for _, m in ipairs(hangarStore:GetChildren()) do
			local n = string.lower(m.Name)
			if string.find(n, "maybach", 1, true) or (not tmpl and string.find(n, "mercedes", 1, true) and m:GetAttribute("FCCar") == true and not string.find(n, "brandweer", 1, true)) then tmpl = m end
		end
		if not tmpl then return "Такси сегодня не работает" end
		local m = moneyValue(p)
		if not m or m.Value < dest.price then return "Такси: поездка стоит $" .. dest.price .. ", не хватает денег" end
		tell(p, "Такси выехало. Подожди немного")

		-- подача: последние полторы сотни шагов пути от дороги к игроку
		local r, leg = toRoad(at)
		if not r then return "Такси сюда не доедет. Выйди ближе к дороге" end
		local far = (r.a - r.p).Magnitude > (r.b - r.p).Magnitude and r.a or r.b
		local dirR = Vector3.new(far.X - r.p.X, 0, far.Z - r.p.Z)
		local way = {}
		if dirR.Magnitude > 20 then
			addRoad(way, { r.p + dirR.Unit * math.min(160, dirR.Magnitude), r.p }, 60)
		else
			addLeg(way, { r.p }, OFF)
		end
		addLeg(way, leg, OFF)
		local pts, len = build(way)
		if #pts < 2 then return "Такси сюда не доедет. Выйди ближе к дороге" end
		local stop = #leg > 0 and math.max(len - 9, len * 0.5) or len -- не наезжаем на пассажира
		local s0 = math.max(0, stop - 170)
		local probe = { way = pts, len = len }
		local p0, d0 = along(probe, s0)
		refresh()
		local hit = workspace:Raycast(Vector3.new(p0.X, at.Y + 12, p0.Z), Vector3.new(0, -60, 0), ray)
		local start = Vector3.new(p0.X, hit and hit.Position.Y or at.Y - 3, p0.Z)
		if call.cancel or not p.Parent then return nil end
		CAR.noSit = true
		local okS, errS = pcall(spawnFlight, p, tmpl.Name, 1, CFrame.lookAt(start, start + d0))
		CAR.noSit = nil
		local f = flights[p]
		if not okS or not f or not f.noSit then
			warn("FlyCrash: такси не выехало: " .. tostring(errS))
			return "Такси сломалось. Попробуй ещё раз"
		end
		f.taxi = { way = pts, len = stop, s = s0, i = 1, v = 30, side = 0 }
		f.plane:SetAttribute("FCTaxi", nil)
		f.pilotSeat.Disabled = true
		if f.prompt then f.prompt.ObjectText, f.prompt.ActionText = "Такси", "Сесть: " .. dest.name end
		pcall(dress, f)
		local function alive() return flights[p] == f and not f.state.crashed and p.Parent ~= nil end
		local function gone(text)
			if alive() then destroyFlight(p) end
			return text
		end

		local t0, told = os.clock(), false
		while alive() and not anyone(f) do
			if call.cancel then return gone("Такси отменено") end
			if not told and f.taxi.s >= f.taxi.len - 1 then
				told = true
				t0 = os.clock()
				local here = ground(p)
				local d = here and (here - f.state.pos).Magnitude or 0
				tell(p, d > 45 and "Такси ждёт на дороге, видно надпись «ТАКСИ»" or "Такси у тебя. Подойди и садись")
			end
			if os.clock() - t0 > 90 then return gone("Такси не дождалось и уехало") end
			task.wait(0.2)
		end
		if not alive() then return nil end
		if m.Value < dest.price then return gone("Такси: не хватает денег") end
		f.taxi.hold = true
		tell(p, "Едем: " .. dest.name .. ", $" .. dest.price)
		-- к игроку или домой: берём, где он сейчас
		for _, q in ipairs(places(p)) do
			if q.id == dest.id then dest.pos = q.pos end
		end
		local full = plan(f.state.pos, dest.pos)
		if not alive() then return nil end
		if not full or not drive(f, full) then return gone("Такси не нашло дорогу. Деньги не взяли") end
		m.Value -= dest.price
		showSpend(p, dest.price, "Такси")
		for _, q in ipairs(f.plane:GetDescendants()) do
			if q.Name == "TaxiMark" then q.Enabled = false end -- едем: надпись больше не нужна
		end
		task.wait(1.2) -- второй успеет сесть
		f.taxi.hold = false
		local empty = 0
		while alive() and f.taxi.s < f.taxi.len - 1 do
			task.wait(0.2)
			if call.cancel then
				f.taxi.hold = true
				break
			end
			if anyone(f) then
				empty = 0
				f.taxi.hold = false
			else
				empty += 0.2
				f.taxi.hold = true
				if empty > 15 then return gone("Такси уехало") end
			end
		end
		if not alive() then return nil end
		tell(p, call.cancel and "Такси остановилось. Можно выходить" or ("Приехали: " .. dest.name .. ". Выходи!"))
		t0 = os.clock()
		while alive() and anyone(f) and os.clock() - t0 < 60 do task.wait(0.3) end
		task.wait(4)
		if alive() and not anyone(f) then return gone(nil) end
		for _, s in ipairs(alive() and f.seats or {}) do
			if s.Occupant then s.Occupant.Sit = false end
		end
		task.wait(2)
		return gone(nil)
	end

	-- точки для карты (рисует BotRace)
	task.spawn(function()
		local function put(o, name, v)
			local old = o:GetAttribute(name)
			if v == nil then
				if old ~= nil then o:SetAttribute(name, nil) end
			elseif typeof(v) ~= "Vector3" then
				if old ~= v then o:SetAttribute(name, v) end
			elseif not old or (old - v).Magnitude > 8 then
				o:SetAttribute(name, v)
			end
		end
		while true do
			task.wait(1)
			put(Net, "PtDealer", CAR.dealerAt)
			local ps = workspace:FindFirstChild("PoliceStation")
			local sp = ps and ps:FindFirstChild("StationPad", true)
			put(Net, "PtPolice", sp and sp.Position)
			for _, p in ipairs(Players:GetPlayers()) do
				put(p, "FCPos", p:GetAttribute("FCInLobby") ~= true and ground(p) or nil)
				local homes = {}
				for _, c in ipairs(CAR.homes and CAR.homes(p) or {}) do table.insert(homes, ("%.0f,%.0f"):format(c.street.X - 60, c.street.Z + 19)) end
				put(p, "FCHomes", #homes > 0 and table.concat(homes, ";") or nil)
				local f = flights[p]
				local carAt = f and not f.noSit and not f.state.crashed and not getPilot(f) and f.state.pos or nil
				if not carAt and not (f and getPilot(f)) then carAt = CAR.parkedAt(p) end -- пешком: где оставил транспорт
				put(p, "FCCarAt", carAt)
			end
		end
	end)
	ev.OnServerEvent:Connect(function(p, what, id)
		if what == "menu" then
			local list = {}
			for _, q in ipairs(places(p)) do table.insert(list, { id = q.id, name = q.name, price = q.price }) end
			ev:FireClient(p, list, calls[p] ~= nil)
		elseif what == "cancel" then
			if calls[p] then calls[p].cancel = true end
		elseif what == "go" and type(id) == "string" and not calls[p] and not p:GetAttribute("FCJailed") and p:GetAttribute("FCInLobby") ~= true then
			for _, q in ipairs(places(p)) do
				if q.id == id then
					local call = {}
					calls[p] = call
					task.spawn(function()
						local ok, text = pcall(ride, p, call, q)
						if not ok then
							warn("FlyCrash: такси: " .. tostring(text))
							text = "Такси сломалось"
							if flights[p] and flights[p].noSit then destroyFlight(p) end
						end
						calls[p] = nil
						if text and p.Parent then tell(p, text) end
					end)
					return
				end
			end
		end
	end)
end

---------------------------------------------------------------- БАНК: счёт, банкоматы, проценты и ограбление
CAR.bankStart = function(bank, atms)
	local ev = Instance.new("RemoteEvent") -- сервер → клиент: (наличные, счёт); клиент → сервер: сколько положить (+) или снять (−)
	ev.Name = "Bank"
	ev.Parent = Net
	local function say(p, text) if p.Parent then HangarEvent:FireClient(p, "toast", text) end end
	local at, saving = setmetatable({}, { __mode = "k" }), {} -- at: у какой кассы или банкомата стоит игрок
	local function open(p, part)
		local d, m = pdata[p], moneyValue(p)
		if not d or not m then return end
		at[p] = part
		ev:FireClient(p, m.Value, d.bank or 0)
	end
	local spots = {}
	for _, pr in ipairs(atms) do
		local pos = pr.Parent.Position
		table.insert(spots, ("%.0f,%.0f"):format(pos.X, pos.Z))
		pr.Triggered:Connect(function(p) open(p, pr.Parent) end)
	end
	Net:SetAttribute("PtAtm", table.concat(spots, ";"))
	ev.OnServerEvent:Connect(function(p, sum)
		local d, m, part = pdata[p], moneyValue(p), at[p]
		if type(sum) ~= "number" or sum ~= sum or not d or not m or not part then return end
		local ch = p.Character
		if not ch or (ch:GetPivot().Position - part.Position).Magnitude > 26 then return end
		sum = math.clamp(math.floor(sum), -1e9, 1e9)
		d.bank = d.bank or 0
		sum = sum > 0 and math.min(sum, math.max(m.Value, 0)) or -math.min(-sum, d.bank)
		if sum == 0 then return end
		m.Value -= sum
		d.bank += sum
		ev:FireClient(p, m.Value, d.bank)
		if not saving[p] then -- хранилище не любит частых записей: копим 7 секунд
			saving[p] = true
			task.delay(7, function()
				saving[p] = nil
				if p.Parent then savePlayer(p) end
			end)
		end
	end)
	task.spawn(function() -- проценты: 1 % каждые пять минут игры, не больше $100 за раз
		while true do
			task.wait(300)
			for _, p in ipairs(Players:GetPlayers()) do
				local d = pdata[p]
				local add = d and math.min(math.floor((d.bank or 0) * 0.01), 100) or 0
				if add > 0 then
					d.bank += add
					say(p, "Банк начислил проценты: +$" .. add)
				end
			end
		end
	end)
	if not bank then return end
	workspace:GetAttributeChangedSignal("FCNight"):Connect(function()
		local night = workspace:GetAttribute("FCNight") == true
		for _, p in ipairs(Players:GetPlayers()) do say(p, night and "Ночь: выходят зомби! Охрана банка ушла домой до утра" or "Утро! Зомби сгорают на солнце, охрана вернулась в банк") end
	end)
	workspace:GetAttributeChangedSignal("FCDusk"):Connect(function()
		for _, p in ipairs(Players:GetPlayers()) do say(p, "Темнеет: через минуту ночь") end
	end)
	bank.teller.Triggered:Connect(function(p)
		if CAR.heist[p] then say(p, "Кассир прячется под столом!") return end
		open(p, bank.teller.Parent)
	end)

	---------------- ограбление
	local LOOT, CRACK, WAIT, RUN = 1500, 8, 300, 80 -- добыча; секунд на сейф; перерыв между ограблениями; сколько ловят
	local fullAt, alarmTill = 0, 0
	local busy -- кто сейчас вскрывает
	local function text(s) bank.vaultText.Text = s end
	local function finish(p, how)
		local h = CAR.heist[p]
		if not h then return end
		CAR.heist[p] = nil
		if h.bag then h.bag:Destroy() end
		if not p.Parent then return end
		p:SetAttribute("FCHeist", nil)
		if how == "won" and h.loot then
			p:SetAttribute("FCCrime", nil)
			addMoney(p, h.loot, "Ушёл с добычей")
		elseif how == "won" then
			say(p, "Полиция уехала")
		elseif how == "dead" then
			say(p, "Ограбление провалилось, добыча потеряна")
		end
	end
	CAR.heistEnd = finish
	CAR.heistBusted = function(p) -- поймала полиция
		local h = CAR.heist[p]
		if not h then return false end
		local loot = h.loot
		finish(p, "busted")
		CAR.jail(p, loot and "Полиция поймала тебя! Деньги вернули в банк. 20 секунд в камере" or "Полиция поймала тебя! 20 секунд в камере")
		return true
	end
	bank.vault.Triggered:Connect(function(p)
		local ch = p.Character
		local hum, root = ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
		if not hum or not root or hum.Health <= 0 or busy or not pdata[p] then return end
		if p:GetAttribute("FCCop") then say(p, "Ты полицейский! Банк нужно охранять") return end
		if CAR.heist[p] then say(p, "Хватит, уходи от полиции!") return end
		if os.clock() < fullAt then say(p, "Сейф пуст. Деньги привезут через " .. math.ceil((fullAt - os.clock()) / 60) .. " мин") return end
		busy = p
		local h = { id = os.clock(), t0 = os.clock() }
		CAR.heist[p] = h
		alarmTill = os.clock() + RUN
		p:SetAttribute("FCCrime", workspace:GetServerTimeNow() + 240)
		p:SetAttribute("FCHeist", "crack")
		say(p, workspace:GetAttribute("FCNight") == true and "ТРЕВОГА! Полиция едет. Стой у сейфа, пока он не откроется!" or "ТРЕВОГА! Охрана стреляет, полиция едет. Стой у сейфа, пока он не откроется!")
		for _, o in ipairs(Players:GetPlayers()) do
			if o ~= p then say(o, o:GetAttribute("FCCop") and ("Ограбление банка! Задержи: " .. p.DisplayName) or "В городе грабят банк!") end
		end
		pcall(playSound, "Alarm", bank.model:FindFirstChild("VaultDoor"))
		local done = 0
		while CAR.heist[p] == h and done < CRACK do
			task.wait(0.2)
			if root.Parent and hum.Health > 0 and (root.Position - bank.vaultAt).Magnitude < 15 then
				done += 0.2
				text(("ВСКРЫВАЕМ  %d%%"):format(math.floor(done / CRACK * 100)))
			else
				break
			end
		end
		busy = nil
		if CAR.heist[p] ~= h or done < CRACK then
			text("СЕЙФ")
			if CAR.heist[p] == h then say(p, "Сейф не вскрыт. Беги, полиция уже едет!") end
			return
		end
		h.loot = LOOT
		h.t0 = os.clock()
		fullAt = os.clock() + WAIT
		alarmTill = os.clock() + RUN
		bank.setVault(true, false)
		text("ПУСТО")
		say(p, "В мешке $" .. LOOT .. "! Беги к машине и оторвись от полиции")
		pcall(function()
			local bag = Instance.new("Part")
			bag.Name, bag.Shape, bag.Size = "LootBag", Enum.PartType.Ball, Vector3.new(2, 2, 2)
			bag.Color, bag.Material = Color3.fromRGB(150, 112, 62), Enum.Material.Fabric
			bag.CanCollide, bag.CanQuery, bag.CanTouch, bag.Massless = false, false, false, true
			bag.CFrame = root.CFrame * CFrame.new(0, 0.3, 1.4)
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = root, bag
			w.Parent = bag
			bag.Parent = ch
			h.bag = bag
		end)
	end)
	task.spawn(function()
		local on = false
		while true do
			task.wait(0.25)
			local now = os.clock()
			for p, h in pairs(CAR.heist) do
				local ch = p.Character
				local hum = ch and ch:FindFirstChildOfClass("Humanoid")
				if not p.Parent then
					CAR.heist[p] = nil
				elseif not hum or hum.Health <= 0 then
					finish(p, "dead")
				elseif p:GetAttribute("FCJailed") then
					finish(p, "busted")
				elseif now - h.t0 > RUN then
					finish(p, "won")
				else
					p:SetAttribute("FCHeist", busy == p and "crack" or ("%d|%d"):format(math.ceil(RUN - (now - h.t0)), h.loot or 0))
				end
			end
			on = now < alarmTill and not on
			for _, q in ipairs(bank.alarm) do q.Color = on and Color3.fromRGB(255, 40, 40) or Color3.fromRGB(90, 20, 20) end
			if now > fullAt and fullAt > 0 then
				fullAt = 0
				bank.setVault(false, true)
				text("СЕЙФ")
			elseif fullAt > 0 and now < fullAt then
				text(("ПУСТО · %d:%02d"):format((fullAt - now) // 60, math.floor((fullAt - now) % 60)))
			end
		end
	end)
end

---------------------------------------------------------------- КОТТЕДЖИ ИГРОКОВ: купить, достроить, загнать машину в гараж
task.spawn(function()
	while not workspace:GetAttribute("MapDone") do task.wait(1) end
	local food = ServerStorage:FindFirstChild("HomeFood") or Instance.new("BindableEvent")
	food.Name = "HomeFood"
	food.Parent = ServerStorage
	local MF = require(game:GetService("ServerScriptService"):WaitForChild("MapFeatures"))
	local ok, houses, hall, bank, atms, mupBell = pcall(MF.cottages)
	if not ok then
		warn("FlyCrash: коттеджи не построились: " .. tostring(houses))
		return
	end
	local okBank, errBank = pcall(CAR.bankStart, bank, atms or {})
	if not okBank then warn("FlyCrash: банк: " .. tostring(errBank)) end
	local PRICE = { 0, 1000, 1500, 2500, 4000, 6000, 8000, 10000, 13000, 16000 } -- [2] — сам дом, дальше каждый этаж
	local SLOTS = 3
	local function say(p, text) HangarEvent:FireClient(p, "toast", text) end
	CAR.homes = function(p) -- для такси
		local list = {}
		for _, c in ipairs(houses) do
			if c.owner == p then table.insert(list, c) end
		end
		return list
	end
	local FREE_HOMES, MAX_HOMES = 2, 4 -- два дома свободно, остальные с разрешения мэрии
	local function paint(c)
		if not c.owner and c.reserved then -- хозяин вышел из игры: дом его, просто закрыт
			c.label(("ДОМ: %s\nне в игре"):format(c.reserved.name), "ДОМ: " .. c.reserved.name, "Занято")
			return
		end
		if not c.owner then
			c.label("ПРОДАЁТСЯ\n$" .. PRICE[2], "ДОМ ПРОДАЁТСЯ", "Купить за $" .. PRICE[2])
			return
		end
		local name = c.owner.DisplayName
		local nextP = PRICE[c.level + 1]
		c.label(("ДОМ: %s\nэтажей %d"):format(name, c.level), "ДОМ: " .. name, nextP and ("Достроить этаж %d за $%d"):format(c.level + 1, nextP) or "Дом достроен")
	end

	-- машина в гараже: неподвижная копия с кнопкой «Сесть»
	local showCars
	local function parkedCopy(c, i, car)
		local tmpl = hangarStore:FindFirstChild(car.n)
		if not tmpl or not c.slots[i] then return nil end
		local m = tmpl:Clone()
		m.Name = "HomeCar"
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("Seat") or d:IsA("VehicleSeat") then
				d.Disabled = true
				d.CanTouch = false
			end
			if d:IsA("BasePart") then
				d.Anchored, d.CanTouch = true, false
				d.CanCollide = d.Transparency < 0.9 and d.Name ~= "Root" and d.Name ~= "Core" and not d:IsA("Seat") and not d:IsA("VehicleSeat")
			elseif d:IsA("ProximityPrompt") or d:IsA("LuaSourceContainer") or d:IsA("Sound") then
				d:Destroy()
			end
		end
		pcall(function() Shared.applyLivery(m, car.l or 1) end)
		local spot = CFrame.lookAt(c.slots[i], c.slots[i] + Vector3.new(1, 0, 0))
		m:PivotTo(spot)
		-- место шириной 12: широкую машину показываем чуть меньше и ставим ровно по середине видимых частей
		local function bounds()
			local lo, hi = Vector3.new(1e6, 1e6, 1e6), Vector3.new(-1e6, -1e6, -1e6)
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") and d.CanCollide then
					local cf, h = spot:ToObjectSpace(d.CFrame), d.Size / 2
					local r, u, l = cf.RightVector * h.X, cf.UpVector * h.Y, cf.LookVector * h.Z
					local e = Vector3.new(math.abs(r.X) + math.abs(u.X) + math.abs(l.X), math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y),
						math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z))
					lo, hi = lo:Min(cf.Position - e), hi:Max(cf.Position + e)
				end
			end
			return lo, hi
		end
		local lo, hi = bounds()
		if hi.X > lo.X then
			local k = math.min(1, 10.4 / (hi.X - lo.X), 35 / (hi.Z - lo.Z), 10 / (hi.Y - lo.Y))
			if k < 1 then
				m:ScaleTo(m:GetScale() * k)
				lo, hi = bounds()
			end
			m:PivotTo(m:GetPivot() + spot:VectorToWorldSpace(Vector3.new(-(lo.X + hi.X) / 2, 0.05 - lo.Y, -(lo.Z + hi.Z) / 2)))
		end
		local host = m:FindFirstChild("Core") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
		if not host then m:Destroy() return nil end
		local pr = Instance.new("ProximityPrompt")
		pr.ObjectText, pr.ActionText = car.n, "Сесть"
		pr.MaxActivationDistance, pr.RequiresLineOfSight = math.max(9, (tmpl:GetAttribute("FCLength") or 14) / 2 + 4), false
		pr.Parent = host
		pr.Triggered:Connect(function(p)
			if c.owner ~= p then say(p, "Это машина хозяина дома") return end
			local rec = pdata[p] and c.rec
			local ch = p.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if not rec or not hum or hum.Health <= 0 or hum.SeatPart then return end
			local k = table.find(rec.cars, car)
			if not k then return end
			table.remove(rec.cars, k)
			m:Destroy()
			spawnFlight(p, car.n, car.l or 1, spot)
			local f = flights[p]
			if f then
				f.homeOut = os.clock()
				f.stolen = car.s == true
			end
			showCars(c)
		end)
		m.Parent = c.model
		return m
	end
	showCars = function(c)
		for _, m in ipairs(c.parked or {}) do m:Destroy() end
		c.parked = {}
		local d = c.owner and pdata[c.owner]
		-- место закреплено за машиной: забрал одну — остальные не сдвигаются
		local res = not c.owner and c.reserved and c.reserved.rec -- хозяин не в игре: его машины стоят на месте
		local taken, list = {}, (d and c.rec and c.rec.cars) or (res and res.cars) or {}
		for _, car in ipairs(list) do
			if not c.slots[car.b or 0] or taken[car.b] then car.b = nil else taken[car.b] = true end
		end
		for _, car in ipairs(list) do
			for b = 1, SLOTS do
				if not car.b and not taken[b] then
					car.b = b
					taken[b] = true
				end
			end
			local okC, m = pcall(parkedCopy, c, car.b, car)
			if okC and m then table.insert(c.parked, m) end
		end
	end

	---------------- замок: войти можно с ключом от хозяина или пока он сам дома (если он не закрылся: rec.shut)
	local ask = Instance.new("RemoteEvent") -- сервер → хозяину: (userId, имя); хозяин → серверу: (userId, пустить?)
	ask.Name = "HouseAsk"
	ask.Parent = Net
	local function rootOf(p)
		local ch = p.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		if not hum or not r or hum.Health <= 0 then return nil end
		return r, hum, ch
	end
	local function ownerHome(c)
		local r = rootOf(c.owner)
		return r ~= nil and c.inside(r.Position)
	end
	local function lockReset(c)
		c.guests, c.asked, c.late = {}, {}, {}
		c.model:SetAttribute("Owner", c.owner and c.owner.UserId or nil)
		c.showLock(c.owner ~= nil, c.rec ~= nil and c.rec.shut == true)
	end
	local function ring(c, p)
		if not c.owner then return end
		if c.owner == p then return end
		if c.guests[p] then say(p, "У тебя уже есть ключ, заходи") return end
		if ownerHome(c) and not c.rec.shut then say(p, "Хозяин дома, дверь открыта") return end
		local now = os.clock()
		if c.asked[p] and now - c.asked[p] < 20 then say(p, "Ждём ответа хозяина") return end
		c.asked[p] = now
		ask:FireClient(c.owner, p.UserId, p.DisplayName)
		say(p, "Позвонили хозяину: " .. c.owner.DisplayName)
	end
	ask.OnServerEvent:Connect(function(owner, id, yes)
		local p = type(id) == "number" and Players:GetPlayerByUserId(id) or nil
		if not p then return end
		local c -- в какой из домов хозяина звонили последним
		for _, q in ipairs(houses) do
			if q.owner == owner and q.asked[p] and os.clock() - q.asked[p] <= 30 and (not c or q.asked[p] > c.asked[p]) then c = q end
		end
		if not c then return end
		if yes == true then
			c.asked[p] = nil
			c.guests[p] = true
			say(p, owner.DisplayName .. " дал тебе ключ, заходи!")
			say(owner, "Ключ у " .. p.DisplayName)
		else
			say(p, owner.DisplayName .. " сейчас не пускает")
		end
	end)
	local function putOut(c, p, hum, ch)
		local f = flights[p]
		if hum.SeatPart and f and hum.SeatPart:IsDescendantOf(f.plane) then
			f.state.pos, f.state.fwd, f.state.yaw = c.street, 0, -math.pi / 2
			return
		end
		if hum.SeatPart then
			hum.Sit = false
			task.wait(0.15)
		end
		if ch.Parent then ch:PivotTo(c.outside) end
	end
	task.spawn(function()
		while true do
			task.wait(0.2)
			for _, c in ipairs(houses) do
				if not c.owner and c.reserved then -- хозяина нет в игре: зашедших (например, с крыши) мягко выводим
					local door = false
					for _, p in ipairs(Players:GetPlayers()) do
						local r, hum, ch = rootOf(p)
						if r and c.inside(r.Position) then
							if not c.late[p] then
								c.late[p] = os.clock()
								say(p, "Хозяина нет в игре. Выходи из дома")
							elseif os.clock() - c.late[p] > 8 then
								c.late[p] = nil
								task.spawn(putOut, c, p, hum, ch)
							end
							local a, b, h = c.spot(r.Position)
							if math.abs(h) < 14 and math.abs(a - 16) < 8 and b < 10 then door = true end -- выйти можно всегда
						elseif r then
							c.late[p] = nil
						end
					end
					if door ~= c.doorOpen or c.gateOpen then
						c.doorOpen, c.gateOpen = door, false
						c.setOpen(door, false)
					end
				end
				if c.owner and c.owner.Parent then
					local home = ownerHome(c) and not c.rec.shut
					local door, gate = false, false
					for _, p in ipairs(Players:GetPlayers()) do
						local r, hum, ch = rootOf(p)
						if r then
							local a, b, h = c.spot(r.Position)
							local may = p == c.owner or home or c.guests[p] == true
							local near = math.abs(h) < 14
							if may and near then
								if math.abs(a - 16) < 12 and math.abs(b) < 14 then door = true end
								if a > -50 and a < 12 and b > -60 and b < 44 and (hum.SeatPart or (math.abs(a + 19) < 22 and math.abs(b) < 14)) then gate = true end
							end
							if not may and c.inside(r.Position) then
								-- хозяин ушёл: даём время выйти самому
								if not c.late[p] then
									c.late[p] = os.clock()
									say(p, c.rec.shut and "Хозяин закрыл дом. Выходи или позвони в дверь" or "Хозяина нет дома. Выходи или попроси ключ")
								elseif os.clock() - c.late[p] > 8 then
									c.late[p] = nil
									task.spawn(putOut, c, p, hum, ch)
								end
							else
								c.late[p] = nil
							end
							-- уйти из закрытого дома можно всегда
							if c.late[p] and near and math.abs(a - 16) < 8 and b < 10 then door = true end
						end
					end
					if door ~= c.doorOpen or gate ~= c.gateOpen then
						c.doorOpen, c.gateOpen = door, gate
						c.setOpen(door, gate)
					end
				end
			end
		end
	end)

	local function settle(c, p, rec)
		c.reserved = nil
		c.owner, c.rec = p, rec
		rec.lot = c.index
		c.model:SetAttribute("FCOwner", p.UserId) -- холодильник и спортзал знают хозяина
		lockReset(c)
		c.setLevel(math.clamp(rec.l, 2, MF.HOUSE_MAX))
		paint(c)
		showCars(c)
	end
	-- хозяин вышел: дом остаётся за ним навсегда (пока жив сервер) — имя на табличке, этажи, машины, двери закрыты, купить нельзя
	local function reserve(c)
		local p = c.owner
		c.reserved = { uid = p.UserId, name = p.DisplayName, rec = c.rec, t = os.clock() }
		local i, uid = c.index, p.UserId
		task.spawn(regUpdate, function(t) -- запомнить, когда хозяин был в игре (для мэрии)
			local e = t[tostring(i)]
			if not e or e.u ~= uid then return false end
			e.t = os.time()
		end)
		c.owner, c.rec = nil, nil
		lockReset(c)
		c.doorOpen, c.gateOpen = false, false
		c.setOpen(false, false)
		showCars(c)
		paint(c)
	end
	local function vacate(c)
		c.reserved = nil
		c.owner, c.rec = nil, nil
		c.model:SetAttribute("FCOwner", nil)
		lockReset(c)
		c.doorOpen, c.gateOpen = true, true -- непроданный дом можно посмотреть
		c.setOpen(true, true)
		c.setLevel(2)
		showCars(c)
		paint(c)
	end

	---------------- общий реестр участков: чей участок — одинаково на всех серверах
	-- DataStore FlyCrash_Lots_v1, ключ "lots": { ["номер участка"] = { u = UserId, n = имя, l = этажей, t = когда хозяин был в игре (os.time) } }
	-- Участок записывается при покупке и при входе хозяина. Хозяин вышел — участок остаётся за ним везде.
	-- Освободить чужой участок может только мэрия, если хозяин не заходил AWAY_DAYS дней (дом остаётся в его сохранении).
	local lotStore
	pcall(function() lotStore = DataStoreService:GetDataStore("FlyCrash_Lots_v1") end)
	local LOT_KEY, AWAY_DAYS, SEEN_EVERY = "lots", 14, 6 * 3600
	local REG, regReady = {}, false
	local function regAt(i) return REG[tostring(i)] end
	local function regRead()
		if not lotStore then return false end
		local ok, t = pcall(function() return lotStore:GetAsync(LOT_KEY) end)
		if not ok then warn("FlyCrash: реестр участков (чтение): " .. tostring(t)) return false end
		REG, regReady = type(t) == "table" and t or {}, true
		return true
	end
	-- fn(t) правит таблицу реестра; вернула false — ничего не пишем. Возвращает ok (запрос прошёл)
	local function regUpdate(fn)
		if not lotStore then return false end
		local seen
		local ok, err = pcall(function()
			lotStore:UpdateAsync(LOT_KEY, function(t)
				t = type(t) == "table" and t or {}
				seen = t
				if fn(t) == false then return nil end
				return t
			end)
		end)
		if not ok then warn("FlyCrash: реестр участков: " .. tostring(err)) return false end
		if seen then REG, regReady = seen, true end
		return true
	end
	-- занять участок i за игроком p. won — участок наш; ok — реестр ответил (без реестра в Studio всё разрешаем)
	local function claimLot(i, p, level)
		if not lotStore then return true, true end
		local won = false
		local ok = regUpdate(function(t)
			local k, e = tostring(i), t[tostring(i)]
			if e and e.u ~= p.UserId then won = false return false end
			t[k] = { u = p.UserId, n = p.DisplayName, l = level, t = os.time() }
			won = true
		end)
		return ok and won, ok
	end
	local function freeLot()
		for _, o in ipairs(houses) do
			if not o.owner and not o.reserved and not o.claiming and not regAt(o.index) then return o end
		end
	end
	-- показать дома по реестру: чужие участки закрыты с именем хозяина, освобождённые — снова продаются
	local function applyReg()
		if not lotStore or not regReady then return end
		for _, c in ipairs(houses) do
			local e = regAt(c.index)
			if c.owner then
				if e and e.u ~= c.owner.UserId and c.owner.Parent then -- участок раньше занял игрок с другого сервера
					local p = c.owner
					say(p, "Твой участок оказался занят — переносим дом на свободный")
					vacate(c) -- цикл ниже сразу поставит дом игрока на другой участок
				end
			end
			if not c.owner and not c.claiming then
				if e then
					local r = c.reserved
					local lvl = math.clamp(tonumber(e.l) or 2, 2, MF.HOUSE_MAX)
					if not r or r.uid ~= e.u then
						c.reserved = { uid = e.u, name = tostring(e.n or "?"), t = os.clock() }
						lockReset(c)
						c.doorOpen, c.gateOpen = false, false
						c.setOpen(false, false)
						c.setLevel(lvl)
						showCars(c)
						paint(c)
					elseif not r.rec and c.level ~= lvl then
						c.setLevel(lvl)
						paint(c)
					end
				elseif c.reserved then
					vacate(c) -- участок освободила мэрия
				end
			end
		end
	end
	local function regLevel(c, p) -- новый этаж — в реестр, чтобы другие серверы показали ту же высоту
		local i, uid, l = c.index, p.UserId, c.rec and c.rec.l
		task.spawn(regUpdate, function(t)
			local e = t[tostring(i)]
			if not e or e.u ~= uid or e.l == l then return false end
			e.l, e.t = l, os.time()
		end)
	end
	task.spawn(function()
		while true do
			if lotStore and regRead() then
				-- догоняем реестр: свои дома, которых там нет, другое число этажей, давно не отмечались
				local need = false
				for _, c in ipairs(houses) do
					local p, e = c.owner, regAt(c.index)
					if p and p.Parent and c.rec and not c.claiming then
						if not e or (e.u == p.UserId and (e.l ~= c.rec.l or os.time() - (tonumber(e.t) or 0) > SEEN_EVERY)) then need = true end
					end
				end
				if need then
					regUpdate(function(t)
						local any = false
						for _, c in ipairs(houses) do
							local p = c.owner
							if p and p.Parent and c.rec then
								local k = tostring(c.index)
								local e = t[k]
								if not e or e.u == p.UserId then
									t[k] = { u = p.UserId, n = p.DisplayName, l = c.rec.l, t = os.time() }
									any = true
								end
							end
						end
						if not any then return false end
					end)
				end
				applyReg()
			end
			task.wait(30)
		end
	end)

	for _, c in ipairs(houses) do
		lockReset(c)
		paint(c)
		c.bell.Triggered:Connect(function(p) ring(c, p) end)
		for _, q in ipairs(c.keys) do
			q.Triggered:Connect(function(p)
				if c.owner ~= p then return end
				c.guests, c.asked = {}, {}
				say(p, "Ключи у гостей забраны")
			end)
		end
		for _, q in ipairs(c.locks) do
			q.Triggered:Connect(function(p)
				if c.owner ~= p or not c.rec then return end
				c.rec.shut = not c.rec.shut or nil
				c.showLock(true, c.rec.shut == true)
				say(p, c.rec.shut and "Дом закрыт: войдут только те, кому ты дал ключ" or "Дом открыт для всех, пока ты внутри")
			end)
		end
		c.prompt.Triggered:Connect(function(p)
			local d, m = pdata[p], moneyValue(p)
			if not d or not m then return end
			if c.owner and c.owner ~= p then say(p, "Это дом игрока " .. c.owner.DisplayName) return end
			if not c.owner and c.reserved then say(p, "Это дом игрока " .. c.reserved.name .. ". Он сейчас не в игре. Нет свободных участков — спроси в мэрии") return end
			if not c.owner and #d.homes >= math.min(FREE_HOMES + d.permits, MAX_HOMES) then
				say(p, #d.homes >= MAX_HOMES and "Больше четырёх домов иметь нельзя" or ("Домов уже %d. На следующий нужно разрешение мэрии"):format(#d.homes))
				return
			end
			if c.claiming then return end -- участок сейчас оформляется
			local level = c.owner and c.level + 1 or 2
			local price = PRICE[level]
			if not price then say(p, "Дом достроен: " .. c.level .. " этажей!") return end
			if m.Value < price then say(p, "Не хватает денег: нужно $" .. price) return end
			if os.clock() - (c.soldAt or -9) < 2 then return end -- двойное нажатие не купит сразу два этажа
			c.soldAt = os.clock()
			if c.owner then
				m.Value -= price
				showSpend(p, price, "Этаж дома")
				c.rec.l = level
				c.setLevel(level)
				paint(c)
				regLevel(c, p)
				say(p, "Готов этаж " .. level .. "! Поднимись на лифте")
			else
				-- сначала записываем участок в общий реестр: вдруг его только что купили на другом сервере
				c.claiming = p
				local won, ok = claimLot(c.index, p, level)
				c.claiming = nil
				if not ok then say(p, "Реестр участков не отвечает. Попробуй через минуту") return end
				if not won then
					applyReg()
					say(p, "Этот участок только что купил другой игрок")
					return
				end
				if not p.Parent or c.owner or (c.reserved and c.reserved.uid ~= p.UserId) or m.Value < price
					or #d.homes >= math.min(FREE_HOMES + d.permits, MAX_HOMES) then
					local i, uid = c.index, p.UserId -- пока ждали реестр, что-то изменилось: участок отпускаем
					task.spawn(regUpdate, function(t)
						local e = t[tostring(i)]
						if not e or e.u ~= uid then return false end
						t[tostring(i)] = nil
					end)
					return
				end
				m.Value -= price
				showSpend(p, price, "Дом")
				local rec = { l = level, cars = {} }
				table.insert(d.homes, rec)
				settle(c, p, rec)
				say(p, "Дом твой! Заезжай в гараж и выходи — машина останется дома")
				if d.mup and not d.mup.nudged and (d.mup.res or 0) <= 0 then
					d.mup.nudged = true
					task.delay(2.5, function()
						if p.Parent then say(p, "МУП ждёт: оформи прописку по адресу дома — кнопка МУП или здание у мэрии") end
					end)
				end
			end
			task.spawn(savePlayer, p)
		end)
	end


	---------------- МУП: прописка / гражданство / паспорт (диалог инспектора как в мэрии)
	do
		local ev = Instance.new("RemoteEvent")
		ev.Name = "Mup"
		ev.Parent = Net
		local sure = {} -- повторное нажатие подтверждает шаг
		local function push(p)
			local d = pdata[p]
			if not d or not d.mup then return end
			local addr = ""
			if (d.mup.res or 0) > 0 then
				for _, c in ipairs(houses) do
					if c.owner == p and c.index == d.mup.res then
						addr = "коттедж №" .. c.index
						break
					end
				end
				if addr == "" then addr = "участок №" .. d.mup.res end
			end
			ev:FireClient(p, "state", {
				res = d.mup.res or 0,
				citizen = d.mup.citizen == true,
				passport = d.mup.passport == true,
				homes = #d.homes,
				addr = addr,
			})
		end
		local function softCitizenGate(p, d)
			if d.mup.citizen or d.mup.gateSaid then return end
			d.mup.gateSaid = true
			say(p, "Инспектор МУП: для полной жизни в городе — гражданство после прописки")
		end
		local function confirm(p, key, ask)
			local t = sure[p]
			if not t or t.key ~= key or os.clock() - t.at > 12 then
				sure[p] = { key = key, at = os.clock() }
				say(p, ask)
				return false
			end
			if os.clock() - t.at < 0.55 then return false end
			sure[p] = nil
			return true
		end
		local function givePassportProp(p)
			local cott = workspace:FindFirstChild("Cottages")
			local hall = cott and cott:FindFirstChild("MupOffice")
			local npc = hall and (hall:FindFirstChild("Инспектор МУП") or hall:FindFirstChild("Сотрудник МУП 2"))
			local hand = npc and (npc:FindFirstChild("RightHand") or npc:FindFirstChild("Right Arm") or npc:FindFirstChild("HumanoidRootPart"))
			local ch = p.Character
			local hrp = ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart)
			local start = (hand and hand.Position) or (hrp and (hrp.Position + Vector3.new(2, 2, 0))) or Vector3.new()
			local goal = hrp and (hrp.Position + Vector3.new(0, 2.3, 0)) or start
			local pass = Instance.new("Part")
			pass.Name = "MupPassport"
			pass.Anchored, pass.CanCollide, pass.CanQuery, pass.CanTouch = true, false, false, false
			pass.Material = Enum.Material.SmoothPlastic
			pass.Color = Color3.fromRGB(176, 18, 32)
			pass.Size = Vector3.new(1.45, 0.12, 1.02)
			pass.CFrame = CFrame.new(start)
			pass.Parent = workspace
			local band = Instance.new("Part")
			band.Name = "MupPassportBand"
			band.Anchored, band.CanCollide, band.CanQuery = true, false, false
			band.Material = Enum.Material.SmoothPlastic
			band.Color = Color3.fromRGB(222, 178, 70)
			band.Size = Vector3.new(1.45, 0.13, 0.18)
			band.CFrame = pass.CFrame
			band.Parent = pass
			local bb = Instance.new("BillboardGui")
			bb.Size, bb.StudsOffset, bb.AlwaysOnTop = UDim2.fromOffset(160, 36), Vector3.new(0, 0.7, 0), true
			bb.Parent = pass
			local lab = Instance.new("TextLabel")
			lab.Size, lab.BackgroundTransparency = UDim2.fromScale(1, 1), 1
			lab.Font, lab.TextScaled, lab.TextColor3, lab.TextStrokeTransparency = Enum.Font.GothamBlack, true, Color3.new(1, 1, 1), 0.2
			lab.Text = "ПАСПОРТ"
			lab.Parent = bb
			task.spawn(function()
				local t0 = os.clock()
				while pass.Parent and os.clock() - t0 < 1.15 do
					local a = math.clamp((os.clock() - t0) / 1.15, 0, 1)
					local pos = start:Lerp(goal, a) + Vector3.new(0, math.sin(a * math.pi) * 1.4, 0)
					pass.CFrame = CFrame.new(pos) * CFrame.Angles(0, a * 4, math.rad(12))
					band.CFrame = pass.CFrame
					task.wait()
				end
				task.wait(2.2)
				if pass.Parent then pass:Destroy() end
			end)
		end
		local function doStep(p, action, fromGuard)
			local d, m = pdata[p], moneyValue(p)
			if not d or not m then return end
			d.mup = d.mup or { res = 0, citizen = false, passport = false }
			if action == "get" then
				push(p)
				return
			end
			if action == "talk" or action == "guard" then
				-- инспектор спрашивает и ведёт по шагам (как мэрия: повторное нажатие = согласие)
				if #d.homes == 0 then
					say(p, "Инспектор МУП: сначала купи дом — потом оформим прописку")
					push(p)
					return
				end
				if (d.mup.res or 0) <= 0 then
					if not confirm(p, "res", "Инспектор МУП: оформить прописку по адресу дома бесплатно? Нажми ещё раз") then
						push(p)
						return
					end
					action = "residence"
				elseif not d.mup.citizen then
					if not confirm(p, "cit", "Инспектор МУП: подать на гражданство? Нажми ещё раз") then
						push(p)
						return
					end
					action = "citizen"
				elseif not d.mup.passport then
					if not confirm(p, "pas", "Инспектор МУП: выдать паспорт (+$200)? Нажми ещё раз") then
						push(p)
						return
					end
					action = "passport"
				else
					say(p, "Инспектор МУП: прописка, гражданство и паспорт уже есть. Проходи")
					if fromGuard then ev:FireClient(p, "open") end
					push(p)
					return
				end
			end
			if action == "residence" then
				if #d.homes == 0 then say(p, "МУП: сначала купи дом — потом пропишем") push(p) return end
				if (d.mup.res or 0) > 0 then say(p, "МУП: ты уже прописан") push(p) return end
				local lot = nil
				for _, c in ipairs(houses) do
					if c.owner == p then lot = c.index break end
				end
				if not lot then say(p, "МУП: дом в реестре не найден, зайди чуть позже") push(p) return end
				d.mup.res = lot
				say(p, "МУП: прописка готова — коттедж №" .. lot .. ". Дальше можно гражданство")
				task.spawn(savePlayer, p)
				push(p)
				return
			end
			if action == "citizen" then
				if (d.mup.res or 0) <= 0 then say(p, "МУП: сначала прописка по адресу дома") push(p) return end
				if d.mup.citizen then say(p, "МУП: гражданство уже есть") push(p) return end
				d.mup.citizen = true
				givePassportProp(p)
				say(p, "МУП: добро пожаловать в граждане! Забери паспорт — это награда")
				task.spawn(savePlayer, p)
				push(p)
				return
			end
			if action == "passport" then
				if not d.mup.citizen then say(p, "МУП: паспорт — после гражданства") softCitizenGate(p, d) push(p) return end
				if d.mup.passport then say(p, "МУП: паспорт уже выдан") push(p) return end
				d.mup.passport = true
				m.Value += 200
				givePassportProp(p)
				say(p, "МУП: паспорт на руках! +$200 на первое гражданство")
				task.spawn(savePlayer, p)
				push(p)
				return
			end
		end
		ev.OnServerEvent:Connect(function(p, action)
			if type(action) ~= "string" then return end
			doStep(p, action, false)
		end)
		local function wireBell(bell)
			if not bell then return end
			if typeof(bell) == "table" then
				for _, pr in ipairs(bell) do wireBell(pr) end
				return
			end
			if not bell:IsA("ProximityPrompt") then return end
			bell.Triggered:Connect(function(p)
				local d = pdata[p]
				if not d then return end
				push(p)
				doStep(p, "talk", true)
			end)
		end
		wireBell(mupBell)
		Players.PlayerRemoving:Connect(function(p) sure[p] = nil end)
		Players.PlayerAdded:Connect(function(p)
			task.delay(8, function()
				local d = pdata[p]
				if d and #d.homes > 0 and d.mup and (d.mup.res or 0) <= 0 and not d.mup.nudged then
					d.mup.nudged = true
					say(p, "МУП: у тебя дом без прописки — инспектор у входа оформит")
				end
			end)
		end)
		for _, p in ipairs(Players:GetPlayers()) do
			task.spawn(function()
				task.wait(6)
				local d = pdata[p]
				if d and #d.homes > 0 and d.mup and (d.mup.res or 0) <= 0 and not d.mup.nudged then
					d.mup.nudged = true
					say(p, "МУП: у тебя дом без прописки — инспектор у входа оформит")
				end
			end)
		end
	end

	---------------- мэрия: третий и четвёртый дом
	if hall then
		local FEE = { 5000, 10000 }
		local sure = {} -- первое нажатие называет цену, второе платит
		hall.Triggered:Connect(function(p)
			local d, m = pdata[p], moneyValue(p)
			if not d or not m then return end
			if d.mup and not d.mup.citizen and not d.mup.gateSaid then
				d.mup.gateSaid = true
				say(p, "Мэрия шепчет: для полной жизни в городе загляни в МУП за гражданством")
			end
			local n = #d.homes
			if n >= MAX_HOMES then say(p, "Мэрия: больше четырёх домов не разрешаем") return end
			-- свободных участков нет: мэрия забирает участок у того, кто дольше всех не в игре (дом остаётся в его сохранении)
			do
				local free, oldest, seen = 0, nil, math.huge
				local long = os.time() - AWAY_DAYS * 86400
				for _, c in ipairs(houses) do
					if not c.owner and not c.reserved and not c.claiming then free += 1 end
					local e = regAt(c.index)
					if not c.owner and c.reserved and not c.claiming then
						local t = lotStore and e and e.u == c.reserved.uid and tonumber(e.t) or nil
						if not lotStore then t = c.reserved.t end -- без реестра (Studio): кто дольше всех не в игре
						if t and (not lotStore or t < long) and t < seen then oldest, seen = c, t end
					end
				end
				if free == 0 and n < FREE_HOMES + d.permits then
					if not oldest then
						say(p, ("Мэрия: свободных участков нет, а их хозяева заходили меньше %d дней назад. Загляни позже"):format(AWAY_DAYS))
						return
					end
					local who, uid, i = oldest.reserved.name, oldest.reserved.uid, oldest.index
					if lotStore then
						oldest.claiming = p
						local ok = regUpdate(function(t)
							local e = t[tostring(i)]
							if not e or e.u ~= uid then return false end
							t[tostring(i)] = nil
						end)
						oldest.claiming = nil
						if not ok then say(p, "Мэрия: архив участков не отвечает. Попробуй через минуту") return end
					end
					if oldest.owner then return end
					vacate(oldest)
					say(p, "Мэрия: участок выделен! Раньше там жил " .. who .. " — он давно не заходил. Его дом сохранён за ним и встанет на другое место")
					return
				end
			end
			if n < FREE_HOMES then say(p, "Мэрия: два дома можно купить без разрешения") return end
			if FREE_HOMES + d.permits > n then say(p, "Мэрия: разрешение у тебя есть, выбирай участок") return end
			if (p:GetAttribute("FCCrime") or 0) > workspace:GetServerTimeNow() then
				say(p, "Мэрия: тебя ищет полиция. Приходи, когда всё уляжется")
				return
			end
			for _, h in ipairs(d.homes) do
				if h.l < 4 then say(p, "Мэрия: сначала дострой свои дома хотя бы до 4 этажей") return end
			end
			local free = 0
			for _, c in ipairs(houses) do
				if not c.owner and not c.reserved then free += 1 end
			end
			if free < 4 then say(p, "Мэрия: участков мало, оставляем их новым жителям") return end
			local fee = FEE[d.permits + 1]
			if not fee then return end
			if m.Value < fee then say(p, "Мэрия: разрешение стоит $" .. fee .. ", у тебя не хватает") return end
			if os.clock() - (sure[p] or -99) > 12 then
				sure[p] = os.clock()
				say(p, "Мэрия: всё в порядке. Сбор $" .. fee .. ". Нажми ещё раз, чтобы оплатить")
				return
			end
			if os.clock() - sure[p] < 0.6 then return end
			sure[p] = nil
			m.Value -= fee
			showSpend(p, fee, "Разрешение мэрии")
			d.permits += 1
			say(p, "Мэрия: разрешение на " .. (FREE_HOMES + d.permits) .. "-й дом выдано!")
			task.spawn(savePlayer, p)
		end)
		Players.PlayerRemoving:Connect(function(p) sure[p] = nil end)
	end

	while true do
		task.wait(0.4)
		for _, c in ipairs(houses) do
			if c.owner and not c.owner.Parent then reserve(c) end
		end
		for _, p in ipairs(Players:GetPlayers()) do
			local d = pdata[p]
			local f, c = flights[p], nil
			local here = f and f.isCar and f.plane.Parent and f.plane:GetPivot().Position
			for _, rec in ipairs(d and d.homes or {}) do
				local mine
				for _, q in ipairs(houses) do
					if q.rec == rec then mine = q break end
				end
				if not mine and not rec.claiming then -- зашёл в игру: ставим дом на свой участок (по реестру), а если он чужой — на свободный
					local q = houses[rec.lot or 0]
					local e = q and regAt(q.index)
					if not q or q.owner or q.claiming or (q.reserved and q.reserved.uid ~= p.UserId) or (e and e.u ~= p.UserId) then
						q = freeLot()
					end
					if q then
						rec.claiming, q.claiming = true, p
						task.spawn(function()
							local won, ok = claimLot(q.index, p, rec.l)
							rec.claiming, q.claiming = nil, nil
							if not p.Parent then return end
							if ok and not won then applyReg() return end -- заняли с другого сервера: в следующий раз возьмём другой
							-- реестр не ответил: ставим дом здесь, запись догонит общий цикл
							if not q.owner and not (q.reserved and q.reserved.uid ~= p.UserId) then settle(q, p, rec) end
						end)
					end
				elseif mine and here and mine.inGarage(here) then
					c = mine
				end
			end
			local cars = c and c.rec.cars
			if d and f and c and f.isCar and not f.noSit and not f.state.crashed and f.plane.Parent and c.inGarage(f.plane:GetPivot().Position)
				and os.clock() - (f.homeOut or 0) > 4 then
				local pilot = getPilot(f)
				if pilot then
					f.homeSeen = true
					if not f.homeHint then
						f.homeHint = true
						say(p, #cars < SLOTS and "Ты дома. Выйди — машина останется в гараже" or "Гараж полон: в нём уже 3 машины")
					end
				elseif f.homeSeen and math.abs(f.state.fwd or 0) < 1 and #cars < SLOTS then
					local busy = false
					for _, s in ipairs(f.seats) do
						if s.Occupant then busy = true end
					end
					if not busy then
						f.homeGone = f.homeGone or os.clock()
						if os.clock() - f.homeGone > 0.8 then -- игрок уже вышел и стоит рядом
							local used, bay, best = {}, nil, math.huge -- ближайшее свободное место
							for _, q in ipairs(cars) do used[q.b or 0] = true end
							for b = 1, SLOTS do
								local far = (c.slots[b] - here).Magnitude
								if not used[b] and far < best then bay, best = b, far end
							end
							table.insert(cars, { n = f.name, l = f.livery, s = f.stolen == true or nil, b = bay })
							destroyFlight(p)
							showCars(c)
							say(p, f.name .. " в гараже")
							task.spawn(savePlayer, p)
						end
					end
				end
			elseif f then
				f.homeHint, f.homeGone = nil, nil
			end
		end
	end
end)

---------------------------------------------------------------- ГАРАЖ БАРЫГИ: сюда сдают угнанные машины
do
	local pad -- площадка перед воротами
	local function offer(f)
		local full = priceOf(f.name)
		if full == math.huge then full = 400 end
		local state = math.clamp((f.hull or 100) / 100 - 0.07 * (f.bumps or 0), 0.3, 1)
		local sell = math.floor(math.clamp(full * 0.25, 60, 800) * state / 5 + 0.5) * 5
		local keep = math.max(100, math.floor(full * 0.4 / 10 + 0.5) * 10)
		local d = pdata[f.owner]
		if d and d.owned[f.name] then keep = 0 end -- такая уже есть
		if not f.stolen then -- своя: половина цены, за бесплатную — мелочь
			keep = 0
			sell = full > 0 and math.max(60, math.floor(full * 0.5 * state / 10 + 0.5) * 10) or 60
		end
		return sell, keep
	end
	local function atDealer(f)
		if not pad or not f.isCar or f.state.crashed or math.abs(f.state.fwd or 0) > 3 then return false end
		local o = pad.CFrame:PointToObjectSpace(f.plane:GetPivot().Position)
		local half = math.min(f.length or 14, 34) / 2 -- хватит и того, что носом заехал; внутри гаража тоже считается
		return math.abs(o.X) < pad.Size.X / 2 + half and o.Z > -pad.Size.Z / 2 - half and o.Z < 52 and math.abs(o.Y) < 14
	end
	-- полиция рядом: при ней барыга не торгует
	local function copsNear(f)
		if not f.wanted then return false end
		local at = f.plane:GetPivot().Position
		for _, q in ipairs(workspace:FindFirstChild("Traffic") and workspace.Traffic:GetChildren() or {}) do
			if q:IsA("BasePart") and q:GetAttribute("Type") == "Police" and q:GetAttribute("Siren") == true
				and (q.Position - at).Magnitude < 130 then return true end
		end
		return false
	end

	CAR.deal = function(p, what)
		local f = flights[p]
		if not f or f.dealt or getPilot(f) ~= p or not atDealer(f) or copsNear(f) then return end
		if what == "keep" and not f.stolen then return end
		local sell, keep = offer(f)
		if what == "sell" then
			f.dealt = true
			p:SetAttribute("FCDeal", nil)
			addMoney(p, sell, "Сдал барыге: " .. f.name)
			local own = pdata[p]
			if not f.stolen and own and own.owned[f.name] and priceOf(f.name) > 0 then -- свою продал: в ангаре её больше нет
				own.owned[f.name] = nil
				publishOwned(p)
			end
			for _, s in ipairs(f.seats) do
				if s.Occupant then s.Occupant.Sit = false end
			end
			task.delay(0.5, function()
				if flights[p] == f then destroyFlight(p) end
			end)
			task.spawn(savePlayer, p)
		elseif what == "keep" and keep > 0 then
			local m, d = moneyValue(p), pdata[p]
			if not m or not d then return end
			if m.Value < keep then
				HangarEvent:FireClient(p, "toast", "Не хватает: новые номера стоят $" .. keep)
				return
			end
			m.Value -= keep
			showSpend(p, keep, "Номера")
			d.owned[f.name] = true
			publishOwned(p)
			f.stolen = false
			f.plane:SetAttribute("Stolen", nil)
			p:SetAttribute("FCDeal", nil)
			HangarEvent:FireClient(p, "toast", f.name .. " теперь твоя: АНГАР → АВТО")
			task.spawn(savePlayer, p)
		end
	end

	local function build()
		local old = workspace:FindFirstChild("DealerGarage")
		if old then old:Destroy() end
		-- место: через дорогу от аэродрома, на западной обочине трассы x = −700
		local over = OverlapParams.new()
		over.FilterType = Enum.RaycastFilterType.Exclude
		local skip = { workspace.Terrain, flightsFolder }
		for _, nm in ipairs({ "Vegetation", "Traffic", "WorldBounds", "TireTracks" }) do
			local o = workspace:FindFirstChild(nm)
			if o then table.insert(skip, o) end
		end
		over.FilterDescendantsInstances = skip
		local onRoad = RaycastParams.new()
		onRoad.FilterType = Enum.RaycastFilterType.Include
		onRoad.FilterDescendantsInstances = { workspace:FindFirstChild("Roads") or workspace.Terrain }
		local at
		for _, z in ipairs({ 640, 720, 800, 560, 1000, 1080, 1160, 1250, 1350, -120, -220, -320, -420 }) do
			local hit = workspace:Raycast(Vector3.new(-700, 300, z), Vector3.new(0, -400, 0), onRoad)
			local y = hit and hit.Position.Y or 1.2
			if #workspace:GetPartBoundsInBox(CFrame.new(-775, y + 14, z), Vector3.new(96, 24, 60), over) == 0 then
				at = Vector3.new(-796, y - 0.5, z)
				break
			end
		end
		if not at then
			warn("FlyCrash: гаражу барыги не нашлось места")
			return
		end
		-- площадка вровень с дорогой: срезаем бугры, подсыпаем ямы, деревья убираем
		workspace.Terrain:FillBlock(CFrame.new(-771, at.Y - 8, at.Z), Vector3.new(112, 16, 72), Enum.Material.Grass)
		workspace.Terrain:FillBlock(CFrame.new(-771, at.Y + 22, at.Z), Vector3.new(112, 44, 72), Enum.Material.Air)
		local veg = workspace:FindFirstChild("Vegetation")
		for _, q in ipairs(veg and veg:GetChildren() or {}) do
			if q:IsA("BasePart") and math.abs(q.Position.X + 771) < 64 and math.abs(q.Position.Z - at.Z) < 44 then q:Destroy() end
		end
		local box = Instance.new("Model")
		box.Name = "DealerGarage"
		local CONC, RUST = Color3.fromRGB(120, 118, 112), Color3.fromRGB(128, 78, 52)
		local base = CFrame.new(at) * CFrame.Angles(0, math.rad(-90), 0) -- перёд (−Z) смотрит на трассу, на восток
		local function part(name, size, cf, color, mat, ghost)
			local q = Instance.new("Part")
			q.Name, q.Size, q.CFrame, q.Color = name, size, base * cf, color
			q.Material = mat or Enum.Material.Concrete
			q.Anchored = true
			if ghost then q.CanCollide, q.CanQuery, q.CanTouch = false, false, false end
			q.Parent = box
			return q
		end
		part("Floor", Vector3.new(44, 0.6, 34), CFrame.new(0, 0.1, 0), CONC)
		part("Back", Vector3.new(44, 16, 1), CFrame.new(0, 8, 16.5), RUST, Enum.Material.CorrodedMetal)
		for _, s in ipairs({ -1, 1 }) do
			part("Side", Vector3.new(1, 16, 34), CFrame.new(s * 21.5, 8, 0), RUST, Enum.Material.CorrodedMetal)
		end
		part("Roof", Vector3.new(47, 1, 37), CFrame.new(0, 16.5, 0), Color3.fromRGB(70, 72, 76), Enum.Material.Metal)
		local sign = part("Sign", Vector3.new(34, 5, 0.6), CFrame.new(0, 19.5, -17.6), Color3.fromRGB(25, 25, 28), Enum.Material.SmoothPlastic)
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 20
		sg.Parent = sign
		local st = Instance.new("TextLabel")
		st.Size, st.BackgroundTransparency, st.TextScaled = UDim2.fromScale(1, 1), 1, true
		st.Font, st.TextColor3, st.Text = Enum.Font.GothamBlack, Color3.fromRGB(255, 210, 60), "ГАРАЖ · СКУПКА АВТО"
		st.Parent = sg
		-- внутри: верстак, шины, бочки
		part("Bench", Vector3.new(14, 3, 3), CFrame.new(-11, 1.9, 13), Color3.fromRGB(110, 80, 50), Enum.Material.Wood)
		for i = 0, 3 do
			part("Tyre", Vector3.new(1.1, 3.4, 3.4), CFrame.new(16, 1 + i * 1.1, 12) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(28, 28, 30), Enum.Material.SmoothPlastic)
				.Shape = Enum.PartType.Cylinder
		end
		for i = 0, 1 do
			part("Barrel", Vector3.new(4, 2.8, 2.8), CFrame.new(11 + i * 3.2, 2.4, 13) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(40, 90, 150), Enum.Material.Metal)
				.Shape = Enum.PartType.Cylinder
		end
		local lampP = part("Lamp", Vector3.new(6, 0.4, 2), CFrame.new(0, 15.6, -4), Color3.fromRGB(255, 240, 200), Enum.Material.Neon, true)
		local light = Instance.new("PointLight")
		light.Range, light.Brightness, light.Color = 40, 1.4, Color3.fromRGB(255, 225, 170)
		light.Parent = lampP
		-- площадка, на которой надо остановиться
		pad = part("DealerPad", Vector3.new(26, 0.12, 30), CFrame.new(0, 0.5, -33), Color3.fromRGB(255, 200, 40), Enum.Material.Neon, true)
		CAR.dealerAt = pad.Position
		pad.Transparency = 0.55
		part("PadSlab", Vector3.new(30, 0.6, 34), CFrame.new(0, 0.1, -33), Color3.fromRGB(60, 62, 66), Enum.Material.Asphalt)
		-- заезд с дороги
		part("Drive", Vector3.new(26, 0.6, 36), CFrame.new(0, 0.12, -67), Color3.fromRGB(60, 62, 66), Enum.Material.Asphalt)
		-- сам барыга: кепка, тёмные очки, жилетка
		local skin, vest = Color3.fromRGB(234, 190, 150), Color3.fromRGB(60, 70, 50)
		local who = CFrame.new(16.5, 0.4, -19) * CFrame.Angles(0, math.rad(25), 0)
		for _, s in ipairs({ -1, 1 }) do
			part("Leg", Vector3.new(1, 2, 1), who * CFrame.new(s * 0.5, 1, 0), Color3.fromRGB(40, 44, 60), Enum.Material.SmoothPlastic)
			part("Arm", Vector3.new(1, 2, 1), who * CFrame.new(s * 1.5, 3, 0), skin, Enum.Material.SmoothPlastic)
		end
		part("Torso", Vector3.new(2, 2, 1), who * CFrame.new(0, 3, 0), vest, Enum.Material.Fabric)
		local headP = part("Head", Vector3.new(1.25, 1.25, 1.25), who * CFrame.new(0, 4.65, 0), skin, Enum.Material.SmoothPlastic)
		part("Glasses", Vector3.new(1.3, 0.32, 0.2), who * CFrame.new(0, 4.8, -0.62), Color3.fromRGB(15, 15, 18), Enum.Material.SmoothPlastic)
		part("Cap", Vector3.new(1.4, 0.45, 1.4), who * CFrame.new(0, 5.4, 0), Color3.fromRGB(150, 30, 30), Enum.Material.Fabric)
		part("CapBrim", Vector3.new(1.3, 0.12, 0.8), who * CFrame.new(0, 5.22, -1), Color3.fromRGB(150, 30, 30), Enum.Material.Fabric)
		local bb = Instance.new("BillboardGui")
		bb.Size, bb.StudsOffset, bb.MaxDistance, bb.AlwaysOnTop = UDim2.fromOffset(240, 46), Vector3.new(0, 3, 0), 140, true
		bb.Parent = headP
		local tl = Instance.new("TextLabel")
		tl.Size, tl.BackgroundTransparency, tl.TextWrapped = UDim2.fromScale(1, 1), 1, true
		tl.Font, tl.TextSize, tl.TextColor3, tl.TextStrokeTransparency = Enum.Font.GothamBold, 15, Color3.fromRGB(255, 225, 120), 0.3
		tl.Text = "Барыга: пригони тачку — не спрошу, откуда"
		tl.Parent = bb
		pcall(function() box.ModelStreamingMode = Enum.ModelStreamingMode.Persistent end) -- метка «БАРЫГА» видна издалека
		box.Parent = workspace
		print(("FlyCrash: гараж барыги — %.0f, %.0f"):format(at.X, at.Z))
	end
	task.spawn(function()
		while not workspace:GetAttribute("MapDone") do task.wait(1) end
		local ok, err = pcall(build)
		if not ok then
			warn("FlyCrash: гараж барыги: " .. tostring(err))
			return
		end
		while true do
			task.wait(0.3)
			for _, p in ipairs(Players:GetPlayers()) do
				local f = flights[p]
				local text = nil
				if f and atDealer(f) and getPilot(f) == p and not f.dealt then
					if copsNear(f) then
						if os.clock() - (f.dealerSaid or -100) > 4 then
							f.dealerSaid = os.clock()
							HangarEvent:FireClient(p, "toast", "Барыга: полиция рядом! Оторвись и приезжай снова")
						end
					else
						local sell, keep = offer(f)
						text = f.name .. "|" .. sell .. "|" .. keep .. "|" .. (f.stolen and "" or "own")
					end
				end
				if p:GetAttribute("FCDeal") ~= text then p:SetAttribute("FCDeal", text) end
			end
		end
	end)
end

---------------------------------------------------------------- ФОНАРИ И ЗАБОР АЭРОДРОМА: падают от удара любой техники
-- Детали декоративные и в запросах к миру не видны, поэтому держим свой список по клеткам 32×32.
do
	local CELL, cells, ready = 32, {}, false
	-- опора, от которой начинается группа, и что к ней относится (стоят в папке подряд)
	local KIND = { LampPole = { LampArm = true, LampHead = true }, Lamp = { LampBulb = true }, FencePost = { FenceMesh = true, FenceTop = true },
		BaseWall = {}, GatePost = {}, Corner = { CornerTop = true } }
	local WALL = { BaseWall = true, GatePost = true, Corner = true } -- бетон военной базы: разлетается кусками
	CAR.groupOf = {}
	local function register(g)
		g.down = false
		g.wall = WALL[g.parts[1].Name] == true
		g.pts, g.low, g.top = {}, math.huge, -math.huge
		for _, q in ipairs(g.parts) do
			CAR.groupOf[q] = g
			g.top = math.max(g.top, q.Position.Y + (q.Name == "LampArm" and 0 or q.Size.Y / 2))
			g.low = math.min(g.low, q.Position.Y - q.Size.Y / 2)
			if WALL[q.Name] then
				local along = q.Size.X > q.Size.Z and Vector3.xAxis or Vector3.zAxis
				for k = -1, 1 do table.insert(g.pts, q.Position + along * math.max(q.Size.X, q.Size.Z) * 0.4 * k) end
			elseif q.Name == "LampPole" or q.Name == "Lamp" or q.Name == "FencePost" then
				table.insert(g.pts, q.Position)
			elseif q.Name == "FenceMesh" then -- секция забора длинная: проверяем её по всей длине
				for k = -1, 1 do table.insert(g.pts, (q.CFrame * CFrame.new(0, 0, q.Size.Z * 0.4 * k)).Position) end
			end
		end
	end
	local function index()
		local groups = {}
		local function scan(box)
			local cur, want
			for _, q in ipairs(box:GetChildren()) do
				if q:IsA("BasePart") and KIND[q.Name] then
					cur, want = { parts = { q } }, KIND[q.Name]
					table.insert(groups, cur)
				elseif cur and want[q.Name] and q:IsA("BasePart") then
					table.insert(cur.parts, q)
				else
					cur = nil
					if q:IsA("Folder") or q:IsA("Model") then scan(q) end
				end
			end
		end
		-- папок с именем City в мире две, поэтому перебираем все, а не берём первую
		local BOXES = { MapFeatures = true, MilitaryBase = true, City = true, Roads = true, CityAirport = true }
		for _, box in ipairs(workspace:GetChildren()) do
			if BOXES[box.Name] then scan(box) end
		end
		for _, g in ipairs(groups) do
			register(g)
			local p = g.parts[1].Position
			local key = math.floor(p.X / CELL) .. ":" .. math.floor(p.Z / CELL)
			cells[key] = cells[key] or {}
			table.insert(cells[key], g)
		end
		ready = true
		print(("FlyCrash: фонарей и секций забора, которые можно снести: %d"):format(#groups))
	end
	task.spawn(function()
		while not workspace:GetAttribute("MapDone") do task.wait(1) end
		index()
	end)

	CAR.knock = function(g, dir, speed)
		if g.down then return end
		g.down = true
		dir = dir.Magnitude > 0.05 and dir.Unit or Vector3.new(0, 0, -1)
		local home, saved, old = g.parts[1].Parent, {}, g.parts
		for i, q in ipairs(old) do
			saved[i] = q:Clone()
			CAR.groupOf[q] = nil
			for _, l in ipairs(q:GetChildren()) do
				if l:IsA("Light") then l:Destroy() end -- разбитый фонарь гаснет
			end
			q.Parent = felledFolder
		end
		-- через полторы минуты чинят
		task.delay(90, function()
			if not home or not home.Parent then return end
			for _, q in ipairs(saved) do q.Parent = home end
			g.parts = saved
			register(g)
		end)
		if g.wall then -- бетон: вместо секции шесть обломков
			for _, q in ipairs(old) do
				local s = q.Size
				local alongX = s.X > s.Z
				for i = 0, 2 do
					for j = 0, 1 do
						local b = Instance.new("Part")
						b.Name = "WallChunk"
						b.Size = alongX and Vector3.new(s.X / 3, s.Y / 2, s.Z * 0.7) or Vector3.new(s.X * 0.7, s.Y / 2, s.Z / 3)
						b.Material, b.Color = q.Material, q.Color
						local o = (i - 1) * (alongX and s.X or s.Z) / 3
						b.CFrame = q.CFrame * CFrame.new(alongX and o or 0, (j - 0.5) * s.Y / 2, alongX and 0 or o)
						b.CanQuery = false
						b.Parent = felledFolder
						b.AssemblyLinearVelocity = dir * math.clamp(speed * 0.6, 14, 55) * (0.6 + math.random() * 0.6)
							+ Vector3.new(math.random(-8, 8), 10 + j * 12, math.random(-8, 8))
						b.AssemblyAngularVelocity = Vector3.new(math.random(-4, 4), math.random(-4, 4), math.random(-4, 4))
						Debris:AddItem(b, 7)
					end
				end
				q:Destroy()
			end
			return
		end
		local base = old[1]
		for i, q in ipairs(old) do
			if i > 1 then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = base, q
				w.Parent = base
			end
			q.CanCollide = i == 1 or q.Name == "FenceMesh"
			q.CanQuery = false
		end
		for _, q in ipairs(old) do q.Anchored = false end
		pcall(function() base:SetNetworkOwner(nil) end)
		base.AssemblyLinearVelocity = dir * math.clamp(speed * 0.45, 10, 60) + Vector3.new(0, 8, 0)
		base.AssemblyAngularVelocity = Vector3.yAxis:Cross(dir) * 3
		task.delay(10, function()
			for _, q in ipairs(old) do
				if q.Parent then q:Destroy() end
			end
		end)
	end

	-- снаряд, бомба, атомка: сносит всё в радиусе
	CAR.blastProps = function(pos, radius)
		if not ready then return end
		for cx = math.floor((pos.X - radius - 12) / CELL), math.floor((pos.X + radius + 12) / CELL) do
			for cz = math.floor((pos.Z - radius - 12) / CELL), math.floor((pos.Z + radius + 12) / CELL) do
				for _, g in ipairs(cells[cx .. ":" .. cz] or {}) do
					if not g.down and pos.Y < g.top + radius then
						for _, p in ipairs(g.pts) do
							local away = Vector3.new(p.X - pos.X, 0, p.Z - pos.Z)
							if away.Magnitude < radius then
								CAR.knock(g, away, 60)
								break
							end
						end
					end
				end
			end
		end
	end

	CAR.smashProps = function()
		if not ready then return end
		for _, f in pairs(flights) do
			local st = f.state
			if not f.taxi and not st.crashed and math.abs(st.speed) > 4 and f.plane.Parent and f.plane.PrimaryPart then
				local cf = f.plane:GetPivot()
				local hw, hl = math.max(f.span or 6, 4) * 0.5, math.max(f.length or 8, 6) * 0.5
				local r = math.max(hw, hl) + 14
				-- за такт машина успевает проехать вперёд: удлиняем зону на этот путь
				local lead = math.abs(st.speed) * 0.12
				local flat = Vector3.new(st.vel.X, 0, st.vel.Z)
				for cx = math.floor((cf.X - r) / CELL), math.floor((cf.X + r) / CELL) do
					for cz = math.floor((cf.Z - r) / CELL), math.floor((cf.Z + r) / CELL) do
						for _, g in ipairs(cells[cx .. ":" .. cz] or {}) do
							-- бетон ломают только машины и танки с разгона (самолёт об него разбивается сам)
							if not g.down and (not g.wall or (f.isCar and math.abs(st.speed) > 8)) and cf.Y < g.top and cf.Y + (f.plane:GetAttribute("FCHeight") or 6) > g.low then
								for _, p in ipairs(g.pts) do
									local o = cf:PointToObjectSpace(Vector3.new(p.X, cf.Y, p.Z))
									if math.abs(o.X) < hw + 0.6 and math.abs(o.Z) < hl + 0.8 + lead then
										CAR.knock(g, flat.Magnitude > 1 and flat or cf.LookVector, math.abs(st.speed))
										break
									end
								end
							end
						end
					end
				end
			end
		end
	end
end

local eatT, treeT = 0, 0
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	local now = os.clock()
	updateHazards(dt, now)
	while #pendingBlasts > 0 do
		local b = table.remove(pendingBlasts, 1)
		local posB, dirB, who = b.pos, b.dir, b.player
		playSoundAt("Explosion", posB)
		local exShell = Instance.new("Explosion")
		exShell.ExplosionType = Enum.ExplosionType.NoCraters -- землю не рвём
		exShell.Position = posB
		exShell.BlastRadius = 32
		exShell.BlastPressure = 90000
		exShell.DestroyJointRadiusPercent = 0
		exShell.Parent = workspace
		do
			local TS = game:GetService("TweenService")
			local boom = Instance.new("Part")
			boom.Name = "ShellBoom"
			boom.Shape = Enum.PartType.Ball
			boom.Size = Vector3.new(6, 6, 6)
			boom.Color = Color3.fromRGB(255, 220, 140)
			boom.Material = Enum.Material.Neon
			boom.Anchored = true
			boom.CanCollide = false
			boom.CanQuery = false
			boom.CanTouch = false
			boom.CFrame = CFrame.new(posB)
			boom.Parent = workspace
			local lightB = Instance.new("PointLight")
			lightB.Brightness = 14
			lightB.Range = 52
			lightB.Color = Color3.fromRGB(255, 150, 50)
			lightB.Parent = boom
			TS:Create(boom, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(40, 40, 40), Transparency = 1,
			}):Play()
			Debris:AddItem(boom, 0.55)
			local fireP = Instance.new("Part")
			fireP.Name = "ShellFire"
			fireP.Size = Vector3.new(4, 1, 4)
			fireP.Transparency = 1
			fireP.Anchored, fireP.CanCollide, fireP.CanQuery = true, false, false
			fireP.Position = posB
			fireP.Parent = workspace
			local fire = Instance.new("Fire")
			fire.Size = 16
			fire.Heat = 12
			fire.Parent = fireP
			local smoke = Instance.new("Smoke")
			smoke.Size = 22
			smoke.Opacity = 0.35
			smoke.Parent = fireP
			Debris:AddItem(fireP, 4)
		end
		local function blastHumans(folder, rewardTag, killZ)
			if not folder then return end
			for _, z in ipairs(folder:GetChildren()) do
				local h = z:FindFirstChildWhichIsA("Humanoid", true)
				local rootZ = z:FindFirstChild("HumanoidRootPart", true) or z.PrimaryPart
				if h and rootZ and h.Health > 0 and (rootZ.Position - posB).Magnitude < 42 then
					h:TakeDamage(500)
					if h.Health <= 0 and who then
						if killZ then
							addZombieKills(who, 1)
							addMoney(who, CFG.ZOMBIE_REWARD, rewardTag or "Танк")
						else
							addMoney(who, 5, "Житель")
						end
					end
				end
			end
		end
		pcall(CAR.blastProps, posB, 20)
		pcall(CAR.blastFuel, posB, 8)
		pcall(CAR.blastSites, posB, 4, 55, dirB)
		blastHumans(workspace:FindFirstChild("ZombiesLive"), "Танк", true)
		blastHumans(workspace:FindFirstChild("Civilians"), "Житель", false)
		-- танки и машины в радиусе взрыва
		for _, other in pairs(flights) do
			if other.plane and other.core and other.core.Parent and not other.state.crashed then
				local d = (other.core.Position - posB).Magnitude
				if d < 48 then
					local dmg = math.max(CFG.HULL_EXPLODE_MIN, (1 - d / 48) * 55)
					if other.plane:GetAttribute("FCTank") == true then
						dmg = math.max(12, dmg * 0.55)
					end
					local hull = math.max(0, (other.hull or 100) - dmg)
					other.hull = hull
					other.plane:SetAttribute("Hull", math.floor(hull + 0.5))
					if hull <= 0 then
						crash(other, "Попал снаряд")
					else
						msg(other, ("Снаряд! Корпус %d%%"):format(math.floor(hull)))
					end
				end
			end
		end
		local parkF = workspace:FindFirstChild("MilitaryPark")
		if parkF then
			for _, parked in ipairs(parkF:GetChildren()) do
				if parked:IsA("Model") and parked:GetAttribute("FCWrecked") ~= true then
					local pp = parked.PrimaryPart or parked:FindFirstChildWhichIsA("BasePart", true)
					if pp and (pp.Position - posB).Magnitude < 46 then
						local isTank = parked:GetAttribute("FCTank") == true or parked:GetAttribute("FCChaseTank") == true
							or string.find(string.lower(parked.Name), "tank", 1, true) or string.find(string.lower(parked.Name), "танк", 1, true)
						local chip = isTank and 52 or 40
						local hull = math.max(0, (parked:GetAttribute("Hull") or 100) - chip)
						parked:SetAttribute("Hull", hull)
						if hull <= 0 then
							explodeWreck(parked, pp.Position, { radius = isTank and 42 or 30 })
						end
					end
				end
			end
		end
		local vegB = workspace:FindFirstChild("Vegetation")
		if vegB then
			treeParams.FilterDescendantsInstances = { vegB }
			local hits = workspace:GetPartBoundsInRadius(posB, 28, treeParams)
			local nTree = 0
			for _, hit in ipairs(hits) do
				if nTree >= 8 then break end
				if hit.Parent == vegB and TREE_PART[hit.Name] then
					fellTree(vegB, hit, dirB, 48)
					nTree += 1
				end
			end
		end
		local houseFolders = {}
		for _, hn in ipairs({ "Villages", "City", "Buildings", "MapCity" }) do
			local hm = workspace:FindFirstChild(hn)
			if hm then table.insert(houseFolders, hm) end
		end
		if #houseFolders > 0 then
			houseParams.FilterDescendantsInstances = houseFolders
			local hits = workspace:GetPartBoundsInRadius(posB, 24, houseParams)
			local seenF = {}
			local nH = 0
			for _, hit in ipairs(hits) do
				if nH >= 3 then break end
				local folder = buildingFolder(hit)
				if folder and not seenF[folder] then
					seenF[folder] = true
					fellHouse(folder, hit, dirB, 55, nil)
					nH += 1
				end
			end
		end
		local mil = workspace:FindFirstChild("MilitaryBase")
		if mil then
			for _, d in ipairs(mil:GetDescendants()) do
				if d:IsA("BasePart") and d.Anchored and (d.Position - posB).Magnitude < 24 then
					local nm = d.Name
					if nm == "Barracks" or nm == "HQ" or nm == "Hangar" or nm == "Booth" or nm == "Bunker"
						or nm == "Pump" or nm == "Tower" or nm == "BarracksRoof" or nm == "HQRoof" then
						d.Anchored = false
						local away = d.Position - posB
						if away.Magnitude < 0.1 then away = Vector3.yAxis end
						d.AssemblyLinearVelocity = away.Unit * 36 + Vector3.new(0, 22, 0)
						Debris:AddItem(d, 7)
					end
				end
			end
		end
	end
	treeT += dt
	if treeT >= 0.12 then
		treeT = 0
		local okT, errT = pcall(smashTrees)
		if not okT then warn("FlyCrash: деревья: " .. tostring(errT)) end
		pcall(CAR.smashLight)
		local okP, errP = pcall(CAR.smashProps)
		if not okP then warn("FlyCrash: фонари и забор: " .. tostring(errP)) end
		local okH, errH = pcall(smashBuildings)
		if not okH then warn("FlyCrash: дома: " .. tostring(errH)) end
	end
	eatT += dt
	if eatT >= 1 then
		eatT = 0
		zombiesAttackPlanes()
		hordesAndOverrun()
	end
	for owner, f in pairs(flights) do
		if not owner.Parent then
			destroyFlight(owner)
		else
			if not f.state.crashed then
				if f.isCar then stepCar(f, dt, now) else stepFlight(f, dt, now) end
			end
			f.publishT += dt
			if f.publishT >= 0.1 and f.plane.Parent then
				f.publishT = 0
				publish(f)
			end
		end
	end
end)

-- у ангара стоит полицейская: в неё можно сесть без меню
task.spawn(function()
	local t0 = os.clock()
	while not workspace:GetAttribute("WorldReady") and os.clock() - t0 < 40 do
		task.wait(0.5)
	end
	local function policeName(m)
		local n = string.lower(m.Name)
		local cat = string.lower(tostring(m:GetAttribute("FCCategory") or ""))
		return string.find(n, "politie", 1, true) or string.find(n, "police", 1, true)
			or string.find(n, "полиц", 1, true) or string.find(n, "sheriff", 1, true)
			or string.find(n, "polizei", 1, true) or string.find(cat, "полиц", 1, true)
	end
	local pick, fallback
	for _, m in ipairs(hangarStore:GetChildren()) do
		if m:IsA("Model") and m:GetAttribute("FCCar") == true then
			if policeName(m) then
				pick = m
				break
			end
			local jesko = string.find(string.lower(m.Name), "jesko", 1, true) or string.find(string.lower(m.Name), "koenig", 1, true)
			if not fallback or (not jesko and (string.find(string.lower(fallback.Name), "jesko", 1, true) or string.find(string.lower(fallback.Name), "koenig", 1, true))) then
				fallback = m
			end
		end
	end
	pick = pick or fallback
	if not pick or #spawns == 0 then
		warn("FlyCrash: нечего ставить у аэропорта — в ангаре нет машин")
		return
	end
	local sp = spawns[1]
	local right = CFrame.Angles(0, sp.yaw, 0).RightVector
	local spot = sp.pos + right * 48
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local function showParked()
		if workspace:FindFirstChild("AirportCar") then return end
		local hit = workspace:Raycast(Vector3.new(spot.X, spot.Y + 80, spot.Z), Vector3.new(0, -200, 0), params)
		local y = hit and hit.Position.Y or spot.Y
		local cf = CFrame.new(spot.X, y, spot.Z) * CFrame.Angles(0, sp.yaw, 0)
		local m = pick:Clone()
		m.Name = "AirportCar"
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("Seat") or d:IsA("VehicleSeat") then
				d.Disabled = true
				d.CanTouch = false
			end
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = d.Transparency < 0.9 and d.Name ~= "Root" and d.Name ~= "Core" and not d:IsA("Seat") and not d:IsA("VehicleSeat")
				d.CanQuery = false
				d.CanTouch = false
			elseif d:IsA("ProximityPrompt") or d:IsA("LuaSourceContainer") then
				d:Destroy()
			end
		end
		m:PivotTo(cf)
		local host = m:FindFirstChild("Core") or m.PrimaryPart
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Сесть"
		prompt.ObjectText = pick.Name
		prompt.MaxActivationDistance = 18
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0.25
		prompt.Parent = host
		prompt.Triggered:Connect(function(p)
			if not m.Parent then return end
			local cf = m:GetPivot()
			if takeVehicle(p, pick.Name, cf) then
				m:Destroy()
				task.delay(25, showParked)
			end
		end)
		m.Parent = workspace
		print(("FlyCrash: у аэропорта стоит «%s»"):format(pick.Name))
	end
	showParked()
end)

-- военная база: техника стоит на площадке, её угоняют
task.spawn(function()
	local t0 = os.clock()
	while not workspace:GetAttribute("WorldReady") and os.clock() - t0 < 40 do
		task.wait(0.5)
	end
	while not workspace:FindFirstChild("MilitaryBase") and os.clock() - t0 < 90 do
		task.wait(0.4)
	end
	-- дождаться, пока ангар дозаполнится (на всякий)
	task.wait(0.6)
	local BX, BZ = -2400, -2200
	local function findInHangar(pred)
		for _, m in ipairs(hangarStore:GetChildren()) do
			if m:IsA("Model") and pred(m) then return m end
		end
		return nil
	end
	local function byName(exact)
		local m = hangarStore:FindFirstChild(exact)
		if m and m:IsA("Model") then return m end
		local low = string.lower(exact)
		return findInHangar(function(o)
			return string.lower(o.Name) == low or string.find(string.lower(o.Name), low, 1, true)
		end)
	end
	local tanks = {}
	local seenTank = {}
	local function addTank(m)
		if not m or not m:IsA("Model") or seenTank[m] then return end
		seenTank[m] = true
		table.insert(tanks, m)
	end
	for _, nm in ipairs({ "Tank T-90", "Tank T-90 Desert", "Tank Bradley", "Tank 6", "BTR-70", "BTR-80", "BTR-152" }) do
		addTank(byName(nm))
	end
	-- если в ангаре нет брони — подтянуть модели по AssetId
	if #tanks == 0 then
		local InsertService = game:GetService("InsertService")
		local ASSETS = {
			{ 6956692409, "Tank 6" },
			{ 76055078503396, "Tank Bradley" },
			{ 13066651221, "BTR-70" },
		}
		for _, info in ipairs(ASSETS) do
			local ok, model = pcall(function()
				local container = InsertService:LoadAsset(info[1])
				local m = container:GetChildren()[1]
				if m then
					m.Name = info[2]
					m.Parent = hangarStore
				end
				container:Destroy()
				return m
			end)
			if ok and model then
				model:SetAttribute("FCTank", true)
				addTank(model)
				print("FlyCrash: база ← LoadAsset " .. info[2])
			end
		end
	end
	for _, m in ipairs(hangarStore:GetChildren()) do
		if m:IsA("Model") and (m:GetAttribute("FCTank") == true or string.find(string.lower(m.Name), "tank", 1, true)
			or string.find(string.lower(m.Name), "танк", 1, true) or string.find(string.lower(m.Name), "bradley", 1, true)
			or string.find(string.lower(m.Name), "btr", 1, true)) then
			addTank(m)
		end
	end
	local function nthTank(i)
		if #tanks == 0 then return nil end
		return tanks[((i - 1) % #tanks) + 1]
	end
	local jet = byName("JH-7A Flying Leopard") or findInHangar(function(m)
		local n = string.lower(m.Name)
		return string.find(n, "jh-7", 1, true) or string.find(n, "flying leopard", 1, true)
			or (m:GetAttribute("FCCar") ~= true and m:GetAttribute("FCHeli") ~= true and m:GetAttribute("FCTank") ~= true
				and string.find(n, "plane", 1, true))
	end)
	if not jet then
		jet = findInHangar(function(m)
			return m:GetAttribute("FCCar") ~= true and m:GetAttribute("FCHeli") ~= true and m:GetAttribute("FCTank") ~= true
				and m:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil
				and not string.find(string.lower(m.Name), "politie", 1, true)
				and not string.find(string.lower(m.Name), "lacetti", 1, true)
		end)
	end
	local heli = byName("HELIKOPTER") or findInHangar(function(m)
		return m:GetAttribute("FCHeli") == true or string.find(string.lower(m.Name), "heli", 1, true)
	end)
	local truck = findInHangar(function(m)
		local n = string.lower(m.Name)
		return string.find(n, "army truck", 1, true) or string.find(n, "military car", 1, true)
	end)
	local police = findInHangar(function(m)
		if m:GetAttribute("FCCar") ~= true then return false end
		local n = string.lower(m.Name)
		return string.find(n, "politie", 1, true) or string.find(n, "police", 1, true)
			or string.find(n, "полиц", 1, true) or string.find(n, "sheriff", 1, true)
	end)
	do
		local names = {}
		for _, m in ipairs(hangarStore:GetChildren()) do
			table.insert(names, m.Name)
		end
		print("FlyCrash: ангар для базы [" .. table.concat(names, ", ") .. "]")
		print(("FlyCrash: танков=%d jet=%s heli=%s"):format(#tanks, tostring(jet and jet.Name), tostring(heli and heli.Name)))
	end
	-- запасные самолёты из ангара, если танков/jet нет — база не должна быть пустой
	local anyPlane = jet
	if not anyPlane then
		anyPlane = findInHangar(function(m)
			return m:GetAttribute("FCCar") ~= true and m:GetAttribute("FCHeli") ~= true
				and m:GetAttribute("FCTank") ~= true
				and m:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil
		end)
	end
	local filler = anyPlane or jet
	-- танковый двор справа; самолёты на JetPad у полосы (нос вдоль ВПП, не в ангар);
	-- вертолёт у хелипада севернее ангаров
	local spots = {
		{ tanks[1] or nthTank(1) or filler, 200, 170, math.rad(180) },
		{ tanks[2] or nthTank(2) or filler, 250, 170, math.rad(180) },
		{ tanks[3] or nthTank(3) or filler, 300, 170, math.rad(180) },
		{ tanks[4] or nthTank(4) or filler, 200, 230, math.rad(180) },
		{ tanks[5] or nthTank(5) or filler, 250, 230, math.rad(180) },
		{ tanks[6] or nthTank(1) or filler, 300, 230, math.rad(180) },
		{ jet or filler, -62, -240, 0 },
		{ jet or filler, -62, -162, 0 },
		{ jet or filler, -62, -84, math.rad(180) },
		{ jet or filler, -62, -6, math.rad(180) },
		{ heli or filler, 360, -250, math.rad(20) },
		{ truck or filler, 40, 220, math.rad(90) },
		{ police, 120, 300, math.rad(180) },
		{ police, 200, 300, 0 },
	}
	local folder = workspace:FindFirstChild("MilitaryPark")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "MilitaryPark"
		folder.Parent = workspace
	end
	for _, old in ipairs(folder:GetChildren()) do
		old:Destroy()
	end
	local wreck = workspace:FindFirstChild("BTR-152")
	if wreck and wreck:IsA("Model") then
		for _, d in ipairs(wreck:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanQuery = false
			end
		end
		local hit = workspace:Raycast(Vector3.new(BX - 20, 80, BZ + 250), Vector3.new(0, -200, 0))
		local y = hit and hit.Position.Y or 4
		wreck:PivotTo(CFrame.new(BX - 20, y + 2, BZ + 250))
		wreck.Parent = folder
	end
	local milBase = workspace:FindFirstChild("MilitaryBase")
	-- Exclude только парк: луч ловит Terrain + асфальт/ВПП
	local groundParams = RaycastParams.new()
	groundParams.FilterType = Enum.RaycastFilterType.Exclude
	groundParams.FilterDescendantsInstances = { folder }
	groundParams.IgnoreWater = true
	local function groundY(x, z)
		local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), groundParams)
		if hit then return hit.Position.Y end
		if milBase then
			local only = RaycastParams.new()
			only.FilterType = Enum.RaycastFilterType.Include
			only.FilterDescendantsInstances = { milBase }
			hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), only)
			if hit then return hit.Position.Y end
		end
		return 4.2
	end
	local SKIP_BOTTOM = {
		Root = true, Core = true, Hitbox = true, HumanoidRootPart = true,
		BoundingBox = true, AABB = true, Collider = true, Collision = true,
	}
	local function visibleBottom(model)
		local minY = math.huge
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 0.9 and not SKIP_BOTTOM[d.Name]
				and not d:IsA("Seat") and not d:IsA("VehicleSeat") then
				local vol = d.Size.X * d.Size.Y * d.Size.Z
				if not (d.Transparency >= 0.5 and vol > 800) then
					local h = d.Size * 0.5
					for _, sx in ipairs({ -1, 1 }) do
						for _, sy in ipairs({ -1, 1 }) do
							for _, sz in ipairs({ -1, 1 }) do
								local w = d.CFrame:PointToWorldSpace(Vector3.new(sx * h.X, sy * h.Y, sz * h.Z))
								if w.Y < minY then minY = w.Y end
							end
						end
					end
				end
			end
		end
		if minY == math.huge then
			local cf, sz = model:GetBoundingBox()
			minY = cf.Position.Y - sz.Y * 0.5
		end
		return minY
	end
	local parkedN = 0
	local park
	park = function(tmpl, ox, oz, yaw)
		if not tmpl then return end
		local y = groundY(BX + ox, BZ + oz)
		local m = tmpl:Clone()
		m.Name = "Parked_" .. tmpl.Name
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("Seat") or d:IsA("VehicleSeat") then
				d.Disabled = true
				d.CanTouch = false
			end
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = d.Transparency < 0.9 and d.Name ~= "Root" and d.Name ~= "Core" and not d:IsA("Seat") and not d:IsA("VehicleSeat")
				d.CanQuery = true
				d.CanTouch = false
			elseif d:IsA("ProximityPrompt") or d:IsA("LuaSourceContainer") then
				d:Destroy()
			end
		end
		-- низ видимых частей → на асфальт/газон (Root/невидимое не учитываем)
		local yawCF = CFrame.Angles(0, yaw, 0)
		m:PivotTo(CFrame.new(BX + ox, y + 80, BZ + oz) * yawCF)
		local dy = (y + 0.04) - visibleBottom(m)
		if tmpl:GetAttribute("FCHeli") == true then dy += 0.8 end
		m:PivotTo(m:GetPivot() + Vector3.new(0, dy, 0))
		-- второй проход: луч из-под модели на землю
		do
			local bottom = visibleBottom(m)
			local pivot = m:GetPivot().Position
			local hit = workspace:Raycast(Vector3.new(pivot.X, bottom + 6, pivot.Z), Vector3.new(0, -120, 0), groundParams)
			if hit then
				m:PivotTo(m:GetPivot() + Vector3.new(0, hit.Position.Y + 0.04 - bottom, 0))
			end
		end
		local host = m:FindFirstChild("Core") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
		if not host then
			m:Destroy()
			warn("FlyCrash: парковка «" .. tmpl.Name .. "» без частей — пропуск")
			return
		end
		-- угон — частыми нажатиями B рядом с техникой (TrafficServer считает, BotRace показывает полоску)
		m:SetAttribute("Stealable", tmpl.Name)
		m:GetAttributeChangedSignal("FCBlown"):Connect(function()
			m:SetAttribute("Stealable", nil)
			task.delay(60, function() park(tmpl, ox, oz, yaw) end)
		end)
		CAR.takers = CAR.takers or setmetatable({}, { __mode = "k" })
		CAR.takers[m] = function(p)
			if not m.Parent or m:GetAttribute("FCWrecked") == true or m:GetAttribute("FCBlown") == true then return false end
			local at = m:GetPivot()
			if tmpl:GetAttribute("FCHeli") == true then
				at = at * CFrame.new(0, -2, 0)
			end
			if not takeVehicle(p, tmpl.Name, at) then return false end
			m:Destroy()
			task.delay(70, function() park(tmpl, ox, oz, yaw) end)
			return true
		end
		m.Parent = folder
		parkedN += 1
		print("FlyCrash: база ← " .. tmpl.Name .. (" @%.0f,%.0f"):format(ox, oz))
	end
	for _, s in ipairs(spots) do
		park(s[1], s[2], s[3], s[4])
	end
	if parkedN == 0 then
		warn("FlyCrash: военная база ПУСТА — в ангаре нет танков/самолётов для парковки")
	else
		print("FlyCrash: на военной базе стоит техника: " .. parkedN)
	end
	-- патруль базы: БТР ездит по кругу, заметив пешего нарушителя — не спеша едет за ним.
	-- Нарочно слабый: медленнее бегущего игрока, бьёт редко, сам отстаёт, технику игрока не трогает.
	local PATROL = {
		SPEED = 15, CHASE = 17,      -- по кругу / в погоне (игрок идёт 26, бежит 46)
		SEE = 110, LOSE = 170,       -- с какого расстояния замечает и теряет
		HIT_DIST = 24, HIT = 5, HIT_EVERY = 2, -- урон 5 раз в 2 секунды: было 14 почти каждую секунду
		CHASE_TIME = 15, REST = 20,  -- столько гонится, потом столько не обращает внимания
	}
	-- круг по дорогам базы в обход зданий, башни и стоянки танков
	local ROUTE = {}
	for _, p in ipairs({ { 160, 330 }, { 160, 135 }, { 205, 120 }, { 205, 50 }, { 172, -10 }, { 160, -120 }, { 392, -120 }, { 392, 330 } }) do
		table.insert(ROUTE, Vector3.new(BX + p[1], 0, BZ + p[2]))
	end
	local solid = RaycastParams.new()
	solid.FilterType = Enum.RaycastFilterType.Include
	solid.FilterDescendantsInstances = milBase and { workspace.Terrain, milBase } or { workspace.Terrain }
	solid.RespectCanCollide = true
	solid.IgnoreWater = true

	local function pickPatrol()
		local btr, other = nil, nil
		for _, m in ipairs(folder:GetChildren()) do
			if m:IsA("Model") and m.PrimaryPart and m:GetAttribute("FCWrecked") ~= true and m:GetAttribute("FCBlown") ~= true then
				local n = string.lower(m.Name)
				if string.find(n, "btr", 1, true) then
					btr = btr or m
				elseif string.find(n, "tank", 1, true) or string.find(n, "military car", 1, true) then
					other = other or m
				end
			end
		end
		return btr or other
	end
	local function onFoot(near, dist)
		local best, bd = nil, dist
		for _, plr in ipairs(Players:GetPlayers()) do
			local ch = plr.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if hrp and hum and hum.Health > 0 and not hum.SeatPart and plr:GetAttribute("FCInLobby") ~= true then
				local p = hrp.Position
				if math.abs(p.X - BX) < 416 and p.Z > BZ - 856 and p.Z < BZ + 796 and p.Y < near.Y + 30 then
					local d = Vector3.new(p.X - near.X, 0, p.Z - near.Z).Magnitude
					if d < bd then best, bd = plr, d end
				end
			end
		end
		return best, bd
	end
	local function anyoneNear()
		for _, plr in ipairs(Players:GetPlayers()) do
			local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
			if hrp and Vector3.new(hrp.Position.X - BX, 0, hrp.Position.Z - BZ).Magnitude < 1600 then return true end
		end
		return false
	end

	local function patrol(car)
		car:SetAttribute("FCChaseTank", true)
		car:SetAttribute("FCTank", true)
		car:SetAttribute("Hull", car:GetAttribute("Hull") or 100)
		local low = car:GetPivot().Position.Y - visibleBottom(car)
		local half = (car:GetAttribute("FCLength") or 26) / 2
		-- закреплён только корень, остальное приварено к нему: по сети летит одна деталь, а не сотня
		local root = car.PrimaryPart
		for _, d in ipairs(car:GetDescendants()) do
			if d:IsA("BasePart") and d ~= root then
				if d.Transparency >= 0.95 and d.Name ~= "Core" and not d:FindFirstChildWhichIsA("ProximityPrompt") then
					d.CanCollide, d.CanQuery = false, false
				end
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = root, d
				w.Parent = root
				d.Massless = true
				d.Anchored = false
			end
		end
		root.Anchored = true
		local wp, pos, speed = 2, ROUTE[1], 0
		local function floorY(p, y)
			local hit = workspace:Raycast(Vector3.new(p.X, y, p.Z), Vector3.new(0, -60, 0), solid)
			return hit and hit.Position.Y
		end
		pos = Vector3.new(pos.X, (floorY(pos, 30) or 4.5) + low + 0.05, pos.Z)
		local d0 = ROUTE[2] - ROUTE[1]
		local yaw = math.atan2(-d0.X, -d0.Z)
		car:PivotTo(CFrame.new(pos) * CFrame.Angles(0, yaw, 0))
		print("FlyCrash: патруль базы — " .. car.Name)
		local prey, since, restTill, lastHit, stuck = nil, 0, 0, 0, 0
		while car.Parent == folder and car:GetAttribute("FCWrecked") ~= true do
			local dt = math.min(RunService.Heartbeat:Wait(), 0.1)
			if not anyoneNear() then
				prey = nil
				task.wait(1)
				continue
			end
			local now = os.clock()
			-- кого видим
			if Net:GetAttribute("EnemyMode") == "off" or now < restTill then
				prey = nil
			elseif prey then
				local who = onFoot(pos, PATROL.LOSE)
				if who ~= prey or now - since > PATROL.CHASE_TIME then
					prey = nil
					restTill = now + PATROL.REST
				end
			else
				prey = onFoot(pos, PATROL.SEE)
				if prey then
					since = now
					HangarEvent:FireClient(prey, "toast", "Патруль тебя заметил! Беги или садись в технику")
				end
			end
			local goal, want = ROUTE[wp], PATROL.SPEED
			if prey then
				local hrp = prey.Character and prey.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					goal = hrp.Position
					local d = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z).Magnitude
					want = d > half + 5 and PATROL.CHASE or 0
					if d < PATROL.HIT_DIST and now - lastHit > PATROL.HIT_EVERY then
						lastHit = now
						local hum = prey.Character:FindFirstChildOfClass("Humanoid")
						if hum then hum:TakeDamage(PATROL.HIT) end
					end
				end
			elseif Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z).Magnitude < 14 then
				wp = wp % #ROUTE + 1
				goal = ROUTE[wp]
			end
			local to = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
			if to.Magnitude > 0.5 then
				local dy = (math.atan2(-to.X, -to.Z) - yaw + math.pi) % (math.pi * 2) - math.pi
				yaw += math.clamp(dy, -1.1 * dt, 1.1 * dt)
				if math.abs(dy) > 0.5 then want *= 0.3 end -- сначала разворот, потом газ
			end
			local look = CFrame.Angles(0, yaw, 0).LookVector
			-- здание или стена впереди: стоим, погоню бросаем, к маршруту возвращаемся
			local wall = want > 0 and workspace:Raycast(pos + Vector3.new(0, 4 - low, 0), look * (half + 5), solid)
			if wall and wall.Normal.Y < 0.5 then
				want = 0
				speed = 0
				stuck += dt
				if prey then
					prey = nil
					restTill = now + PATROL.REST
				elseif stuck > 5 then -- сам не выбрался: ставим на ближайшую точку круга
					stuck = 0
					local best, bd = 1, math.huge
					for i, p in ipairs(ROUTE) do
						local d = Vector3.new(p.X - pos.X, 0, p.Z - pos.Z).Magnitude
						if d < bd then best, bd = i, d end
					end
					pos = Vector3.new(ROUTE[best].X, pos.Y, ROUTE[best].Z)
					wp = best % #ROUTE + 1
				end
			else
				stuck = 0
			end
			speed += (want - speed) * math.min(1, dt * 2)
			pos += look * speed * dt
			local gy = floorY(pos, pos.Y - low + 6)
			if gy then pos = Vector3.new(pos.X, pos.Y + (gy + low + 0.05 - pos.Y) * math.min(1, dt * 8), pos.Z) end
			car:PivotTo(CFrame.new(pos) * CFrame.Angles(0, yaw, 0))
		end
	end
	task.spawn(function()
		while true do
			local car = pickPatrol()
			if car then
				local ok, err = pcall(patrol, car)
				if not ok then
					warn("FlyCrash: патруль базы: " .. tostring(err))
					return
				end
				task.wait(60) -- угнали или подбили: новый выедет не сразу
			end
			task.wait(10)
		end
	end)
end)
