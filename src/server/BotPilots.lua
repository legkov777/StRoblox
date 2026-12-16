-- BotPilots: боты-пилоты для «Последний рейс»
-- Куда: ServerScriptService -> Script с именем BotPilots. Остальные скрипты игры менять не нужно.
-- Лобби у Spawn: светящиеся площадки (2/4/6) со счётчиком; боты бегают, прыгают и встают на пады.
-- Потом появляются на стоянках сразу в кабинах, летают аэропорт -> остров -> аэропорт.
-- Внешность как у игроков: волосы, одежда, ник. Самолёты ботов «призрачные».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local PathfindingService = game:GetService("PathfindingService")

---------------------------------------------------------------- НАСТРОЙКИ
local CFG = {
	BOTS_MAX = 8,             -- меньше ботов — меньше деталей на сервере
	BOTS_MIN = 5,             -- меньше не бывает, даже если игроков много
	MAX_PARTS = 220,          -- самолёты тяжелее ботам не даём: будет тормозить / пропадать
	MAX_SPAN = 95,            -- самый большой размах и длина, чтобы помещались на стоянке
	MAX_PASSENGERS = 12,      -- больше людей за рейс бот не возит (чтобы игрок мог выиграть)
	WAIT_AIRPORT = { 25, 55 },-- сколько секунд бот стоит в аэропорту
	WAIT_ISLAND = { 12, 25 }, -- и на острове
	CRUISE = 150,             -- скорость полёта, studs/с
	LOBBY_JOIN = { 0.8, 2.2 },-- пауза между входами пилотов в лобби, секунд
	LOBBY_WALK = { 14, 18 },  -- скорость ходьбы ботов к площадкам
	LOBBY_RUN = { 20, 24 },   -- иногда бегут
	NAME_DISTANCE = 300,      -- с какого расстояния виден ник над самолётом
	HELP_CHANCE = 0.25,       -- как часто пилот просит помощи на стоянке
	HELP_TIME = 25,           -- сколько секунд ждёт помощи
	HELP_PAUSE = 90,          -- пауза между просьбами (на весь сервер)
	HELP_REWARD = 50,         -- сколько денег получает спаситель
	POSE_STEP = 1 / 12,
	AMBIENT_MAX = 3,          -- декоративный трафик: мало копий, но всегда видны
	AMBIENT_MAX_PARTS = 120,  -- упрощённые ambient-модели
}

-- площадки у Spawn: крупные Neon-полы (видны сразу у спавна, не GUI)
local LOBBY_PAD_SPECS = {
	{ name = "LobbyPad2", cap = 2, color = Color3.fromRGB(70, 190, 255), off = Vector3.new(14, 0, 12), size = 18 },
	{ name = "LobbyPad4", cap = 4, color = Color3.fromRGB(90, 230, 120), off = Vector3.new(34, 0, -2), size = 22 },
	{ name = "LobbyPad6", cap = 6, color = Color3.fromRGB(255, 200, 70), off = Vector3.new(16, 0, -22), size = 26 },
}

-- анимации R15 для живых ботов в лобби (сервер крутит Animator сам)
local LOBBY_ANIMS = {
	idle = "rbxassetid://507766666",
	walk = "rbxassetid://507777826",
	run = "rbxassetid://507767714",
	jump = "rbxassetid://507765000",
}

local NAMES = {
	"Max_Flyer12", "luka_ns", "SkyFox77", "MiaPlays", "kapitan_kot", "TurboVanya",
	"zoe_star08", "MarkoPro", "neo_pilot", "DashaCat", "Kirill_YT", "pixel_bear",
}
-- внешность: номера вещей из каталога Roblox. Скрипт сам проверит каждую и пропустит недоступные.
local ITEMS = {
	376548738, 63690008, 62234425, 451221329, 1103003368, 2956239660, 16630147, 376526888,
	13655562, 78635289, 106708066, 323476364, 62692030, 83013207,                  -- волосы
	607702162,                                                                     -- кепка
	398633584, 750876673, 144076358, 607785314, 382537085, 382538059,              -- рубашки
	240589254, 144076760, 398635338, 382537569, 382537950,                         -- штаны
}
local SAY = {
	board = { "Садимся, быстрее!", "Кто со мной на остров?", "Я следующий на взлёт!", "Зомби рядом, торопимся!", "Сейчас я вас обгоню!" },
	fly = { "Взлетаю!", "Погнали на остров!", "Догоняй!", "Я уже в небе!" },
	land = { "Я спас уже %d!", "Сел! Всего спасено: %d", "Ещё рейс, и я первый! Спасено: %d" },
	help = { "Помоги! Мотор не заводится!", "Ребята, у меня мотор заглох!" },
	thanks = { "Спасибо, друг!", "Завёлся! Спасибо!", "Я твой должник!" },
}

-- запасная геометрия, если детали полос не нашлись
local MAIN = { x = 0, z0 = -1200, z1 = 1200, top = 0.4 }
local ISLE = { x = 4900, z0 = -700, z1 = 700, top = 4.4 }

