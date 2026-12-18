-- BotPilots: боты-пилоты для «Последний рейс»
-- Куда: ServerScriptService -> Script с именем BotPilots. Остальные скрипты игры менять не нужно.
-- Лобби: зал-ангар с тремя площадками (2/4/6). Игрок встаёт на площадку, экипаж добирается, все вылетают.
-- Пилоты на стоянках сразу в кабинах, летают аэропорт -> остров -> аэропорт.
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
	LOBBY_WALK = { 14, 18 },  -- скорость ходьбы ботов к площадкам
	LOBBY_RUN = { 20, 24 },   -- иногда бегут
	NAME_DISTANCE = 300,      -- с какого расстояния виден ник над самолётом
	HELP_CHANCE = 0.25,       -- как часто пилот просит помощи на стоянке
	HELP_TIME = 25,           -- сколько секунд ждёт помощи
	HELP_PAUSE = 90,          -- пауза между просьбами (на весь сервер)
	HELP_REWARD = 50,         -- сколько денег получает спаситель
	POSE_STEP = 1 / 12,
	STEAL_PRESSES = 12,       -- сколько раз нажать, чтобы угнать самолёт бота
	STEAL_DECAY = 1.5,        -- сколько нажатий «забывается» за секунду: жать надо часто
	RESPAWN = 8,              -- через сколько секунд разбившийся бот вернётся на стоянку
	AMBIENT_MAX = 3,          -- декоративный трафик: мало копий, но всегда видны
	AMBIENT_MAX_PARTS = 120,  -- упрощённые ambient-модели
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
-- x, z — середина полосы; ux, uz — вдоль неё; half — половина длины; lane — сдвиг полосы взлёта/посадки
local MAIN = { x = 0, z = 0, ux = 0, uz = 1, half = 1200, top = 0.4, lane = 30 }
-- остров WorldBuilder разворачивает: его полоса идёт вдоль X
local ISLE = { x = 4900, z = 0, ux = 1, uz = 0, half = 700, top = 4.4, lane = 25 }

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

-- Полосы разделены пополам: из кабины взлёт всегда по ЛЕВОЙ половине, посадка — по ПРАВОЙ.
-- d — куда смотрит нос вдоль полосы (-1 или 1), side: -1 левая половина, 1 правая, 0 середина.
-- along — место вдоль полосы от её середины
local function onLane(rw, along, d, side)
	local hx, hz = rw.ux * d, rw.uz * d
	return rw.x + rw.ux * along - hz * rw.lane * side, rw.z + rw.uz * along + hx * rw.lane * side
end
local function alongOf(rw, x, z) return (x - rw.x) * rw.ux + (z - rw.z) * rw.uz end

-- скорости бота в studs/с из тех же характеристик, что у игрока: цифры на приборах совпадают
local function speedsOf(plane, kmh)
	local top = math.max(45, math.min(170, (plane:GetAttribute("FCTopSpeed") or 400) / kmh))
	return { cruise = top * 0.85, lift = top * 0.4, land = top * 0.42, accel = top * 0.2 }
end

