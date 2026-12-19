-- FlyCrash: ЭВАКУАЦИЯ. Пассажиры-NPC и зомби.
-- Пассажиры толпятся у терминала и бегут к любому стоящему самолёту игрока, где есть места.
-- Зомби охотятся на игроков и пассажиров. Укушенный пассажир сам становится зомби.
-- Свои модели зомби можно положить в папку Workspace > Zombies.
-- Охрана военной базы (солдаты) — отдельно от зомби: кнопка «Зомби: ВЫКЛ» её не убирает.
-- Режим зомби: атрибут ZombiesEnabled у ReplicatedStorage/FlyCrash, кнопка в BotRace шлёт RemoteEvent ZombieMode.

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CFG = {
	ZOMBIES = 14,              -- сколько зомби одновременно
	CIVILIANS = 52,            -- всего мирных: прохожие на улицах города + пассажиры у аэропортов
	CIV_STREET = 22,           -- из них гуляют по тротуарам центра города
	AGGRO = 130,               -- с какого расстояния зомби замечают жертву
	ZOMBIE_WALK = 8,
	ZOMBIE_RUN = 15,
	CIV_RUN = 20,              -- пассажиры бегают быстрее зомби, но не намного
	DAMAGE = 15,               -- урон игроку за укус
	HIT_COOLDOWN = 1,
	PUNCH_HITS = 2,            -- со скольких ударов игрока зомби умирает
	PUNCH_RANGE = 10,          -- с какого расстояния достаёт удар
	PUNCH_COOLDOWN = 0.4,      -- не чаще одного удара за столько секунд
	CIV_COINS = { 2, 4 },      -- сколько монет выпадает из прохожего с первого и второго удара
	COIN_VALUE = 2,            -- сколько денег в монете
	CIV_WALLET = 40,           -- через сколько секунд у прохожего снова есть деньги
	PUNCH_STUN = 0.9,          -- сколько секунд зомби приходит в себя после удара
	ZOMBIE_RESPAWN = 8,
	CIV_RESPAWN = 5,
	BOARD_SEARCH = 700,        -- с какого расстояния пассажир видит самолёт
	ZOMBIE_AREA = { x = { 450, 1100 }, z = { -900, 900 } },   -- поля к востоку от аэропорта
	HORDE_RUN = 17,            -- орда бежит к самолёту быстрее обычных зомби
	MAX_ZOMBIES = 70,          -- больше зомби одновременно не бывает
	HORDE_LIFETIME = 150,      -- зомби из орды исчезают через N секунд
	GUARD_MAX = 6,             -- сколько НПС-охраны на военной базе
	GUARD_SPAWN_CD = 18,       -- секунд отсчёта до следующего НПС на базе
	CIV_AREA = { x = { -250, -216 }, z = { -120, 960 } },     -- посадочный перрон у рулёжки (где стоят самолёты)
	CIV_AREA_CITY = { x = { -3280, -1680 }, z = { 2180, 3480 } }, -- улицы города и перрон городского аэропорта
}

local Net = ReplicatedStorage:WaitForChild("FlyCrash", 60)
-- сумка, цены и прилавок продавца — общие для всех магазинов (ShopService + ShopCatalog)
local Shop = require(game:GetService("ServerScriptService"):WaitForChild("ShopService", 60))
local Catalog = Shop.Catalog
local function zombiesEnabled()
	if not Net then return true end
	local v = Net:GetAttribute("ZombiesEnabled")
	if v == nil then return true end
	return v == true
end
if Net and Net:GetAttribute("ZombiesEnabled") == nil then
	Net:SetAttribute("ZombiesEnabled", true)
end
-- кто нападает: "zombies", "guards" (солдаты вместо зомби, без рычания) или "off"
if Net and Net:GetAttribute("EnemyMode") == nil then Net:SetAttribute("EnemyMode", "zombies") end
local function enemyMode() return Net and Net:GetAttribute("EnemyMode") or "zombies" end
local zombieModeEvent = Net and Net:FindFirstChild("ZombieMode")
if Net and not (zombieModeEvent and zombieModeEvent:IsA("RemoteEvent")) then
	if zombieModeEvent then zombieModeEvent:Destroy() end
	zombieModeEvent = Instance.new("RemoteEvent")
	zombieModeEvent.Name = "ZombieMode"
	zombieModeEvent.Parent = Net
end

local ANIM = {
	R15 = { walk = "rbxassetid://507777826", idle = "rbxassetid://507766388" },
	R6 = { walk = "rbxassetid://180426354", idle = "rbxassetid://180435571" },
}

local zombiesLive = Instance.new("Folder")
zombiesLive.Name = "ZombiesLive"
zombiesLive.Parent = workspace
local civFolder = Instance.new("Folder")
civFolder.Name = "Civilians"
civFolder.Parent = workspace
local store = Instance.new("Folder")
store.Name = "ZombieTemplates"
store.Parent = ServerStorage
local guardStore = Instance.new("Folder")
guardStore.Name = "GuardTemplates"
guardStore.Parent = ServerStorage

local api = ServerStorage:WaitForChild("FlyCrashAPI", 30)

---------------------------------------------------------------- ШАБЛОНЫ ЗОМБИ / ОХРАНЫ
local GUARD_ASSET = {
	[6272375055] = true,
	[5609117667] = true, -- VDV Soldier
	[10461057281] = true,
}
local function prepTemplate(m, dest)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("LuaSourceContainer") and d.Name ~= "Animate" then d:Destroy() end
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = false end
	end
	m.Parent = dest or store
end
local candidates = {}
local folder = workspace:FindFirstChild("Zombies")
if folder then
	for _, m in ipairs(folder:GetChildren()) do table.insert(candidates, m) end
end
for _, m in ipairs(workspace:GetChildren()) do
	local n = string.lower(m.Name)
	if m:IsA("Model") and (string.find(n, "zombie", 1, true) or string.find(m.Name, "омби", 1, true)) then
		table.insert(candidates, m)
	end
end
for _, m in ipairs(candidates) do
	if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then prepTemplate(m, store) end
end
if folder then folder:Destroy() end
-- солдаты с полосы → охрана военной базы
for _, m in ipairs(workspace:GetChildren()) do
	if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then
		local id = 0
		pcall(function() id = m.SourceAssetId end)
		local n = string.lower(m.Name)
		local named = string.find(n, "vdv", 1, true) or string.find(n, "soldier", 1, true)
			or string.find(n, "солдат", 1, true) or string.find(n, "охран", 1, true)
		if GUARD_ASSET[id] or named then
			prepTemplate(m, guardStore)
			print("FlyCrash: охрана базы ← " .. m.Name)
		end
	end
end

local function rig(skin, torso, legs, name)
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.TorsoColor = torso
	desc.LeftLegColor = legs
	desc.RightLegColor = legs
	local ok, m = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if ok and m then
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then d:Destroy() end -- LocalScript Animate на сервере не работает, из-за него люди скользили без шагов
		end
		m.Name = name
		return m
	end
	warn("FlyCrash: не удалось создать персонажа: " .. tostring(m))
	return nil
end

if #store:GetChildren() == 0 then
	local z = rig(Color3.fromRGB(95, 145, 75), Color3.fromRGB(105, 85, 70), Color3.fromRGB(55, 60, 80), "Зомби")
	if z then z.Parent = store end
end

-- моделей солдат в месте нет — охранник в тёмной форме
if #guardStore:GetChildren() == 0 then
	local g = rig(Color3.fromRGB(235, 190, 150), Color3.fromRGB(45, 52, 45), Color3.fromRGB(30, 34, 30), "Охрана")
	if g then g.Parent = guardStore end
end