local rng = Random.new()
local function pick(list) return list[rng:NextInteger(1, #list)] end

---------------------------------------------------------------- МАРШРУТ (чистая математика)
local function sgn(v) return v < 0 and -1 or 1 end
local function smooth(t)
	t = math.max(0, math.min(1, t))
	return t * t * (3 - 2 * t)
end

-- центростремительный Catmull-Rom: без петель на поворотах
local function curve(p0, p1, p2, p3, u)
	local function gap(a, b)
		return math.max(0.01, math.sqrt(math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)))
	end
	local t1 = gap(p0, p1)
	local t2 = t1 + gap(p1, p2)
	local t3 = t2 + gap(p2, p3)
	local t = t1 + (t2 - t1) * u
	local out = {}
	for k = 1, 2 do
		local a1 = (t1 - t) / t1 * p0[k] + t / t1 * p1[k]
		local a2 = (t2 - t) / (t2 - t1) * p1[k] + (t - t1) / (t2 - t1) * p2[k]
		local a3 = (t3 - t) / (t3 - t2) * p2[k] + (t - t2) / (t3 - t2) * p3[k]
		local b1 = (t2 - t) / t2 * a1 + t / t2 * a2
		local b2 = (t3 - t) / (t3 - t1) * a2 + (t - t1) / (t3 - t1) * a3
		out[k] = (t2 - t) / (t2 - t1) * b1 + (t - t1) / (t2 - t1) * b2
	end
	return out[1], out[2]
end

-- ground(x, z, top) — высота земли рядом с полосой; terrain(x, z) — высота рельефа под полётом
local function buildRoute(a, rwA, b, rwB, lane, ground, terrain)
	local d = (a.z - rwA.z0 > 420) and -1 or 1        -- куда взлетаем
	local dir = sgn(rwB.x - rwA.x)
	local tz = math.min(b.z + 330, rwB.z1 - 60)       -- точка касания, садимся всегда в сторону -Z
	local pts = {
		{ a.x, a.z },
		{ a.x + (rwA.x - a.x) * 0.6, a.z },
		{ rwA.x, a.z + d * 50 },
		{ rwA.x, a.z + d * 140 },
		{ rwA.x, a.z + d * 300 },                       -- 5: отрыв
		{ rwA.x, a.z + d * 900 },
		{ rwA.x + dir * 260, a.z + d * 1500 },
		{ rwA.x + dir * 900, a.z + d * 1950 },
		{ (rwA.x + rwB.x) / 2, (a.z + d * 1950 + tz + 1950) / 2 + lane * 40 },
		{ rwB.x - dir * 900, tz + 1950 },
		{ rwB.x - dir * 260, tz + 1500 },
		{ rwB.x, tz + 800 },
		{ rwB.x, tz },                                  -- 13: касание
		{ rwB.x, b.z + 60 },
		{ rwB.x + (b.x - rwB.x) * 0.4, b.z },
		{ b.x, b.z },
	}
	local n = #pts
	local LIFT, TOUCH = 5, 13
	local r, knot = {}, {}
	local s = 0
	for i = 1, n - 1 do
		local p1, p2 = pts[i], pts[i + 1]
		local p0 = pts[i - 1] or { 2 * p1[1] - p2[1], 2 * p1[2] - p2[2] }
		local p3 = pts[i + 2] or { 2 * p2[1] - p1[1], 2 * p2[2] - p1[2] }
		local len = math.sqrt((p2[1] - p1[1]) ^ 2 + (p2[2] - p1[2]) ^ 2)
		local steps = math.max(3, math.ceil(len / 14))
		knot[i] = #r + 1
		for k = 0, steps - 1 do
			local x, z = curve(p0, p1, p2, p3, k / steps)
			local last = r[#r]
			if last then s = s + math.sqrt((x - last.x) ^ 2 + (z - last.z) ^ 2) end
			r[#r + 1] = { x = x, z = z, s = s }
		end
	end
	do
		local last = r[#r]
		s = s + math.sqrt((b.x - last.x) ^ 2 + (b.z - last.z) ^ 2)
		r[#r + 1] = { x = b.x, z = b.z, s = s }
		knot[n] = #r
	end
	local iL, iT = knot[LIFT], knot[TOUCH]
	local sL, sT = r[iL].s, r[iT].s

	-- высота: земля, плавный набор, эшелон, плавное снижение
	local yA = ground(r[iL].x, r[iL].z, rwA.top)
	local yB = ground(r[iT].x, r[iT].z, rwB.top)
	local cruise = 240 + lane * 16
	for i, q in ipairs(r) do
		if i <= iL then
			q.y = ground(q.x, q.z, rwA.top)
		elseif i >= iT then
			q.y = ground(q.x, q.z, rwB.top)
		else
			local up = yA + (cruise - yA) * smooth((q.s - sL) / 1500)
			local down = yB + (cruise - yB) * smooth((sT - q.s) / 1800)
			q.y = math.min(up, down)
		end
	end
	-- горы: поднимаемся заранее, а не в последний момент
	local raised = false
	local i1, i2 = iL + 35, iT - 45
	for i = i1, i2, 6 do
		local need = terrain(r[i].x, r[i].z) + 70
		if need > r[i].y then
			r[i].y = need
			raised = true
		end
	end
	if raised then
		for i = iL + 2, iT - 1 do
			r[i].y = math.max(r[i].y, r[i - 1].y - 0.3 * (r[i].s - r[i - 1].s))
		end
		for i = iT - 2, iL + 1, -1 do
			r[i].y = math.max(r[i].y, r[i + 1].y - 0.3 * (r[i + 1].s - r[i].s))
		end
	end

	-- скорость: руление, разбег, полёт, заход, пробег
	local s3, sStop = r[knot[3]].s, r[knot[14]].s
	for _, q in ipairs(r) do
		if q.s < s3 or q.s > sStop then q.v = 22
		elseif q.s < sL then q.v = 85
		elseif q.s < sT - 900 then q.v = CFG.CRUISE
		else q.v = 78 end
	end
	r[1].v, r[#r].v = 0, 0
	for i = 2, #r do
		r[i].v = math.min(r[i].v, math.sqrt(r[i - 1].v ^ 2 + 2 * 14 * (r[i].s - r[i - 1].s)))
	end
	for i = #r - 1, 1, -1 do
		r[i].v = math.min(r[i].v, math.sqrt(r[i + 1].v ^ 2 + 2 * 11 * (r[i + 1].s - r[i].s)))
	end
	return { pts = r, length = s, lift = sL, touch = sT, dir = d }
end

-- точка маршрута на расстоянии s; i — подсказка, с какого отрезка искать
local function sample(route, s, i)
	local r = route.pts
	while i < #r - 1 and r[i + 1].s < s do i = i + 1 end
	local p, q = r[i], r[i + 1]
	local t = math.max(0, math.min(1, (s - p.s) / math.max(0.001, q.s - p.s)))
	return p.x + (q.x - p.x) * t, p.y + (q.y - p.y) * t, p.z + (q.z - p.z) * t, p.v + (q.v - p.v) * t, i
end

---------------------------------------------------------------- ВНЕШНОСТЬ ПИЛОТОВ
local Net = ReplicatedStorage:WaitForChild("FlyCrash")
local rosterFolder = Instance.new("Folder") -- пилоты в лобби: клиент рисует их карточки
rosterFolder.Name = "BotRoster"
rosterFolder.Parent = ReplicatedStorage

local looks = { hair = {}, hat = {}, shirt = {}, pants = {} }
local SLOT = { [41] = "hair", [8] = "hat", [11] = "shirt", [12] = "pants" }
local function loadLooks()
	local left = #ITEMS
	for _, id in ipairs(ITEMS) do
		task.spawn(function()
			local ok, info = pcall(function() return MarketplaceService:GetProductInfo(id) end)
			local slot = ok and info and SLOT[info.AssetTypeId]
			if slot then table.insert(looks[slot], id) end
			left = left - 1
		end)
	end
	local t = os.clock()
	while left > 0 and os.clock() - t < 8 do task.wait(0.1) end
	print(("BotPilots: причёсок %d, рубашек %d, штанов %d"):format(#looks.hair, #looks.shirt, #looks.pants))
end

local SKINS = { { 255, 220, 190 }, { 240, 200, 160 }, { 225, 175, 135 }, { 180, 130, 95 }, { 125, 88, 62 }, { 248, 217, 109 } }
local function describe(full, n)
	local c = SKINS[(n * 5) % #SKINS + 1]
	local skin = Color3.fromRGB(c[1], c[2], c[3])
	local look = Instance.new("HumanoidDescription")
	look.HeadColor, look.LeftArmColor, look.RightArmColor = skin, skin, skin
	look.TorsoColor = Color3.fromHSV((n * 0.31) % 1, 0.65, 0.85)
	look.LeftLegColor = Color3.fromHSV((n * 0.17 + 0.55) % 1, 0.35, 0.35)
	look.RightLegColor = look.LeftLegColor
	if full then
		local function item(slot) return looks[slot][(n - 1) % math.max(1, #looks[slot]) + 1] end
		if #looks.hat > 0 and n % 5 == 0 then
			look.HatAccessory = tostring(item("hat"))
		elseif #looks.hair > 0 then
			look.HairAccessory = tostring(item("hair"))
		end
		if #looks.shirt > 0 then look.Shirt = item("shirt") end
		if #looks.pants > 0 then look.Pants = item("pants") end
	end
	return look
end

-- расставить части тела без физики: стоя (для лобби) или сидя за штурвалом, и всё заякорить
local SIT = {
	LeftHip = { 88, 0, 6 }, RightHip = { 88, 0, -6 }, LeftKnee = { -80, 0, 0 }, RightKnee = { -80, 0, 0 },
	LeftShoulder = { 55, 0, 0 }, RightShoulder = { 55, 0, 0 }, LeftElbow = { 25, 0, 0 }, RightElbow = { 25, 0, 0 },
}
local function posed(rig, rootCF, sit)
	local m = rig:Clone()
	local root = m:FindFirstChild("HumanoidRootPart")
	local links, old = {}, {}
	local oldRoot = root.CFrame
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then old[d] = oldRoot:ToObjectSpace(d.CFrame) end
		local p0, p1, c0, c1
		if d:IsA("JointInstance") then
			p0, p1, c0, c1 = d.Part0, d.Part1, d.C0, d.C1
		elseif (d:IsA("AnimationConstraint") or d:IsA("RigidConstraint")) and d.Attachment0 and d.Attachment1 then
			p0, p1, c0, c1 = d.Attachment0.Parent, d.Attachment1.Parent, d.Attachment0.CFrame, d.Attachment1.CFrame
		end
		if p0 and p1 then
			local a = sit and SIT[d.Name]
			if a then c0 = c0 * CFrame.Angles(math.rad(a[1]), math.rad(a[2]), math.rad(a[3])) end
			table.insert(links, { p0, p1, c0 * c1:Inverse(), d })
		end
	end
	local at, changed = { [root] = rootCF }, true
	while changed do
		changed = false
		for _, l in ipairs(links) do
			if at[l[1]] and not at[l[2]] then
				at[l[2]] = at[l[1]] * l[3]
				changed = true
			elseif at[l[2]] and not at[l[1]] then
				at[l[1]] = at[l[2]] * l[3]:Inverse()
				changed = true
			end
		end
	end
	for _, l in ipairs(links) do l[4]:Destroy() end
	for p, rel in pairs(old) do
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.CFrame = at[p] or rootCF * rel
	end
	return m
end

local function makeRig(name, n, living)
	local ok, rig
	for _, full in ipairs({ true, false }) do -- не вышло с вещами — хотя бы цветной человечек
		ok, rig = pcall(function()
			return Players:CreateHumanoidModelFromDescription(describe(full, n), Enum.HumanoidRigType.R15)
		end)
		if ok and rig then break end
	end
	if not ok or not rig then
		warn("BotPilots: не удалось создать пилота: " .. tostring(rig))
		return nil
	end
	rig.Name = name
	local hum = rig:FindFirstChildOfClass("Humanoid")
	hum.DisplayName = name
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	if living then
		-- живой бот в лобби: ходит/прыгает, ник виден над головой
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		hum.NameDisplayDistance = 80
		hum.EvaluateStateMachine = true
		hum.WalkSpeed = rng:NextNumber(CFG.LOBBY_WALK[1], CFG.LOBBY_WALK[2])
		hum.JumpPower = 50
		hum.AutoRotate = true
		rig:SetAttribute("IsLobbyBot", true)
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CollisionGroup = "Default"
			elseif d:IsA("LuaSourceContainer") then
				d:Destroy() -- LocalScript Animate на сервере не крутится — анимации ниже сами
			end
		end
	else
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- ник рисуем сами, он виден и сквозь кабину
		hum.EvaluateStateMachine = false
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then d:Destroy() end
		end
	end
	return rig
end

local function bindAnims(hum)
	local tracks = {}
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	for key, id in pairs(LOBBY_ANIMS) do
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, tr = pcall(function() return animator:LoadAnimation(a) end)
		if ok and tr then
			tr.Looped = key ~= "jump"
			tr.Priority = key == "jump" and Enum.AnimationPriority.Action or Enum.AnimationPriority.Movement
			tracks[key] = tr
		end
	end
	local playing = nil
	local function play(key)
		if playing == key then return end
		if playing and tracks[playing] then tracks[playing]:Stop(0.15) end
		playing = key
		if tracks[key] then tracks[key]:Play(0.15) end
	end
	return play
end

---------------------------------------------------------------- ЛОББИ: площадки у Spawn + живые боты
local function wantedRaw()
	local n = CFG.BOTS_MAX + 1 - #Players:GetPlayers()
	return math.max(CFG.BOTS_MIN, math.min(CFG.BOTS_MAX, n))
end
for i = #NAMES, 2, -1 do -- каждый раз другой порядок
	local j = rng:NextInteger(1, i)
	NAMES[i], NAMES[j] = NAMES[j], NAMES[i]
end
local lookSeed = rng:NextInteger(0, 50)
local roster = {} -- [id] = { name, rig, walker, pad }
local lobbyPads = {} -- { part, label, cap, color }
local lobbyBotsFolder = Instance.new("Folder")
lobbyBotsFolder.Name = "LobbyBots"
lobbyBotsFolder.Parent = workspace
local lobbyDone = false

local function findSpawnPart()
	local sp = workspace:FindFirstChild("Spawn")
	if sp and sp:IsA("BasePart") then return sp end
	sp = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if sp then return sp end
	return nil
end

local function groundYAt(x, z, fallback)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = {}
	local lp = workspace:FindFirstChild("LobbyPads")
	if lp then table.insert(skip, lp) end
	local lb = workspace:FindFirstChild("LobbyBots")
	if lb then table.insert(skip, lb) end
	params.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(Vector3.new(x, (fallback or 4) + 120, z), Vector3.new(0, -280, 0), params)
	if hit then return hit.Position.Y end
	return fallback or 1
end

local function markPersistent(inst)
	pcall(function()
		if inst:IsA("Model") then
			inst.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		end
	end)
end

local function raiseLobbyPad(disk, gx, gz, fallbackY)
	local gy = groundYAt(gx, gz, fallbackY)
	-- выше асфальта/травы: WorldBuilder ещё двигает плиты после раннего WorldReady
	local y = math.max(gy + 1.05, (fallbackY or 1) + 0.8)
	disk.CFrame = CFrame.new(gx, y, gz)
	local glow = disk:FindFirstChild("Glow")
	if glow and glow:IsA("BasePart") then
		glow.CFrame = disk.CFrame * CFrame.new(0, -0.55, 0)
	end
	local beam = disk:FindFirstChild("Beacon")
	if beam and beam:IsA("BasePart") then
		beam.CFrame = disk.CFrame * CFrame.new(0, 7, 0)
	end
end

local function buildLobbyPads()
	local old = workspace:FindFirstChild("LobbyPads")
	if old then old:Destroy() end
	for i = #lobbyPads, 1, -1 do
		lobbyPads[i] = nil
	end
	-- ждём мир И достройку карты: ранний WorldReady ещё не финал (асфальт/трава двигаются)
	local t0 = os.clock()
	while not workspace:GetAttribute("WorldReady") and os.clock() - t0 < 25 do
		task.wait(0.2)
	end
	t0 = os.clock()
	while os.clock() - t0 < 12 and not workspace:FindFirstChild("CityAirport") do
		task.wait(0.35)
	end
	task.wait(1.2)

	local folder = Instance.new("Folder")
	folder.Name = "LobbyPads"
	folder.Parent = workspace

	local sp = findSpawnPart()
	local base = sp and sp.Position or Vector3.new(-330, 1, 330)
	for i, spec in ipairs(LOBBY_PAD_SPECS) do
		local gx = base.X + spec.off.X
		local gz = base.Z + spec.off.Z
		local side = spec.size or (14 + (i - 1) * 4)
		-- Model + Persistent: при StreamingEnabled пады не выгружаются
		local model = Instance.new("Model")
		model.Name = spec.name
		model.Parent = folder
		markPersistent(model)

		local disk = Instance.new("Part")
		disk.Name = "Pad"
		disk.Size = Vector3.new(side, 1.1, side)
		disk.Anchored = true
		disk.CanCollide = true
		disk.CanQuery = true
		disk.CanTouch = true
		disk.Material = Enum.Material.Neon
		disk.Color = spec.color
		disk.Transparency = 0.05
		disk.CastShadow = false
		disk:SetAttribute("LobbyCap", spec.cap)
		disk.Parent = model
		model.PrimaryPart = disk

		local ring = Instance.new("Part")
		ring.Name = "Glow"
		ring.Size = Vector3.new(side + 3, 0.2, side + 3)
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.Material = Enum.Material.Neon
		ring.Color = spec.color
		ring.Transparency = 0.35
		ring.CastShadow = false
		ring.Parent = disk

		-- маяк: видно издалека, даже если пол чуть ушёл под траву
		local beacon = Instance.new("Part")
		beacon.Name = "Beacon"
		beacon.Size = Vector3.new(1.4, 14, 1.4)
		beacon.Anchored = true
		beacon.CanCollide = false
		beacon.CanQuery = false
		beacon.CanTouch = false
		beacon.Material = Enum.Material.Neon
		beacon.Color = spec.color
		beacon.Transparency = 0.15
		beacon.CastShadow = false
		beacon.Parent = disk

		local light = Instance.new("PointLight")
		light.Color = spec.color
		light.Brightness = 3.2
		light.Range = 42
		light.Parent = disk

		local gui = Instance.new("BillboardGui")
		gui.Name = "Count"
		gui.Size = UDim2.fromOffset(130, 52)
		gui.StudsOffset = Vector3.new(0, 12, 0)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 420
		gui.Parent = disk
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3 = Color3.fromRGB(12, 18, 28)
		label.BackgroundTransparency = 0.12
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Font = Enum.Font.GothamBlack
		label.TextSize = 28
		label.Text = "0/" .. spec.cap
		label.Parent = gui
		Instance.new("UICorner").Parent = label
		local stroke = Instance.new("UIStroke")
		stroke.Color = spec.color
		stroke.Thickness = 2.5
		stroke.Parent = label

		local capTag = Instance.new("BillboardGui")
		capTag.Name = "CapTag"
		capTag.Size = UDim2.fromOffset(100, 30)
		capTag.StudsOffset = Vector3.new(0, 8.5, 0)
		capTag.AlwaysOnTop = true
		capTag.MaxDistance = 420
		capTag.Parent = disk
		local capL = Instance.new("TextLabel")
		capL.Size = UDim2.fromScale(1, 1)
		capL.BackgroundTransparency = 1
		capL.TextColor3 = spec.color
		capL.Font = Enum.Font.GothamBlack
		capL.TextSize = 22
		capL.TextStrokeTransparency = 0.35
		capL.Text = tostring(spec.cap) .. " МЕСТА"
		capL.Parent = capTag

		raiseLobbyPad(disk, gx, gz, base.Y)
		lobbyPads[i] = {
			part = disk,
			label = label,
			cap = spec.cap,
			radius = side * 0.5,
			color = spec.color,
			gx = gx,
			gz = gz,
			baseY = base.Y,
		}
	end
	print(("BotPilots: лобби-площадки %d у Spawn (%.0f,%.0f)"):format(#lobbyPads, base.X, base.Z))
	-- повторный подъём: WorldBuilder может сдвинуть землю после нашего билда
	task.spawn(function()
		for _ = 1, 8 do
			task.wait(2.5)
			for _, pad in ipairs(lobbyPads) do
				if pad.part and pad.part.Parent then
					raiseLobbyPad(pad.part, pad.gx, pad.gz, pad.baseY)
				end
			end
		end
	end)
	return folder
end

local function padOccupants(pad)
	local n, center = 0, pad.part.Position
	local r2 = pad.radius * pad.radius
	local function near(root)
		if not root then return false end
		local d = root.Position - center
		return d.X * d.X + d.Z * d.Z <= r2 and math.abs(d.Y) < 8
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if near(root) then n += 1 end
	end
	for _, m in ipairs(lobbyBotsFolder:GetChildren()) do
		local root = m:FindFirstChild("HumanoidRootPart")
		if near(root) then n += 1 end
	end
	return n
end

local function refreshPadLabels()
	for _, pad in ipairs(lobbyPads) do
		local n = math.min(pad.cap, padOccupants(pad))
		pad.label.Text = n .. "/" .. pad.cap
		pad.label.TextColor3 = n >= pad.cap and Color3.fromRGB(255, 220, 80) or Color3.new(1, 1, 1)
		pad.part.Transparency = n >= pad.cap and 0.05 or 0.12
	end
end

local function pickPadForBot()
	-- сначала площадки с местом, предпочитая почти заполненные (как в типичном лобби)
	local best, bestScore = nil, -1e9
	for _, pad in ipairs(lobbyPads) do
		local n = padOccupants(pad)
		if n < pad.cap then
			local score = n * 10 - pad.cap + rng:NextNumber(0, 1)
			if score > bestScore then
				bestScore, best = score, pad
			end
		end
	end
	return best or lobbyPads[rng:NextInteger(1, #lobbyPads)]
end

local function moveAlong(hum, root, goal, play)
	local path = PathfindingService:CreatePath({
		AgentRadius = 1.6,
		AgentHeight = 5,
		AgentCanJump = true,
	})
	local ok = pcall(function() path:ComputeAsync(root.Position, goal) end)
	local waypoints = ok and path.Status == Enum.PathStatus.Success and path:GetWaypoints() or nil
	if not waypoints or #waypoints == 0 then
		play(hum.WalkSpeed >= 20 and "run" or "walk")
		hum:MoveTo(goal)
		hum.MoveToFinished:Wait()
		return
	end
	for _, wp in ipairs(waypoints) do
		if lobbyDone then return end
		if wp.Action == Enum.PathWaypointAction.Jump then
			play("jump")
			hum.Jump = true
		end
		play(hum.WalkSpeed >= 20 and "run" or "walk")
		hum:MoveTo(wp.Position)
		local finished = false
		local conn
		conn = hum.MoveToFinished:Connect(function()
			finished = true
			conn:Disconnect()
		end)
		local t = os.clock()
		while not finished and not lobbyDone and os.clock() - t < 6 do
			if (root.Position - wp.Position).Magnitude < 3 then break end
			task.wait(0.1)
		end
		if conn then conn:Disconnect() end
	end
end

local function lobbyAI(entry)
	local walker = entry.walker
	if not walker then return end
	local hum = walker:FindFirstChildOfClass("Humanoid")
	local root = walker:FindFirstChild("HumanoidRootPart")
	if not (hum and root) then return end
	local play = bindAnims(hum)
	play("idle")
	while not lobbyDone and walker.Parent do
		local pad = entry.pad
		if not pad or padOccupants(pad) > pad.cap then
			pad = pickPadForBot()
			entry.pad = pad
		end
		if not pad then
			task.wait(0.5)
			continue
		end
		-- слот на площадке: чуть разнести ботов
		local slot = Vector3.new(rng:NextNumber(-pad.radius * 0.55, pad.radius * 0.55), 0, rng:NextNumber(-pad.radius * 0.55, pad.radius * 0.55))
		local goal = pad.part.Position + slot + Vector3.new(0, 3, 0)
		hum.WalkSpeed = rng:NextNumber() < 0.45
			and rng:NextNumber(CFG.LOBBY_RUN[1], CFG.LOBBY_RUN[2])
			or rng:NextNumber(CFG.LOBBY_WALK[1], CFG.LOBBY_WALK[2])
		moveAlong(hum, root, goal, play)
		if lobbyDone then break end
		play("idle")
		-- на паде: топчемся и иногда прыгаем, как живые игроки
		local idleUntil = os.clock() + rng:NextNumber(2.5, 6)
		while not lobbyDone and walker.Parent and os.clock() < idleUntil do
			if rng:NextNumber() < 0.22 then
				play("jump")
				hum.Jump = true
				task.wait(0.6)
				play("idle")
			elseif rng:NextNumber() < 0.3 then
				local wobble = pad.part.Position + Vector3.new(rng:NextNumber(-2, 2), 3, rng:NextNumber(-2, 2))
				hum.WalkSpeed = 8
				play("walk")
				hum:MoveTo(wobble)
				task.wait(0.8)
				play("idle")
			else
				task.wait(0.4)
			end
		end
		-- иногда сбегает с пада и возвращается
		if not lobbyDone and rng:NextNumber() < 0.35 then
			local away = root.Position + Vector3.new(rng:NextNumber(-18, 18), 0, rng:NextNumber(-18, 18))
			hum.WalkSpeed = rng:NextNumber(CFG.LOBBY_RUN[1], CFG.LOBBY_RUN[2])
			moveAlong(hum, root, away + Vector3.new(0, 3, 0), play)
		end
	end
	play("idle")
end

local function spawnNearSpawn(model)
	local sp = findSpawnPart()
	local base = sp and sp.Position or Vector3.new(-330, 1, 330)
	local ang = rng:NextNumber(0, math.pi * 2)
	local dist = rng:NextNumber(6, 16)
	local pos = base + Vector3.new(math.cos(ang) * dist, 4, math.sin(ang) * dist)
	local root = model:FindFirstChild("HumanoidRootPart")
	if root then
		model:PivotTo(CFrame.new(pos))
	end
end

local function enlist(id)
	local r = { name = NAMES[(id - 1) % #NAMES + 1] }
	r.rig = makeRig(r.name, id + lookSeed, false) -- шаблон для кабины/карточки
	roster[id] = r
	if r.rig then
		local card = posed(r.rig, CFrame.new(0, 0, 0), false)
		card:SetAttribute("Order", id)
		card.Parent = rosterFolder
		r.card = card
	end
	-- живой двойник на площадке у Spawn (только пока идёт набор)
	if not lobbyDone then
		local walker = makeRig(r.name, id + lookSeed, true)
		if walker then
			spawnNearSpawn(walker)
			walker.Parent = lobbyBotsFolder
			r.walker = walker
			r.pad = pickPadForBot()
			task.spawn(lobbyAI, r)
		end
	end
	return r
end

Net:SetAttribute("LobbyNeed", wantedRaw())
task.spawn(function()
	local ok, err = pcall(function()
		buildLobbyPads()
		task.spawn(function()
			while not lobbyDone do
				refreshPadLabels()
				task.wait(0.35)
			end
			refreshPadLabels()
		end)
		loadLooks()
		for id = 1, wantedRaw() do
			enlist(id)
			task.wait(rng:NextNumber(CFG.LOBBY_JOIN[1], CFG.LOBBY_JOIN[2]))
		end
		-- дать ботам дойти до падов (коротко — не держим игрока в UI)
		local t = os.clock()
		while os.clock() - t < 3.5 do
			refreshPadLabels()
			task.wait(0.35)
		end
	end)
	if not ok then warn("BotPilots: лобби: " .. tostring(err)) end
	lobbyDone = true
	Net:SetAttribute("LobbyFull", true)
	-- убрать живых ботов с площадок перед вылетом; сами Neon-пады оставляем
	for _, r in pairs(roster) do
		if r.walker then
			r.walker:Destroy()
			r.walker = nil
		end
	end
	refreshPadLabels()
end)

---------------------------------------------------------------- МИР
-- Важно: FlyCrashServer создаёт Flights ПОЗЖЕ ангара (после prepPlane).
-- Жёсткий WaitForChild("Flights") на старте убивал ботов — делаем устойчивый старт.
local Shared = require(ReplicatedStorage:WaitForChild("FlyCrashShared", 120))

local function ensurePose()
	local ev = Net:FindFirstChild("Pose")
	if ev and ev:IsA("UnreliableRemoteEvent") then return ev end
	local t = os.clock()
	while os.clock() - t < 90 do
		ev = Net:FindFirstChild("Pose")
		if ev and ev:IsA("UnreliableRemoteEvent") then return ev end
		task.wait(0.25)
	end
	if ev then ev:Destroy() end
	ev = Instance.new("UnreliableRemoteEvent")
	ev.Name = "Pose"
	ev.Parent = Net
	warn("BotPilots: создал Pose сам — FlyCrashServer не успел")
	return ev
end

local PoseEvent = ensurePose()
local hangar = ReplicatedStorage:WaitForChild("FlyCrashHangar", 180)
if not hangar then
	warn("BotPilots: нет FlyCrashHangar — боты выключены")
	return
end

local t0 = os.clock()
while os.clock() - t0 < 180 and not (workspace:GetAttribute("WorldReady") and Net:GetAttribute("Planes")) do
	task.wait(0.5)
end
if not Net:GetAttribute("Planes") then
	warn("BotPilots: атрибут Planes так и не появился — жду самолёты в ангаре напрямую")
end
-- ждём, пока prepPlane положит в ангар хотя бы одну модель с Root
do
	local tw = os.clock()
	while os.clock() - tw < 120 do
		local ready = 0
		for _, m in ipairs(hangar:GetChildren()) do
			if m:IsA("Model") and m:FindFirstChild("Root") and m:FindFirstChild("Core") then
				ready += 1
			end
		end
		if ready > 0 then break end
		task.wait(0.5)
	end
end
-- Flights: создаём сами, если сервер ещё не успел
local flights = workspace:FindFirstChild("Flights")
if not flights then
	flights = Instance.new("Folder")
	flights.Name = "Flights"
	flights.Parent = workspace
	print("BotPilots: создал Workspace/Flights (FlyCrashServer ещё не создал)")
end
-- карта достраивается уже после WorldReady
do
	local tw = os.clock()
	while os.clock() - tw < 90 and not workspace:FindFirstChild("CityAirport") do
		task.wait(0.5)
	end
end
task.wait(2)

local function readRunway(rw, name)
	local model = workspace:FindFirstChild("Runway")
	if not model then return end
	local z0, z1, x, top = math.huge, -math.huge, nil, nil
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.Name == name then
			z0 = math.min(z0, p.Position.Z - p.Size.Z / 2)
			z1 = math.max(z1, p.Position.Z + p.Size.Z / 2)
			x, top = p.Position.X, p.Position.Y + p.Size.Y / 2
		end
	end
	if x then rw.x, rw.top, rw.z0, rw.z1 = x, top, z0, z1 end
end
readRunway(MAIN, "RunwaySeg")
readRunway(ISLE, "SafeRunwaySeg")

local function movingThings()
	local list = { flights }
	for _, n in ipairs({ "Civilians", "ZombiesLive", "Vegetation", "FelledTrees", "Traffic", "BotPilots", "FlyCrashDebris" }) do
		local o = workspace:FindFirstChild(n)
		if o then table.insert(list, o) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(list, p.Character) end
	end
	return list
end
local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude
ray.RespectCanCollide = true
local function ground(x, z, top)
	local hit = workspace:Raycast(Vector3.new(x, top + 10, z), Vector3.new(0, -24, 0), ray)
	return hit and hit.Position.Y or top
end
local function terrain(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 1500, z), Vector3.new(0, -1600, 0), ray)
	return hit and hit.Position.Y or 0
end

-- стоянки: пробуем список мест и выкидываем занятые постройками и стоянками игроков
local function freeSpots(candidates, top)
	local over = OverlapParams.new()
	over.FilterType = Enum.RaycastFilterType.Exclude
	over.FilterDescendantsInstances = movingThings()
	over.RespectCanCollide = true
	local good = {}
	for _, c in ipairs(candidates) do
		local ok = true
		for _, p in ipairs(workspace:GetChildren()) do
			if p:IsA("BasePart") and string.sub(p.Name, 1, 10) == "PlaneSpawn"
				and math.abs(p.Position.X - c.x) < 90 and math.abs(p.Position.Z - c.z) < 110 then
				ok = false
			end
		end
		if ok then
			for _, p in ipairs(workspace:GetPartBoundsInBox(CFrame.new(c.x, top + 12, c.z), Vector3.new(50, 14, 50), over)) do
				if p ~= workspace.Terrain then ok = false break end
			end
		end
		if ok then table.insert(good, c) end
	end
	return good
end
ray.FilterDescendantsInstances = movingThings()
local mainCand, isleCand = {}, {}
for _, z in ipairs({ 70, -30, -130, -230 }) do table.insert(mainCand, { x = MAIN.x + 125, z = z }) end
for z = -230, -1000, -110 do table.insert(mainCand, { x = MAIN.x - 150, z = z }) end
for z = 340, -560, -100 do table.insert(isleCand, { x = ISLE.x - 85, z = z }) end
local mainSpots = freeSpots(mainCand, MAIN.top)
local isleSpots = freeSpots(isleCand, ISLE.top)
if #mainSpots < CFG.BOTS_MIN then mainSpots = mainCand end
if #isleSpots < 4 then isleSpots = isleCand end

---------------------------------------------------------------- САМОЛЁТЫ ИЗ АНГАРА
local NOT_PLANE = { "jesko", "koenig", "cyber", "jeep", "mustang", "suv", "tank", "танк", "bradley", "heli" }
local function partCount(m)
	local n = 0
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.95 then n = n + 1 end
	end
	return n
end
local templates = {}
do
	local all = {}
	local seen = 0
	for _, m in ipairs(hangar:GetChildren()) do
		if not m:IsA("Model") then continue end
		seen += 1
		local span, len = m:GetAttribute("FCSpan") or 0, m:GetAttribute("FCLength") or 0
		local hasFrame = m:FindFirstChild("Root") and m:FindFirstChild("Core")
		-- размах > длины*0.55 отсекает машины; если паспорт ещё кривой — доверяем флагам FC*
		local wingish = (span > 0 and len > 0 and span > len * 0.55) or (span == 0 and len == 0)
		local ok = hasFrame
			and m:GetAttribute("FCCar") ~= true and m:GetAttribute("FCHeli") ~= true
			and m:GetAttribute("FCTank") ~= true and m:GetAttribute("FCArmed") ~= true
			and wingish
		local low = string.lower(m.Name)
		for _, w in ipairs(NOT_PLANE) do
			if string.find(low, w, 1, true) then ok = false end
		end
		if ok then table.insert(all, { m = m, parts = partCount(m), size = math.max(span, len) }) end
	end
	table.sort(all, function(a, b) return a.parts < b.parts end)
	for _, t in ipairs(all) do
		if t.parts <= CFG.MAX_PARTS and (t.size == 0 or t.size <= CFG.MAX_SPAN) then
			table.insert(templates, t.m)
		end
	end
	if #templates == 0 then
		for i = 1, math.min(3, #all) do table.insert(templates, all[i].m) end
		if #all > 0 then warn("BotPilots: лёгких самолётов нет, беру самые простые из тяжёлых — может тормозить") end
	end
	print(("BotPilots: в ангаре моделей %d, кандидатов %d, берём %d"):format(seen, #all, #templates))
end
if #templates == 0 then
	warn("BotPilots: в ангаре нет подходящих самолётов — боты выключены")
	return
end

-- есть ли крыша над креслом: в открытых моделях игра прячет и живых пилотов, делаем так же
local function covered(model, seat)
	local base = seat.CFrame.Position + seat.CFrame.UpVector * 2.6
	for k = 0, 24 do
		local p = base + seat.CFrame.UpVector * (k * 0.25)
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 0.95 and not d:IsA("Seat") and not d:IsA("VehicleSeat")
				and d.Name ~= "Root" and d.Name ~= "Core" and (d.Position - p).Magnitude < d.Size.Magnitude / 2 + 1 then
				local l, h = d.CFrame:PointToObjectSpace(p), d.Size / 2
				if math.abs(l.X) <= h.X and math.abs(l.Y) <= h.Y and math.abs(l.Z) <= h.Z then return true end
			end
		end
	end
	return false
end

local function makePlane(bot)
	local plane = pick(templates):Clone()
	plane.Name = bot.name
	plane:SetAttribute("IsBot", true)
	plane:SetAttribute("FCBot", true)
	plane:SetAttribute("FCOwnerName", bot.name)
	local root = plane:FindFirstChild("Root")
	plane.PrimaryPart = root
	local livers = Shared.LIVERIES
	if type(livers) == "table" and #livers > 0 then
		pcall(Shared.applyLivery, plane, rng:NextInteger(1, #livers))
	end
	local seat = plane:FindFirstChild("PilotSeat", true)
	local pilot = nil
	if seat and bot.rig and covered(plane, seat) then
		local hrp = bot.rig:FindFirstChild("HumanoidRootPart")
		local up = seat.Size.Y / 2 + hrp.Size.Y / 2 + 0.35
		pilot = posed(bot.rig, seat.CFrame * CFrame.new(0, up, 0), true)
		pilot.Name = "Pilot"
	end
	for _, d in ipairs(plane:GetDescendants()) do
		if d:IsA("Seat") or d:IsA("VehicleSeat") or d:IsA("ProximityPrompt") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			-- призрачный самолёт: игрок не разобьётся о бота
			-- CanQuery оставляем у Root/Core — клиентский Pose/клон стабильнее находит модель
			local keepQuery = d.Name == "Root" or d.Name == "Core"
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = keepQuery
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	-- винты крутит клиент, ему нужны втулка и группа каждой лопасти
	local groups, order = {}, 0
	for _, d in ipairs(plane:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("FCProp") then
			order = order + 1
			local slot = d:GetAttribute("FCEngine")
			local key = d:GetAttribute("FCPropKey") or (slot and ("s" .. slot)) or ("p" .. order)
			groups[key] = groups[key] or {}
			table.insert(groups[key], d)
		end
	end
	for key, parts in pairs(groups) do
		local hub = Vector3.new(0, 0, 0)
		for _, p in ipairs(parts) do hub = hub + root.CFrame:PointToObjectSpace(p.Position) end
		hub = hub / #parts
		for _, p in ipairs(parts) do
			p:SetAttribute("FCBase", root.CFrame:ToObjectSpace(p.CFrame))
			p:SetAttribute("FCHub", hub)
			p:SetAttribute("FCGroup", key)
		end
	end
	if pilot then pilot.Parent = plane end
	-- ник в том же виде, что у игроков Roblox: белый с тёмной обводкой, без приписок
	local tag = Instance.new("BillboardGui")
	tag.Name = "NameTag"
	tag.Size = UDim2.fromOffset(200, 22)
	tag.StudsOffsetWorldSpace = Vector3.new(0, (plane:GetAttribute("FCHeight") or 14) * 0.5 + 4, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = CFG.NAME_DISTANCE
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.SourceSansBold
	text.TextSize = 20
	text.TextColor3 = Color3.fromRGB(255, 255, 255)
	text.TextStrokeTransparency = 0.5
	text.Text = bot.name
	text.Parent = tag
	tag.Parent = plane:FindFirstChild("Core")
	bot.capacity = math.min(CFG.MAX_PASSENGERS, plane:GetAttribute("FCCapacity") or 4)
	plane:SetAttribute("Capacity", bot.capacity)
	plane:SetAttribute("Passengers", 0)
	plane:SetAttribute("State", "НА ЗЕМЛЕ")
	plane:SetAttribute("Gear", "DOWN")
	markPersistent(plane)
	return plane
end

---------------------------------------------------------------- СЧЁТ И ФРАЗЫ
local bots = {}
local baseline = {} -- сколько спас игрок до входа на этот сервер
local function publish()
	local rows = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local ls = p:FindFirstChild("leaderstats")
		local v = ls and ls:FindFirstChild("Спасено")
		if v then
			if not baseline[p] then baseline[p] = v.Value end
			table.insert(rows, { p.DisplayName, math.max(0, v.Value - baseline[p]), p.UserId })
		end
	end
	for _, b in ipairs(bots) do table.insert(rows, { b.name, b.score, 0 }) end
	table.sort(rows, function(a, b)
		if a[2] == b[2] then return a[3] > b[3] end
		return a[2] > b[2]
	end)
	local lines = {}
	for i, r in ipairs(rows) do
		local clean = string.gsub(r[1], "[\t\n]", " ")
		lines[i] = clean .. "\t" .. r[2] .. "\t" .. r[3]
	end
	Net:SetAttribute("BotRace", table.concat(lines, "\n"))
end
Players.PlayerRemoving:Connect(function(p) baseline[p] = nil end)

local sayN, lastSay = 0, 0
local function announce(bot, text, force)
	if not force and os.clock() - lastSay < 6 then return end
	lastSay = os.clock()
	sayN = sayN + 1
	Net:SetAttribute("BotSay", sayN .. "\t" .. bot.name .. ": " .. text)
end

---------------------------------------------------------------- РАЗГОВОРЫ У САМОЛЁТА
local talkFolder = Instance.new("Folder")
talkFolder.Name = "BotPilots"
talkFolder.Parent = workspace

-- невидимая точка над носом стоящего самолёта: на ней облачко с репликой и кнопка «Починить»
local function talkPoint(bot)
	local p = bot.talk
	if not p then
		p = Instance.new("Part")
		p.Name = "Talk"
		p.Size = Vector3.new(1, 1, 1)
		p.Transparency = 1
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Parent = talkFolder
		bot.talk = p
	end
	p.CFrame = bot.cf * CFrame.new(0, 4, -(bot.plane:GetAttribute("FCLength") or 40) * 0.4)
	return p
end

local function bubble(bot, text, sec)
	local p = talkPoint(bot)
	local old = p:FindFirstChild("Say")
	if old then old:Destroy() end
	local gui = Instance.new("BillboardGui")
	gui.Name = "Say"
	gui.Size = UDim2.fromOffset(220, 36)
	gui.StudsOffset = Vector3.new(0, (bot.plane:GetAttribute("FCHeight") or 14) * 0.5 + 8, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 200
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundColor3 = Color3.new(1, 1, 1)
	l.TextColor3 = Color3.fromRGB(40, 45, 55)
	l.Font = Enum.Font.GothamMedium
	l.TextSize = 15
	l.TextWrapped = true
	l.Text = text
	l.Parent = gui
	Instance.new("UICorner").Parent = l
	gui.Parent = p
	task.delay(sec or 5, function() gui:Destroy() end)
end

local lastHelp = 0
local function askHelp(bot)
	if os.clock() - lastHelp < CFG.HELP_PAUSE then return end
	local point = talkPoint(bot)
	local near = false
	for _, p in ipairs(Players:GetPlayers()) do
		local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r and (r.Position - point.Position).Magnitude < 700 then near = true end
	end
	if not near then return end
	lastHelp = os.clock()
	local text = pick(SAY.help)
	bubble(bot, text, CFG.HELP_TIME)
	announce(bot, text, true)
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(60, 60, 60)
	smoke.Size = 3
	smoke.RiseVelocity = 5
	smoke.Parent = point
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Починить мотор"
	prompt.ObjectText = bot.name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 1.5
	prompt.MaxActivationDistance = 20
	prompt.RequiresLineOfSight = false
	prompt.Parent = point
	local saver = nil
	prompt.Triggered:Connect(function(p) saver = saver or p end)
	local t = os.clock()
	while not saver and os.clock() - t < CFG.HELP_TIME do task.wait(0.2) end
	prompt:Destroy()
	smoke:Destroy()
	if saver then
		bubble(bot, pick(SAY.thanks), 5)
		announce(bot, saver.DisplayName .. ", спасибо за помощь!", true)
		local api = ServerStorage:FindFirstChild("FlyCrashAPI")
		if api then
			pcall(function() api:Invoke("taxiPay", saver.UserId, CFG.HELP_REWARD, "Помог пилоту " .. bot.name) end)
		end
	end
end

---------------------------------------------------------------- ПОЛЁТ
local function sendPose(bot, cf, vel)
	bot.cf = cf
	PoseEvent:FireAllClients(bot.plane, cf, vel)
end
-- настоящую модель двигаем редко: игрок видит плавную копию, а сеть не забивается
local function place(bot, cf)
	bot.plane:PivotTo(cf)
	sendPose(bot, cf, Vector3.new(0, 0, 0))
end

local lastStart = {}
local function runwayBusy(rw, z, d)
	if os.clock() - (lastStart[rw] or -100) < 8 then return true end
	for _, m in ipairs(flights:GetChildren()) do
		if m:GetAttribute("FCOwner") and m:GetAttribute("FCCar") ~= true then -- самолёт живого игрока
			local p = m:GetPivot().Position
			local along = (p.Z - z) * d
			if math.abs(p.X - rw.x) < 70 and p.Y < rw.top + 60 and along > -250 and along < 700 then return true end
		end
	end
	return false
end

local function angle(d) return (d + math.pi) % (2 * math.pi) - math.pi end

local function fly(bot, rwA, rwB, target)
	local from = { x = bot.cf.X, z = bot.cf.Z }
	ray.FilterDescendantsInstances = movingThings()
	local route = buildRoute(from, rwA, target, rwB, bot.id, ground, terrain)
	-- уступаем полосу, но не вечно
	local t = os.clock()
	while runwayBusy(rwA, from.z, route.dir) and os.clock() - t < 30 do task.wait(0.5) end
	lastStart[rwA] = os.clock()

	local plane = bot.plane
	plane:SetAttribute("EngineOn", true)
	plane:SetAttribute("Throttle", 60)
	local s, i, roll, yaw = 0, 1, 0, nil
	local synced, air, gear, stat = os.clock(), false, "DOWN", 0
	local prev = os.clock()
	while s < route.length - 0.5 do
		task.wait(CFG.POSE_STEP)
		local now = os.clock()
		local dt = math.min(now - prev, 0.25)
		prev = now
		local _, _, _, v = sample(route, s, i)
		v = math.max(v, 4)
		s = math.min(s + v * dt, route.length)
		local x, y, z
		x, y, z, v, i = sample(route, s, i)
		local x2, y2, z2 = sample(route, math.min(s + 12, route.length), i)
		local x1, y1, z1 = sample(route, math.max(s - 12, 0), 1 < i - 3 and i - 3 or 1)
		local dx, dy, dz = x2 - x1, y2 - y1, z2 - z1
		local flat = math.sqrt(dx * dx + dz * dz)
		local want = flat > 0.5 and math.atan2(-dx, -dz) or yaw or 0
		local turn = yaw and angle(want - yaw) / math.max(dt, 0.01) or 0
		yaw = want
		local inAir = s > route.lift and s < route.touch
		local pitch = inAir and math.atan2(dy, math.max(flat, 0.1)) or 0
		roll = roll + ((inAir and math.max(-0.6, math.min(0.6, turn * 2.2)) or 0) - roll) * math.min(1, dt * 2)
		local cf = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.Angles(0, 0, roll)
		sendPose(bot, cf, cf.LookVector * v)
		if inAir ~= air then
			air = inAir
			plane:SetAttribute("State", air and "В ВОЗДУХЕ" or "НА ЗЕМЛЕ")
			if air and rwB == ISLE then announce(bot, pick(SAY.fly)) end
		end
		local g = (s > route.lift + 500 and s < route.touch - 900) and "UP" or "DOWN"
		if g ~= gear then
			gear = g
			plane:SetAttribute("Gear", g)
		end
		if now - stat > 0.7 then
			stat = now
			plane:SetAttribute("Speed", math.floor(v * Shared.KMH))
			plane:SetAttribute("Throttle", (s > route.touch) and 10 or 80)
		end
		if now - synced > 4 then
			synced = now
			plane:PivotTo(cf)
		end
	end
	local last = route.pts[#route.pts]
	plane:SetAttribute("Speed", 0)
	plane:SetAttribute("EngineOn", false)
	plane:SetAttribute("Throttle", 0)
	place(bot, CFrame.new(last.x, last.y, last.z) * CFrame.Angles(0, yaw or 0, 0))
end

-- разворот на месте носом к полосе
local function turnAround(bot, rw)
	local from = math.atan2(-bot.cf.LookVector.X, -bot.cf.LookVector.Z)
	local to = math.atan2(-(rw.x - bot.cf.X), 0)
	local delta = angle(to - from)
	if math.abs(delta) < 0.1 then return end
	local base = CFrame.new(bot.cf.X, bot.cf.Y, bot.cf.Z)
	for k = 1, 48 do
		task.wait(CFG.POSE_STEP)
		sendPose(bot, base * CFrame.Angles(0, from + delta * smooth(k / 48), 0), Vector3.new(0, 0, 0))
	end
	place(bot, base * CFrame.Angles(0, to, 0))
end

local function wait_(range) return rng:NextNumber(range[1], range[2]) end

local function parkAirport(bot, sec)
	local plane = bot.plane
	turnAround(bot, MAIN)
	local t, load, nextLoad = os.clock(), 0, 0
	local goal = rng:NextInteger(math.max(1, math.ceil(bot.capacity * 0.4)), bot.capacity)
	if rng:NextNumber() < 0.6 then bubble(bot, pick(SAY.board)) end
	if rng:NextNumber() < CFG.HELP_CHANCE then askHelp(bot) end
	while os.clock() - t < sec or load < goal do
		sendPose(bot, bot.cf, Vector3.new(0, 0, 0)) -- чтобы самолёт увидели и только что вошедшие
		if load < goal and os.clock() > nextLoad then
			nextLoad = os.clock() + 1.2
			load = load + 1
			plane:SetAttribute("Passengers", load)
		end
		if rng:NextNumber() < 0.04 then bubble(bot, pick(SAY.board)) end
		task.wait(1)
	end
	bot.load = load
end

local function parkIsland(bot)
	local plane = bot.plane
	if bot.load > 0 then
		bot.score = bot.score + bot.load
		bot.load = 0
		plane:SetAttribute("Passengers", 0)
		publish()
		announce(bot, string.format(pick(SAY.land), bot.score))
	end
	turnAround(bot, ISLE)
	local t, sec = os.clock(), wait_(CFG.WAIT_ISLAND)
	while os.clock() - t < sec do
		sendPose(bot, bot.cf, Vector3.new(0, 0, 0))
		task.wait(1)
	end
end

local isleBusy = {}
local function takeIsle()
	local free = {}
	for _, c in ipairs(isleSpots) do
		if not isleBusy[c] then table.insert(free, c) end
	end
	local c = #free > 0 and pick(free) or pick(isleSpots)
	isleBusy[c] = true
	return c
end

local function wanted() return math.min(#mainSpots, wantedRaw()) end

local function spotCF(c, rw)
	return CFrame.new(c.x, ground(c.x, c.z, rw.top), c.z) * CFrame.Angles(0, math.atan2(-(rw.x - c.x), 0), 0)
end

local function live(bot)
	place(bot, spotCF(bot.home, MAIN))
	local first = true
	while not bot.leaving do
		parkAirport(bot, first and rng:NextNumber(8, 70) or wait_(CFG.WAIT_AIRPORT))
		first = false
		local isle = takeIsle()
		fly(bot, MAIN, ISLE, isle)
		parkIsland(bot)
		fly(bot, ISLE, MAIN, bot.home)
		isleBusy[isle] = nil
	end
end

local function remove(bot)
	if bot.talk then bot.talk:Destroy() end
	if bot.card then bot.card:Destroy() end
	if bot.walker then bot.walker:Destroy() end
	if bot.rig then bot.rig:Destroy() end
	roster[bot.id] = nil
	if bot.plane then bot.plane:Destroy() end
	bot.home.used = nil
	for i, b in ipairs(bots) do
		if b == bot then table.remove(bots, i) break end
	end
end

local function add()
	local used = {}
	for _, b in ipairs(bots) do used[b.id] = true end
	local id = 1
	while used[id] do id = id + 1 end
	local home = nil
	for _, c in ipairs(mainSpots) do
		if not c.used then home = c break end
	end
	if not home then return end
	home.used = true
	local who = roster[id] or enlist(id)
	local bot = { id = id, name = who.name, rig = who.rig, card = who.card, score = 0, load = 0, home = home }
	bot.plane = makePlane(bot)
	bot.cf = spotCF(home, MAIN)
	bot.plane:PivotTo(bot.cf)
	bot.plane.Parent = flights
	table.insert(bots, bot)
	task.spawn(function()
		local ok, err = xpcall(live, debug.traceback, bot)
		if not ok then warn("BotPilots: " .. bot.name .. " сломался: " .. tostring(err)) end
		remove(bot)
	end)
end

---------------------------------------------------------------- АМБИЕНТ: самолёты взлетают/садятся как NPC-машины на дорогах
-- Не участвуют в гонке: декоративный трафик. Persistent + урезанные детали — не пропадают.
local function startAmbientAir()
	if #templates == 0 then
		warn("BotPilots: ambient air — нет шаблонов")
		return
	end
	local folder = workspace:FindFirstChild("AmbientAir") or Instance.new("Folder")
	folder.Name = "AmbientAir"
	folder.Parent = workspace
	for _, c in ipairs(folder:GetChildren()) do c:Destroy() end

	-- маршруты ближе к игроку: главная ВПП + круг над аэропортом (военная далеко — опционально)
	local circuits = {
		{ name = "MainRW", x = MAIN.x, z0 = -700, z1 = 700, yCruise = 160, top = MAIN.top },
		{ name = "MainRW2", x = MAIN.x - 50, z0 = 700, z1 = -700, yCruise = 190, top = MAIN.top },
		{ name = "ApronLoop", x = MAIN.x + 180, z0 = -200, z1 = 400, yCruise = 140, top = MAIN.top },
	}

	local function slimPlane(plane, maxParts)
		local parts = {}
		for _, d in ipairs(plane:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "Root" and d.Name ~= "Core" then
				local vol = d.Size.X * d.Size.Y * d.Size.Z
				table.insert(parts, { d = d, vol = vol })
			end
		end
		table.sort(parts, function(a, b) return a.vol > b.vol end)
		for i = maxParts + 1, #parts do
			parts[i].d:Destroy()
		end
	end

	local function makeGhost(tmpl)
		local plane = tmpl:Clone()
		plane.Name = "Ambient_" .. tmpl.Name
		plane:SetAttribute("IsBot", true)
		plane:SetAttribute("FCBot", true)
		plane:SetAttribute("IsAmbient", true)
		plane:SetAttribute("State", "В ВОЗДУХЕ")
		plane:SetAttribute("EngineOn", true)
		plane:SetAttribute("Passengers", 0)
		plane:SetAttribute("Capacity", 0)
		local root = plane:FindFirstChild("Root")
		if root then plane.PrimaryPart = root end
		for _, d in ipairs(plane:GetDescendants()) do
			if d:IsA("Seat") or d:IsA("VehicleSeat") or d:IsA("ProximityPrompt")
				or d:IsA("Sound") or d:IsA("LuaSourceContainer") or d:IsA("Humanoid")
				or d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanTouch = false
				d.CastShadow = false
				d.CanQuery = (d.Name == "Root" or d.Name == "Core")
				-- не прячем: ambient не идёт через FlyCrashVisuals/Pose
				if d.Transparency >= 1 and d.Name ~= "Root" and d.Name ~= "Core" then
					d.Transparency = 0.15
				end
			end
		end
		slimPlane(plane, CFG.AMBIENT_MAX_PARTS)
		markPersistent(plane)
		return plane
	end

	local function flyCircuit(plane, circ, lane)
		local dir = circ.z1 >= circ.z0 and 1 or -1
		local zA, zB = circ.z0, circ.z1
		local x = circ.x + (lane or 0)
		local gy0 = ground(x, zA, circ.top)
		local gy1 = ground(x, zB, circ.top)
		local pts = {
			{ x = x + 90, y = gy0 + 2, z = zA - dir * 40 },
			{ x = x, y = gy0 + 2, z = zA },
			{ x = x, y = gy0 + 2, z = zA + dir * 180 },
			{ x = x, y = circ.yCruise, z = zA + dir * 500 },
			{ x = x + lane * 30, y = circ.yCruise + 20, z = (zA + zB) / 2 },
			{ x = x, y = circ.yCruise, z = zB - dir * 500 },
			{ x = x, y = gy1 + 2, z = zB - dir * 160 },
			{ x = x, y = gy1 + 2, z = zB },
			{ x = x + 70, y = gy1 + 2, z = zB + dir * 30 },
		}
		local speed = rng:NextNumber(110, 150)
		while plane.Parent do
			for i = 1, #pts - 1 do
				if not plane.Parent then return end
				local a, b = pts[i], pts[i + 1]
				local dist = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2 + (b.z - a.z) ^ 2)
				local steps = math.max(8, math.ceil(dist / (speed * CFG.POSE_STEP)))
				local airborne = (a.y + b.y) * 0.5 > circ.top + 20
				plane:SetAttribute("State", airborne and "В ВОЗДУХЕ" or "НА ЗЕМЛЕ")
				plane:SetAttribute("EngineOn", true)
				for s = 0, steps do
					if not plane.Parent then return end
					local u = s / steps
					local x0 = a.x + (b.x - a.x) * u
					local y0 = a.y + (b.y - a.y) * u
					local z0 = a.z + (b.z - a.z) * u
					local look = Vector3.new(b.x - a.x, (b.y - a.y) * 0.35, b.z - a.z)
					if look.Magnitude < 0.1 then look = Vector3.new(0, 0, dir) end
					plane:PivotTo(CFrame.lookAt(Vector3.new(x0, y0, z0), Vector3.new(x0, y0, z0) + look.Unit))
					plane:SetAttribute("Speed", speed)
					plane:SetAttribute("Altitude", math.max(0, y0 - circ.top))
					task.wait(CFG.POSE_STEP)
				end
			end
			plane:SetAttribute("EngineOn", false)
			plane:SetAttribute("State", "НА ЗЕМЛЕ")
			task.wait(rng:NextNumber(4, 10))
			plane:SetAttribute("EngineOn", true)
		end
	end

	local n = math.min(CFG.AMBIENT_MAX, #templates)
	for i = 1, n do
		local circ = circuits[((i - 1) % #circuits) + 1]
		local tmpl = templates[((i - 1) % #templates) + 1]
		local plane = makeGhost(tmpl)
		plane.Parent = folder
		local lane = (i % 3) - 1
		task.spawn(function()
			local ok, err = pcall(flyCircuit, plane, circ, lane * 12)
			if not ok then warn("BotPilots: ambient: " .. tostring(err)) end
		end)
		task.wait(0.4)
	end
	print(("BotPilots: ambient air %d самолётов (Persistent, ВПП)"):format(n))
end

-- стриминг + Persistent для ангара/рейсов: мир грузится ближе, самолёты не исчезают
local function enableStreamingOpt()
	pcall(function()
		workspace.StreamingEnabled = true
		workspace.StreamingMinRadius = 128
		workspace.StreamingTargetRadius = 768
	end)
	local hangarWS = workspace:FindFirstChild("Hangar")
	if hangarWS then
		for _, m in ipairs(hangarWS:GetChildren()) do
			if m:IsA("Model") then markPersistent(m) end
		end
	end
	local fl = workspace:FindFirstChild("Flights")
	if fl then
		for _, m in ipairs(fl:GetChildren()) do
			if m:IsA("Model") then markPersistent(m) end
		end
		fl.ChildAdded:Connect(function(ch)
			if ch:IsA("Model") then markPersistent(ch) end
		end)
	end
	print("BotPilots: StreamingEnabled + Persistent Hangar/Flights/Ambient")
end

---------------------------------------------------------------- СТАРТ
print(("BotPilots: моделей самолётов %d, стоянок %d + %d"):format(#templates, #mainSpots, #isleSpots))
enableStreamingOpt()
while not lobbyDone do task.wait(0.2) end
for _ = 1, wanted() do
	add()
	task.wait(0.15)
end
task.spawn(startAmbientAir)
while true do
	publish()
	local active, last = 0, nil
	for _, b in ipairs(bots) do
		if not b.leaving then active, last = active + 1, b end
	end
	if active > wanted() and last then
		last.leaving = true -- улетит последним рейсом и исчезнет на стоянке
	elseif active < wanted() then
		add()
	end
	task.wait(3)
end