local finishRoute
-- ground(x, z, top) — высота земли рядом с полосой; terrain(x, z) — высота рельефа под полётом
local function buildRoute(a, rwA, b, rwB, lane, ground, terrain, perf)
	local aa, ba = alongOf(rwA, a.x, a.z), alongOf(rwB, b.x, b.z)
	local d = (aa + rwA.half > 420) and -1 or 1       -- куда взлетаем
	local e = rwB.ux > 0.5 and 1 or -1                -- на остров садимся с материка, дома — в сторону -Z
	local t = math.max(e * ba - 330, 60 - rwB.half)   -- касание, считая по ходу посадки
	local pts = { { a.x, a.z } }
	local function add(x, z) pts[#pts + 1] = { x, z } end
	local lx, lz = onLane(rwA, aa, d, -1)
	add(a.x + (lx - a.x) * 0.6, a.z + (lz - a.z) * 0.6)
	for _, k in ipairs({ 50, 140, 300, 900 }) do add(onLane(rwA, aa + d * k, d, -1)) end -- 300: отрыв, точка 5
	-- выход из аэропорта и вход к другому: вбок в ту сторону, где вторая точка
	local ex, ez = onLane(rwA, aa + d * 1900, d, -1)
	local fx, fz = onLane(rwB, e * (t - 1950), e, 1)
	local function toward(rw, x, z, tx, tz)
		local px, pz = -rw.uz, rw.ux
		local s = sgn((tx - x) * px + (tz - z) * pz)
		return px * s, pz * s
	end
	local sx, sz = toward(rwA, ex, ez, fx, fz)
	local qx, qz = toward(rwB, fx, fz, ex, ez)
	local x, z = onLane(rwA, aa + d * 1450, d, -1)
	add(x + sx * 230, z + sz * 230)
	add(ex + sx * 800, ez + sz * 800)
	local ix, iz = fx + qx * 800, fz + qz * 800
	add((ex + sx * 800 + ix) / 2, (ez + sz * 800 + iz) / 2 + (lane - 4) * 45)
	add(ix, iz)
	x, z = onLane(rwB, e * (t - 1450), e, 1)
	add(x + qx * 230, z + qz * 230)
	add(onLane(rwB, e * (t - 800), e, 1))
	add(onLane(rwB, e * t, e, 1))                       -- 13: касание
	local rx, rz = onLane(rwB, ba - e * 60, e, 1)
	add(rx, rz)
	rx, rz = onLane(rwB, ba, e, 1)
	add(rx + (b.x - rx) * 0.4, rz + (b.z - rz) * 0.4)
	add(b.x, b.z)
	return finishRoute(pts, 5, 13, rwA.top, rwB.top, 240 + lane * 16, d, ground, terrain, perf)
end

-- по точкам строит гладкий путь с высотой и скоростью; LIFT и TOUCH — номера точек отрыва и касания
finishRoute = function(pts, LIFT, TOUCH, topA, topB, cruise, d, ground, terrain, perf)
	local n = #pts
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
		local last, b = r[#r], pts[n]
		s = s + math.sqrt((b[1] - last.x) ^ 2 + (b[2] - last.z) ^ 2)
		r[#r + 1] = { x = b[1], z = b[2], s = s }
		knot[n] = #r
	end
	local iL, iT = knot[LIFT], knot[TOUCH]
	local sL, sT = r[iL].s, r[iT].s

	-- высота: земля, плавный набор, эшелон, плавное снижение
	local yA = ground(r[iL].x, r[iL].z, topA)
	local yB = ground(r[iT].x, r[iT].z, topB)
	for i, q in ipairs(r) do
		if i <= iL then
			q.y = ground(q.x, q.z, topA)
		elseif i >= iT then
			q.y = ground(q.x, q.z, topB)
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
	local s3, sStop = r[knot[3]].s, r[knot[TOUCH + 1]].s
	for _, q in ipairs(r) do
		if q.s < s3 or q.s > sStop then q.v = 13
		elseif q.s < sL then q.v = perf.lift * 1.15
		elseif q.s < sT - 900 then q.v = perf.cruise
		else q.v = perf.land end
	end
	r[1].v, r[#r].v = 0, 0
	for i = 2, #r do
		r[i].v = math.min(r[i].v, math.sqrt(r[i - 1].v ^ 2 + 2 * perf.accel * (r[i].s - r[i - 1].s)))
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
-- про зомби говорим, только когда они включены
local function calm(text)
	return Net:GetAttribute("EnemyMode") ~= "zombies" and (string.find(text, "омби", 1, true) or string.find(text, "рда ", 1, true)) ~= nil
end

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
	-- те же причёски и одежда — прохожим (OutbreakServer): 26 случайных сочетаний
	local box = Instance.new("Folder")
	box.Name = "CivLooks"
	local tones = { { 255, 220, 190 }, { 240, 200, 160 }, { 225, 175, 135 }, { 180, 130, 95 }, { 125, 88, 62 } }
	local function any(slot) return looks[slot][math.random(#looks[slot])] end
	for i = 1, 26 do
		local s = tones[math.random(#tones)]
		local skin = Color3.fromRGB(s[1], s[2], s[3])
		local d = Instance.new("HumanoidDescription")
		d.Name = "Look" .. i
		d.HeadColor, d.LeftArmColor, d.RightArmColor = skin, skin, skin
		d.TorsoColor = Color3.fromHSV(math.random(), 0.35 + math.random() * 0.5, 0.45 + math.random() * 0.5)
		d.LeftLegColor = Color3.fromHSV(math.random(), 0.3, 0.2 + math.random() * 0.4)
		d.RightLegColor = d.LeftLegColor
		d.HeightScale = 0.9 + math.random() * 0.15 -- высокие и низкие, худые и крепкие
		d.WidthScale = 0.75 + math.random() * 0.25
		d.DepthScale = d.WidthScale
		d.HeadScale = 0.95 + math.random() * 0.05
		if #looks.hat > 0 and math.random() < 0.15 then
			d.HatAccessory = tostring(any("hat"))
		elseif #looks.hair > 0 and math.random() < 0.94 then
			d.HairAccessory = tostring(any("hair"))
		end
		if #looks.shirt > 0 and math.random() < 0.8 then d.Shirt = any("shirt") end -- остальные в одноцветном
		if #looks.pants > 0 and math.random() < 0.8 then d.Pants = any("pants") end
		d.Parent = box
	end
	box.Parent = ServerStorage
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

---------------------------------------------------------------- ЛОББИ: зал-ангар с тремя площадками
local function wantedRaw()
	local n = CFG.BOTS_MAX + 1 - #Players:GetPlayers()
	return math.max(CFG.BOTS_MIN, math.min(CFG.BOTS_MAX, n))
end
for i = #NAMES, 2, -1 do -- каждый раз другой порядок
	local j = rng:NextInteger(1, i)
	NAMES[i], NAMES[j] = NAMES[j], NAMES[i]
end
local lookSeed = rng:NextInteger(0, 50)
local roster = {} -- [id] = { name, rig }
local lobbyDone = false
local function markPersistent(inst)
	pcall(function()
		if inst:IsA("Model") then inst.ModelStreamingMode = Enum.ModelStreamingMode.Persistent end
	end)
end
local function enlist(id)
	local r = { name = NAMES[(id - 1) % #NAMES + 1] }
	r.rig = makeRig(r.name, id + lookSeed, false)
	roster[id] = r
	return r
end

-- Зал стоит глубоко под аэропортом: снаружи его не видно, а за окнами построен свой вид.
local HALL = Vector3.new(0, -300, 0) -- центр пола
local PADS = {
	{ cap = 2, idle = 1, x = -40, color = Color3.fromRGB(150, 215, 60) },
	{ cap = 4, idle = 2, x = 0, color = Color3.fromRGB(70, 205, 235) },
	{ cap = 6, idle = 0, x = 40, color = Color3.fromRGB(255, 170, 40) },
}
local PAD_Z, PAD_W, PAD_D = -24, 30, 22

local function buildHall()
	local lobbyBots = Instance.new("Folder")
	lobbyBots.Name = "LobbyBots"
	lobbyBots.Parent = workspace
	-- зал уже лежит в файле места (Workspace/LobbyHall) — берём его как есть
	local old = workspace:FindFirstChild("LobbyHall")
	if old then
		local pads = {}
		for i, spec in ipairs(PADS) do
			local board = old:FindFirstChild("PadSign" .. i, true)
			local label = board and board:FindFirstChildWhichIsA("TextLabel", true)
			if label then
				pads[i] = { cap = spec.cap, idle = spec.idle, center = HALL + Vector3.new(spec.x, 0, PAD_Z), label = label }
			end
		end
		if #pads == #PADS then
			print("BotPilots: зал-лобби взят из места")
			return pads, lobbyBots
		end
		old:Destroy()
	end
	warn("BotPilots: зала нет в месте, строю его скриптом")
	-- папка, а не модель: сборщики самолётов и машин перебирают модели в Workspace и могли бы забрать зал
	local holder = Instance.new("Folder")
	holder.Name = "LobbyHall"
	local hall = Instance.new("Model")
	hall.Name = "Zal"
	hall.Parent = holder
	local rgb = Color3.fromRGB
	local BLUE, STEEL, ORANGE, CREAM = rgb(52, 78, 122), rgb(70, 78, 98), rgb(240, 120, 40), rgb(236, 222, 196)
	local WALL, FLOOR, DARK = rgb(104, 136, 134), rgb(112, 112, 120), rgb(34, 38, 48)
	local M = Enum.Material
	local function box(size, at, color, mat, rot, solid)
		local p = Instance.new("Part")
		p.Name = "ZalPart"
		p.Size = size
		p.CFrame = CFrame.new(HALL + at) * (rot or CFrame.new())
		p.Color = color
		p.Material = mat or M.SmoothPlastic
		p.Anchored = true
		p.CanCollide = solid == true
		p.CanQuery = solid == true
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = hall
		return p
	end
	local function v(x, y, z) return Vector3.new(x, y, z) end
	local function rad(x, y, z) return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z)) end
	local function cyl(h, d, at, color, mat, rot)
		local p = box(v(h, d, d), at, color, mat, rot or rad(0, 0, 90))
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local function ball(d, at, color, mat)
		local p = box(v(d, d, d), at, color, mat)
		p.Shape = Enum.PartType.Ball
		return p
	end
	local function light(p, range, power, color)
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Color, l.Shadows = range, power, color or rgb(255, 214, 160), false
		l.Parent = p
	end
	-- надпись на стороне детали, повёрнутой в зал (+Z)
	local function sign(p, str, color, font)
		local g = Instance.new("SurfaceGui")
		g.Face = Enum.NormalId.Back
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 24
		g.LightInfluence = 0
		g.Parent = p
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.Font = font or Enum.Font.GothamBlack
		l.TextScaled = true
		l.TextColor3 = color
		l.Text = str
		l.Parent = g
		return l
	end

	-- коробка: пол, стены, низ и верх окна
	box(v(140, 2, 100), v(0, -1, 0), FLOOR, M.Concrete, nil, true)
	for _, s in ipairs({ -1, 1 }) do
		box(v(2, 36, 100), v(s * 67, 18, 0), WALL, M.Metal, nil, true)
		box(v(0.4, 1.6, 100), v(s * 65.8, 12.2, 0), CREAM)
		box(v(0.4, 1.6, 100), v(s * 65.8, 10.4, 0), ORANGE)
	end
	box(v(140, 44, 2), v(0, 22, 49), WALL, M.Metal, nil, true)
	box(v(136, 15, 2), v(0, 7.5, -45), WALL, M.Metal, nil, true)
	box(v(136, 14, 2), v(0, 36, -45), WALL, M.Metal)
	box(v(136, 1.6, 0.4), v(0, 12.2, -43.8), CREAM)
	box(v(136, 1.6, 0.4), v(0, 10.4, -43.8), ORANGE)
	box(v(132, 40, 0.5), v(0, 20, -44.2), WALL, M.SmoothPlastic, nil, true).Transparency = 1 -- стекло-преграда
	-- крыша двумя скатами
	for _, s in ipairs({ -1, 1 }) do
		box(v(74, 1, 100), v(s * 34, 39.5, 0), rgb(88, 112, 116), M.Metal, rad(0, 0, -s * 9))
	end

	-- колонны и фермы
	for _, z in ipairs({ -43, -8, 24 }) do
		for _, s in ipairs({ -1, 1 }) do
			box(v(3, 36, 3), v(s * 64, 18, z), STEEL, M.Metal, nil, true)
			box(v(4.4, 5, 4.4), v(s * 64, 2.5, z), STEEL, M.Metal)
			box(v(3.6, 7, 3.6), v(s * 64, 8, z), ORANGE, M.Metal)
			box(v(4.4, 4, 4.4), v(s * 63.6, 31, z), ORANGE, M.Metal)
			box(v(66, 1.6, 1.8), v(s * 32.5, 37.4, z), BLUE, M.Metal, rad(0, 0, -s * 9))
			for k = 0, 4 do
				box(v(9.5, 0.9, 1), v(s * (10 + k * 12), 35 - k * 0.5, z), BLUE, M.Metal, rad(0, 0, (k % 2 == 0) and 38 or -38))
			end
		end
		box(v(128, 1.4, 1.8), v(0, 32.4, z), BLUE, M.Metal)
		box(v(5, 5, 2.2), v(0, 35.5, z), ORANGE, M.Metal)
	end
	for _, x in ipairs({ -32, 32 }) do box(v(1.8, 1.8, 96), v(x, 33.5, 0), BLUE, M.Metal) end

	-- окна: рама и свой закат за стеклом
	for _, x in ipairs({ -22, 22 }) do
		box(v(3, 19, 1.6), v(x, 23.5, -43.6), STEEL, M.Metal)
		box(v(3.8, 3, 2), v(x, 14.6, -43.4), ORANGE, M.Metal)
	end
	for x = -60, 60, 6.667 do box(v(0.4, 15, 0.5), v(x, 22.2, -44.4), BLUE, M.Metal) end
	for _, y in ipairs({ 15.2, 22.4, 29.4 }) do box(v(132, 0.6, 0.6), v(0, y, -44.4), BLUE, M.Metal) end
	-- за окнами всё приподнято: из зала смотрят снизу вверх
	local UP = 12.5
	local SKY = { rgb(255, 196, 120), rgb(255, 206, 146), rgb(252, 214, 178), rgb(222, 212, 206), rgb(184, 206, 224), rgb(150, 192, 228), rgb(122, 176, 222) }
	for i, c in ipairs(SKY) do box(v(260, 8, 1), v(0, UP + i * 7, -130), c, M.Neon) end
	box(v(260, 1, 86), v(0, UP + 4.5, -88), rgb(150, 138, 130), M.Concrete) -- перрон
	box(v(260, 0.2, 14), v(0, UP + 5.1, -118), rgb(112, 146, 74), M.Grass)
	ball(13, v(54, UP + 14, -127), rgb(255, 238, 170), M.Neon)
	for i = 0, 12 do
		local h = 3 + (i * 37 % 5)
		box(v(20, h, 4), v(-120 + i * 20, UP + 5 + h / 2, -126), rgb(120, 132, 112), M.SmoothPlastic)
	end
	for _, c in ipairs({ { -44, 34, 22 }, { -38, 36, 12 }, { -4, 31, 26 }, { 6, 33, 14 }, { 36, 37, 20 } }) do
		box(v(c[3], 2, 1), v(c[1], UP + c[2] - 6, -128), rgb(255, 232, 214), M.Neon).Transparency = 0.25
	end
	-- самолёт на перроне
	local AX, AY, AZ = 10, UP + 11, -82
	cyl(30, 6, v(AX, AY, AZ), rgb(245, 240, 230), nil, CFrame.new())
	ball(6, v(AX - 15, AY, AZ), rgb(245, 240, 230))
	box(v(31, 0.9, 0.3), v(AX, AY - 0.6, AZ + 3), ORANGE)
	for i = 0, 8 do box(v(1.1, 1.1, 0.3), v(AX - 9 + i * 2.5, AY + 0.9, AZ + 2.9), rgb(60, 84, 110)) end
	box(v(6, 8, 0.8), v(AX + 14.5, AY + 6, AZ), ORANGE, nil, rad(0, 0, -24))
	box(v(5, 0.6, 14), v(AX + 14, AY + 2, AZ), rgb(236, 226, 210))
	box(v(7, 0.7, 40), v(AX - 1, AY - 1, AZ), rgb(236, 226, 210))
	for _, s in ipairs({ -1, 1 }) do
		cyl(7, 2.6, v(AX - 5, AY - 0.6, AZ + s * 10), ORANGE, nil, CFrame.new())
		for k = 0, 2 do box(v(0.3, 9, 0.7), v(AX - 8.8, AY - 0.6, AZ + s * 10), DARK, nil, rad(k * 60, 0, 0)) end
		cyl(1, 2.6, v(AX, UP + 6.4, AZ + s * 5), DARK, nil, rad(0, 90, 0))
	end
	-- ветроуказатель
	box(v(0.5, 15, 0.5), v(-44, UP + 10, -78), rgb(230, 230, 230))
	for i = 0, 3 do
		cyl(2, 3 - i * 0.4, v(-42.6 + i * 2, UP + 16.5, -78), i % 2 == 0 and ORANGE or rgb(255, 255, 255), nil, CFrame.new())
	end

	-- лампы под потолком
	for _, x in ipairs({ -44, 0, 44 }) do
		for _, z in ipairs({ -22, 14 }) do
			if x ~= 0 or z < 0 then -- передняя средняя лампа закрывала бы вид
				box(v(0.3, 6, 0.3), v(x, 32, z), DARK)
				cyl(2.2, 6.5, v(x, 28.4, z), DARK, M.Metal)
				light(cyl(0.5, 5.4, v(x, 27.1, z), rgb(255, 226, 170), M.Neon), 60, 2)
			end
		end
	end
	light(box(v(1, 1, 1), v(0, 22, -38), CREAM, M.SmoothPlastic), 55, 0.9, rgb(255, 190, 130))
	-- трубы вентиляции
	for _, s in ipairs({ -1, 1 }) do
		cyl(60, 6, v(s * 58, 28, -14), rgb(150, 158, 170), M.Metal, rad(0, 90, 0))
		for k = 0, 4 do box(v(4.6, 0.4, 0.3), v(s * 58, 26.8 + k * 0.7, 16.2), DARK) end
	end
	-- солнечные пятна на полу
	for _, q in ipairs({ { -48, 4 }, { -30, 12 }, { 26, 6 }, { 44, 14 } }) do
		for a = 0, 2 do
			box(v(5, 0.04, 15), v(q[1] + a * 6, 0.06, q[2]), rgb(255, 176, 96), M.Neon, rad(0, -28, 0)).Transparency = 0.72
		end
	end

	-- площадки с табло
	local pads = {}
	for i, spec in ipairs(PADS) do
		local c = v(spec.x, 0, PAD_Z)
		for _, s in ipairs({ -1, 1 }) do
			box(v(PAD_W, 0.7, 1.6), c + v(0, 0.35, s * PAD_D / 2), spec.color, M.SmoothPlastic)
			box(v(1.6, 0.7, PAD_D), c + v(s * PAD_W / 2, 0.35, 0), spec.color, M.SmoothPlastic)
			box(v(PAD_W - 2, 0.1, 0.3), c + v(0, 0.72, s * PAD_D / 2), spec.color, M.Neon)
			box(v(0.3, 0.1, PAD_D - 2), c + v(s * PAD_W / 2, 0.72, 0), spec.color, M.Neon)
			for _, t in ipairs({ -1, 1 }) do
				light(cyl(0.3, 2, c + v(s * (PAD_W / 2 - 3), 0.2, t * (PAD_D / 2 - 3)), rgb(255, 224, 160), M.Neon), 10, 1.2)
			end
		end
		box(v(PAD_W - 2, 0.06, PAD_D - 2), c + v(0, 0.05, 0), rgb(94, 96, 106), M.Concrete)
		local board = box(v(17, 7, 1), v(spec.x, 8, -42.6), DARK)
		board.Name = "PadSign" .. i
		box(v(18, 8, 0.6), v(spec.x, 8, -43.2), rgb(58, 64, 78), M.Metal)
		for _, s in ipairs({ -1, 1 }) do box(v(1.6, 5, 1.6), v(spec.x + s * 9.4, 8, -42.6), ORANGE, M.Metal) end
		light(box(v(11, 0.6, 0.8), v(spec.x, 12.4, -42.2), rgb(255, 214, 140), M.Neon), 16, 1.4)
		pads[i] = { cap = spec.cap, idle = spec.idle, center = HALL + c, label = sign(board, "0/" .. spec.cap, rgb(255, 255, 255)) }
	end
	local logo = box(v(19, 4, 0.3), v(-20, 8, -43.8), WALL, M.Metal)
	logo.Transparency = 1
	sign(logo, "Welcome to Serbia", rgb(38, 56, 92), Enum.Font.GothamBlack)
	for k = 0, 6 do -- оранжевый росчерк под названием
		box(v(2.8, 0.45, 0.2), v(-28 + k * 2.5, 5.2 + k * k * 0.05, -43.75), ORANGE, nil, rad(0, 0, 1 + k * 3))
	end

	-- линии на полу от места старта к площадкам
	box(v(0.7, 0.05, 28), v(0, 0.04, 1), rgb(240, 240, 240))
	box(v(0.7, 0.05, 2.6), v(0, 0.04, -11.8), rgb(240, 240, 240))
	for _, s in ipairs({ -1, 1 }) do
		box(v(28, 0.05, 0.7), v(s * 20, 0.04, -7), rgb(240, 240, 240))
		for k = 0, 5 do -- скругления, как на схеме
			local a = math.rad(7.5 + k * 15)
			box(v(0.7, 0.05, 1.8), v(s * (34 + 6 * math.sin(a)), 0.04, -13 + 6 * math.cos(a)), rgb(240, 240, 240), nil, CFrame.Angles(0, s * (math.pi / 2 + a), 0))
			box(v(0.7, 0.05, 1.8), v(s * (6 - 6 * math.sin(a)), 0.04, -1 - 6 * math.cos(a)), rgb(240, 240, 240), nil, CFrame.Angles(0, s * (math.pi / 2 + a), 0))
		end
	end
	-- плита, где появляется игрок
	box(v(14, 0.3, 14), v(0, 0.1, 24), rgb(150, 152, 160), M.DiamondPlate)
	cyl(0.1, 11, v(0, 0.3, 24), rgb(235, 235, 240))
	cyl(0.12, 10, v(0, 0.31, 24), rgb(140, 142, 150))
	box(v(1.1, 0.1, 7.4), v(0, 0.4, 24), rgb(245, 245, 245))
	box(v(7.4, 0.1, 1.2), v(0, 0.4, 23.6), rgb(245, 245, 245))
	box(v(3, 0.1, 0.8), v(0, 0.4, 27), rgb(245, 245, 245))
	for _, a in ipairs({ -1, 1 }) do
		for _, b in ipairs({ -1, 1 }) do cyl(0.2, 1.2, v(a * 6, 0.35, 24 + b * 6), rgb(190, 192, 200), M.Metal) end
	end

	-- реквизит: ящики, тележка с багажом, инструменты, столб с полосами
	local WOOD = rgb(168, 112, 66)
	for _, c in ipairs({ { -58, 3, -34, 7, 6 }, { -51, 2.5, -35, 6, 5 }, { -56, 8, -34.5, 5, 4 } }) do
		box(v(c[4], c[5], c[4]), v(c[1], c[2], c[3]), WOOD, M.WoodPlanks, nil, true)
		box(v(c[4] + 0.2, 0.6, c[4] + 0.2), v(c[1], c[2] + c[5] / 2 - 0.3, c[3]), rgb(122, 78, 44), M.Wood)
	end
	box(v(11, 0.8, 7), v(-52, 2, 2), rgb(245, 190, 50), M.Metal, nil, true)
	box(v(0.6, 8, 0.6), v(-57, 6, -1), rgb(245, 190, 50), M.Metal)
	box(v(0.6, 8, 0.6), v(-57, 6, 5), rgb(245, 190, 50), M.Metal)
	box(v(0.6, 0.6, 6.6), v(-57, 10, 2), rgb(245, 190, 50), M.Metal)
	for _, a in ipairs({ -4, 4 }) do
		for _, b in ipairs({ -2.8, 2.8 }) do cyl(0.8, 2, v(-52 + a, 1, 2 + b), DARK, M.SmoothPlastic, rad(0, 90, 0)) end
	end
	box(v(4, 6, 3), v(-53.6, 5.4, 0.6), rgb(34, 122, 142), nil, nil, true)
	box(v(4.4, 4.6, 3), v(-49.4, 4.7, 3.2), ORANGE, nil, nil, true)
	box(v(1.6, 0.8, 0.5), v(-53.6, 8.8, 0.6), DARK)
	box(v(1.6, 0.8, 0.5), v(-49.4, 7.4, 3.2), DARK)
	box(v(8, 7, 5), v(58, 4.5, -32), rgb(196, 44, 40), M.Metal, nil, true)
	for k = 0, 3 do box(v(7, 0.3, 0.3), v(58, 2.4 + k * 1.5, -29.4), rgb(220, 220, 225), M.Metal) end
	ball(2.6, v(56, 8.6, -32), rgb(250, 196, 40))
	box(v(0.5, 3, 0.5), v(59.6, 9.4, -32), rgb(170, 176, 186), M.Metal, rad(0, 0, 15))
	for k = 0, 5 do
		box(v(3.5, 1.6, 3.5), v(61, 12 + k * 1.6, 24), k % 2 == 0 and rgb(250, 190, 30) or DARK)
	end

	markPersistent(hall)
	holder.Parent = workspace
	return pads, lobbyBots
end

local inLobby = {} -- [player] = true, пока игрок в зале
local preloadFor   -- задаётся ниже: подгрузка карты по частям
local wantGo = {}  -- кто нажал «В ИГРУ», пока карта ещё не готова
local function mapReady(p)
	if p:GetAttribute("FCMapReady") == true and workspace:GetAttribute("MapDone") then return true end
	return os.clock() - (p:GetAttribute("FCLobbySince") or 0) > 75 -- дольше не держим ни при каких условиях
end
local function leaveLobby(p)
	if not inLobby[p] then return end
	inLobby[p], wantGo[p] = nil, nil
	p:SetAttribute("FCLobbyText", nil)
	local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	local sp = workspace:FindFirstChild("Spawn") or workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if root then
		local at = (sp and sp.Position or Vector3.new(-330, 1, 330)) + Vector3.new(rng:NextNumber(-5, 5), 5, rng:NextNumber(-5, 5))
		root.Anchored = false
		p.Character:PivotTo(CFrame.new(at))
	end
	p:SetAttribute("FCInLobby", false) -- клиент по этому сигналу открывает ангар
end

local function enterLobby(p)
	if inLobby[p] or p:GetAttribute("FCInLobby") ~= nil then return end
	inLobby[p] = true
	p:SetAttribute("FCLobbySince", os.clock())
	p:SetAttribute("FCInLobby", true)
	p:SetAttribute("FCLobbyText", "Встань на площадку")
	local function seat(char)
		if not inLobby[p] then return end
		local root = char:WaitForChild("HumanoidRootPart", 15)
		if not root then return end
		task.wait(0.15) -- Roblox сам ставит персонажа на точку спавна, мы — после него
		if not inLobby[p] or not root.Parent then return end
		char:PivotTo(CFrame.new(HALL + Vector3.new(rng:NextNumber(-3, 3), 4, 24)))
		root.Anchored = true -- не провалиться, пока зал едет на устройство
		pcall(function() p:RequestStreamAroundAsync(HALL, 5) end)
		task.wait(0.4)
		if root.Parent then root.Anchored = false end
	end
	p.CharacterAdded:Connect(function(char) task.spawn(seat, char) end)
	if p.Character then task.spawn(seat, p.Character) end
	if preloadFor then preloadFor(p) end
end

local function startLobby()
	local pads, folder = buildHall()
	local go = Instance.new("RemoteEvent")
	go.Name = "LobbyGo"
	go.Parent = Net
	go.OnServerEvent:Connect(function(p)
		if inLobby[p] then wantGo[p] = true end
	end)
	Players.PlayerAdded:Connect(enterLobby)
	Players.PlayerRemoving:Connect(function(p) inLobby[p], wantGo[p] = nil, nil end)
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(enterLobby, p) end

	local walkers, templates_, nextIn, serial = {}, {}, 0, 0
	local function inside(pad, pos)
		return math.abs(pos.X - pad.center.X) < PAD_W / 2 and math.abs(pos.Z - pad.center.Z) < PAD_D / 2
			and math.abs(pos.Y - pad.center.Y) < 12
	end
	local function slot(pad)
		return pad.center + Vector3.new(rng:NextNumber(-PAD_W / 2 + 4, PAD_W / 2 - 4), 3, rng:NextNumber(-PAD_D / 2 + 4, PAD_D / 2 - 4))
	end
	local function drop(w)
		for i, x in ipairs(walkers) do
			if x == w then table.remove(walkers, i) break end
		end
		w.gone = true
		w.m:Destroy()
	end
	local function walkerLoop(w)
		local play = bindAnims(w.hum)
		play("idle")
		while not w.gone do
			local goal = w.goal
			if goal and (Vector3.new(goal.X, 0, goal.Z) - Vector3.new(w.root.Position.X, 0, w.root.Position.Z)).Magnitude > 2.5 then
				w.hum:MoveTo(goal)
				play("walk")
				task.wait(0.2)
			else
				play("idle")
				local r = rng:NextNumber()
				if r < 0.08 then
					play("jump")
					w.hum.Jump = true
					task.wait(0.7)
				elseif r < 0.16 and w.pad then
					w.goal = slot(w.pad) -- переминается с места на место
				end
				task.wait(0.5)
			end
		end
	end
	local function addWalker(pad)
		serial = serial + 1
		local n = (serial - 1) % #NAMES + 1
		for _, w in ipairs(walkers) do
			if w.name == NAMES[n] then return end
		end
		if templates_[n] == nil then templates_[n] = makeRig(NAMES[n], n + lookSeed, true) or false end
		if not templates_[n] then return end
		local m = templates_[n]:Clone()
		local w = { m = m, name = NAMES[n], pad = pad, hum = m:FindFirstChildOfClass("Humanoid"), root = m:FindFirstChild("HumanoidRootPart") }
		w.hum.WalkSpeed = rng:NextNumber(12, 16)
		m:PivotTo(CFrame.new(HALL + Vector3.new(rng:NextNumber(-8, 8), 4, rng:NextNumber(30, 38))))
		m.Parent = folder
		w.goal = slot(pad)
		table.insert(walkers, w)
		task.spawn(walkerLoop, w)
	end

	while true do
		task.wait(0.25)
		local someone = next(inLobby) ~= nil
		if not someone then
			while #walkers > 0 do drop(walkers[1]) end
		end
		for _, pad in ipairs(pads) do
			-- кто стоит на площадке; лишние сверх мест не считаются
			local people = {}
			for p in pairs(inLobby) do
				local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if root and inside(pad, root.Position) then table.insert(people, p) end
			end
			while #people > pad.cap do table.remove(people) end
			local here, coming = 0, 0
			for _, w in ipairs(walkers) do
				if w.pad == pad then
					coming = coming + 1
					if inside(pad, w.root.Position) then here = here + 1 end
				end
			end
			-- без живого игрока всегда остаётся свободное место; встал игрок — команда добирается
			local want = #people > 0 and pad.cap - #people or pad.idle
			if someone and coming < want and os.clock() > nextIn then
				nextIn = os.clock() + (#people > 0 and rng:NextNumber(0.5, 1.2) or rng:NextNumber(1.2, 3))
				addWalker(pad)
			elseif coming > want then
				for _, w in ipairs(walkers) do
					if w.pad == pad then drop(w) break end
				end
			end
			local n = math.min(pad.cap, #people + here)
			pad.label.Text = n .. "/" .. pad.cap

			if #people == 0 then
				pad.since, pad.go = nil, nil
			else
				pad.since = pad.since or os.clock()
				local ready = true
				for _, p in ipairs(people) do
					if not mapReady(p) then ready = false end
				end
				if ready and not pad.go and (n >= pad.cap or os.clock() - pad.since > 15) then pad.go = os.clock() + 4 end
				local left = pad.go and math.ceil(pad.go - os.clock())
				for _, p in ipairs(people) do
					p:SetAttribute("FCLobbyText", left and ("Вылет через " .. math.max(0, left)) or not ready and n >= pad.cap and "Экипаж готов. Готовим карту…" or ("Набираем экипаж: " .. n .. " из " .. pad.cap))
				end
				if left and left <= 0 then
					for _, p in ipairs(people) do leaveLobby(p) end
					for i = #walkers, 1, -1 do
						if walkers[i].pad == pad then drop(walkers[i]) end
					end
					pad.since, pad.go = nil, nil
				end
			end
		end
		for p in pairs(wantGo) do
			if mapReady(p) then leaveLobby(p) end
		end
		for p in pairs(inLobby) do
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local on = false
			for _, pad in ipairs(pads) do
				if root and inside(pad, root.Position) then on = true end
			end
			if wantGo[p] then
				p:SetAttribute("FCLobbyText", "Готовим карту…")
			elseif not on then
				p:SetAttribute("FCLobbyText", "Встань на площадку")
			end
			-- оказался не в зале (выбросило, провалился) — возвращаем на плиту
			if root and not root.Anchored and (root.Position - HALL).Magnitude > 130 and os.clock() - (inLobby[p] == true and 0 or inLobby[p]) > 1.5 then
				inLobby[p] = os.clock()
				p.Character:PivotTo(CFrame.new(HALL + Vector3.new(0, 4, 24)))
			end
		end
	end
end
task.spawn(function()
	local ok, err = xpcall(startLobby, debug.traceback)
	if not ok then
		warn("BotPilots: лобби сломалось, пускаю всех в игру: " .. tostring(err))
		for p in pairs(inLobby) do leaveLobby(p) end
		Players.PlayerAdded:Connect(function(p) p:SetAttribute("FCInLobby", false) end)
	end
end)
task.spawn(function()
	local ok, err = pcall(function()
		loadLooks()
		for id = 1, wantedRaw() do enlist(id) end
	end)
	if not ok then warn("BotPilots: пилоты: " .. tostring(err)) end
	lobbyDone = true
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
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.Name == name then
			local look = p.CFrame.LookVector
			local alongX = math.abs(look.X) > 0.7
			local hx, hz = (alongX and p.Size.Z or p.Size.X) / 2, (alongX and p.Size.X or p.Size.Z) / 2
			x0, x1 = math.min(x0, p.Position.X - hx), math.max(x1, p.Position.X + hx)
			z0, z1 = math.min(z0, p.Position.Z - hz), math.max(z1, p.Position.Z + hz)
			rw.top = p.Position.Y + p.Size.Y / 2
		end
	end
	if x0 > x1 then return end
	local alongX = x1 - x0 > z1 - z0
	rw.x, rw.z = (x0 + x1) / 2, (z0 + z1) / 2
	rw.ux, rw.uz = alongX and 1 or 0, alongX and 0 or 1
	rw.half = (alongX and x1 - x0 or z1 - z0) / 2
	rw.lane = (alongX and z1 - z0 or x1 - x0) / 4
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
for along = -240, 460, 100 do -- сторона полосы напротив терминала
	table.insert(isleCand, ISLE.ux > 0.5 and { x = ISLE.x + along, z = ISLE.z + 88 } or { x = ISLE.x - 88, z = ISLE.z + along })
end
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
	local tmpl = pick(templates)
	local plane = tmpl:Clone()
	bot.model, bot.livery = tmpl.Name, 1 -- по ним угонщик получит такой же самолёт
	plane.Name = bot.name
	plane:SetAttribute("IsBot", true)
	plane:SetAttribute("FCBot", true)
	plane:SetAttribute("FCOwnerName", bot.name)
	local root = plane:FindFirstChild("Root")
	plane.PrimaryPart = root
	local livers = Shared.LIVERIES
	if type(livers) == "table" and #livers > 0 then
		bot.livery = rng:NextInteger(1, #livers)
		pcall(Shared.applyLivery, plane, bot.livery)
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
	while not saver and not bot.crashed and os.clock() - t < CFG.HELP_TIME do task.wait(0.2) end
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
	if bot.crashed then return end
	bot.vel = vel
	bot.cf = cf
	PoseEvent:FireAllClients(bot.plane, cf, vel)
end
-- настоящую модель двигаем редко: игрок видит плавную копию, а сеть не забивается
local function place(bot, cf)
	if bot.crashed then return end
	bot.plane:PivotTo(cf)
	sendPose(bot, cf, Vector3.new(0, 0, 0))
end

local lastStart = {}
local function runwayBusy(rw, along, d, me)
	if os.clock() - (lastStart[rw] or -100) < 8 then return true end
	for _, b in ipairs(bots) do -- боты пропускают друг друга: столкновение теперь настоящее
		local v = b.vel and b.vel.Magnitude or 0
		if b ~= me and not b.crashed and b.cf and v > 2 then
			local p = b.cf.Position
			local ahead = (alongOf(rw, p.X, p.Z) - along) * d
			local side = math.abs((p.X - rw.x) * rw.uz + (p.Z - rw.z) * rw.ux)
			if side < 90 and p.Y < rw.top + 110 and ((v > 25 and ahead > -1100 and ahead < 500) or math.abs(ahead) < 220) then return true end
		end
	end
	for _, m in ipairs(flights:GetChildren()) do
		if m:GetAttribute("FCOwner") and m:GetAttribute("FCCar") ~= true then -- самолёт живого игрока
			local p = m:GetPivot().Position
			local ahead = (alongOf(rw, p.X, p.Z) - along) * d
			local side = math.abs((p.X - rw.x) * rw.uz + (p.Z - rw.z) * rw.ux)
			local moving = (m:GetAttribute("Speed") or 0) > 25
			if side < 70 and p.Y < rw.top + 60 and ((moving and ahead > -1000 and ahead < 700) or math.abs(ahead) < 150) then return true end
		end
	end
	return false
end

-- куда смотреть на стоянке: носом к полосе
local function yawToRunway(rw, x, z)
	local along = alongOf(rw, x, z)
	local dx, dz = rw.x + rw.ux * along - x, rw.z + rw.uz * along - z
	return math.atan2(-dx, -dz)
end

local function angle(d) return (d + math.pi) % (2 * math.pi) - math.pi end

-- ведёт по маршруту: каждый шаг отдаёт положение, скорость, «в воздухе ли» и пройденный путь
local function follow(route, alive, onPose, hold)
	local s, i, roll, yaw = 0, 1, 0, nil
	local prev = os.clock()
	while s < route.length - 0.5 and alive() do
		task.wait(CFG.POSE_STEP)
		local now = os.clock()
		local dt = math.min(now - prev, 0.25)
		prev = now
		local _, _, _, v = sample(route, s, i)
		v = math.max(v, 4)
		local wait4 = hold ~= nil and not (s > route.lift and s < route.touch) and hold(route, s, i, v)
		if not wait4 then s = math.min(s + v * dt, route.length) end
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
		onPose(CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.Angles(0, 0, roll), wait4 and 0 or v, inAir, s, now)
	end
	return yaw or 0
end

-- на рулении пилот останавливается, если впереди пересечётся с другим самолётом, и ждёт, пока тот проедет.
-- Стоять имеет смысл, только если стоя не мешаешь; разбег и пробег после посадки не прерываем.
local function yieldTo(bot)
	local held = 0
	local function radius(p) return math.max(p:GetAttribute("FCLength") or 40, p:GetAttribute("FCSpan") or 40) * 0.5 end
	return function(route, s, i, v)
		if v > 32 or held > 40 then return false end
		local me, r = bot.cf.Position, radius(bot.plane)
		for _, b in ipairs(bots) do
			local bv = b.vel and b.vel.Magnitude or 0
			if b ~= bot and not b.crashed and b.cf and b.plane and bv > 2 and (bv > v + 4 or b.id < bot.id) then
				local need = (r + radius(b.plane)) * 0.85
				local p = b.cf.Position
				if math.abs(p.Y - me.Y) < 120 then
					local go, stay = false, false
					for t = 0.5, 6.5, 1 do
						local ox, oz = p.X + b.vel.X * t, p.Z + b.vel.Z * t
						local x, _, z = sample(route, math.min(s + v * t, route.length), i)
						if (x - ox) ^ 2 + (z - oz) ^ 2 < need * need then go = true end
						if (me.X - ox) ^ 2 + (me.Z - oz) ^ 2 < need * need then stay = true end
					end
					if go and not stay then
						held = held + CFG.POSE_STEP
						return true
					end
				end
			end
		end
		return false
	end
end

local function fly(bot, rwA, rwB, target)
	local from = { x = bot.cf.X, z = bot.cf.Z }
	local plane = bot.plane
	ray.FilterDescendantsInstances = movingThings()
	local route = buildRoute(from, rwA, target, rwB, bot.id, ground, terrain, speedsOf(plane, Shared.KMH))
	-- уступаем полосу, но не вечно
	local t = os.clock()
	while not bot.crashed and runwayBusy(rwA, alongOf(rwA, from.x, from.z), route.dir, bot) and os.clock() - t < 60 do task.wait(0.5) end
	lastStart[rwA] = os.clock()

	plane:SetAttribute("EngineOn", true)
	plane:SetAttribute("Throttle", 60)
	local synced, air, gear, stat = os.clock(), false, "DOWN", 0
	local yaw = follow(route, function() return plane.Parent ~= nil and not bot.crashed end, function(cf, v, inAir, s, now)
		bot.air = inAir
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
	end, yieldTo(bot))
	bot.air = false
	if bot.crashed then return end
	local last = route.pts[#route.pts]
	plane:SetAttribute("Speed", 0)
	plane:SetAttribute("EngineOn", false)
	plane:SetAttribute("Throttle", 0)
	place(bot, CFrame.new(last.x, last.y, last.z) * CFrame.Angles(0, yaw, 0))
end

-- разворот на месте носом к полосе
local function turnAround(bot, rw)
	local from = math.atan2(-bot.cf.LookVector.X, -bot.cf.LookVector.Z)
	local to = yawToRunway(rw, bot.cf.X, bot.cf.Z)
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
	local line = pick(SAY.board)
	if rng:NextNumber() < 0.6 and not calm(line) then bubble(bot, line) end
	if rng:NextNumber() < CFG.HELP_CHANCE then askHelp(bot) end
	while not bot.crashed and (os.clock() - t < sec or load < goal) do
		sendPose(bot, bot.cf, Vector3.new(0, 0, 0)) -- чтобы самолёт увидели и только что вошедшие
		if load < goal and os.clock() > nextLoad then
			nextLoad = os.clock() + 1.2
			load = load + 1
			plane:SetAttribute("Passengers", load)
		end
		line = pick(SAY.board)
		if rng:NextNumber() < 0.04 and not calm(line) then bubble(bot, line) end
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
	while not bot.crashed and os.clock() - t < sec do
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
	return CFrame.new(c.x, ground(c.x, c.z, rw.top), c.z) * CFrame.Angles(0, yawToRunway(rw, c.x, c.z), 0)
end

local function respawn(bot)
	task.wait(CFG.RESPAWN)
	-- угнанный самолёт может ещё стоять на этой стоянке: ждём, пока место освободится
	local t = os.clock()
	local function busy()
		for _, m in ipairs(flights:GetChildren()) do
			if m:GetAttribute("FCOwner") then
				local p = m:GetPivot().Position
				if Vector3.new(p.X - bot.home.x, 0, p.Z - bot.home.z).Magnitude < 70 then return true end
			end
		end
		return false
	end
	while busy() and os.clock() - t < 120 and not bot.leaving do task.wait(1) end
	bot.load = 0
	bot.plane = makePlane(bot)
	bot.crashed = false
	bot.air, bot.vel = false, Vector3.new(0, 0, 0)
	bot.cf = spotCF(bot.home, MAIN)
	bot.plane:PivotTo(bot.cf)
	bot.plane.Parent = flights
	place(bot, bot.cf)
end

local function live(bot)
	place(bot, spotCF(bot.home, MAIN))
	local first = true
	while not bot.leaving do
		parkAirport(bot, first and rng:NextNumber(8, 70) or wait_(CFG.WAIT_AIRPORT))
		first = false
		if not bot.crashed then
			local isle = takeIsle()
			fly(bot, MAIN, ISLE, isle)
			if not bot.crashed then parkIsland(bot) end
			if not bot.crashed then fly(bot, ISLE, MAIN, bot.home) end
			isleBusy[isle] = nil
		end
		if bot.crashed and not bot.leaving then respawn(bot) end
	end
end

local function remove(bot)
	if bot.talk then bot.talk:Destroy() end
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
	local bot = { id = id, name = who.name, rig = who.rig, score = 0, load = 0, home = home }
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
local ambient = {} -- [самолёт] = { cf, vel, air }
local function startAmbientAir()
	if #templates == 0 then
		warn("BotPilots: ambient air — нет шаблонов")
		return
	end
	local folder = workspace:FindFirstChild("AmbientAir") or Instance.new("Folder")
	folder.Name = "AmbientAir"
	folder.Parent = workspace
	for _, c in ipairs(folder:GetChildren()) do c:Destroy() end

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

	-- коробочка вокруг аэропорта: взлёт по левой половине полосы, круг, посадка по правой, снова на стоянку
	local function flyCircuit(plane, i)
		local perf = speedsOf(plane, Shared.KMH)
		local L, R = MAIN.x - MAIN.lane, MAIN.x + MAIN.lane
		local px, pz = MAIN.x + 100, 320 + i * 90
		local tz, wide = pz + 340, 900 + i * 160
		ray.FilterDescendantsInstances = movingThings()
		local route = finishRoute({
			{ px, pz }, { px + (L - px) * 0.6, pz }, { L, pz - 50 }, { L, pz - 140 }, { L, pz - 300 },
			{ L, pz - 900 }, { L + 260, pz - 1500 }, { L + wide, pz - 1950 },
			{ L + wide + 250, (pz + tz) / 2 },
			{ R + wide, tz + 1950 }, { R + 260, tz + 1500 }, { R, tz + 800 }, { R, tz },
			{ R, pz + 60 }, { R + (px - R) * 0.4, pz }, { px, pz },
		}, 5, 13, MAIN.top, MAIN.top, 170 + i * 35, -1, ground, terrain, perf)
		local function alive() return plane.Parent ~= nil and not plane:GetAttribute("Crashed") end
		local y0 = route.pts[1].y
		local base = CFrame.new(px, y0, pz)
		plane:PivotTo(base * CFrame.Angles(0, math.pi / 2, 0)) -- носом к полосе
		task.wait((i - 1) * 25)
		while alive() do
			local t = os.clock()
			while runwayBusy(MAIN, pz, -1) and os.clock() - t < 30 do task.wait(0.5) end
			lastStart[MAIN] = os.clock()
			plane:SetAttribute("EngineOn", true)
			local shown, stat = nil, 0
			local yaw = follow(route, alive, function(cf, v, inAir, _, now)
				plane:PivotTo(cf)
				ambient[plane] = { cf = cf, vel = cf.LookVector * v, air = inAir }
				if inAir ~= shown then
					shown = inAir
					plane:SetAttribute("State", inAir and "В ВОЗДУХЕ" or "НА ЗЕМЛЕ")
				end
				if now - stat > 0.7 then
					stat = now
					plane:SetAttribute("Speed", math.floor(v * Shared.KMH))
				end
			end)
			if not alive() then return end
			plane:SetAttribute("Speed", 0)
			local turn = angle(math.pi / 2 - yaw)
			for k = 1, 48 do
				if not alive() then return end
				plane:PivotTo(base * CFrame.Angles(0, yaw + turn * smooth(k / 48), 0))
				task.wait(CFG.POSE_STEP)
			end
			plane:SetAttribute("EngineOn", false)
			task.wait(rng:NextNumber(8, 25))
		end
	end

	local n = math.min(CFG.AMBIENT_MAX, #templates)
	for i = 1, n do
		local tmpl = templates[((i - 1) % #templates) + 1]
		task.spawn(function()
			while true do
				local plane = makeGhost(tmpl)
				plane.Parent = folder
				local ok, err = pcall(flyCircuit, plane, i)
				ambient[plane] = nil
				if not ok then
					warn("BotPilots: ambient: " .. tostring(err))
					return
				end
				task.wait(15) -- разбился: новый прилетит позже
			end
		end)
		task.wait(0.4)
	end
	print(("BotPilots: ambient air %d самолётов (Persistent, ВПП)"):format(n))
end

-- Карта едет на устройство частями (StreamingEnabled включён в самом месте).
-- Всегда целиком держим только полосы, их постройки и рейсы: по ним работают приборы посадки.
local function keepLoaded()
	for _, n in ipairs({ "Runway", "RunwayMarkings", "SafeAirport", "PassengerGate", "Airport" }) do
		local m = workspace:FindFirstChild(n)
		if m then markPersistent(m) end
	end
	local fl = workspace:FindFirstChild("Flights")
	if fl then
		for _, m in ipairs(fl:GetChildren()) do markPersistent(m) end
		fl.ChildAdded:Connect(markPersistent)
	end
end

-- разметка двух половин полосы и таблички у торцов
local function paintLanes()
	local folder = Instance.new("Model")
	folder.Name = "LaneSigns"
	local GREEN, BLUE = Color3.fromRGB(70, 200, 90), Color3.fromRGB(60, 150, 255)
	local function part(size, cf, color, mat)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat or Enum.Material.SmoothPlastic
		p.Parent = folder
		return p
	end
	for _, rw in ipairs({ MAIN, ISLE }) do
		for _, d in ipairs({ -1, 1 }) do -- с какого торца смотрим
			local face = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(rw.ux * d, 0, rw.uz * d))
			local start = -d * rw.half
			for _, side in ipairs({ -1, 1 }) do
				local color = side < 0 and GREEN or BLUE
				for k = 0, 2 do -- стрелки по ходу движения
					local x, z = onLane(rw, start + d * (150 + k * 60), d, side)
					local at = CFrame.new(x, rw.top + 0.12, z) * face
					for _, s in ipairs({ -1, 1 }) do
						part(Vector3.new(2.4, 0.1, 18), at * CFrame.Angles(0, s * math.rad(35), 0) + (at.RightVector * s * 5), color)
					end
				end
				local x, z = onLane(rw, start + d * 60, d, 0)
				local post = CFrame.new(x, rw.top + 9, z) * face * CFrame.new(side * (rw.lane * 2 + 16), 0, 0)
				part(Vector3.new(1, 14, 1), post * CFrame.new(0, -3, -0.8), Color3.fromRGB(70, 78, 98))
				local board = part(Vector3.new(24, 6, 0.6), post, color)
				local g = Instance.new("SurfaceGui")
				g.Face = Enum.NormalId.Back
				g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				g.PixelsPerStud = 16
				g.Parent = board
				local l = Instance.new("TextLabel")
				l.Size, l.BackgroundTransparency, l.TextScaled = UDim2.fromScale(1, 1), 1, true
				l.Font, l.TextColor3 = Enum.Font.GothamBlack, Color3.new(1, 1, 1)
				l.Text = side < 0 and "ВЗЛЁТ" or "ПОСАДКА"
				l.Parent = g
			end
		end
	end
	markPersistent(folder)
	folder.Parent = workspace
end

-- Пока игрок в лобби: ждём, когда сервер достроит карту, и заранее качаем аэропорт, путь и остров.
-- Город и база докачиваются уже в игре.
preloadFor = function(p)
	task.spawn(function()
		local function around(x, y, z)
			if p.Parent then pcall(function() p:RequestStreamAroundAsync(Vector3.new(x, y, z), 10) end) end
		end
		local t = os.clock()
		while not workspace:GetAttribute("MapDone") and os.clock() - t < 60 do task.wait(0.5) end
		around(-150, 10, 330)
		around(ISLE.x, ISLE.top + 10, ISLE.z)
		p:SetAttribute("FCMapReady", true)
		for _, x in ipairs({ 1200, 2400, 3600 }) do around(x, 60, -600) end
		local city = workspace:FindFirstChild("CityAirport")
		if city and city:IsA("Model") then
			local c = city:GetPivot().Position
			around(c.X, c.Y, c.Z)
		end
		around(-2400, 20, -2200)
	end)
end
for p in pairs(inLobby) do preloadFor(p) end

---------------------------------------------------------------- СТОЛКНОВЕНИЯ
-- Самолёт считаем двумя отрезками: фюзеляж и крыло. Ближе суммы толщин — удар, взрываются оба.
local function segDistance(p1, q1, p2, q2)
	local d1, d2, r = q1 - p1, q2 - p2, p1 - p2
	local a, e, f = d1:Dot(d1), d2:Dot(d2), d2:Dot(r)
	local c, b = d1:Dot(r), d1:Dot(d2)
	local den = a * e - b * b
	local s = den > 1e-6 and math.max(0, math.min(1, (b * f - c * e) / den)) or 0
	local t = (b * s + f) / e
	if t < 0 then
		t = 0
		s = math.max(0, math.min(1, -c / a))
	elseif t > 1 then
		t = 1
		s = math.max(0, math.min(1, (b - c) / a))
	end
	return ((p1 + d1 * s) - (p2 + d2 * t)).Magnitude
end
local function bodyOf(plane, cf)
	local L = math.max(8, plane:GetAttribute("FCLength") or 40)
	local S = math.max(8, plane:GetAttribute("FCSpan") or 40)
	local h = (plane:GetAttribute("FCHeight") or 12) * 0.4
	local thick = math.max(2, math.min(L, S) * 0.06)
	return {
		c = cf * Vector3.new(0, h, 0), r = math.max(L, S) / 2,
		{ cf * Vector3.new(0, h, -L / 2), cf * Vector3.new(0, h, L / 2), thick },
		{ cf * Vector3.new(-S / 2, h, 0), cf * Vector3.new(S / 2, h, 0), thick * 0.6 },
	}
end
local function touching(a, b)
	if (a.c - b.c).Magnitude > a.r + b.r + 8 then return false end
	for i = 1, 2 do
		for j = 1, 2 do
			if segDistance(a[i][1], a[i][2], b[j][1], b[j][2]) < a[i][3] + b[j][3] then return true end
		end
	end
	return false
end

-- машина или танк против самолёта: сравниваем вид сверху и высоту. Под высоким крылом проехать можно, в фюзеляж — нет.
local function carTouches(car, plane)
	local ch, ph = car.plane:GetAttribute("FCHeight") or 5, plane.plane:GetAttribute("FCHeight") or 12
	local up = plane.cf.Y - car.cf.Y
	if up > ch or up < -ph then return false end
	local S = math.max(8, plane.plane:GetAttribute("FCSpan") or 40)
	local L = math.max(8, plane.plane:GetAttribute("FCLength") or 40)
	local w = (car.plane:GetAttribute("FCSpan") or 7) / 2
	local l = math.max(w + 0.5, (car.plane:GetAttribute("FCLength") or 14) / 2)
	local d = car.cf.Position - plane.cf.Position
	if Vector3.new(d.X, 0, d.Z).Magnitude > math.max(L, S) / 2 + l + 2 then return false end
	local function flat(cf, x, z)
		local p = cf * Vector3.new(x, 0, z)
		return Vector3.new(p.X, 0, p.Z)
	end
	local a, b = flat(car.cf, 0, -(l - w)), flat(car.cf, 0, l - w)
	if segDistance(a, b, flat(plane.cf, 0, -L / 2), flat(plane.cf, 0, L / 2)) < w + math.max(1.5, S * 0.05) then return true end
	-- до крыла достаёт только высокая техника (или самолёт летит низко)
	return up + ph * 0.55 < ch and segDistance(a, b, flat(plane.cf, -S / 2, 0), flat(plane.cf, S / 2, 0)) < w + 1.5
end

local awake = setmetatable({}, { __mode = "k" }) -- техника игрока, которая уже хоть раз тронулась с места
local function watchCollisions()
	local api = ServerStorage:WaitForChild("FlyCrashAPI", 60)
	if not api then return end
	local function call(...)
		local args = { ... }
		pcall(function() api:Invoke(args[1], args[2], args[3], args[4]) end)
	end
	local function blow(o) -- бот или самолёт из массовки
		if o.bot then
			if o.bot.crashed then return end
			o.bot.crashed = true
			o.bot.load = 0
			o.plane:PivotTo(o.cf) -- настоящая модель могла отстать от плавной копии
		else
			if o.plane:GetAttribute("Crashed") then return end
			o.plane:SetAttribute("Crashed", true)
			ambient[o.plane] = nil
		end
		call("wreck", 0, o.plane, o.vel)
	end
	while true do
		task.wait()
		local list, people, cars = {}, {}, {}
		for _, b in ipairs(bots) do
			if not b.crashed and b.plane and b.plane.Parent then
				table.insert(list, { bot = b, plane = b.plane, cf = b.cf, vel = b.vel or Vector3.new(0, 0, 0), air = b.air, name = b.name })
			end
		end
		for plane, a in pairs(ambient) do
			if plane.Parent then table.insert(list, { plane = plane, cf = a.cf, vel = a.vel or Vector3.new(0, 0, 0), air = a.air, name = "встречный борт" }) end
		end
		for _, m in ipairs(flights:GetChildren()) do
			local uid = m:GetAttribute("FCOwner")
			if uid and m:GetAttribute("State") ~= "КРУШЕНИЕ" then
				local kmh = m:GetAttribute("FCCar") == true and (Shared.CAR_KMH or Shared.KMH) or Shared.KMH
				local speed = math.abs(m:GetAttribute("Speed") or 0) / kmh
				if speed > 10 then awake[m] = true end
				table.insert(m:GetAttribute("FCCar") == true and cars or people, { uid = uid, plane = m, cf = m:GetPivot(), speed = speed,
					air = m:GetAttribute("State") ~= "НА ЗЕМЛЕ", name = m.Name })
			end
		end
		for _, o in ipairs(list) do o.body = bodyOf(o.plane, o.cf) end
		for i, p in ipairs(people) do
			p.body = bodyOf(p.plane, p.cf)
			for _, o in ipairs(list) do
				-- не взрываем только самолёт, который ещё ни разу не тронулся с места: иначе игрок мог бы
				-- погибнуть, едва появившись на стоянке
				local fair = p.air or p.speed > 10 or (awake[p.plane] and o.vel.Magnitude > 10)
				if fair and touching(p.body, o.body) then
					call("crash", p.uid, "Столкновение: " .. o.name)
					blow(o)
				end
			end
			for j = 1, i - 1 do -- два живых игрока
				local q = people[j]
				if (p.speed > 10 or q.speed > 10) and touching(p.body, q.body) then
					call("crash", p.uid, "Столкновение: " .. q.name)
					call("crash", q.uid, "Столкновение: " .. p.name)
				end
			end
		end
		-- машины и танки против любых самолётов: ботов, встречных и живых игроков
		for _, c in ipairs(cars) do
			for _, o in ipairs(list) do
				if not (o.bot and o.bot.crashed) and (c.speed > 6 or (awake[c.plane] and o.vel.Magnitude > 10)) and carTouches(c, o) then
					call("ram", c.uid, "Врезался в самолёт: " .. o.name)
					blow(o)
				end
			end
			for _, p in ipairs(people) do
				if (c.speed > 6 or (awake[c.plane] and p.speed > 10)) and carTouches(c, p) then
					call("ram", c.uid, "Врезался в самолёт: " .. p.name)
					call("crash", p.uid, "Столкновение с машиной: " .. c.name)
				end
			end
		end
		-- боты между собой: в воздухе и на земле, если едут оба (стоящих на тесной стоянке не задеваем)
		for i, a in ipairs(list) do
			for j = 1, i - 1 do
				local b = list[j]
				local va, vb = a.vel.Magnitude, b.vel.Magnitude
				if math.max(va, vb) > 10 and math.min(va, vb) > 2 and touching(a.body, b.body) then
					blow(a)
					blow(b)
				end
			end
		end
	end
end
task.spawn(function()
	local ok, err = xpcall(watchCollisions, debug.traceback)
	if not ok then warn("BotPilots: столкновения: " .. tostring(err)) end
end)

---------------------------------------------------------------- УГОН
-- Подошёл к стоящему самолёту бота и часто жмёшь кнопку: полоска набирается, пилот вылетает, самолёт твой.
local stealSay -- задаётся в чате: реплика обиженного пилота
task.spawn(function()
	local ev = Instance.new("RemoteEvent")
	ev.Name = "StealBot"
	ev.Parent = Net
	local tries = {} -- [игрок] = { bot, n, at, last }

	local function stealable(bot)
		return bot.plane and bot.plane.Parent and bot.cf and not bot.crashed and not bot.leaving and not bot.air
			and (bot.vel == nil or bot.vel.Magnitude < 1)
	end
	local function reach(bot)
		return math.max(bot.plane:GetAttribute("FCLength") or 40, bot.plane:GetAttribute("FCSpan") or 40) / 2 + 12
	end
	local function target(root)
		local best, bd
		for _, b in ipairs(bots) do
			if stealable(b) then
				local d = (b.cf.Position - root.Position).Magnitude
				if d < reach(b) and (not bd or d < bd) then best, bd = b, d end
			end
		end
		return best
	end

	-- пилот вылетает из кабины и отряхивается
	local function eject(plane)
		local pilot = plane:FindFirstChild("Pilot")
		if not pilot then return end
		pilot.Parent = workspace:FindFirstChild("FlyCrashDebris") or workspace
		local core = pilot:FindFirstChild("HumanoidRootPart") or pilot:FindFirstChildWhichIsA("BasePart", true)
		if not core then
			pilot:Destroy()
			return
		end
		for _, d in ipairs(pilot:GetDescendants()) do
			if d:IsA("BasePart") and d ~= core then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = core, d
				w.Parent = core
			end
		end
		for _, d in ipairs(pilot:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = d.Transparency < 0.95
			end
		end
		core.AssemblyLinearVelocity = plane:GetPivot().RightVector * -30 + Vector3.new(0, 45, 0)
		core.AssemblyAngularVelocity = Vector3.new(4, 2, 5)
		game:GetService("Debris"):AddItem(pilot, 5)
	end

	local function steal(p, bot)
		local api = ServerStorage:FindFirstChild("FlyCrashAPI")
		if not api then return end
		local plane = bot.plane
		local pax = plane:GetAttribute("Passengers") or 0
		bot.crashed = true -- рейс отменён, новый самолёт бот получит как после аварии
		bot.load = 0
		p:SetAttribute("FCStole", true)
		task.delay(3, function() if p.Parent then p:SetAttribute("FCStole", nil) end end)
		plane:PivotTo(bot.cf)
		eject(plane)
		plane:Destroy()
		local ok, err = pcall(function()
			return api:Invoke("steal", p.UserId, { name = bot.model, cf = bot.cf, livery = bot.livery, pax = pax })
		end)
		if not ok then warn("BotPilots: угон: " .. tostring(err)) end
		local text = pick({ "Эй! Это мой самолёт!", "Стой! Верни самолёт!", "Меня ограбили! Держи вора!", "Ну всё, " .. p.DisplayName .. ", я тебя догоню!" })
		announce(bot, text, true)
		if stealSay then stealSay(bot, text) end
	end

	Players.PlayerRemoving:Connect(function(p) tries[p] = nil end)
	ev.OnServerEvent:Connect(function(p, what)
		if what ~= nil then return end -- машины и техника базы: этим занят TrafficServer
		local now = os.clock()
		local t = tries[p]
		if t and now - t.last < 0.05 then return end -- быстрее 20 раз в секунду не нажать
		local c = p.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if not (h and r and h.Health > 0) or h.SeatPart or p:GetAttribute("FCInLobby") == true then return end
		local bot = target(r)
		if not bot then return end
		if not t or t.bot ~= bot then t = { bot = bot, n = 0, at = now } end
		t.n = math.max(0, t.n - (now - t.at) * CFG.STEAL_DECAY) + 1
		t.at, t.last = now, now
		tries[p] = t
		if t.n >= CFG.STEAL_PRESSES then
			tries[p] = nil
			p:SetAttribute("FCSteal", nil)
			steal(p, bot)
		else
			p:SetAttribute("FCSteal", t.n / CFG.STEAL_PRESSES)
		end
	end)
	while true do -- полоска сползает, если перестал жать
		task.wait(0.15)
		for p, t in pairs(tries) do
			local n = math.max(0, t.n - (os.clock() - t.at) * CFG.STEAL_DECAY)
			if n <= 0 then tries[p] = nil end
			p:SetAttribute("FCSteal", n > 0 and n / CFG.STEAL_PRESSES or nil)
		end
	end
end)

---------------------------------------------------------------- ЧАТ: боты отвечают игрокам
-- Слова игрока нужны только чтобы понять вопрос: на экран они не попадают, все ответы готовые.
-- Если у ребёнка чат Roblox выключен, работает кнопка «РАЦИЯ»: она шлёт номер готовой фразы.
task.spawn(function()
	local chatEvent = Instance.new("RemoteEvent")
	chatEvent.Name = "BotChat"
	chatEvent.Parent = Net

	-- string.lower не знает русских букв
	local function lower(s)
		s = string.lower(s)
		s = string.gsub(s, "\208([\144-\159])", function(c) return "\208" .. string.char(string.byte(c) + 32) end)
		s = string.gsub(s, "\208([\160-\175])", function(c) return "\209" .. string.char(string.byte(c) - 32) end)
		s = string.gsub(s, "\208\129", "е")
		s = string.gsub(s, "ё", "е")
		return s
	end

	-- порядок важен: первое совпадение побеждает. Слово с пробелами по краям ищется целиком.
	local INTENTS = {
		{ "bot", { " бот ", " боты ", " ботов ", " бота ", "настоящи", "живой", "живые", " bot ", " bots ", " real ", "pravi igra", "робот" } },
		{ "private", { "сколько тебе лет", "сколько лет", "где живешь", "где ты живешь", "откуда ты", "из какого город", "телефон", "адрес", "фамили", "how old", "where do you live", "phone", "koliko imas godina", "gde zivis" } },
		{ "alone", { "никого", "никто", "есть кто", "кто тут", "тут кто", "здесь кто", "кто здесь", "кто-нибудь", "кто нибудь", "кто-то", "кто в игре", "я один", "пусто", "anyone", "anybody", "nobody", "no one", "ima li koga", "nema nikog" } },
		{ "how", { "как дела", "как ты", "как вы", "че как", "чо как", "how are", "wassup", "kako si", "kak dela", "как жизнь", "како си" } },
		{ "takeoff", { "взлет", "взлит", "как летать", "как лететь", "как полететь", "take off", "how to fly", "poleteti", "uzlet" } },
		{ "landing", { "как сесть", "посадк", "приземл", "как садит", "how to land", "sletet" } },
		{ "zombie", { "зомби", "зонби", "zombi" } },
		{ "island", { "остров", "куда лететь", "где убежище", "island", "ostrv" } },
		{ "money", { "деньги", "денег", "купить", "заработ", "money", "novac", "pare" } },
		{ "help", { "помоги", "помощь", "спасите", "не могу", "не получ", "не знаю", "плохо", "страшно", "грустно", "help", "pomo" } },
		{ "together", { "давай", "вместе", "со мной", "за мной", "дружи", "друг", "поиграем", "скучно", "играть", "гонк", "догони", "together", "race", "friend", "play", "hajde", "ajde", "igra" } },
		{ "where", { "где ты", "где вы", "ты где", "вы где", "что делаешь", "что делаете", "чем занят", "where are", "what are you doing", "gde si", "sta radis", "где си" } },
		{ "bye", { "пока", "до свидан", "я ушел", "ухожу", "bye", "poka ", "vidimo se", "dovidjenja" } },
		{ "thanks", { "спасибо", "спс", "пасиб", "thank", " thx ", "hvala", "хвала" } },
		{ "rude", { "дурак", "тупой", "тупые", " лох ", "идиот", "плохой", "плохие", "stupid", "noob", "нуб", "glup" } },
		{ "cool", { "круто", "класс", "ура", "ахах", "хаха", "хехе", "супер", "смешно", "победил", "cool", "lol", "haha", "super", "nice", "wow", "вау" } },
		{ "hello", { "прив", "превет", " ку ", "здаров", "здоров", "дарова", "здравств", " хай ", "хелло", "алло", " эй ", "hello", " hi ", " hey ", "privet", "zdravo", " cao ", "здраво", "ћао" } },
	}
	local R = {
		ru = {
			hello = { "Привет, {p}!", "Привет! Как дела?", "О, {p} зашёл! Привет!", "Здарова! Летим?", "Привет-привет! Я {s}", "Хай! Кто со мной на остров?" },
			alone = { "Я тут!", "Мы тут, нас {n} пилотов!", "Как это никого? А я?", "Есть, есть! Я {s}", "Все тут, просто летаем", "Ты не один, {p}!" },
			how = { "Отлично! Я {s}. А ты?", "Хорошо, спас уже {c}! А у тебя?", "Супер, только зомби надоели", "Нормально! Погнали летать?" },
			bot = { "Ага, я бот-пилот! Но летаю по-настоящему", "Я бот, зато поболтать люблю", "Бот, бот. Бип-буп! Обгонишь меня?" },
			private = { "Про себя в интернете не рассказываю. И ты никому не говори!", "Это секрет! Пилоты такое никому не пишут", "Не скажу! И ты про себя не рассказывай, это правило пилотов" },
			takeoff = { "Газ на полную, разгонись по полосе и тяни нос вверх!", "Сначала полный газ! Наберёшь скорость, тогда нос вверх", "Главное не сбавляй газ, а то упадёшь" },
			landing = { "Выйди на полосу и сбавь газ. Или жми АВТОПОСАДКА!", "Я сажусь на правую полосу. Медленно и ровно!", "Не умеешь пока? Жми АВТОПОСАДКА, она сама сядет" },
			zombie = { "Зомби бей два раза, и всё!", "Подойди к зомби и жми УДАР. Два удара!", "Не бойся зомби! Ударь и отбеги", "В самолёте они тебя не достанут, взлетай!" },
			island = { "Остров на востоке, там зелёный маяк!", "Лети за мной, я знаю дорогу на остров", "Видишь зелёный маяк? Туда!" },
			money = { "Вози пассажиров на остров, за них платят!", "За зомби тоже дают деньги. Два удара!", "Накопи и купи в ангаре самолёт побольше" },
			help = { "Что случилось, {p}?", "Держись! Садись в самолёт и взлетай", "Спокойно! Открой АНГАР и выбери самолёт", "Я {s}. Жми на газ и лети ко мне!" },
			together = { "Давай! Кто первый на остров?", "Погнали, {p}! Я {s}", "Я за! Взлетай, догоню", "Давай дружить в небе! Летим", "Ха, попробуй меня обгони!" },
			where = { "Я {s}!", "Сейчас {s}. А ты где?", "Я {s}, прилетай!" },
			bye = { "Пока, {p}! Приходи ещё!", "Пока-пока! Было весело", "До встречи в небе!" },
			thanks = { "Не за что!", "Обращайся!", "Пилоты помогают друг другу!" },
			rude = { "Эй, давай без обзывалок. Лучше наперегонки!", "Не обижай пилотов! Летим лучше", "Обидно... Но я всё равно за мир" },
			cool = { "Ага, круто!", "Ха-ха!", "А я ещё петлю умею! Почти", "Ты молодец, {p}!" },
			other = { "Ага!", "Ого, правда?", "Понял, {p}! Летим дальше?", "Ничего себе!", "Я тут, просто {s}", "Не расслышал, мотор шумит! Летишь на остров?", "Точно! А ты сколько людей спас?" },
		},
		en = {
			hello = { "Hi {p}!", "Hey! Wanna fly?", "Hello! Ready for takeoff?" },
			alone = { "I'm here!", "We are here, {n} pilots!", "You're not alone, {p}!" },
			how = { "Great! And you?", "Good, saved {c} people already!" },
			bot = { "Yep, I'm a bot pilot! But I really fly", "I'm a bot. Beep boop! Can you beat me?" },
			private = { "I don't share that online. You shouldn't either!", "That's a secret! Pilots never tell" },
			takeoff = { "Full throttle, get speed, then nose up!" },
			landing = { "Line up with the runway and slow down. Or use auto landing!" },
			zombie = { "Hit a zombie twice and it's done!", "Get in the plane, they can't reach you!" },
			island = { "The island is east, look for the green light!" },
			money = { "Take passengers to the island, they pay!" },
			help = { "What happened, {p}?", "Get in a plane and take off!" },
			together = { "Let's go! Race to the island?", "Sure! Take off, I'll catch up" },
			where = { "Flying around, come find me!", "At the airport or in the sky, look up!" },
			bye = { "Bye {p}! Come back soon!", "See you in the sky!" },
			thanks = { "No problem!", "Anytime!" },
			rude = { "Hey, be nice! Let's race instead" },
			cool = { "Haha!", "Cool!", "Nice one, {p}!" },
			other = { "Yeah!", "Really?", "Engine is loud, say again?", "Let's fly, {p}!" },
		},
		sr = {
			hello = { "Ćao, {p}!", "Zdravo! Letimo?", "Ćao! Ko ide sa mnom na ostrvo?" },
			alone = { "Tu sam!", "Tu smo, ima nas {n} pilota!", "Nisi sam, {p}!" },
			how = { "Super! A ti?", "Odlično, spasao sam već {c}!" },
			bot = { "Da, ja sam bot pilot! Ali stvarno letim", "Bot sam. Bip-bup! Možeš li brže od mene?" },
			private = { "To ne pričam na internetu. Nemoj ni ti!" },
			takeoff = { "Pun gas, ubrzaj po pisti i nos gore!" },
			landing = { "Poravnaj se sa pistom i smanji gas!" },
			zombie = { "Udari zombija dva puta i gotovo!" },
			island = { "Ostrvo je na istoku, traži zeleno svetlo!" },
			money = { "Vozi putnike na ostrvo, za to se plaća!" },
			help = { "Šta je bilo, {p}?", "Uđi u avion i poleti!" },
			together = { "Hajde! Ko će prvi na ostrvo?", "Važi! Poleti, stižem te" },
			where = { "Letim! Nađi me na nebu!" },
			bye = { "Ćao, {p}! Dođi opet!", "Vidimo se na nebu!" },
			thanks = { "Nema na čemu!" },
			rude = { "Hej, budi dobar! Hajde da se trkamo" },
			cool = { "Haha!", "Super!", "Bravo, {p}!" },
			other = { "Aha!", "Stvarno?", "Motor je glasan, ponovi!", "Letimo, {p}!" },
		},
	}
	-- номера фраз кнопки «РАЦИЯ» (тот же порядок в BotRace)
	local QUICK = { "hello", "alone", "how", "together", "where", "help", "takeoff", "bye" }
	-- пилоты болтают между собой, когда игроки молчат
	local TALK = {
		{ "Кто летит на остров?", "Я! Только дождусь пассажиров" },
		{ "Сколько там зомби у аэропорта...", "Бей два раза, и нет зомби" },
		{ "Я сегодня первый в гонке!", "Это ненадолго!" },
		{ "Какой самолёт самый быстрый?", "Реактивный! Но сажать его трудно" },
		{ "Красиво сверху!", "Ага, город как игрушечный" },
		{ "Я сейчас петлю сделаю!", "Только не над аэропортом!" },
		{ "Кто-нибудь видел гусей?", "Да, чуть в мотор не залетели" },
		{ "Пассажиры сегодня шумные", "Зато живые!" },
		{ "Коплю на большой самолёт", "А мне маленький нравится, он шустрый" },
		{ "Сел ровно, как по линейке!", "Видел, красиво!" },
		{ "Следите за скоростью, а то упадёте", "Есть, капитан!" },
		{ "Маяк на острове ночью классный", "Ага, его издалека видно" },
		{ "Орда идёт!", "Взлетаем, взлетаем!" },
		{ "{p}, ты как там?" },
		{ "{p}, летишь с нами?" },
		{ "{p}, догоняй!" },
	}

	local function classify(text)
		local low = lower(text)
		local words = " " .. string.gsub(low, "[%p%s]+", " ") .. " "
		for _, it in ipairs(INTENTS) do
			for _, w in ipairs(it[2]) do
				-- «пока» в длинной фразе («у меня пока нет самолёта») — не прощание
				local long = it[1] == "bye" and select(2, string.gsub(words, " ", "")) > 4
				if not long and string.find(words, w, 1, true) then return it[1], words end
			end
		end
		return "other", words
	end
	local function language(words)
		for _, w in ipairs({ "ђ", "ј", "љ", "њ", "ћ", "џ", " здраво ", "č", "ć", "š", "ž", "đ", " cao ", "zdravo", "kako", " si ", "gde ", "hvala", "hajde", "ajde", " ima ", "nema", "sta ", "ostrv", "novac", "pomo", "igra", "pravi", "vidimo", "dovidj" }) do
			if string.find(words, w, 1, true) then return "sr" end
		end
		if string.find(words, "[\208\209]") then return "ru" end
		for _, w in ipairs({ "privet", "kak ", "poka ", "davay", "spasibo" }) do
			if string.find(words, w, 1, true) then return "ru" end
		end
		return string.find(words, "%a") and "en" or "ru"
	end

	local function doing(bot)
		if bot.crashed then return "жду новый самолёт" end
		if bot.air then return "в небе" end
		if bot.cf and bot.cf.X > 3000 then return "на острове" end
		return "в аэропорту"
	end
	local lastUsed = {} -- чтобы один ответ не повторялся подряд
	local function choose(list, key)
		local i = rng:NextInteger(1, #list)
		if #list > 1 and lastUsed[key] == i then i = i % #list + 1 end
		lastUsed[key] = i
		return list[i]
	end
	local function speak(bot, text, p)
		local vals = { p = p and p.DisplayName or "друг", s = doing(bot), n = tostring(#bots), c = tostring(bot.score or 0) }
		text = string.gsub(text, "{(%a)}", vals)
		chatEvent:FireAllClients(bot.name, text)
	end
	stealSay = function(bot, text) chatEvent:FireAllClients(bot.name, text) end
	local function ready()
		local list = {}
		for _, b in ipairs(bots) do
			if not b.leaving then table.insert(list, b) end
		end
		return list
	end

	local NICK = {
		Max_Flyer12 = "макс", luka_ns = "лука", SkyFox77 = "скай", MiaPlays = "мия", kapitan_kot = "капитан", TurboVanya = "ваня",
		zoe_star08 = "зоя", MarkoPro = "марко", neo_pilot = "нео", DashaCat = "даша", Kirill_YT = "кирилл", pixel_bear = "пиксель",
	}
	local talk = {} -- [player] = { bot, at }: с кем игрок сейчас разговаривает
	local lastHuman, lastReply = 0, {}
	Players.PlayerRemoving:Connect(function(p) talk[p], lastReply[p] = nil, nil end)

	local function answer(p, intent, words, lang)
		local list = ready()
		if #list == 0 then return end
		local now = os.clock()
		lastHuman = now
		if now - (lastReply[p] or -10) < 1.2 then return end -- на поток сообщений отвечаем раз в секунду
		lastReply[p] = now
		local bot
		for _, b in ipairs(list) do
			local nick = NICK[b.name]
			if string.find(words, " " .. string.lower(b.name) .. " ", 1, true) or (nick and string.find(words, " " .. nick, 1, true)) then bot = b end
		end
		-- живых много: пусть говорят между собой, боты встревают реже
		if not bot and #Players:GetPlayers() > 2 and intent == "other" and rng:NextNumber() < 0.7 then return end
		local t = talk[p]
		if not bot and t and now - t.at < 40 and not t.bot.leaving and table.find(list, t.bot) then bot = t.bot end
		bot = bot or pick(list)
		talk[p] = { bot = bot, at = now }
		local lines = R[lang][intent]
		task.delay(rng:NextNumber(1.2, 2.8), function()
			if p.Parent then speak(bot, choose(lines, lang .. intent), p) end
		end)
		-- на «привет» и «есть кто?» откликается ещё один-два пилота
		if intent == "hello" or intent == "alone" or intent == "together" then
			for i = 1, rng:NextInteger(1, 2) do
				local other = pick(list)
				if other ~= bot then
					task.delay(2.6 + i * rng:NextNumber(1.2, 2.4), function()
						if p.Parent then speak(other, choose(lines, lang .. intent), p) end
					end)
				end
			end
		end
	end

	local function hook(p)
		p.Chatted:Connect(function(text)
			if string.sub(text, 1, 1) == "/" then return end -- команды чата
			local intent, words = classify(string.sub(text, 1, 200))
			answer(p, intent, words, language(words))
		end)
		-- новенького встречают сами
		task.delay(7, function()
			for _ = 1, 30 do
				if #ready() > 0 then break end
				task.wait(1)
			end
			if p.Parent and #ready() > 0 then
				lastHuman = os.clock()
				speak(pick(ready()), choose(R.ru.hello, "ruhello"), p)
				task.wait(3)
				if p.Parent and #ready() > 0 then speak(pick(ready()), choose({ "Привет, {p}! Летим с нами!", "{p}, выбирай площадку, и погнали!", "Ура, ещё один пилот!" }, "join"), p) end
			end
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in ipairs(Players:GetPlayers()) do hook(p) end

	chatEvent.OnServerEvent:Connect(function(p, n)
		local intent = type(n) == "number" and QUICK[n]
		if intent then answer(p, intent, " ", "ru") end
	end)

	local deck = {} -- пока не прозвучат все разговоры, ни один не повторяется
	while true do
		task.wait(rng:NextNumber(80, 150))
		local list, people = ready(), Players:GetPlayers()
		if #list > 1 and #people > 0 and #people < 4 and os.clock() - lastHuman > 25 then
			if #deck == 0 then
				for _, t in ipairs(TALK) do
					if not calm(t[1]) and not calm(t[2] or "") then table.insert(deck, t) end
				end
			end
			local t, p = table.remove(deck, rng:NextInteger(1, #deck)), pick(people)
			local a = rng:NextInteger(1, #list)
			speak(list[a], t[1], p)
			if t[2] then
				task.wait(rng:NextNumber(2.5, 4))
				speak(list[a % #list + 1], t[2], p)
			else
				talk[p] = { bot = list[a], at = os.clock() } -- на ответ игрока откликнется тот же пилот
			end
		end
	end
end)

---------------------------------------------------------------- СТАРТ
print(("BotPilots: моделей самолётов %d, стоянок %d + %d"):format(#templates, #mainSpots, #isleSpots))
keepLoaded()
pcall(paintLanes)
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