-- несколько вариантов пассажиров (разная одежда)
local civTemplates = {}
local SKINS = { Color3.fromRGB(255, 220, 190), Color3.fromRGB(235, 190, 150), Color3.fromRGB(180, 130, 95), Color3.fromRGB(120, 85, 60) }
local SHIRTS = { Color3.fromRGB(40, 90, 180), Color3.fromRGB(200, 50, 50), Color3.fromRGB(240, 240, 240), Color3.fromRGB(235, 120, 40), Color3.fromRGB(240, 180, 40), Color3.fromRGB(120, 60, 160) }
local PANTS = { Color3.fromRGB(40, 45, 60), Color3.fromRGB(90, 70, 50), Color3.fromRGB(30, 30, 35), Color3.fromRGB(70, 90, 130) }
for i = 1, 6 do
	local c = rig(SKINS[(i - 1) % #SKINS + 1], SHIRTS[i], PANTS[(i - 1) % #PANTS + 1], "Пассажир")
	if c then
		local hum = c:FindFirstChildOfClass("Humanoid")
		if hum then hum.DisplayName = "Пассажир" end
		table.insert(civTemplates, c)
	end
end

-- как в лобби: причёски, рубашки, штаны, разный рост. Список вещей готовит BotPilots
local richLooks = false
local function loadCivLooks()
	local box = ServerStorage:WaitForChild("CivLooks", 40)
	if not box then return end
	local fresh, left = {}, 0
	for _, d in ipairs(box:GetChildren()) do
		left += 1
		task.spawn(function()
			local ok, m = pcall(function() return Players:CreateHumanoidModelFromDescription(d, Enum.HumanoidRigType.R15) end)
			if ok and m then
				for _, s in ipairs(m:GetDescendants()) do
					if s:IsA("LuaSourceContainer") then s:Destroy() end
				end
				m.Name = "Пассажир"
				table.insert(fresh, m)
			end
			left -= 1
		end)
		task.wait(0.05)
	end
	local t0 = os.clock()
	while left > 0 and os.clock() - t0 < 20 do task.wait(0.1) end
	if #fresh >= 4 then
		civTemplates = fresh
		richLooks = true
	end
	print(("OutbreakServer: разных прохожих — %d"):format(#civTemplates))
end
task.spawn(loadCivLooks)

---------------------------------------------------------------- АНИМАЦИЯ
local function setupAnimation(m, hum)
	if m:FindFirstChild("Animate") then return end
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local set = hum.RigType == Enum.HumanoidRigType.R15 and ANIM.R15 or ANIM.R6
	local function load(id)
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, track = pcall(function() return animator:LoadAnimation(a) end)
		return ok and track or nil
	end
	local walk, idle = load(set.walk), load(set.idle)
	if idle then
		idle.Looped = true
		idle:Play()
	end
	hum.Running:Connect(function(speed)
		if not walk then return end
		if speed > 0.5 then
			if not walk.IsPlaying then walk:Play() end
			walk:AdjustSpeed(speed / 14)
		elseif walk.IsPlaying then
			walk:Stop()
		end
	end)
end

---------------------------------------------------------------- ОБЩЕЕ
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = { zombiesLive, civFolder }

local function groundPos(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0), params)
	return Vector3.new(x, (hit and hit.Position.Y or 0) + 4, z)
end

local function randIn(area)
	return groundPos(math.random(area.x[1], area.x[2]), math.random(area.z[1], area.z[2]))
end

local function rootOf(m)
	return m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Torso")
end

local spawnZombie, spawnCivilian -- объявлены ниже

---------------------------------------------------------------- ЗОМБИ
local function nearestPrey(pos, maxDist, playersOnly)
	local best, bestD = nil, maxDist or CFG.AGGRO
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if h and r and h.Health > 0 and not h.SeatPart then
			local d = (r.Position - pos).Magnitude
			if d < bestD then best, bestD = { hum = h, root = r }, d end
		end
	end
	for _, c in ipairs(playersOnly and {} or civFolder:GetChildren()) do -- охрана мирных не трогает
		local h = c:FindFirstChildOfClass("Humanoid")
		local r = rootOf(c)
		if h and r and h.Health > 0 then
			local d = (r.Position - pos).Magnitude
			if d < bestD then best, bestD = { hum = h, root = r, civ = c }, d end
		end
	end
	return best, bestD
end

local planeCache, planeCacheT = {}, 0
local function groundPlanes()
	if os.clock() - planeCacheT > 0.5 and api then
		planeCacheT = os.clock()
		local ok, list = pcall(function() return api:Invoke("groundPlanes") end)
		planeCache = (ok and list) or {}
	end
	return planeCache
end

local function nearestPlane(pos, maxD)
	local best, bd = nil, maxD
	for _, pl in ipairs(groundPlanes()) do
		local d = Vector3.new(pl.pos.X - pos.X, 0, pl.pos.Z - pos.Z).Magnitude
		if d < bd then best, bd = pl, d end
	end
	return best, bd
end

local GUARD_BASE = { x = -2400, z = -2200, hx = 400, hz = 520 }
local function inGuardBase(pos)
	return math.abs(pos.X - GUARD_BASE.x) < GUARD_BASE.hx and math.abs(pos.Z - GUARD_BASE.z) < GUARD_BASE.hz
end

local function zombieBrain(m, hum, root, rusher)
	local lastHit, nextWander, stuckT = 0, 0, 0
	local lastPos = root.Position
	local guard = m:GetAttribute("FCGuard") == true
	while m.Parent and hum.Health > 0 do
		local now = os.clock()
		if now < (m:GetAttribute("StunUntil") or 0) then -- получил удар: пятится и не кусает
			hum:MoveTo(root.Position)
			lastPos = root.Position
			task.wait(0.1)
			continue
		end
		local prey, dist = nearestPrey(root.Position, guard and 240 or nil, m:GetAttribute("FCSoldier") == true)
		if guard and prey and not inGuardBase(prey.root.Position) and dist > 70 then
			prey, dist = nil, nil
		end
		-- орда сначала бежит к самолёту; обычные зомби идут к нему, если рядом нет людей
		local plane, pd = nearestPlane(root.Position, rusher and 1500 or (guard and 180 or 450))
		if guard and plane and not inGuardBase(plane.pos) then
			plane, pd = nil, nil
		end
		if plane and (rusher or not prey) and not (prey and dist < 12) then
			hum.WalkSpeed = rusher and CFG.HORDE_RUN or CFG.ZOMBIE_RUN
			hum:MoveTo(Vector3.new(plane.pos.X, root.Position.Y, plane.pos.Z))
			if pd < plane.radius + 10 and math.random() < 0.3 then
				hum.Jump = true -- колотят по самолёту
			end
			prey = nil
		elseif prey then
			hum.WalkSpeed = CFG.ZOMBIE_RUN
			hum:MoveTo(prey.root.Position)
			if dist < 5 and now - lastHit > CFG.HIT_COOLDOWN then
				lastHit = now
				if prey.civ then
					-- заражение: пассажир превращается в зомби
					local pos = prey.root.Position
					prey.civ:Destroy()
					task.delay(CFG.CIV_RESPAWN, spawnCivilian)
					task.spawn(spawnZombie, pos, true)
				else
					prey.hum:TakeDamage(CFG.DAMAGE)
				end
			end
		elseif now > nextWander then
			nextWander = now + math.random(3, 6)
			hum.WalkSpeed = CFG.ZOMBIE_WALK
			if guard then
				local gx = GUARD_BASE.x + math.random(-200, 200)
				local gz = GUARD_BASE.z + math.random(-260, 260)
				hum:MoveTo(groundPos(gx, gz))
			else
				hum:MoveTo(root.Position + Vector3.new(math.random(-40, 40), 0, math.random(-40, 40)))
			end
		end
		local moved = (root.Position - lastPos).Magnitude
		if prey and moved < 0.5 then
			stuckT += 0.25
		else
			stuckT = 0
		end
		if stuckT > 1 then
			hum.Jump = true
			stuckT = 0
		end
		lastPos = root.Position
		task.wait(0.25)
	end
end

local zombieCount = 0
-- зомби выходят только ночью: днём (FCNight == false) новых нет. Охрана базы и солдаты — в любое время
local function zombieDay() return enemyMode() == "zombies" and workspace:GetAttribute("FCNight") == false end
spawnZombie = function(atPos, infected, rusher, guard)
	if not guard and not zombiesEnabled() then return end
	if not guard and zombieDay() then return end
	local pool = store:GetChildren()
	local soldier = not guard and enemyMode() == "guards"
	if (guard or soldier) and #guardStore:GetChildren() > 0 then
		pool = guardStore:GetChildren()
	end
	if #pool == 0 or #zombiesLive:GetChildren() >= CFG.MAX_ZOMBIES then return end
	local m = pool[math.random(#pool)]:Clone()
	local hum = m:FindFirstChildOfClass("Humanoid")
	local root = rootOf(m)
	if not hum or not root then
		m:Destroy()
		return
	end
	if soldier then
		m:SetAttribute("FCSoldier", true)
		m.Name = "Охранник"
		hum.DisplayName = "Охранник"
	end
	if guard then
		infected = true
		m:SetAttribute("FCGuard", true)
		m.Name = "Охрана"
		hum.DisplayName = "Охрана"
		hum.MaxHealth = math.max(hum.MaxHealth, 120)
		hum.Health = hum.MaxHealth
		hum.WalkSpeed = CFG.ZOMBIE_WALK + 2
	end
	if not guard and not soldier then -- подпись над головой у всех зомби, и своих моделей тоже
		hum.DisplayName = "Zombi"
		hum.NameDisplayDistance = 40
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	end
	local pos = atPos or randIn(CFG.ZOMBIE_AREA)
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, math.rad(math.random(0, 359)), 0))
	if not guard then
		hum.Health = hum.MaxHealth
		hum.WalkSpeed = CFG.ZOMBIE_WALK
	end
	m.Parent = zombiesLive
	pcall(function() root:SetNetworkOwner(nil) end)
	setupAnimation(m, hum)
	if not guard and not soldier then
		local lib = game:GetService("ReplicatedStorage"):FindFirstChild("FlyCrashSounds")
		local src = lib and lib:FindFirstChild("Zombies")
		if src and src:IsA("Sound") and (src.SoundId ~= "" or src:GetAttribute("SndId")) and not root:FindFirstChild("ZombieGrowl") then
			local s = src:Clone()
			s.SoundId = src:GetAttribute("SndId") or src.SoundId -- качается только с первым зомби
			s.Name = "ZombieGrowl"
			s.Looped = true
			s.Volume = 0.7
			s.RollOffMinDistance = 6
			s.RollOffMaxDistance = 80
			s.Parent = root
			s:Play()
		end
	end
	if not infected then zombieCount += 1 end
	hum.Died:Connect(function()
		task.delay(4, function() m:Destroy() end)
		-- обычные зомби возрождаются; «заражённые» — нет (их становится больше только от укусов)
		if not infected then
			zombieCount = math.max(0, zombieCount - 1)
			task.delay(CFG.ZOMBIE_RESPAWN, function()
				if zombieCount < CFG.ZOMBIES then spawnZombie() end
			end)
		end
	end)
	if rusher then
		task.delay(CFG.HORDE_LIFETIME, function()
			if m.Parent and hum.Health > 0 then m:Destroy() end
		end)
	end
	task.spawn(zombieBrain, m, hum, root, rusher)
end

local function clearZombies()
	for _, z in ipairs(zombiesLive:GetChildren()) do
		if z:GetAttribute("FCGuard") ~= true then z:Destroy() end -- охрана базы остаётся
	end
	zombieCount = 0
end

local function fillZombies()
	if not zombiesEnabled() or zombieDay() then return end
	while zombiesEnabled() and zombieCount < CFG.ZOMBIES do
		spawnZombie()
		task.wait(0.05)
	end
end

---------------------------------------------------------------- УДАР ИГРОКА
-- Клиент присылает только «ударил». Кого достал, считает сервер: ближайший зомби рядом, лучше тот, что впереди.
local punchEvent = Instance.new("RemoteEvent")
punchEvent.Name = "ZombiePunch"
punchEvent.Parent = Net
local lastPunch = {}
Players.PlayerRemoving:Connect(function(p) lastPunch[p] = nil end)

local function punchTarget(root)
	local best, bestScore
	for _, z in ipairs(zombiesLive:GetChildren()) do
		local h = z:FindFirstChildOfClass("Humanoid")
		local r = rootOf(z)
		if h and r and h.Health > 0 then
			local to = r.Position - root.Position
			local d = to.Magnitude
			if d < CFG.PUNCH_RANGE then
				local score = d + (to:Dot(root.CFrame.LookVector) < 0 and 6 or 0)
				if not best or score < bestScore then best, bestScore = { m = z, hum = h, root = r }, score end
			end
		end
	end
	if best then return best end -- зомби рядом важнее: по своим случайно не попадёшь
	for _, c in ipairs(civFolder:GetChildren()) do
		local h = c:FindFirstChildOfClass("Humanoid")
		local r = rootOf(c)
		if h and r and h.Health > 0 then
			local to = r.Position - root.Position
			local d = to.Magnitude
			if d < CFG.PUNCH_RANGE and to:Dot(root.CFrame.LookVector) > 0 and (not best or d < bestScore) then
				best, bestScore = { m = c, hum = h, root = r, civ = true }, d
			end
		end
	end
	return best
end

-- монеты из прохожего: падают на землю, подбирает тот, кто подошёл
local coinFolder = Instance.new("Folder")
coinFolder.Name = "FlyCrashDebris" -- под этим именем сканеры карты их пропускают
coinFolder.Parent = workspace
local function dropCoins(pos, count)
	local coins = {}
	for i = 1, count do
		local c = Instance.new("Part")
		c.Name = "Coin"
		c.Shape = Enum.PartType.Cylinder
		c.Size = Vector3.new(0.3, 1.5, 1.5)
		c.Color = Color3.fromRGB(255, 205, 50)
		c.Material = Enum.Material.Neon
		c.CanTouch, c.CanQuery = false, false
		local a = math.random() * math.pi * 2
		c.CFrame = CFrame.new(pos + Vector3.new(math.cos(a), 2, math.sin(a))) * CFrame.Angles(0, a, math.rad(90))
		c.AssemblyLinearVelocity = Vector3.new(math.cos(a) * 9, 26, math.sin(a) * 9)
		c.Parent = coinFolder
		coins[i] = c
	end
	task.spawn(function()
		task.wait(1) -- пусть сначала видно, как они сыплются
		for i = 1, count do -- дальше просто лежат: самолёты и лучи их не замечают
			coins[i].Anchored = true
			coins[i].CanCollide = false
		end
		local t0 = os.clock()
		while os.clock() - t0 < 20 do
			local left = 0
			for _, p in ipairs(Players:GetPlayers()) do
				local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				local got = 0
				for i = 1, count do
					local c = coins[i]
					if r and c and c.Parent and (c.Position - r.Position).Magnitude < 7 then
						c:Destroy()
						got += 1
					end
				end
				if got > 0 and api then
					pcall(function() api:Invoke("coins", p.UserId, got * CFG.COIN_VALUE) end)
				end
			end
			for i = 1, count do
				if coins[i].Parent then left += 1 end
			end
			if left == 0 then return end
			task.wait(0.15)
		end
		for i = 1, count do coins[i]:Destroy() end
	end)
end

---------------------------------------------------------------- ХАРАКТЕРЫ ПРОХОЖИХ
-- coward — убегает, fighter — лезет в драку, calm — терпит первый удар и ругается, rich — отдаёт кошелёк и убегает
local MOODS = { { "coward", 0.4 }, { "fighter", 0.3 }, { "calm", 0.18 }, { "rich", 0.12 } }
local LINES = {
	coward = { "А-а-а! Помогите!", "Не бейте меня!", "Я ничего не видел!", "Мама!" },
	fighter = { "Ах так?! Ну держись!", "Ты на кого руку поднял?", "Иди сюда!", "Сейчас получишь!" },
	calm = { "Эй, ты чего?", "Ещё раз тронешь — пожалеешь.", "Совсем уже?" },
	rich = { "Забирай кошелёк, только не бей!", "Вот деньги! Вот!", "Бери всё!" },
	yield = { "Всё-всё, сдаюсь!", "Ладно, твоя взяла!", "Ой, хватит!" },
	friend = { "Эй! Отстань от друга!", "Наших бьют!", "А ну отошёл от него!" },
	bored = { "То-то же!", "И чтоб больше не видел!", "Гуляй отсюда." },
	car = { "Эй! Это моя машина!", "Полиция! Угоняют!", "Стой! Куда?!", "Я за неё ещё кредит не выплатил!" },
	talk = { "А он ему и говорит…", "Ха-ха-ха!", "Да ладно?!", "Слышал, зомби видели?", "Пойдём в Макдоналдс?", "Я вчера на самолёте летал.", "Погода сегодня — класс.", "Ты где пропадал?" },
}
LINES.cuffed = { "Я ничего не делал!", "Полегче, начальник!", "Мне положен звонок!", "Ладно, ладно, иду…", "Вы ещё пожалеете!" }
LINES.free = { "Свобода!", "Фух, пронесло!", "Прощайте, лопухи!" }
LINES.thief = { "Не догонишь!", "Это не я!", "Атас, полиция!", "Ха-ха, кошелёк мой!" }
local holds = {} -- [владелец полицейской машины] = { token = машина, list = { кто сидит сзади } }
local copCache = {}
local function copCar(userId) -- запрос не чаще двух раз в секунду
	local c = copCache[userId]
	if not c or os.clock() - c.at > 0.5 then
		local ok, info = pcall(function() return api:Invoke("copCar", userId) end)
		c = { at = os.clock(), info = ok and info or nil }
		copCache[userId] = c
	end
	return c.info
end
local function nearestCop(pos, dist)
	local best, bd = nil, dist
	for _, p in ipairs(Players:GetPlayers()) do
		local r = p:GetAttribute("FCCop") and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		local d = r and (r.Position - pos).Magnitude
		if d and d < bd then best, bd = r, d end
	end
	return best
end
local function pickMood()
	local r = math.random()
	for _, e in ipairs(MOODS) do
		r -= e[2]
		if r <= 0 then return e[1] end
	end
	return "coward"
end
local function say(m, kind)
	local head = m:FindFirstChild("Head") or rootOf(m)
	if not head then return end
	local old = head:FindFirstChild("Say")
	if old then old:Destroy() end
	local bb = Instance.new("BillboardGui")
	bb.Name = "Say"
	bb.Size, bb.StudsOffset, bb.MaxDistance = UDim2.fromOffset(230, 34), Vector3.new(0, 3.2, 0), 70
	bb.AlwaysOnTop = true
	bb.Parent = head
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundColor3, l.BackgroundTransparency = UDim2.fromScale(1, 1), Color3.new(1, 1, 1), 0.1
	l.Font, l.TextScaled, l.TextColor3 = Enum.Font.GothamBold, true, Color3.fromRGB(30, 30, 36)
	l.Text = LINES[kind][math.random(#LINES[kind])]
	l.Parent = bb
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 10), UDim.new(0, 10), UDim.new(0, 7), UDim.new(0, 7)
	pad.Parent = l
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 12)
	round.Parent = l
	game:GetService("Debris"):AddItem(bb, 2.8)
end

-- компании: ведущий гуляет, остальные идут рядом с ним
local groups = {} -- [житель] = { want = сколько человек, members = { первый — ведущий } }
local function groupAlive(g)
	for i = #g.members, 1, -1 do
		local m = g.members[i]
		local h = m.Parent and m:FindFirstChildOfClass("Humanoid")
		if not h or h.Health <= 0 then
			groups[m] = nil
			table.remove(g.members, i)
		end
	end
	return g.members
end
local function startFight(m, player, now)
	m:SetAttribute("FightUser", player.UserId)
	m:SetAttribute("FightUntil", now + 15)
	m:SetAttribute("FightHits", 0)
	m:SetAttribute("FearUntil", nil)
end
local function friendsReact(victim, player, from, now)
	local g = groups[victim]
	if not g then return end
	for _, m in ipairs(groupAlive(g)) do
		local r = rootOf(m)
		if m ~= victim and r and (r.Position - from.Position).Magnitude < 45 and (m:GetAttribute("FightUntil") or 0) < now then
			if m:GetAttribute("Mood") == "fighter" then
				startFight(m, player, now)
				say(m, "friend")
			else
				m:SetAttribute("FearFrom", from.Position)
				m:SetAttribute("FearUntil", now + 6)
				if math.random() < 0.5 then say(m, "coward") end
			end
		end
	end
end

-- прохожий не погибает: падает, роняет монеты, встаёт — а дальше по характеру
local function punchCivilian(c, from, now, player)
	if now > (c.m:GetAttribute("WalletAt") or 0) then
		c.m:SetAttribute("PunchHits", 0)
		c.m:SetAttribute("WalletAt", now + CFG.CIV_WALLET)
	end
	local hits = (c.m:GetAttribute("PunchHits") or 0) + 1
	c.m:SetAttribute("PunchHits", hits)
	local down = hits >= 2 and 3 or 1.5
	local mood = c.m:GetAttribute("Mood") or "coward"
	local fights = (mood == "fighter" and hits < 3) or (mood == "calm" and hits == 2)
	if fights then
		down = 1
		startFight(c.m, player, now + down)
		say(c.m, "fighter")
	else
		local quiet = mood == "calm" and hits == 1 -- спокойный с первого раза только ругается
		c.m:SetAttribute("FightUntil", nil)
		c.m:SetAttribute("FearFrom", from.Position)
		c.m:SetAttribute("FearUntil", quiet and 0 or now + down + (mood == "coward" and 10 or 6))
		say(c.m, (mood == "fighter" or mood == "calm" and hits > 2) and "yield" or mood)
	end
	friendsReact(c.m, player, from, now)
	c.m:SetAttribute("StunUntil", now + down)
	local away = Vector3.new(c.root.Position.X - from.Position.X, 0, c.root.Position.Z - from.Position.Z)
	away = away.Magnitude > 0.1 and away.Unit or from.CFrame.LookVector
	c.hum.PlatformStand = true
	pcall(function() c.root.AssemblyLinearVelocity = away * 24 + Vector3.new(0, 18, 0) end)
	task.delay(down, function()
		if c.m.Parent and c.hum.Health > 0 and os.clock() >= (c.m:GetAttribute("StunUntil") or 0) - 0.05 then
			c.hum.PlatformStand = false
			pcall(function() c.hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
		end
	end)
	local n = CFG.CIV_COINS[hits]
	if mood == "rich" then n = hits == 1 and 8 or nil end -- отдал всё сразу
	if n then dropCoins(c.root.Position, n) end
	if not player:GetAttribute("FCCop") then player:SetAttribute("FCCrime", workspace:GetServerTimeNow() + 45) end -- за драку могут арестовать
end

punchEvent.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if now - (lastPunch[player] or 0) < CFG.PUNCH_COOLDOWN then return end
	lastPunch[player] = now
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if not (h and r and h.Health > 0) or h.SeatPart or player:GetAttribute("FCInLobby") == true then return end
	local z = punchTarget(r)
	if not z then return end
	if z.civ then
		punchCivilian(z, r, now, player)
		return
	end

	local hits = (z.m:GetAttribute("PunchHits") or 0) + 1
	local strong = (player:GetAttribute("FCStr") or 0) >= 60 -- накачался в спортзале: валит с одного удара
	local dead = hits >= CFG.PUNCH_HITS or (strong and z.m:GetAttribute("FCGuard") ~= true)
	z.m:SetAttribute("PunchHits", hits)
	z.m:SetAttribute("StunUntil", now + CFG.PUNCH_STUN)
	-- отлетает от игрока
	local away = Vector3.new(z.root.Position.X - r.Position.X, 0, z.root.Position.Z - r.Position.Z)
	away = away.Magnitude > 0.1 and away.Unit or r.CFrame.LookVector
	pcall(function()
		z.root.AssemblyLinearVelocity = away * (dead and 45 or 28) + Vector3.new(0, dead and 30 or 16, 0)
	end)
	-- красная вспышка
	local flash = Instance.new("Highlight")
	flash.FillColor = Color3.fromRGB(255, 40, 40)
	flash.FillTransparency = 0.35
	flash.OutlineTransparency = 1
	flash.Parent = z.m
	game:GetService("Debris"):AddItem(flash, 0.25)
	if dead then
		z.hum.Health = 0
	else
		z.hum.Health = math.max(1, z.hum.MaxHealth * (1 - hits / CFG.PUNCH_HITS))
	end
	if api then
		task.spawn(function()
			pcall(function() api:Invoke("zombiePunch", player.UserId, dead) end)
		end)
	end
end)

local settings = nil
pcall(function() settings = game:GetService("DataStoreService"):GetDataStore("FlyCrash_Enemy_v1") end)
local MODES = { zombies = true, guards = true, off = true }
local function setEnemyMode(mode, who)
	if not MODES[mode] or not Net or mode == enemyMode() then return end
	print("OutbreakServer: враги — " .. mode .. (who and (" (" .. who .. ")") or ""))
	Net:SetAttribute("EnemyMode", mode)
	clearZombies()
	local on = mode ~= "off"
	if Net:GetAttribute("ZombiesEnabled") ~= on then
		Net:SetAttribute("ZombiesEnabled", on) -- заполнит слушатель ниже
	elseif on then
		task.spawn(fillZombies)
	end
end
if zombieModeEvent then
	local lastSwitch = {}
	Players.PlayerRemoving:Connect(function(p) lastSwitch[p] = nil end)
	zombieModeEvent.OnServerEvent:Connect(function(player, mode)
		if type(mode) ~= "string" or not MODES[mode] then return end
		if os.clock() - (lastSwitch[player] or -1) < 0.4 then return end
		lastSwitch[player] = os.clock()
		setEnemyMode(mode, player.Name)
		-- выбор запоминается: в следующий раз он включится сам
		task.spawn(function()
			task.wait(3)
			if settings and player.Parent and enemyMode() == mode then
				pcall(function() settings:SetAsync("p_" .. player.UserId, mode) end)
			end
		end)
	end)
end
-- первый, кто зашёл на сервер, получает свой прошлый выбор
local function restoreMode(p)
	if not settings or #Players:GetPlayers() > 1 then return end
	local ok, mode = pcall(function() return settings:GetAsync("p_" .. p.UserId) end)
	if ok and type(mode) == "string" then setEnemyMode(mode, p.Name) end
end
Players.PlayerAdded:Connect(restoreMode)
for _, p in ipairs(Players:GetPlayers()) do task.spawn(restoreMode, p) end
-- Studio: можно переключить атрибут FlyCrash.ZombiesEnabled вручную
if Net then
	Net:GetAttributeChangedSignal("ZombiesEnabled"):Connect(function()
		if zombiesEnabled() then
			fillZombies()
		else
			clearZombies()
		end
	end)
end

-- ОРДА: толпа зомби появляется кольцом вокруг самолёта и бежит к нему
local hordeEvent = ServerStorage:WaitForChild("FlyCrashHorde", 30)
if hordeEvent then
	hordeEvent.Event:Connect(function(pos, count)
		for i = 1, count do
			local ang = math.random() * math.pi * 2
			local r = math.random(160, 240)
			local p = groundPos(pos.X + math.cos(ang) * r, pos.Z + math.sin(ang) * r)
			task.spawn(spawnZombie, p, true, true)
			if i % 4 == 0 then task.wait(0.1) end
		end
	end)
end

---------------------------------------------------------------- ПАССАЖИРЫ
local function nearestZombie(pos, radius)
	local best, bestD = nil, radius
	for _, z in ipairs(zombiesLive:GetChildren()) do
		local h = z:FindFirstChildOfClass("Humanoid")
		local r = rootOf(z)
		if h and r and h.Health > 0 then
			local d = (r.Position - pos).Magnitude
			if d < bestD then best, bestD = r, d end
		end
	end
	return best, bestD
end

local function moveToward(hum, pos, goal)
	local path = PathfindingService:CreatePath({
		AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 8,
	})
	local ok = pcall(function() path:ComputeAsync(pos, goal) end)
	if ok and path.Status == Enum.PathStatus.Success then
		local wps = path:GetWaypoints()
		local wp = wps[math.min(3, #wps)]
		if wp then
			if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
			hum:MoveTo(wp.Position)
			return
		end
	end
	hum:MoveTo(goal)
end

local SWING = Instance.new("Animation")
SWING.AnimationId = "rbxassetid://522635514"
local SLOTS = { Vector3.new(3.6, 0, 0.6), Vector3.new(-3.6, 0, 0.6), Vector3.new(0.4, 0, 4.2) }
local function civBrain(m, hum, root, area)
	local nextWander, pathTick = 0, 0
	local lastHit, swing = 0, nil
	local nextTalk = os.clock() + math.random(8, 40)
	while m.Parent and hum.Health > 0 do
		local now = os.clock()
		local pos = root.Position
		if now < (m:GetAttribute("StunUntil") or 0) then -- сбит с ног
			task.wait(0.2)
			continue
		end
		-- задержан: идёт за полицейским и садится в его машину
		local cuffed = m:GetAttribute("Cuffed")
		if cuffed then
			local cop = Players:GetPlayerByUserId(cuffed)
			local cr = cop and cop.Character and cop.Character:FindFirstChild("HumanoidRootPart")
			local d = cr and (cr.Position - pos).Magnitude or math.huge
			local car = cop and copCar(cuffed)
			if not car or d > 170 then
				m:SetAttribute("Cuffed", nil)
				m:SetAttribute("Thief", nil)
				say(m, "free")
				task.wait(0.5)
				continue
			end
			local h = holds[car.owner]
			if not h or h.token ~= car.token then
				h = { token = car.token, list = {} }
				holds[car.owner] = h
			end
			local toCar = Vector3.new(car.pos.X - pos.X, 0, car.pos.Z - pos.Z).Magnitude
			if toCar < car.radius + 8 and car.speed < 6 and #h.list < 4 then
				table.insert(h.list, { kind = m:GetAttribute("CuffKind"), by = cuffed, body = m:Clone() })
				pcall(function()
					api:Invoke("copJail", car.owner, #h.list)
					api:Invoke("cafeToast", cuffed, ("В машине задержанных: %d из 4. Вези в участок — метка на экране"):format(#h.list))
				end)
				m:Destroy()
				task.delay(CFG.CIV_RESPAWN, spawnCivilian)
				return
			end
			-- рядом с машиной идёт прямо к ней, иначе — за полицейским
			local goal = toCar < 26 and car.pos or cr.Position - cr.CFrame.LookVector * 4
			if toCar < 26 or d > 5.5 then
				hum.WalkSpeed = d > 30 and 42 or d > 10 and 27 or 14
				hum:MoveTo(Vector3.new(goal.X, pos.Y, goal.Z))
			end
			task.wait(0.2)
			continue
		end
		-- вор: увидел полицейского — бежит, но медленнее бегущего игрока
		if m:GetAttribute("Thief") then
			local cr = nearestCop(pos, 75)
			if cr then
				local away = Vector3.new(pos.X - cr.Position.X, 0, pos.Z - cr.Position.Z)
				away = away.Magnitude > 0.1 and away.Unit or Vector3.new(1, 0, 0)
				local turn = CFrame.Angles(0, math.sin(now * 0.9 + pos.X) * 0.6, 0) -- петляет
				hum.WalkSpeed = 23
				hum:MoveTo(pos + turn:VectorToWorldSpace(away) * 40)
				if math.random() < 0.03 then say(m, "thief") end
				task.wait(0.3)
				continue
			end
		end
		-- драка: бежит за обидчиком и бьёт, как зомби. Выдыхается через 15 секунд или после шести ударов
		if now < (m:GetAttribute("FightUntil") or 0) then
			local foe = Players:GetPlayerByUserId(m:GetAttribute("FightUser") or 0)
			local ch = foe and foe.Character
			local fh = ch and ch:FindFirstChildOfClass("Humanoid")
			local fr = ch and ch:FindFirstChild("HumanoidRootPart")
			local d = fr and (fr.Position - pos).Magnitude or math.huge
			local done = m:GetAttribute("FightHits") or 0
			if not fh or fh.Health <= 0 or fh.SeatPart or d > 90 or done >= 6 or fh.Health <= 15 then
				m:SetAttribute("FightUntil", nil)
				if done > 0 then say(m, "bored") end
			else
				hum.WalkSpeed = 18 -- игрок идёт 26: от драчуна можно уйти
				hum:MoveTo(d > 3.5 and fr.Position or pos + (fr.Position - pos) * 0.05) -- вплотную не лезет, но поворачивается лицом
				if d < 5.5 and now - lastHit > 1.1 then
					lastHit = now
					m:SetAttribute("FightHits", done + 1)
					if not swing then
						local animator = hum:FindFirstChildOfClass("Animator")
						local ok, tr = pcall(function() return animator:LoadAnimation(SWING) end)
						if ok and tr then
							tr.Priority = Enum.AnimationPriority.Action
							swing = tr
						end
					end
					if swing then swing:Play(0.05) end
					fh:TakeDamage(7)
				end
				task.wait(0.15)
				continue
			end
		end
		local fear = m:GetAttribute("FearFrom")
		if fear and now < (m:GetAttribute("FearUntil") or 0) then -- убегает от обидчика
			local away = Vector3.new(pos.X - fear.X, 0, pos.Z - fear.Z)
			if away.Magnitude < 0.1 then away = Vector3.new(1, 0, 0) end
			hum.WalkSpeed = CFG.CIV_RUN
			hum:MoveTo(pos + away.Unit * 40)
			task.wait(0.4)
			continue
		end
		-- ищем ближайший самолёт со свободными местами
		local best, bestD = nil, CFG.BOARD_SEARCH
		if api then
			local ok, list = pcall(function() return api:Invoke("boardable") end)
			if ok and list then
				for _, pl in ipairs(list) do
					local d = Vector3.new(pl.pos.X - pos.X, 0, pl.pos.Z - pos.Z).Magnitude
					if d < bestD then best, bestD = pl, d end
				end
			end
		end
		local z = nearestZombie(pos, 60)
		if best then
			hum.WalkSpeed = CFG.CIV_RUN
			pathTick += 1
			-- путь пересчитываем не каждый тик: 30 пассажиров и полный поиск каждый кадр кладут сервер
			if pathTick % 3 == 1 then
				moveToward(hum, pos, Vector3.new(best.pos.X, pos.Y, best.pos.Z))
			end
			if bestD < best.radius then
				local ok, boarded = pcall(function() return api:Invoke("board", best.id) end)
				if ok and boarded then
					m:Destroy()
					task.delay(CFG.CIV_RESPAWN, spawnCivilian)
					return
				end
			end
		elseif z then
			hum.WalkSpeed = CFG.CIV_RUN
			local away = pos - z.Position
			away = Vector3.new(away.X, 0, away.Z)
			if away.Magnitude < 0.1 then away = Vector3.new(1, 0, 0) end
			hum:MoveTo(pos + away.Unit * 40)
		elseif groups[m] and groupAlive(groups[m])[1] ~= m and groups[m].members[1] then -- идёт рядом со своей компанией
			local g = groups[m]
			local lead = rootOf(g.members[1])
			local k = table.find(g.members, m) or 2
			if lead then
				local goal = lead.CFrame * SLOTS[(k - 2) % #SLOTS + 1] + lead.AssemblyLinearVelocity * 0.5
				local d = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z).Magnitude
				if d > 2.5 then
					hum.WalkSpeed = d > 40 and 18 or d > 9 and 12 or 8.5
					hum:MoveTo(Vector3.new(goal.X, pos.Y, goal.Z))
				end
			end
		elseif now > nextWander then
			nextWander = now + math.random(3, 7)
			hum.WalkSpeed = 8
			-- гуляем только в пределах посадочного перрона
			local a = area
			local wide = (a.x[2] - a.x[1]) > 200
			local long = (a.z[2] - a.z[1]) > 200 -- тротуар вдоль улицы: шагаем далеко вдоль неё
			local tx = math.clamp(pos.X + (wide and math.random(-70, 70) or math.random(-20, 20)), a.x[1], a.x[2])
			local tz = math.clamp(pos.Z + ((wide or long) and math.random(-70, 70) or math.random(-30, 30)), a.z[1], a.z[2])
			hum:MoveTo(Vector3.new(tx, pos.Y, tz))
		end
		if now > nextTalk then
			nextTalk = now + math.random(25, 60)
			if groups[m] and #groups[m].members > 1 and not best and not z then say(m, "talk") end
		end
		task.wait(0.4)
	end
end

-- тротуары центра: узкие полосы вдоль улиц (числа — из MapFeatures.buildCity: улицы через 150 по X и 141 по Z)
local STREET_STRIPS = {}
do
	local function sw(w) return w / 2 + 2, w / 2 + 5 end -- от оси улицы до полосы тротуара
	for _, x in ipairs({ -2750, -2600, -2450, -2300 }) do
		local a, b = sw(x == -2750 and 40 or 22)
		for _, sgn in ipairs({ -1, 1 }) do
			local x0, x1 = x + sgn * a, x + sgn * b
			table.insert(STREET_STRIPS, { x = { math.floor(math.min(x0, x1)), math.ceil(math.max(x0, x1)) }, z = { 2330, 3380 } })
		end
	end
	for j = 4, 8 do
		local z = 2150 + 141 * (j - 1)
		local a, b = sw(j == 6 and 40 or 22)
		for _, sgn in ipairs({ -1, 1 }) do
			local z0, z1 = z + sgn * a, z + sgn * b
			table.insert(STREET_STRIPS, { x = { -3180, -2220 }, z = { math.floor(math.min(z0, z1)), math.ceil(math.max(z0, z1)) } })
		end
	end
end

local NAMES = { "Мила", "Дядя Саша", "Аня", "Кирилл", "Софа", "Игорь", "Вероника", "Степан", "Юля", "Борис", "Лена", "Макс",
	"Тётя Галя", "Паша", "Даша", "Рома", "Катя", "Гоша", "Ника", "Виктор", "Злата", "Тимур", "Оля", "Федя", "Йован", "Милица", "Марко", "Ана" }
spawnCivilian = function(fromTraffic)
	-- привезённые NPC-машинами — сверх обычного лимита, но не бесконечно
	local cap = fromTraffic == true and CFG.CIVILIANS + 12 or CFG.CIVILIANS
	if #civTemplates == 0 or #civFolder:GetChildren() >= cap then return end
	local m = civTemplates[math.random(#civTemplates)]:Clone()
	local hum = m:FindFirstChildOfClass("Humanoid")
	local root = rootOf(m)
	if not hum or not root then
		m:Destroy()
		return
	end
	-- поровну: на главном перроне и у городского терминала (если он построен)
	local area = CFG.CIV_AREA
	if fromTraffic ~= true and workspace:FindFirstChild("CityAirport") then
		local city, street = 0, 0
		for _, c in ipairs(civFolder:GetChildren()) do
			if c:GetAttribute("CivCity") then city += 1 end
			if c:GetAttribute("CivStreet") then street += 1 end
		end
		if street < CFG.CIV_STREET then -- прохожий: полоска тротуара вдоль одной из улиц центра
			area = STREET_STRIPS[math.random(#STREET_STRIPS)]
			m:SetAttribute("CivStreet", true)
		elseif city < 16 then
			area = CFG.CIV_AREA_CITY
			m:SetAttribute("CivCity", true)
		end
	end
	m:SetAttribute("Mood", pickMood())
	hum.DisplayName = NAMES[math.random(#NAMES)]
	hum.NameDisplayDistance = 45
	-- кто-то гуляет один, кто-то вдвоём, кто-то компанией: сначала добираем начатые компании
	local at, team
	for _, c in ipairs(fromTraffic ~= true and civFolder:GetChildren() or {}) do
		local g = groups[c]
		if g and g.area == area and #groupAlive(g) > 0 and #g.members < g.want then
			local lead = rootOf(g.members[1])
			if lead then
				team = g
				at = groundPos(lead.Position.X + math.random(-5, 5), lead.Position.Z + math.random(-5, 5))
				break
			end
		end
	end
	if not team then
		local r = math.random()
		team = { want = r < 0.4 and 1 or r < 0.72 and 2 or math.random(3, 4), area = area, members = {} }
	end
	table.insert(team.members, m)
	groups[m] = team
	m:PivotTo(CFrame.new(at or randIn(area)) * CFrame.Angles(0, math.rad(math.random(0, 359)), 0))
	hum.WalkSpeed = 8
	m.Parent = civFolder
	m.Destroying:Connect(function() groups[m] = nil end)
	pcall(function() root:SetNetworkOwner(nil) end)
	setupAnimation(m, hum)
	hum.Died:Connect(function()
		task.delay(3, function() m:Destroy() end)
		task.delay(CFG.CIV_RESPAWN, spawnCivilian)
	end)
	task.spawn(civBrain, m, hum, root, area)
end

-- у водителя отняли машину: он вылетает на дорогу и ведёт себя по характеру
do
	local ev = Instance.new("BindableEvent")
	ev.Name = "FlyCrashDriverOut"
	ev.Parent = ServerStorage
	local out = 0
	ev.Event:Connect(function(cf, player)
		if #civTemplates == 0 or out >= 5 or typeof(cf) ~= "CFrame" then return end
		local m = civTemplates[math.random(#civTemplates)]:Clone()
		local hum, root = m:FindFirstChildOfClass("Humanoid"), rootOf(m)
		if not hum or not root then m:Destroy() return end
		out += 1
		local p = (cf * CFrame.new(-8, 4, 0)).Position
		m:SetAttribute("Mood", math.random() < 0.55 and "fighter" or pickMood())
		hum.DisplayName = "Водитель"
		hum.NameDisplayDistance = 45
		m:PivotTo(CFrame.new(p))
		m.Parent = civFolder
		pcall(function() root:SetNetworkOwner(nil) end)
		setupAnimation(m, hum)
		root.AssemblyLinearVelocity = cf.RightVector * -14 + Vector3.new(0, 12, 0)
		say(m, "car")
		local now = os.clock()
		m:SetAttribute("StunUntil", now + 0.8)
		if m:GetAttribute("Mood") == "fighter" and typeof(player) == "Instance" then
			startFight(m, player, now + 1)
		else
			m:SetAttribute("FearFrom", cf.Position)
			m:SetAttribute("FearUntil", now + 7)
		end
		local area = { x = { math.floor(p.X - 50), math.floor(p.X + 50) }, z = { math.floor(p.Z - 50), math.floor(p.Z + 50) } }
		task.spawn(civBrain, m, hum, root, area)
		task.delay(60, function()
			out -= 1
			if m.Parent then m:Destroy() end
		end)
	end)
end

-- NPC-машины, удравшие от орды, высаживают людей у аэропорта — они встают в очередь на рейс
do
	local ev = Instance.new("BindableEvent")
	ev.Name = "FlyCrashSpawnCivs"
	ev.Parent = ServerStorage
	ev.Event:Connect(function(count)
		for _ = 1, math.clamp(tonumber(count) or 0, 0, 6) do
			spawnCivilian(true)
			task.wait(0.2)
		end
	end)
end

---------------------------------------------------------------- ПОЛИЦИЯ: арест, участок и камера
task.spawn(function()
	local PAY = { thief = { 80, "Пойман вор" }, brawl = { 50, "Пойман драчун" }, clean = { 5, "Невиновен, отпустили" } }
	local ev = Instance.new("RemoteEvent")
	ev.Name = "PoliceArrest"
	ev.Parent = Net
	local last = {}
	Players.PlayerRemoving:Connect(function(p)
		last[p] = nil
		holds[p.UserId] = nil
		copCache[p.UserId] = nil
	end)
	local function tell(id, text) pcall(function() api:Invoke("cafeToast", id, text) end) end
	ev.OnServerEvent:Connect(function(p, who)
		local now = os.clock()
		if typeof(who) ~= "Instance" or not p:GetAttribute("FCCop") or now - (last[p] or 0) < 0.4 then return end
		last[p] = now
		if who:IsA("Player") then
			pcall(function() api:Invoke("copPlayer", p.UserId, who.UserId) end)
			return
		end
		local ch = p.Character
		local h, r = ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
		local wr, wh = who.Parent == civFolder and rootOf(who), who:FindFirstChildOfClass("Humanoid")
		if not h or not r or h.Health <= 0 or h.SeatPart or not wr or not wh or wh.Health <= 0 or who:GetAttribute("Cuffed") then return end
		if (wr.Position - r.Position).Magnitude > 13 then return end
		local kind = who:GetAttribute("Thief") and "thief" or (who:GetAttribute("FightUntil") or 0) > now and "brawl" or "clean"
		who:SetAttribute("CuffKind", kind)
		who:SetAttribute("Cuffed", p.UserId)
		who:SetAttribute("FightUntil", nil)
		who:SetAttribute("FearUntil", nil)
		wh.PlatformStand = false
		say(who, "cuffed")
		local tag = who:FindFirstChild("ThiefTag", true)
		if tag then tag:Destroy() end
		tell(p.UserId, kind == "clean" and "Задержан. Но, кажется, он ничего не сделал…" or "Задержан! Веди его к своей машине")
	end)

	-- участок: через дорогу от аэродрома, рядом с трассой
	while not workspace:GetAttribute("MapDone") do task.wait(1) end
	local t0 = os.clock()
	while not workspace:FindFirstChild("DealerGarage") and os.clock() - t0 < 12 do task.wait(0.5) end
	local over = OverlapParams.new()
	over.FilterType = Enum.RaycastFilterType.Exclude
	local skip = { workspace.Terrain, zombiesLive, civFolder }
	for _, n in ipairs({ "Vegetation", "Traffic", "WorldBounds", "TireTracks", "Flights", "BotPilots" }) do
		local x = workspace:FindFirstChild(n)
		if x then table.insert(skip, x) end
	end
	over.FilterDescendantsInstances = skip
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace:FindFirstChild("Roads") or workspace.Terrain }
	local at
	for _, z in ipairs({ 560, 740, 800, 1000, 1080, 1160, 1250, 1350, -120, -220, -320, -420, -740, -820, -900 }) do
		local hit = workspace:Raycast(Vector3.new(-700, 300, z), Vector3.new(0, -400, 0), rp)
		local y = hit and hit.Position.Y or 1.2
		if #workspace:GetPartBoundsInBox(CFrame.new(-775, y + 14, z), Vector3.new(96, 24, 60), over) == 0 then
			at = Vector3.new(-796, y - 0.5, z)
			break
		end
	end
	if not at then
		warn("OutbreakServer: полицейскому участку не нашлось места")
		return
	end
	workspace.Terrain:FillBlock(CFrame.new(-771, at.Y - 8, at.Z), Vector3.new(112, 16, 72), Enum.Material.Grass)
	workspace.Terrain:FillBlock(CFrame.new(-771, at.Y + 22, at.Z), Vector3.new(112, 44, 72), Enum.Material.Air)
	local veg = workspace:FindFirstChild("Vegetation")
	for _, q in ipairs(veg and veg:GetChildren() or {}) do
		if q:IsA("BasePart") and math.abs(q.Position.X + 771) < 64 and math.abs(q.Position.Z - at.Z) < 44 then q:Destroy() end
	end
	local house = Instance.new("Model")
	house.Name = "PoliceStation"
	local base = CFrame.new(at) * CFrame.Angles(0, math.rad(-90), 0) -- перёд (−Z) к трассе
	local M = Enum.Material
	local BLUE, WHITE, GREY, DARK = Color3.fromRGB(30, 80, 180), Color3.fromRGB(232, 236, 242), Color3.fromRGB(130, 134, 140), Color3.fromRGB(50, 54, 60)
	local function part(name, size, cf, color, mat, ghost)
		local q = Instance.new("Part")
		q.Name, q.Size, q.CFrame, q.Color, q.Material = name, size, base * cf, color, mat or M.SmoothPlastic
		q.Anchored = true
		if ghost then q.CanCollide, q.CanQuery, q.CanTouch = false, false, false end
		q.Parent = house
		return q
	end
	part("Floor", Vector3.new(46, 0.6, 34), CFrame.new(0, 0.1, 0), GREY, M.Concrete)
	part("Back", Vector3.new(46, 16, 1), CFrame.new(0, 8, 16.5), WHITE)
	for _, s in ipairs({ -22.5, 22.5 }) do part("Side", Vector3.new(1, 16, 34), CFrame.new(s, 8, 0), WHITE) end
	part("Middle", Vector3.new(1, 16, 34), CFrame.new(0, 8, 0), WHITE)
	part("Roof", Vector3.new(49, 1, 37), CFrame.new(0, 16.5, 0), DARK)
	part("Stripe", Vector3.new(47, 2, 0.4), CFrame.new(0, 14.5, -17), BLUE)
	-- слева (если смотреть с дороги) — дежурная часть, справа — камера с решёткой
	part("Front", Vector3.new(8, 14, 1), CFrame.new(18.5, 7, -16.5), WHITE)
	part("Front", Vector3.new(7, 14, 1), CFrame.new(3.5, 7, -16.5), WHITE)
	part("Desk", Vector3.new(12, 3.6, 2.4), CFrame.new(11, 2.2, 3), Color3.fromRGB(110, 78, 50), M.Wood)
	part("Lamp", Vector3.new(8, 0.4, 2), CFrame.new(11, 15.7, 0), Color3.fromRGB(240, 246, 255), M.Neon, true)
	for i = 0, 10 do part("Bars", Vector3.new(0.5, 14, 0.5), CFrame.new(-21.5 + i * 2.1, 7.3, -16.5), DARK, M.Metal) end
	part("BarTop", Vector3.new(22, 0.6, 0.6), CFrame.new(-11.2, 10, -16.5), DARK, M.Metal)
	part("BarLow", Vector3.new(22, 0.6, 0.6), CFrame.new(-11.2, 4, -16.5), DARK, M.Metal)
	part("Bunk", Vector3.new(14, 1.6, 4), CFrame.new(-12, 1.2, 14), Color3.fromRGB(90, 96, 104), M.Metal)
	local sign = part("Sign", Vector3.new(36, 5, 0.6), CFrame.new(0, 19.5, -17.6), BLUE)
	local sg = Instance.new("SurfaceGui")
	sg.Face, sg.SizingMode, sg.PixelsPerStud = Enum.NormalId.Front, Enum.SurfaceGuiSizingMode.PixelsPerStud, 20
	sg.Parent = sign
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency, l.TextScaled = UDim2.fromScale(1, 1), 1, true
	l.Font, l.TextColor3, l.Text = Enum.Font.GothamBlack, Color3.new(1, 1, 1), "ПОЛИЦИЯ · УЧАСТОК"
	l.Parent = sg
	part("PadSlab", Vector3.new(30, 0.6, 34), CFrame.new(0, 0.1, -33), DARK, M.Asphalt)
	part("Drive", Vector3.new(26, 0.6, 36), CFrame.new(0, 0.12, -67), DARK, M.Asphalt)
	local pad = part("StationPad", Vector3.new(26, 0.12, 30), CFrame.new(0, 0.5, -33), Color3.fromRGB(60, 140, 255), M.Neon, true)
	pad.Transparency = 0.5
	pcall(function() house.ModelStreamingMode = Enum.ModelStreamingMode.Persistent end)
	house.Parent = workspace
	print(("OutbreakServer: полицейский участок — %.0f, %.0f"):format(at.X, at.Z))

	-- сдать задержанных: остановиться на синей площадке
	local cell = {}
	local function lockUp(body)
		local hum, root = body:FindFirstChildOfClass("Humanoid"), rootOf(body)
		if not hum or not root then body:Destroy() return end
		for _, d in ipairs(body:GetDescendants()) do
			if d:IsA("BillboardGui") then d:Destroy() end
		end
		for _, k in ipairs({ "Cuffed", "Thief", "StunUntil" }) do body:SetAttribute(k, nil) end
		root.Anchored = true
		local i = #cell + 1
		for k = 1, 8 do if not cell[k] then i = k break end end
		cell[i] = body
		local spot = base * CFrame.new(-19 + ((i - 1) % 4) * 4.8, 0.4 + hum.HipHeight + root.Size.Y / 2, i > 4 and 2 or -8)
		body:PivotTo(spot) -- лицом к решётке
		body.Parent = house
		setupAnimation(body, hum)
		say(body, "cuffed")
		task.delay(70, function()
			if cell[i] == body then cell[i] = nil end
			body:Destroy()
		end)
	end
	local function deliver()
		for id, h in pairs(holds) do
			if #h.list > 0 then
				local car = copCar(id)
				if not car or car.token ~= h.token then
					holds[id] = nil -- машину потеряли: задержанные сбежали
					tell(id, "Задержанные сбежали!")
				else
					local o = pad.CFrame:PointToObjectSpace(car.pos)
					if math.abs(o.X) < 13 + car.radius and math.abs(o.Z) < 15 + car.radius and math.abs(o.Y) < 14 and car.speed < 4 then
						holds[id] = nil
						pcall(function() api:Invoke("copJail", id, 0) end)
						for _, e in ipairs(h.list) do
							local pay = PAY[e.kind] or PAY.clean
							for _, p in ipairs(Players:GetPlayers()) do -- напарнику платят столько же
								if p:GetAttribute("FCCop") == id then
									pcall(function() api:Invoke("copEarn", p.UserId, pay[1], pay[2]) end)
								end
							end
							if e.kind == "clean" then e.body:Destroy() else lockUp(e.body) end
							task.wait(0.6)
						end
					end
				end
			end
		end
	end

	-- воры появляются, только когда есть кому ловить
	local function tagThief(m)
		local head = m:FindFirstChild("Head") or rootOf(m)
		m:SetAttribute("Thief", true)
		local bb = Instance.new("BillboardGui")
		bb.Name = "ThiefTag"
		bb.Size, bb.StudsOffset, bb.MaxDistance, bb.AlwaysOnTop = UDim2.fromOffset(90, 30), Vector3.new(0, 4.6, 0), 420, true
		bb.Parent = head
		local tl = Instance.new("TextLabel")
		tl.Size, tl.BackgroundColor3, tl.BackgroundTransparency = UDim2.fromScale(1, 1), Color3.fromRGB(200, 40, 40), 0.1
		tl.Font, tl.TextScaled, tl.TextColor3, tl.Text = Enum.Font.GothamBlack, true, Color3.new(1, 1, 1), "ВОР!"
		tl.Parent = bb
		Instance.new("UICorner").Parent = tl
		task.delay(150, function()
			if m.Parent and not m:GetAttribute("Cuffed") then
				m:SetAttribute("Thief", nil)
				bb:Destroy()
			end
		end)
	end
	local nextThief, told = 0, {}
	while true do
		task.wait(0.5)
		pcall(deliver)
		local now = os.clock()
		if now > nextThief then
			nextThief = now + 12
			for _, p in ipairs(Players:GetPlayers()) do
				local r = p:GetAttribute("FCCop") and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if r then
					if not told[p] then
						told[p] = true
						tell(p.UserId, "Ты полицейский! Лови воров с красной меткой и вези в участок")
					end
					local thieves, pool = 0, {}
					for _, m in ipairs(civFolder:GetChildren()) do
						local mr = rootOf(m)
						if mr and (mr.Position - r.Position).Magnitude < 900 then
							if m:GetAttribute("Thief") then
								thieves += 1
							elseif not m:GetAttribute("Cuffed") and (mr.Position - r.Position).Magnitude > 35 then
								table.insert(pool, m)
							end
						end
					end
					if thieves < 2 and #pool > 0 then tagThief(pool[math.random(#pool)]) end
				else
					told[p] = nil
				end
			end
		end
	end
end)

---------------------------------------------------------------- КАФЕ: купить еду или встать за кассу
-- Координаты P(x, y, z) — в исходном размере модели, FlyCrashServer увеличил её и записал MapO и MapS.
LINES.thanks = { "Спасибо!", "Ням, вкуснятина!", "О, горяченькое!", "Лучшее кафе в городе!", "Сдачи не надо!" }
LINES.wrong = { "Я это не заказывал!", "Это что вообще?", "Вы меня слушали?", "Не то!" }
LINES.late = { "Сколько можно ждать?!", "Я уже состарился тут!", "Всё, пойду в другое место!", "Жалобную книгу!" }
LINES.boom = { "Спасайся кто может!", "Мой бургер!", "Бежим!" }
local cafeEvent = Instance.new("RemoteEvent")
cafeEvent.Name = "CafeShift"
cafeEvent.Parent = Net
local cafeGuests = Instance.new("Folder")
cafeGuests.Name = "Guests"
cafeGuests.Parent = workspace
local homeFood = ServerStorage:FindFirstChild("HomeFood") or Instance.new("BindableEvent") -- еда с домашней кухни (MapFeatures)
homeFood.Name = "HomeFood"
homeFood.Parent = ServerStorage
-- одно и то же заведение в двух видах: Макдоналдс у аэродрома (с кухней) и Бруно Бар в городе
local function runCafe(bar)
	-- название, значок, цена и сытность — из ShopCatalog; здесь только оплата кассиру (pay) и место на прилавке (z)
	local SHOP_ID = bar and "bar" or "cafe"
	local FOOD = bar and {
		lemonade = { pay = 6, z = 78.2 + 2.2 },
		fries = { pay = 5, z = 81.8 },
		kvass = { pay = 5, z = 86.6 },
	} or {
		burger = { pay = 6, z = 78.2 },
		fries = { pay = 5, z = 80.9 },
		cola = { pay = 4, z = 86.6 },
	}
	for id, f in pairs(FOOD) do
		local it = Catalog.get(id)
		f.name, f.icon, f.price, f.heal = it.name, it.icon, it.price, it.heal
	end
	-- сувениры и внешность: стоят на краю прилавка, за второй кассой
	local MERCH = bar and { { "mug_bruno", 91.3 }, { "bandana_bruno", 92.5 } } or { { "cap_burger", 91.6 } }
	local KINDS = bar and { "lemonade", "fries", "kvass" } or { "burger", "fries", "cola" }
	local shops = workspace:WaitForChild(bar and "City" or "Buildings", 180)
	if not shops then return end
	local shop
	repeat
		task.wait(1)
		if bar then
			local city = workspace:FindFirstChild("City") -- город строится заново при запуске
			local m = city and city:FindFirstChild("BrunoBar", true)
			if m and m:GetAttribute("MapS") then shop = m end
		else
			for _, m in ipairs(shops:GetChildren()) do
				if m:GetAttribute("MapS") then shop = m end
			end
		end
	until shop
	local O, S = shop:GetAttribute("MapO"), shop:GetAttribute("MapS")
	local function P(x, y, z) return O + Vector3.new(x, y, z) * S end
	print(("FlyCrash: магазины: %s найден (%s), ставлю прилавок"):format(bar and "Бруно Бар" or "бургерная", shop:GetFullName()))
	local FLOOR, STAFF, GUEST = 0.5, 1.5, 1 -- пол; высота подставок у кассы: прилавок после увеличения человеку по шею
	local shift = nil -- { player, root, … }
	local event, folderG = cafeEvent, cafeGuests
	pcall(function()
		local PS = game:GetService("PhysicsService")
		PS:RegisterCollisionGroup("Guests")
		PS:CollisionGroupSetCollidable("Guests", "Guests", false) -- в очереди не толкаются
	end)
	local function open() return shop.Parent ~= nil end

	-- еда из деталей; held — приварена к руке, иначе стоит на месте
	local RED, WHITE, BUN = Color3.fromRGB(200, 30, 35), Color3.fromRGB(245, 245, 245), Color3.fromRGB(214, 150, 80)
	local CYL = Enum.PartType.Cylinder
	local SHAPES = setmetatable({}, { __index = Catalog.SHAPES }) -- еда из каталога + полуфабрикаты кухни
	SHAPES.patty = {
		{ CYL, Vector3.new(0.22, 1.6, 1.6), Color3.fromRGB(95, 55, 35), 0.12 }, { CYL, Vector3.new(0.22, 1.6, 1.6), Color3.fromRGB(105, 62, 40), 0.38 },
	}
	SHAPES.hotfries = {
		{ nil, Vector3.new(1.5, 0.5, 1.1), Color3.fromRGB(150, 155, 160), 0.3 }, { nil, Vector3.new(1.2, 0.3, 0.2), Color3.fromRGB(255, 215, 80), 0.65 },
		{ nil, Vector3.new(0.2, 0.3, 0.9), Color3.fromRGB(255, 205, 70), 0.75, 0.3 }, { nil, Vector3.new(1, 0.3, 0.2), Color3.fromRGB(255, 220, 95), 0.8, -0.1 },
	}
	local function food(kind, cf, hand)
		local m = Instance.new("Model")
		m.Name = "CafeFood"
		local first
		for _, d in ipairs(SHAPES[kind]) do
			local q = Instance.new("Part")
			q.Size, q.Color, q.Material = d[2], d[3], Enum.Material.SmoothPlastic
			q.CFrame = cf * CFrame.new(d[5] or 0, d[4], d[6] or 0)
			if d[1] then
				q.Shape = d[1]
				q.CFrame = q.CFrame * CFrame.Angles(0, 0, math.rad(90))
			end
			q.CanCollide, q.CanQuery, q.CanTouch, q.Massless = false, false, false, true
			q.Anchored = hand == nil
			q.Parent = m
			first = first or q
			if hand then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = hand, q
				w.Parent = q
			end
		end
		m.PrimaryPart = first
		return m
	end
	local function handOf(ch) return ch and (ch:FindFirstChild("RightHand") or ch:FindFirstChild("Right Arm")) end
	local function give(ch, kind)
		local hand = handOf(ch)
		if not hand then return nil end
		local f = food(kind, hand.CFrame * CFrame.new(0, -0.5, -0.5) * CFrame.Angles(math.rad(-90), 0, 0), hand)
		f.Parent = ch
		return f
	end
	local function board(adornee, text, color, size, dist)
		local bb = Instance.new("BillboardGui")
		bb.Name = "Board"
		bb.Size, bb.StudsOffset, bb.MaxDistance = size or UDim2.fromOffset(170, 40), Vector3.new(0, 2.6, 0), dist or 45
		bb.AlwaysOnTop = true
		bb.Parent = adornee
		local l = Instance.new("TextLabel")
		l.Size, l.BackgroundTransparency = UDim2.fromScale(1, 1), 1
		l.Font, l.TextScaled, l.TextColor3, l.TextStrokeTransparency = Enum.Font.GothamBlack, true, color, 0.2
		l.Text = text
		l.Parent = bb
		return l
	end
	local function block(name, size, cf, color)
		local q = Instance.new("Part")
		q.Name, q.Size, q.CFrame, q.Color = name, size, cf, color
		q.Material, q.Anchored = Enum.Material.WoodPlanks, true
		q.Parent = shop
		return q
	end
	local base = P(0, FLOOR, 0).Y
	block("StaffStep", Vector3.new(3 * S, STAFF, 17 * S), CFrame.new(P(-241.1, FLOOR, 84.5) + Vector3.new(0, STAFF / 2, 0)), Color3.fromRGB(120, 90, 60))
	block("GuestStep", Vector3.new(3.4 * S, GUEST, 17 * S), CFrame.new(P(-234.2, FLOOR, 84.5) + Vector3.new(0, GUEST / 2, 0)), Color3.fromRGB(96, 98, 104))

	---------------- что в руках у повара и что стоит на выдаче
	local eating, hold = {}, {} -- hold[игрок] = { kind, ch, model }
	local lastCook = {} -- когда игрок последний раз что-то делал на кухне
	local function setHold(p, kind)
		local h = hold[p]
		if h and h.model then h.model:Destroy() end
		hold[p] = nil
		local ch = p.Character
		if kind and ch then hold[p] = { kind = kind, ch = ch, model = give(ch, kind) } end
		if p.Parent then p:SetAttribute("FCHold", hold[p] and kind or nil) end
	end
	Players.PlayerRemoving:Connect(function(p)
		setHold(p, nil)
		eating[p], lastCook[p] = nil, nil
	end)
	local function cooking() -- на кухне кто-то работает: гости готовы подождать горячее
		for p, t in pairs(lastCook) do
			if p.Parent and os.clock() - t < 45 then return true end
		end
		return false
	end
	local stock = { burger = {}, fries = {} }
	local STOCK_Z = { burger = 85.5, fries = 87.1 }
	local function takeStock(kind)
		local list = stock[kind]
		if not list or #list == 0 then return false end
		table.remove(list):Destroy()
		return true
	end
	local function mark(pr, need) pr:SetAttribute("Hold", need) end -- кнопку видит только тот, у кого в руках нужное (BotRace)

	---------------- купить: прилавок из общего модуля ShopService (цена, списание, сумка — там)
	local function eat(p, kind) Shop.eat(p, kind) end
	local function isEating(p) return eating[p] or Shop.isEating(p) end
	local function canBuy(p) return not isEating(p) and not hold[p] and not (shift and shift.player == p) end
	for _, kind in ipairs(KINDS) do
		local it = FOOD[kind]
		local f = food(kind, CFrame.new(P(-236.8, 3.35, it.z)) * CFrame.Angles(0, math.rad(90), 0))
		f.Name = "Menu_" .. kind
		f.Parent = shop
		board(f.PrimaryPart, it.name .. "  $" .. it.price, Color3.fromRGB(255, 220, 90))
		Shop.stand({ part = f.PrimaryPart, id = kind, shop = SHOP_ID, hold = "none", canBuy = canBuy })
	end
	for i, m in ipairs(MERCH) do
		local it = Catalog.get(m[1])
		local f = food(m[1], CFrame.new(P(-236.8, 3.35, m[2])) * CFrame.Angles(0, math.rad(90), 0))
		if f then
			f.Name = "Menu_" .. m[1]
			f.Parent = shop
			local l = board(f.PrimaryPart, it.name .. "  $" .. it.price, Color3.fromRGB(140, 230, 255))
			l.Parent.StudsOffset = Vector3.new(0, 2.6 + (i - 1) * 1.6, 0) -- соседние таблички друг над другом
			Shop.stand({ part = f.PrimaryPart, id = m[1], shop = SHOP_ID, hold = "none", canBuy = canBuy })
		end
	end

	---------------- посетители
	local function register(z) return { z = z, line = {} } end
	local mine, auto = register(83.9), register(89.9) -- касса игрока и касса сотрудника
	local function slot(reg, i) return P(-234.4 + (i - 1) * 2.2, FLOOR, reg.z) end
	local function go(gst, goal, limit)
		local t0 = os.clock()
		while gst.m.Parent and open() do
			local d = Vector3.new(goal.X - gst.root.Position.X, 0, goal.Z - gst.root.Position.Z).Magnitude
			if d < 1.8 then return true end
			if os.clock() - t0 > (limit or 12) then -- застрял за столом: переставляем, чтобы очередь не встала
				gst.m:PivotTo(CFrame.new(goal + Vector3.new(0, 4, 0)))
				return true
			end
			gst.hum:MoveTo(Vector3.new(goal.X, gst.root.Position.Y, goal.Z))
			task.wait(0.25)
		end
		return false
	end
	local function guest(reg)
		if #civTemplates == 0 then return end
		local m = civTemplates[math.random(#civTemplates)]:Clone()
		local hum, root = m:FindFirstChildOfClass("Humanoid"), rootOf(m)
		if not hum or not root then m:Destroy() return end
		for _, q in ipairs(m:GetDescendants()) do
			if q:IsA("BasePart") then pcall(function() q.CollisionGroup = "Guests" end) end
		end
		hum.DisplayName = NAMES[math.random(#NAMES)]
		hum.NameDisplayDistance = 25
		local out = P(-216, 0, 76.2 + math.random(-4, 4))
		m:PivotTo(CFrame.new(groundPos(out.X, out.Z)))
		hum.WalkSpeed = 13
		m.Parent = folderG
		pcall(function() root:SetNetworkOwner(nil) end)
		setupAnimation(m, hum)
		local gst = { m = m, hum = hum, root = root, reg = reg }
		table.insert(reg.line, gst)
		local ok = go(gst, P(-223, FLOOR, 76.2)) and go(gst, P(-230, FLOOR, 76.4))
		local at = 0
		while ok and not gst.result do
			local i = table.find(reg.line, gst) or 1
			if i ~= at then
				ok = go(gst, slot(reg, i))
				at = i
				if i == 1 then
					gst.ready = true
					gst.hum:MoveTo(P(-235, FLOOR, reg.z)) -- лицом к кассе
				end
			end
			task.wait(0.15)
			ok = ok and open() and m.Parent ~= nil
			if ok and reg == auto and gst.ready then -- обслуживает сотрудник
				local kind = KINDS[math.random(3)]
				if kind == "cola" and cooking() then kind = KINDS[math.random(2)] end
				gst.want = kind
				local t0 = os.clock()
				local l = board(m:FindFirstChild("Head") or root, FOOD[kind].icon, Color3.new(1, 1, 1), UDim2.fromOffset(60, 60), 60)
				task.wait(math.random(25, 45) / 10)
				-- работает повар — гость ждёт его еду, но не вечно
				while stock[kind] and #stock[kind] == 0 and cooking() and os.clock() - t0 < 50 and m.Parent and open() do task.wait(0.3) end
				takeStock(kind)
				gst.want = nil
				if l.Parent then l.Parent:Destroy() end
				gst.take = { kind }
				gst.result = "thanks"
			end
			if ok and reg == mine and not shift and not gst.result then gst.result = "gone" end
		end
		local i = table.find(reg.line, gst)
		if i then table.remove(reg.line, i) end
		if not m.Parent then return end
		if not open() then -- кафе рушится
			say(m, "boom")
			hum.WalkSpeed = 22
			hum:MoveTo(root.Position + Vector3.new(80, 0, math.random(-40, 40)))
			task.wait(5)
			m:Destroy()
			return
		end
		if gst.result ~= "gone" then say(m, gst.result) end
		if gst.take and gst.take[1] then give(m, gst.take[1]) end
		if go(gst, P(-230, FLOOR, 76.4), 10) and go(gst, P(-222, FLOOR, 76.2), 8) then go(gst, P(-212, 0, 70 + math.random(0, 14)), 8) end
		m:Destroy()
	end

	---------------- смена игрока
	local function tell(text) pcall(function() api:Invoke("cafeToast", shift.player.UserId, text) end) end
	local function publish()
		local s = shift
		if not s then return end
		local left = s.order and math.max(0, math.ceil(s.till - os.clock())) or 0
		local str = table.concat({ s.order and table.concat(s.order, ",") or "", left, s.earned, s.served, s.streak, bar and "bar" or "" }, "|")
		if str ~= s.sent then
			s.sent = str
			s.player:SetAttribute("FCShift", str)
		end
	end
	local function clearCounter()
		for _, f in ipairs(shift.tray) do f:Destroy() end
		shift.tray = {}
	end
	local function showOrder()
		local front = shift.front
		if not front or not front.m.Parent then return end
		local icons = {}
		for _, k in ipairs(shift.order) do table.insert(icons, FOOD[k].icon) end
		if not front.label or not front.label.Parent then
			front.label = board(front.m:FindFirstChild("Head") or front.root, "", Color3.new(1, 1, 1), UDim2.fromOffset(150, 58), 60)
		end
		front.label.Text = table.concat(icons, " ")
	end
	local function closeOrder(result)
		local s, front = shift, shift.front
		s.order, s.front = nil, nil
		if front then
			if front.label and front.label.Parent then front.label.Parent:Destroy() end
			if result == "thanks" then front.take = s.given end
			front.result = result
		end
		task.delay(0.6, function()
			if shift == s then clearCounter() else for _, f in ipairs(s.tray) do f:Destroy() end end
		end)
	end
	local function endShift()
		local s = shift
		if not s then return end
		if s.front then closeOrder("gone") end
		for _, f in ipairs(s.tray) do f:Destroy() end
		shift = nil
		if s.root.Parent then s.root.Anchored = false end
		if s.player.Parent then
			s.player:SetAttribute("FCShift", nil)
			pcall(function()
				api:Invoke("cafeToast", s.player.UserId, ("Смена окончена: гостей %d, заработано $%d"):format(s.served, s.earned))
			end)
		end
	end
	event.OnServerEvent:Connect(function(p, what)
		if what == "eat" then -- съесть то, что приготовил
			local h = hold[p]
			if h and FOOD[h.kind] and not isEating(p) then
				eating[p] = true
				setHold(p, nil)
				pcall(eat, p, h.kind)
				eating[p] = nil
			end
			return
		end
		local s = shift
		if not s or s.player ~= p or type(what) ~= "string" then return end
		if what == "quit" then endShift() return end
		if not FOOD[what] or not s.order or os.clock() - s.last < 0.2 then return end
		s.last = os.clock()
		local i = table.find(s.order, what)
		if not i then -- не то: время тает, серия сбивается
			s.streak = 0
			s.till -= 3
			if s.front and s.front.m.Parent then say(s.front.m, "wrong") end
			publish()
			return
		end
		table.remove(s.order, i)
		table.insert(s.given, what)
		if takeStock(what) then s.hot = (s.hot or 0) + 4 end -- отдал горячее с кухни: чаевые больше
		local f = food(what, CFrame.new(P(-236.6, 3.35, 82.9 + #s.given * 0.75)) * CFrame.Angles(0, math.rad(90), 0))
		f.Parent = folderG
		table.insert(s.tray, f)
		if #s.order == 0 then
			local sum = 0
			for _, k in ipairs(s.given) do sum += FOOD[k].pay end
			sum += s.hot or 0
			s.hot = 0
			s.streak += 1
			local fast = math.clamp((s.till - os.clock()) / s.time, 0, 1)
			sum += math.floor(sum * fast * 0.6 + math.min(s.streak, 10) * 0.5 + 0.5) -- чаевые за скорость и серию
			s.earned += sum
			s.served += 1
			pcall(function() api:Invoke("cafeEarn", p.UserId, sum) end)
			closeOrder("thanks")
		else
			showOrder()
		end
		publish()
	end)

	local job = Instance.new("Part")
	job.Name, job.Size, job.Transparency = "CafeJob", Vector3.new(1, 1, 1), 1
	job.Anchored, job.CanCollide, job.CanQuery = true, false, false
	job.CFrame = CFrame.new(P(-241, 2.6, 83.9))
	job.Parent = shop
	board(job, bar and "СТОЙКА: ПОРАБОТАТЬ" or "КАССА: ПОРАБОТАТЬ", Color3.fromRGB(120, 255, 150), UDim2.fromOffset(210, 34), 70)
	local pr = Instance.new("ProximityPrompt")
	pr.ObjectText, pr.ActionText = bar and "Стойка" or "Касса", "Встать на смену"
	pr.MaxActivationDistance, pr.RequiresLineOfSight = 9, false
	mark(pr, "none")
	pr.Parent = job
	pr.Triggered:Connect(function(p)
		local ch = p.Character
		local h, r = ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
		if not h or not r or h.Health <= 0 or h.SeatPart or isEating(p) or hold[p] then return end
		if shift then
			pcall(function() api:Invoke("cafeToast", p.UserId, (bar and "Стойка занята: " or "Касса занята: ") .. shift.player.DisplayName) end)
			return
		end
		local s = { player = p, root = r, hum = h, earned = 0, served = 0, streak = 0, tray = {}, given = {}, last = 0, nextGuest = 0 }
		shift = s
		pr.Enabled = false
		pr:SetAttribute("Off", true)
		r.Anchored = true
		local spot = P(-240.9, FLOOR, 83.9) + Vector3.new(0, STAFF + h.HipHeight + r.Size.Y / 2 + (h.RigType == Enum.HumanoidRigType.R6 and 2 or 0), 0)
		ch:PivotTo(CFrame.lookAt(spot, spot + Vector3.new(1, 0, 0)))
		tell("Смена началась! Отдавай гостям то, что у них над головой")
		publish()
		while shift == s do
			if not p.Parent or not r.Parent or h.Health <= 0 or h.SeatPart or not open() or p:GetAttribute("FCInLobby") == true
				or (r.Position - spot).Magnitude > 12 then -- ушёл, сел в самолёт, вернулся в лобби
				endShift()
				break
			end
			local now = os.clock()
			if #mine.line < 3 and now > s.nextGuest then
				s.nextGuest = now + 2.5
				task.spawn(guest, mine)
			end
			local front = mine.line[1]
			if not s.order and front and front.ready and not front.result then
				s.front, s.order, s.given = front, {}, {}
				local n = s.served < 3 and 1 or s.served < 8 and math.random(1, 2) or math.random(1, 3)
				for _ = 1, n do table.insert(s.order, KINDS[math.random(3)]) end
				s.time = 11 + n * 3
				s.till = now + s.time
				showOrder()
			elseif s.order and now > s.till then
				s.streak = 0
				closeOrder("late")
			end
			publish()
			task.wait(0.15)
		end
		pr.Enabled = true
		pr:SetAttribute("Off", nil)
	end)

	---------------- кухня: котлеты на плите, бургер по слоям, картошка во фритюре
	if not bar then
	local COOK, KEEP = 6, 16 -- жарится; сколько готовое ждёт, пока не подгорит
	local RAW = { grill = Color3.fromRGB(225, 120, 120), fryer = Color3.fromRGB(250, 240, 195) }
	local DONE = { grill = Color3.fromRGB(95, 55, 35), fryer = Color3.fromRGB(255, 200, 60) }
	local COAL = Color3.fromRGB(28, 24, 22)
	local COOK_PAY = { burger = 14, fries = 10 }
	local function toast(p, text) pcall(function() api:Invoke("cafeToast", p.UserId, text) end) end
	local function cookReady(p) -- живой, стоит на ногах, не за кассой
		local ch = p.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		return h ~= nil and h.Health > 0 and not h.SeatPart and not isEating(p) and not (shift and shift.player == p) and open()
	end
	local function station(name, at, text, need, dist)
		local q = Instance.new("Part")
		q.Name, q.Size, q.Transparency = name, Vector3.new(1, 1, 1), 1
		q.Anchored, q.CanCollide, q.CanQuery = true, false, false
		q.CFrame = CFrame.new(at)
		q.Parent = shop
		local l = board(q, text, Color3.fromRGB(255, 220, 90), UDim2.fromOffset(190, 32), 60)
		local pr2 = Instance.new("ProximityPrompt")
		pr2.ObjectText, pr2.ActionText = "Кухня", text
		pr2.MaxActivationDistance, pr2.RequiresLineOfSight = dist or 8, false
		mark(pr2, need)
		pr2.Parent = q
		return q, pr2, l
	end
	local function ping(part)
		local snd = Instance.new("Sound")
		snd.SoundId, snd.Volume, snd.RollOffMaxDistance = "rbxasset://sounds/electronicpingshort.wav", 0.7, 70
		snd.Parent = part
		snd:Play()
		game:GetService("Debris"):AddItem(snd, 3)
	end

	local zones = {}
	local function zone(kind, n, x, z, title, start)
		local grill = kind == "grill"
		local q, zp, l = station(grill and "CookGrill" or "CookFryer", P(x, grill and 3.9 or 4.2, z), title, "none")
		local zn = { kind = kind, part = q, prompt = zp, label = l, title = title, start = start, state = "empty", t = 0, parts = {}, basket = {} }
		if not grill then -- корзина из модели: опускается в масло
			for _, b in ipairs(shop:GetDescendants()) do
				if b:IsA("BasePart") and b.Parent.Name == "Basket" and math.abs(b.Position.Z - q.Position.Z) < 0.6 * S and math.abs(b.Position.X - q.Position.X) < 2 * S then
					table.insert(zn.basket, { b, b.CFrame })
				end
			end
		end
		local function paint(color)
			for _, b in ipairs(zn.parts) do b.Color = color end
		end
		local function dip(down)
			for _, b in ipairs(zn.basket) do b[1].CFrame = b[2] + Vector3.new(0, down and -1 * S or 0, 0) end
			for _, b in ipairs(zn.parts) do b.Position += Vector3.new(0, down and -1 * S or 1 * S, 0) end
		end
		function zn.set(state)
			zn.state, zn.t = state, os.clock()
			if state == "empty" then
				for _, b in ipairs(zn.parts) do b:Destroy() end
				zn.parts, zn.owner = {}, nil
				if not grill then dip(false) end
				zp.ActionText, l.Text, l.TextColor3 = start, title, Color3.fromRGB(255, 220, 90)
			elseif state == "cook" then
				for i = 1, grill and 2 or 8 do
					local b = Instance.new("Part")
					b.Name, b.Material, b.Color = "Cooking", Enum.Material.SmoothPlastic, RAW[kind]
					b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch = true, false, false, false
					if grill then
						b.Shape, b.Size = CYL, Vector3.new(0.25, 1.7, 1.7)
						b.CFrame = CFrame.new(P(x + (i == 1 and -0.6 or 0.6), 3.25, z)) * CFrame.Angles(0, 0, math.rad(90))
					else
						b.Size = Vector3.new(1.5, 0.2, 0.2)
						b.CFrame = CFrame.new(P(x - 0.35 + (i % 4) * 0.2, 3.65 + math.floor(i / 4) * 0.12, z - 0.25 + (i % 3) * 0.22)) * CFrame.Angles(0, i * 0.9, 0)
					end
					b.Parent = folderG
					zn.parts[i] = b
				end
				local smoke = Instance.new("Smoke")
				smoke.Size, smoke.Opacity, smoke.RiseVelocity, smoke.Color = 0.4, 0.12, 2.5, Color3.new(1, 1, 1)
				smoke.Parent = zn.parts[1]
				zn.smoke = smoke
				if not grill then dip(true) end
			elseif state == "ready" then
				paint(DONE[kind])
				if not grill then dip(false) end
				zp.ActionText = grill and "Снять котлеты" or "Забрать картошку"
				l.Text, l.TextColor3 = "ГОТОВО!", Color3.fromRGB(120, 255, 150)
				ping(q)
			elseif state == "burnt" then
				paint(COAL)
				zn.smoke.Opacity, zn.smoke.Color = 0.5, Color3.fromRGB(40, 40, 40)
				zp.ActionText = "Выбросить"
				l.Text, l.TextColor3 = "ПОДГОРЕЛО!", Color3.fromRGB(255, 110, 90)
			end
			zp:SetAttribute("Off", state == "cook" or nil)
		end
		function zn.step()
			local dt = os.clock() - zn.t
			if zn.state == "cook" then
				local k = math.clamp(dt / COOK, 0, 1)
				paint(RAW[kind]:Lerp(DONE[kind], k))
				l.Text, l.TextColor3 = "Жарится… " .. math.max(1, math.ceil(COOK - dt)), Color3.new(1, 1, 1)
				if k >= 1 then zn.set("ready") end
			elseif zn.state == "ready" and dt > KEEP then
				zn.set("burnt")
			elseif zn.state == "burnt" and dt > 25 then
				zn.set("empty")
			end
		end
		zp.Triggered:Connect(function(p)
			if not cookReady(p) or hold[p] then return end
			lastCook[p] = os.clock()
			if zn.state == "empty" then
				zn.set("cook")
				zn.owner = p
			elseif zn.state == "ready" then
				zn.set("empty")
				setHold(p, grill and "patty" or "hotfries")
			elseif zn.state == "burnt" then
				zn.set("empty")
			end
		end)
		zn.prompt.ActionText = start
		table.insert(zones, zn)
	end
	zone("grill", 1, -258.7, 101.3, "ПЛИТА: БУРГЕР", "Пожарить котлеты")
	zone("grill", 2, -255.7, 101.3, "ПЛИТА: БУРГЕР", "Пожарить котлеты")
	zone("fryer", 1, -258.3, 82.2, "ФРИТЮР: КАРТОШКА", "Пожарить картошку")
	zone("fryer", 2, -258.3, 85, "ФРИТЮР: КАРТОШКА", "Пожарить картошку")
	for _, d in ipairs(shop:GetDescendants()) do -- нарисованные котлеты с плиты убираем: теперь там настоящие
		if d:IsA("BasePart") and d.Name == "Meat" then d.Transparency = 1 end
	end

	-- стол: образец бургера из модели разбираем на слои и собираем заново по одному
	local STEPS = {
		{ "Положить булочку", { "Heel" } }, { "Положить котлету и сыр", { "Beef", "Cheese" } }, { "Добавить салат", { "Lettuce", "Middle" } },
		{ "Вторая котлета", { "Beef", "Lettuce" } }, { "Накрыть булочкой", { "Crown" } },
	}
	local layers = {}
	do
		local big = shop:FindFirstChild("BigMac", true)
		local pool = {}
		for _, q in ipairs(big and big:GetDescendants() or {}) do
			if q:IsA("BasePart") then table.insert(pool, q) end
		end
		table.sort(pool, function(a, b) return a.Position.Y < b.Position.Y end)
		for i, st in ipairs(STEPS) do
			layers[i] = {}
			for _, name in ipairs(st[2]) do
				for k, q in ipairs(pool) do
					if q.Name == name then
						table.insert(layers[i], table.remove(pool, k))
						break
					end
				end
			end
		end
	end
	local build = nil -- { player, step, t }
	local tableAt, tablePr, tableL = station("CookTable", P(-252.9, 4.1, 92.9), "СТОЛ: СОБРАТЬ БУРГЕР", "patty", 9)
	local function showBuild()
		local n = build and build.step or 0
		for i, list in ipairs(layers) do
			for _, q in ipairs(list) do q.Transparency = i <= n and 0 or 1 end
		end
		tablePr.ActionText = STEPS[math.min(n + 1, #STEPS)][1]
		tableL.Text = n == 0 and "СТОЛ: СОБРАТЬ БУРГЕР" or (n .. " из " .. #STEPS)
	end
	showBuild()
	tablePr.Triggered:Connect(function(p)
		local h = hold[p]
		if not h or h.kind ~= "patty" or not cookReady(p) then return end
		lastCook[p] = os.clock()
		if build and build.player ~= p then
			toast(p, "Стол занят: " .. build.player.DisplayName .. " собирает бургер")
			return
		end
		build = build or { player = p, step = 0 }
		build.step += 1
		build.t = os.clock()
		if build.step == 4 and h.model then -- котлеты ушли в бургер
			h.model:Destroy()
			h.model = nil
		end
		if build.step < #STEPS then
			showBuild()
			return
		end
		showBuild()
		task.wait(0.5) -- полюбоваться
		build = nil
		showBuild()
		if hold[p] == h then setHold(p, "burger") end
	end)

	local trayAt, trayPr = station("CookTray", P(-258.6, 4.3, 88), "СОЛЬ И ПАКЕТ", "hotfries", 9)
	trayPr.ActionText = "Посолить и насыпать"
	trayPr.Triggered:Connect(function(p)
		local h = hold[p]
		if not h or h.kind ~= "hotfries" or not cookReady(p) then return end
		lastCook[p] = os.clock()
		setHold(p, "fries")
	end)

	local passAt, passPr = station("CookPass", P(-239, 4.3, 86.3), "ВЫДАЧА", "food", 10)
	passPr.ActionText = "Отдать гостям"
	local function wanted(kind)
		for _, gst in ipairs(auto.line) do
			if gst.want == kind then return true end
		end
		return shift ~= nil and shift.order ~= nil and table.find(shift.order, kind) ~= nil
	end
	passPr.Triggered:Connect(function(p)
		local h = hold[p]
		local kind = h and h.kind
		if not stock[kind or ""] or not cookReady(p) then return end
		lastCook[p] = os.clock()
		local list = stock[kind]
		if #list >= 3 then
			toast(p, "На выдаче уже полно! Съешь сам или подожди гостя")
			return
		end
		local hot = wanted(kind) and #list == 0
		setHold(p, nil)
		local f = food(kind, CFrame.new(P(-238.7, 3.35, STOCK_Z[kind]) + Vector3.new(0, #list * 1.4, 0)) * CFrame.Angles(0, math.rad(90), 0))
		f.Parent = folderG
		table.insert(list, f)
		ping(passAt)
		pcall(function() api:Invoke("cafeEarn", p.UserId, COOK_PAY[kind] + (hot and 4 or 0), "Повар") end)
	end)

	homeFood.Event:Connect(function(p, kind)
		if FOOD[kind] and typeof(p) == "Instance" and p.Parent and not hold[p] and not isEating(p) then setHold(p, kind) end
	end)

	-- подсказка повару: что делать и куда идти (панель и стрелку рисует BotRace)
	local kitchen = P(-251, FLOOR, 89)
	local function hint(p)
		local h = hold[p]
		if h and h.kind == "patty" then return STEPS[math.min((build and build.player == p and build.step or 0) + 1, #STEPS)][1], tableAt end
		if h and h.kind == "hotfries" then return "Посоли картошку и насыпь в пакет", trayAt end
		if h then return "Отнеси гостям на выдачу — или съешь сам", passAt end
		local busy
		for _, zn in ipairs(zones) do
			if zn.owner == p then
				if zn.state == "ready" then return "Готово! Снимай, пока не подгорело", zn.part end
				if zn.state == "burnt" then return "Подгорело! Выброси и пожарь ещё", zn.part end
				if zn.state == "cook" then busy = zn end
			end
		end
		if busy then return "Жарится… подожди", busy.part end
		local want = wanted("fries") and not wanted("burger") and "fryer" or "grill"
		for _, zn in ipairs(zones) do
			if zn.kind == want and zn.state == "empty" then return zn.start, zn.part end
		end
		return "Подожди, всё занято", nil
	end
	task.spawn(function()
		local was = true
		while true do
			task.wait(0.2)
			local now = open()
			if now then
				for _, zn in ipairs(zones) do zn.step() end
				if build and (os.clock() - build.t > 20 or not hold[build.player]) and build.step < #STEPS then
					build = nil
					showBuild()
				end
			elseif was then -- кафе рухнуло: еда пропала вместе с ним
				for _, zn in ipairs(zones) do zn.set("empty") end
				for _, kind in ipairs({ "burger", "fries" }) do
					while takeStock(kind) do end
				end
				build = nil
				showBuild()
			end
			was = now
			for _, p in ipairs(Players:GetPlayers()) do
				local ch = p.Character
				local hum, r = ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
				local far = not r and 1e6 or (r.Position - kitchen).Magnitude
				local h = hold[p]
				if h and (h.ch ~= ch or not hum or hum.Health <= 0 or (hum.SeatPart and workspace:FindFirstChild("Flights") and hum.SeatPart:IsDescendantOf(workspace.Flights))
					or (not FOOD[h.kind] and (far > 60 or not now))) then
					setHold(p, nil)
				end
				local str
				if now and far < 45 and not isEating(p) and not (shift and shift.player == p) and (hold[p] or os.clock() - (lastCook[p] or -99) < 40) then
					local text, at = hint(p)
					local orders = {}
					for _, gst in ipairs(auto.line) do
						if gst.want and FOOD[gst.want] then table.insert(orders, FOOD[gst.want].icon) end
					end
					local v = at and at.Position
					str = table.concat({ text, v and math.floor(v.X * 10) / 10 or "", v and math.floor(v.Y * 10) / 10 or "", v and math.floor(v.Z * 10) / 10 or "", table.concat(orders, " ") }, "|")
				end
				if p:GetAttribute("FCCook") ~= str then p:SetAttribute("FCCook", str) end
			end
		end
	end)

	end

	---------------- обычная жизнь: сотрудник за второй кассой и гости, пока рядом есть игроки
	while #civTemplates == 0 or not richLooks and os.clock() < 60 do task.wait(0.5) end
	local staff = civTemplates[math.random(#civTemplates)]:Clone()
	local sh, sr = staff:FindFirstChildOfClass("Humanoid"), rootOf(staff)
	staff.Name, sh.DisplayName = bar and "Бармен" or "Кассир", bar and "Бармен" or "Кассир"
	sr.Anchored = true
	local ss = P(-240.9, FLOOR, 89.9) + Vector3.new(0, STAFF + sh.HipHeight + sr.Size.Y / 2, 0)
	staff:PivotTo(CFrame.lookAt(ss, ss + Vector3.new(1, 0, 0)))
	staff.Parent = shop
	pcall(function() -- мимо кассира проходят на кухню, он не загораживает дорогу
		local PS = game:GetService("PhysicsService")
		PS:RegisterCollisionGroup("CafeStaff")
		PS:CollisionGroupSetCollidable("CafeStaff", "Default", false)
		for _, q in ipairs(staff:GetDescendants()) do
			if q:IsA("BasePart") then q.CollisionGroup = "CafeStaff" end
		end
	end)
	setupAnimation(staff, sh)
	local middle = P(-248, FLOOR, 85)
	while true do
		task.wait(math.random(4, 9))
		if open() and #auto.line < 3 then
			for _, p in ipairs(Players:GetPlayers()) do
				local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if r and (r.Position - middle).Magnitude < 260 then
					task.spawn(guest, auto)
					break
				end
			end
		end
	end
end
task.spawn(runCafe, false)
-- ставит фигуру подошвами на точку: у разных моделей «середина» в разных местах (у охраны — голова), меряем по ногам
local function standOn(m, at, dir)
	m:PivotTo(CFrame.lookAt(at, at + dir))
	local low, any = math.huge, math.huge
	for _, q in ipairs(m:GetDescendants()) do
		if q:IsA("BasePart") then
			local u = q.CFrame
			local h = (math.abs(u.RightVector.Y) * q.Size.X + math.abs(u.UpVector.Y) * q.Size.Y + math.abs(u.LookVector.Y) * q.Size.Z) / 2
			local n = string.lower(q.Name)
			if string.find(n, "leg", 1, true) or string.find(n, "foot", 1, true) then low = math.min(low, q.Position.Y - h) end
			if q.Transparency < 1 then any = math.min(any, q.Position.Y - h) end
		end
	end
	if low == math.huge then low = any end
	if low < math.huge then m:PivotTo(m:GetPivot() + Vector3.new(0, at.Y - low, 0)) end
	return m:GetPivot()
end
local function clerkAt(building, title) -- чиновник в мэрии, кассир в банке
	local root = workspace:WaitForChild("Cottages", 300)
	local hall = root and root:WaitForChild(building, 120)
	local spot = hall and hall:WaitForChild("ClerkSpot", 30)
	if not spot then return end
	while #civTemplates == 0 or not richLooks and os.clock() < 60 do task.wait(0.5) end
	local who = civTemplates[math.random(#civTemplates)]:Clone()
	local h = who:FindFirstChildOfClass("Humanoid")
	local r = who:FindFirstChild("HumanoidRootPart") or who.PrimaryPart
	if not h or not r then return end
	who.Name, h.DisplayName = title, title
	r.Anchored = true
	standOn(who, spot.Position, Vector3.new(1, 0, 0))
	who.Parent = hall
	setupAnimation(who, h)
end
task.spawn(clerkAt, "CityHall", "Чиновник")
task.spawn(clerkAt, "Bank", "Кассир банка")
-- МУП: инспектор + сотрудники + живая очередь (пришёл → ждал → обслужен → ушёл) + инспектор у входа
task.spawn(function()
	local root = workspace:WaitForChild("Cottages", 300)
	local hall = root and root:WaitForChild("MupOffice", 120)
	if not hall then return end
	while #civTemplates == 0 or not richLooks and os.clock() < 60 do task.wait(0.5) end
	pcall(function()
		local PS = game:GetService("PhysicsService")
		PS:RegisterCollisionGroup("MupGuests")
		PS:CollisionGroupSetCollidable("MupGuests", "MupGuests", false)
	end)
	local function placeClerk(spotName, title, face)
		local spot = hall:FindFirstChild(spotName)
		if not spot then return end
		local who = civTemplates[math.random(#civTemplates)]:Clone()
		local h = who:FindFirstChildOfClass("Humanoid")
		local r = who:FindFirstChild("HumanoidRootPart") or who.PrimaryPart
		if not h or not r then who:Destroy() return end
		who.Name, h.DisplayName = title, title
		r.Anchored = true
		standOn(who, spot.Position, face or Vector3.new(1, 0, 0))
		who.Parent = hall
		setupAnimation(who, h)
		local head = who:FindFirstChild("Head")
		if head and not head:FindFirstChild("MupFaceLight") then
			local lamp = Instance.new("PointLight")
			lamp.Name = "MupFaceLight"
			lamp.Brightness, lamp.Range, lamp.Color, lamp.Shadows = 2.2, 10, Color3.fromRGB(255, 232, 200), false
			lamp.Parent = head
		end
	end
	for i = 1, 3 do
		placeClerk("ClerkSpot" .. i, i == 2 and "Инспектор МУП" or ("Сотрудник МУП " .. i), Vector3.new(1, 0, 0))
	end
	do
		local spot = hall:FindFirstChild("GuardSpot")
		if spot then
			local src = (#guardStore:GetChildren() > 0 and guardStore:GetChildren()[math.random(#guardStore:GetChildren())])
				or civTemplates[math.random(#civTemplates)]
			local who = src:Clone()
			local h = who:FindFirstChildOfClass("Humanoid")
			local r = who:FindFirstChild("HumanoidRootPart") or who.PrimaryPart
			if h and r then
				who.Name, h.DisplayName = "Инспектор МУП", "Инспектор МУП"
				r.Anchored = true
				standOn(who, spot.Position, Vector3.new(0, 0, -1))
				who.Parent = hall
				setupAnimation(who, h)
				local head = who:FindFirstChild("Head")
				if head and not head:FindFirstChild("MupFaceLight") then
					local lamp = Instance.new("PointLight")
					lamp.Name = "MupFaceLight"
					lamp.Brightness, lamp.Range, lamp.Color, lamp.Shadows = 2.0, 10, Color3.fromRGB(255, 232, 200), false
					lamp.Parent = head
				end
			else
				who:Destroy()
			end
		end
	end

	-- живая очередь как в Макдоналдсе: приходят с улицы, встают в змейку, у окна «получают» бумагу, уходят
	local spots = {}
	for i = 1, 6 do
		local q = hall:FindFirstChild("QueueSpot" .. i)
		if q then table.insert(spots, q.Position) end
	end
	local enter = hall:FindFirstChild("QueueEnter")
	local leaveP = hall:FindFirstChild("QueueLeave")
	local desk = hall:FindFirstChild("ClerkSpot2") or hall:FindFirstChild("ClerkSpot")
	if #spots == 0 or not enter or not leaveP then return end
	local folderG = Instance.new("Folder")
	folderG.Name = "MupQueue"
	folderG.Parent = hall
	local line = {}
	local function go(gst, goal, limit)
		local t0 = os.clock()
		while gst.m.Parent do
			local d = Vector3.new(goal.X - gst.root.Position.X, 0, goal.Z - gst.root.Position.Z).Magnitude
			if d < 2.2 then return true end
			if os.clock() - t0 > (limit or 14) then
				gst.m:PivotTo(CFrame.new(goal + Vector3.new(0, 3, 0)))
				return true
			end
			gst.hum:MoveTo(Vector3.new(goal.X, gst.root.Position.Y, goal.Z))
			task.wait(0.25)
		end
		return false
	end
	local function guest()
		if #civTemplates == 0 then return end
		local m = civTemplates[math.random(#civTemplates)]:Clone()
		local hum, rootP = m:FindFirstChildOfClass("Humanoid"), rootOf(m)
		if not hum or not rootP then m:Destroy() return end
		for _, q in ipairs(m:GetDescendants()) do
			if q:IsA("BasePart") then pcall(function() q.CollisionGroup = "MupGuests" end) end
		end
		hum.DisplayName = NAMES[math.random(#NAMES)]
		hum.NameDisplayDistance = 22
		hum.WalkSpeed = 12
		local spawn = enter.Position + Vector3.new(math.random(-6, 6), 0, -8)
		m:PivotTo(CFrame.new(groundPos(spawn.X, spawn.Z)))
		m.Parent = folderG
		pcall(function() rootP:SetNetworkOwner(nil) end)
		setupAnimation(m, hum)
		local gst = { m = m, hum = hum, root = rootP }
		table.insert(line, gst)
		local ok = go(gst, enter.Position, 16)
		local at = 0
		local served = false
		while ok and m.Parent and not served do
			local i = table.find(line, gst) or 1
			if i ~= at then
				local slot = spots[math.min(i, #spots)]
				ok = go(gst, slot, 12)
				at = i
				if i == 1 and desk then
					gst.hum:MoveTo(desk.Position)
				end
			end
			task.wait(0.2)
			if ok and (table.find(line, gst) or 1) == 1 then
				task.wait(math.random(35, 55) / 10) -- обслуживание у окна
				served = true
			end
			ok = ok and m.Parent ~= nil
		end
		local ix = table.find(line, gst)
		if ix then table.remove(line, ix) end
		if not m.Parent then return end
		go(gst, leaveP.Position, 12)
		go(gst, leaveP.Position + Vector3.new(18, 0, -12), 10)
		m:Destroy()
	end
	-- держим 3–5 человек в очереди
	while hall.Parent do
		while #line < 4 and #civTemplates > 0 do
			task.spawn(guest)
			task.wait(math.random(25, 55) / 10)
		end
		task.wait(1.2)
	end
end)
---------------------------------------------------------------- ОХРАНА БАНКА: солдаты, как на базе. Стоят спокойно, пока никто не грабит
task.spawn(function()
	local root = workspace:WaitForChild("Cottages", 300)
	local bank = root and root:WaitForChild("Bank", 120)
	if not bank then return end
	local posts = {}
	for i = 1, 5 do
		local q = bank:WaitForChild("GuardSpot" .. i, 20)
		if q then table.insert(posts, { at = q.Position, back = 0 }) end
	end
	local door = bank:WaitForChild("VaultDoor", 20)
	if #posts == 0 or not door then return end
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.RespectCanCollide = true
	local function spawnGuard(post)
		local pool = guardStore:GetChildren()
		if #pool == 0 then return end
		local m = pool[math.random(#pool)]:Clone()
		local hum, r = m:FindFirstChildOfClass("Humanoid"), rootOf(m)
		if not hum or not r then m:Destroy() return end
		m.Name, hum.DisplayName = "Охрана банка", "Охрана банка"
		hum.MaxHealth, hum.Health, hum.WalkSpeed = 150, 150, 15
		post.home = standOn(m, post.at, Vector3.new(1, 0, 0))
		post.stand = r.Position
		r.Anchored = true
		m.Parent = bank -- в здании, а не среди зомби: их не бьют и не считают
		pcall(setupAnimation, m, hum)
		post.m, post.hum, post.r, post.fire = m, hum, r, 0
	end
	local function shoot(from, to)
		local d = to - from
		local q = Instance.new("Part")
		q.Name, q.Size, q.Color, q.Material = "GuardShot", Vector3.new(0.12, 0.12, d.Magnitude), Color3.fromRGB(255, 230, 120), Enum.Material.Neon
		q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch = true, false, false, false
		q.CFrame = CFrame.lookAt(from + d / 2, to)
		q.Parent = workspace
		game:GetService("Debris"):AddItem(q, 0.08)
	end
	while true do
		task.wait(0.3)
		local now = os.clock()
		local target, best
		for _, p in ipairs(Players:GetPlayers()) do
			local ch = p.Character
			local h, r = ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
			if p:GetAttribute("FCHeist") and h and r and h.Health > 0 then
				local d = (r.Position - door.Position).Magnitude
				if d < 120 and (not best or d < best) then target, best = { h = h, r = r, ch = ch }, d end
			end
		end
		local skip = { zombiesLive, civFolder, target and target.ch }
		for _, post in ipairs(posts) do if post.m then table.insert(skip, post.m) end end
		local night = workspace:GetAttribute("FCNight") == true
		for _, post in ipairs(posts) do
			if night and not (target and post.m) then -- ночью охраны нет; если ограбление уже идёт, сначала закончат
				if post.m then post.m:Destroy() end
				post.m, post.back = nil, 0
			elseif not post.m or not post.m.Parent or post.hum.Health <= 0 then
				if post.m and post.back == 0 then post.back = now + 45 end -- смена придёт через 45 секунд
				if not post.m or now > post.back then
					if post.m and post.m.Parent then post.m:Destroy() end
					post.back = 0
					spawnGuard(post)
				end
			elseif target then
				post.r.Anchored = false
				local d = (target.r.Position - post.r.Position).Magnitude
				ray.FilterDescendantsInstances = skip
				local eye = post.r.Position + Vector3.new(0, 1.4, 0)
				local clear = d < 75 and workspace:Raycast(eye, target.r.Position - eye, ray) == nil
				if clear and d < 34 then post.hum:MoveTo(post.r.Position) else post.hum:MoveTo(target.r.Position) end
				if clear and now > post.fire then
					post.fire = now + 0.9 + math.random() * 0.5
					post.r.CFrame = CFrame.lookAt(post.r.Position, Vector3.new(target.r.Position.X, post.r.Position.Y, target.r.Position.Z))
					local hit = math.random() < 0.55
					shoot(eye, target.r.Position + (hit and Vector3.zero or Vector3.new(math.random(-3, 3), math.random(1, 3), math.random(-3, 3))))
					if hit then target.h:TakeDamage(3) end
				end
			elseif not post.r.Anchored then
				local d = (post.stand - post.r.Position).Magnitude
				post.walk = (post.walk or 0) + 0.3
				if d < 4 or post.walk > 14 then
					post.m:PivotTo(post.home)
					post.r.Anchored = true
					post.walk = 0
				else
					post.hum:MoveTo(post.stand)
				end
			end
		end
	end
end)

task.spawn(runCafe, true)

---------------------------------------------------------------- ВЫСАДКА В УБЕЖИЩЕ
-- спасённые выходят из самолёта и идут к терминалу; зомби и посадка их не трогают
local rescuedFolder = Instance.new("Folder")
rescuedFolder.Name = "Rescued"
rescuedFolder.Parent = workspace
local exitParams = RaycastParams.new()
exitParams.FilterType = Enum.RaycastFilterType.Exclude

local function exitGround(pos)
	local list = { zombiesLive, civFolder, rescuedFolder }
	local fl = workspace:FindFirstChild("Flights")
	if fl then table.insert(list, fl) end
	exitParams.FilterDescendantsInstances = list
	local hit = workspace:Raycast(pos + Vector3.new(0, 60, 0), Vector3.new(0, -200, 0), exitParams)
	return Vector3.new(pos.X, (hit and hit.Position.Y or pos.Y) + 3, pos.Z)
end

local function walkOut(door, outward, target, idx)
	if #civTemplates == 0 then return end
	local m = civTemplates[math.random(#civTemplates)]:Clone()
	local hum = m:FindFirstChildOfClass("Humanoid")
	local root = rootOf(m)
	if not hum or not root then
		m:Destroy()
		return
	end
	hum.DisplayName = "Спасён"
	local side = Vector3.new(-outward.Z, 0, outward.X)
	local start = exitGround(door + side * ((idx % 3) - 1) * 2.5)
	m:PivotTo(CFrame.lookAt(start, start + outward))
	hum.WalkSpeed = 11
	m.Parent = rescuedFolder
	pcall(function() root:SetNetworkOwner(nil) end)
	setupAnimation(m, hum)
	-- сначала отходим от самолёта, потом к терминалу
	hum:MoveTo(start + outward * 18 + side * ((idx % 5) - 2) * 3)
	task.wait(1.6)
	local t0 = os.clock()
	while m.Parent and hum.Health > 0 and os.clock() - t0 < 35 do
		local goal = target and Vector3.new(target.X, root.Position.Y, target.Z) or (root.Position + outward * 40)
		if (Vector3.new(root.Position.X - goal.X, 0, root.Position.Z - goal.Z)).Magnitude < 14 then break end
		hum:MoveTo(goal)
		task.wait(1.5)
	end
	if m.Parent then m:Destroy() end
end

local disembark = ServerStorage:WaitForChild("FlyCrashDisembark", 30)
if disembark then
	disembark.Event:Connect(function(door, count, outward, goal)
		local term = workspace:FindFirstChild("SafeTerminal", true) or workspace:FindFirstChild("SafeZone", true)
		local target = goal or (term and term:IsA("BasePart") and term.Position or nil)
		for i = 1, count do
			task.spawn(walkOut, door, outward, target, i)
			task.wait(0.45)
		end
	end)
end

---------------------------------------------------------------- СТАРТ
local t0 = os.clock()
while not workspace:GetAttribute("WorldReady") and os.clock() - t0 < 60 do
	task.wait(0.5)
end
t0 = os.clock()
while not richLooks and os.clock() - t0 < 25 do task.wait(0.25) end -- ждём причёски и одежду, чтобы первые прохожие уже были разными
for _ = 1, CFG.CIVILIANS do
	spawnCivilian()
	task.wait(0.1)
end
task.spawn(fillZombies)
-- рассвет: зомби вспыхивают и рассыпаются за несколько секунд; закат — выходят снова
local function burnZombie(z)
	local hum, root = z:FindFirstChildOfClass("Humanoid"), rootOf(z)
	if not hum or not root then z:Destroy() return end
	hum.WalkSpeed = 0
	local f = Instance.new("Fire")
	f.Size, f.Heat = 6, 8
	f.Parent = root
	local sm = Instance.new("Smoke")
	sm.Color, sm.Opacity, sm.RiseVelocity, sm.Size = Color3.fromRGB(70, 70, 70), 0.4, 6, 3
	sm.Parent = root
	local parts = {}
	for _, q in ipairs(z:GetDescendants()) do
		if q:IsA("BasePart") and q.Transparency < 1 then table.insert(parts, { q, q.Transparency }) end
	end
	for i = 1, 10 do
		task.wait(0.15)
		if not z.Parent then return end
		for _, a in ipairs(parts) do a[1].Transparency = a[2] + (1 - a[2]) * i / 10 end
	end
	z:Destroy()
end
workspace:GetAttributeChangedSignal("FCNight"):Connect(function()
	if workspace:GetAttribute("FCNight") == false then
		if enemyMode() ~= "zombies" then return end
		local list = {}
		for _, z in ipairs(zombiesLive:GetChildren()) do
			if z:GetAttribute("FCGuard") ~= true and z:GetAttribute("FCSoldier") ~= true then table.insert(list, z) end
		end
		zombieCount = 0
		for _, z in ipairs(list) do
			task.delay(math.random() * 6, function() if z.Parent then burnZombie(z) end end)
		end
	else
		task.spawn(fillZombies)
	end
end)
task.spawn(function()
	local nextAt = os.clock() + 3
	while true do
		local n = 0
		for _, z in ipairs(zombiesLive:GetChildren()) do
			if z:GetAttribute("FCGuard") == true then n += 1 end
		end
		local left = math.max(0, math.ceil(nextAt - os.clock()))
		pcall(function()
			workspace:SetAttribute("BaseGuardCount", n)
			workspace:SetAttribute("BaseGuardMax", CFG.GUARD_MAX)
			workspace:SetAttribute("BaseGuardIn", n >= CFG.GUARD_MAX and -1 or left)
		end)
		if n < CFG.GUARD_MAX and os.clock() >= nextAt then
			local x = GUARD_BASE.x + math.random(-190, 190)
			local z = GUARD_BASE.z + math.random(-250, 250)
			spawnZombie(groundPos(x, z), true, false, true)
			nextAt = os.clock() + CFG.GUARD_SPAWN_CD
		elseif n >= CFG.GUARD_MAX then
			nextAt = os.clock() + CFG.GUARD_SPAWN_CD
		end
		task.wait(0.5)
	end
end)
