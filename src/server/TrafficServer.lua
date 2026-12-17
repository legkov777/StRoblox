-- FlyCrash: NPC-транспорт на настоящих машинах из гаража (ТЗ: TZ_NPC_traffic.md).
-- Сервер двигает невидимый «призрак» (одна деталь на машину) по графу дорог и решает, куда ехать;
-- клиент рисует поверх него модель из ReplicatedStorage.NPCVehicles и крутит колёса.
-- Состояния: Cruise, Respond, Flee, Work, Wrecked.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Debris = game:GetService("Debris")

---------------------------------------------------------------- НАСТРОЙКИ (TrafficConfig)
local CFG = {
	MAX_CARS = 18,             -- всего на сервере
	MAX_PER_PLAYER = 10,       -- вокруг одного игрока
	SPAWN_MIN = 150, SPAWN_MAX = 450, -- где появляются (от игрока)
	DESPAWN = 750,             -- дальше — убираем
	-- «никто не видит»: машины появляются и исчезают только вне поля зрения
	HIDE_NEAR = 220,           -- ближе этого игрок видит во все стороны (камера сверху)
	VIEW_DIST = 1400,          -- дальше — уже в тумане
	VIEW_ANGLE = 75,           -- полуугол конуса взгляда, градусы
	HIDDEN_SHARE = 0.6,        -- как часто брать скрытую точку (тоннель/гараж), если есть рядом
	TUNNEL_CARS = 6,           -- сколько машин держим в тоннеле на базу, когда игрок рядом с ним
	LANE = 6,                  -- правая полоса: смещение от оси дороги
	ROAD_Y = 1.2,              -- верх асфальта, если луч не нашёл дорогу
	SPEED = { Civilian = { 48, 68 }, Police = { 60, 72 }, Fire = { 52, 64 }, Rescue = { 56, 68 } },
	FLEE_SPEED = 88, RESPOND_SPEED = 96,
	SHARE_POLICE = 0.15, SHARE_FIRE = 0.1,
	RESPOND = { Police = 2, Fire = 2, Rescue = 1 },
	WORK_TIME = 25,            -- сколько стоят на месте события
	EXTINGUISH_TIME = 10,      -- за сколько пожарные тушат огонь
	FLEE_RADIUS = 600,         -- гражданские в этом радиусе от орды уезжают в аэропорт
	CAPACITY = { 2, 4 },       -- сколько пассажиров везёт гражданская машина
	GAP = 24,                  -- держим дистанцию до машины впереди
	RAM_SPEED = 10,            -- быстрее этого самолёт/машина игрока сносит NPC
	WRECK_LIFE = 25, MAX_WRECKS = 3,
	MAX_LEN = 42,              -- длиннее — не берём в трафик (автобусы, фуры)
}
local ROADS = "420,-1900,420,2600;-700,-1900,-700,1900;-2600,1900,420,1900;-1900,-1200,420,-1200;420,2600,1900,2600;420,1700,1900,1700;1900,1700,1900,2600;420,450,2250,450;420,-1500,2250,-1500;2250,-1500,2250,450;-700,900,-1300,900;-1300,900,-1300,1900;-700,-600,-1900,-600;-1900,-1200,-1900,-600;-450,-1200,-450,-2700;-700,-1900,420,-1900"

local folder = workspace:FindFirstChild("Traffic") or Instance.new("Folder")
folder.Name = "Traffic"
folder.Parent = workspace
for _, c in ipairs(folder:GetChildren()) do c:Destroy() end
local wreckFolder = Instance.new("Folder")
wreckFolder.Name = "TrafficWrecks"
wreckFolder.Parent = workspace

---------------------------------------------------------------- ДОРОЖНАЯ СЕТЬ (RoadGraph)
-- узлы — концы участков и перекрёстки; участки только вдоль осей X/Z
local nodes, nodeAt = {}, {}
local onCityLinked -- улицы города добавлены: съезд в тоннель нужно врезать заново
local function nodeFor(x, z)
	local k = math.floor(x + 0.5) .. "," .. math.floor(z + 0.5)
	local n = nodeAt[k]
	if not n then
		n = { id = #nodes + 1, pos = Vector3.new(x, CFG.ROAD_Y, z), links = {} }
		nodes[n.id] = n
		nodeAt[k] = n
	end
	return n
end
local function link(a, b)
	if a == b then return end
	for _, l in ipairs(a.links) do if l == b then return end end
	table.insert(a.links, b)
	table.insert(b.links, a)
end

do
	local segs = {}
	for entry in string.gmatch(ROADS, "[^;]+") do
		local ax, az, bx, bz = string.match(entry, "(-?%d+),(-?%d+),(-?%d+),(-?%d+)")
		if ax then table.insert(segs, { tonumber(ax), tonumber(az), tonumber(bx), tonumber(bz) }) end
	end
	local function within(v, a, b) return v >= math.min(a, b) - 0.5 and v <= math.max(a, b) + 0.5 end
	for i, s in ipairs(segs) do
		local horiz = s[2] == s[4]
		local pts = { { s[1], s[2] }, { s[3], s[4] } }
		for j, o in ipairs(segs) do
			if i ~= j then
				local oh = o[2] == o[4]
				if horiz and not oh then
					if within(o[1], s[1], s[3]) and within(s[2], o[2], o[4]) then table.insert(pts, { o[1], s[2] }) end
				elseif oh and not horiz then
					if within(o[2], s[2], s[4]) and within(s[1], o[1], o[3]) then table.insert(pts, { s[1], o[2] }) end
				else
					-- параллельные: конец другого участка лежит на этом
					for _, e in ipairs({ { o[1], o[2] }, { o[3], o[4] } }) do
						if horiz and math.abs(e[2] - s[2]) < 0.5 and within(e[1], s[1], s[3]) then table.insert(pts, e) end
						if not horiz and math.abs(e[1] - s[1]) < 0.5 and within(e[2], s[2], s[4]) then table.insert(pts, e) end
					end
				end
			end
		end
		table.sort(pts, function(a, b)
			if horiz then return a[1] < b[1] end
			return a[2] < b[2]
		end)
		local prev
		for _, p in ipairs(pts) do
			local n = nodeFor(p[1], p[2])
			if prev and prev ~= n then link(prev, n) end
			prev = n
		end
	end
	-- улицы города и съезд к аэропорту появляются позже: добавляем их в граф, когда City уже построен
	task.spawn(function()
		local city = workspace:WaitForChild("City", 180)
		local streets = city and city:WaitForChild("Streets", 60)
		if not streets then return end
		local extra = {}
		for _, p in ipairs(streets:GetChildren()) do
			if p:IsA("BasePart") and p.Name == "Street" then
				local alongZ = p.Size.Z >= p.Size.X
				local axis = alongZ and p.CFrame.LookVector or p.CFrame.RightVector
				local half = axis * ((alongZ and p.Size.Z or p.Size.X) * 0.5)
				local a, b = p.Position - half, p.Position + half
				table.insert(extra, { a.X, a.Z, b.X, b.Z })
			end
		end
		local function linkSeg(s, others)
			local horiz = math.abs(s[2] - s[4]) < 4
			local pts = { { s[1], s[2] }, { s[3], s[4] } }
			for _, o in ipairs(others) do
				if o ~= s then
					local oh = math.abs(o[2] - o[4]) < 4
					if horiz and not oh and within(o[1], s[1], s[3]) and within(s[2], o[2], o[4]) then
						table.insert(pts, { o[1], s[2] })
					elseif (not horiz) and oh and within(o[2], s[2], s[4]) and within(s[1], o[1], o[3]) then
						table.insert(pts, { s[1], o[2] })
					end
				end
			end
			table.sort(pts, function(a, b)
				if horiz then return a[1] < b[1] end
				return a[2] < b[2]
			end)
			local prevN
			for _, p in ipairs(pts) do
				local n = nodeFor(p[1], p[2])
				if prevN and prevN ~= n then link(prevN, n) end
				prevN = n
			end
		end
		for _, s in ipairs(extra) do linkSeg(s, extra) end
		for _, s in ipairs(segs) do linkSeg(s, extra) end
		task.defer(function() if onCityLinked then onCityLinked() end end)
		print(("Traffic: улицы города в графе, участков %d"):format(#extra))
	end)
end

---------------------------------------------------------------- ТОННЕЛЬ АЭРОДРОМ — БАЗА в графе
-- узлы тоннеля помечены deep = высота дороги: наземные события и погоня их не выбирают
local tunnelNodes = {}
local tunnelJoint
local function splitRoads() -- съезд в тоннель — узел посреди дороги x = −700: режем участки, которые идут мимо
	local j = tunnelJoint
	if not j then return end
	for _, a in ipairs(nodes) do
		for _, b in ipairs(table.clone(a.links)) do
			if a ~= j and b ~= j and not a.deep and not b.deep and math.abs(a.pos.X - j.pos.X) < 1 and math.abs(b.pos.X - j.pos.X) < 1
				and a.pos.Z < j.pos.Z and b.pos.Z > j.pos.Z then
				table.remove(a.links, table.find(a.links, b))
				local back = table.find(b.links, a)
				if back then table.remove(b.links, back) end
				link(a, j)
				link(j, b)
			end
		end
	end
end
onCityLinked = splitRoads
task.spawn(function()
	local tun = workspace:WaitForChild("BaseTunnel", 300)
	if not tun then return end
	while tun.Parent and not tun:GetAttribute("Way") do task.wait(1) end
	local prev
	for x, y, z in string.gmatch(tun:GetAttribute("Way") or "", "(-?[%d%.]+),(-?[%d%.]+),(-?[%d%.]+)") do
		local n = { id = #nodes + 1, pos = Vector3.new(tonumber(x), CFG.ROAD_Y, tonumber(z)), links = {}, deep = tonumber(y) }
		nodes[n.id] = n
		table.insert(tunnelNodes, n)
		if prev then link(prev, n) end
		prev = n
	end
	if #tunnelNodes < 2 then return end
	tunnelJoint = nodeFor(-700, 175)
	link(tunnelJoint, tunnelNodes[1])
	splitRoads()
	link(tunnelNodes[#tunnelNodes], nodeFor(-1900, -1200))
	print(("Traffic: тоннель на базу в графе, узлов %d"):format(#tunnelNodes))
end)

local function nearestNode(pos, minD, maxD)
	local best, bd = nil, math.huge
	for _, n in ipairs(nodes) do
		local d = n.deep and math.huge or Vector3.new(n.pos.X - pos.X, 0, n.pos.Z - pos.Z).Magnitude
		if d < bd and d >= (minD or 0) and d <= (maxD or math.huge) then best, bd = n, d end
	end
	return best, bd
end

-- кратчайший путь (узлов мало — хватает Дейкстры)
local function findPath(from, to)
	if from == to then return { from } end
	local dist, prev, done = { [from] = 0 }, {}, {}
	while true do
		local cur, cd = nil, math.huge
		for n, d in pairs(dist) do
			if not done[n] and d < cd then cur, cd = n, d end
		end
		if not cur then return nil end
		if cur == to then break end
		done[cur] = true
		for _, l in ipairs(cur.links) do
			local nd = cd + (l.pos - cur.pos).Magnitude
			if not dist[l] or nd < dist[l] then
				dist[l] = nd
				prev[l] = cur
			end
		end
	end
	local path, n = {}, to
	while n do
		table.insert(path, 1, n)
		n = prev[n]
	end
	return path
end

local airportNode
task.spawn(function()
	local pz = workspace:WaitForChild("PassengerZone", 30) or workspace:FindFirstChild("PassengerZone", true)
	airportNode = nearestNode(pz and pz.Position or Vector3.new(-230, 0, 400))
end)

---------------------------------------------------------------- ДОРОГИ ДЛЯ ТАКСИ: ближайшая точка и путь (зовёт FlyCrashServer)
do
	local fn = Instance.new("BindableFunction")
	fn.Name = "RoadPath"
	local function flatD(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
	local function near(pos, k)
		local list = {}
		for _, a in ipairs(nodes) do
			for _, b in ipairs(a.links) do
				if a.id < b.id and not a.deep and not b.deep then
					local d = b.pos - a.pos
					local t = math.clamp((pos - a.pos):Dot(d) / math.max(d:Dot(d), 1), 0, 1)
					local p = a.pos + d * t
					table.insert(list, { p = p, a = a.pos, b = b.pos, ia = a.id, ib = b.id, d = flatD(p, pos) })
				end
			end
		end
		table.sort(list, function(x, y) return x.d < y.d end)
		local out = {}
		for _, r in ipairs(list) do
			local same = false
			for _, o in ipairs(out) do if flatD(o.p, r.p) < 20 then same = true end end
			if not same then table.insert(out, r) end
			if #out >= k then break end
		end
		return out
	end
	local function path(A, B)
		if (A.ia == B.ia and A.ib == B.ib) then return { A.p, B.p } end
		local from = { [nodes[A.ia]] = flatD(A.p, A.a), [nodes[A.ib]] = flatD(A.p, A.b) }
		local dist, prev, done = {}, {}, {}
		for n, d in pairs(from) do dist[n] = d end
		while true do
			local cur, cd = nil, math.huge
			for n, d in pairs(dist) do
				if not done[n] and d < cd then cur, cd = n, d end
			end
			if not cur then break end
			done[cur] = true
			for _, l in ipairs(cur.links) do
				local nd = cd + flatD(l.pos, cur.pos)
				if not l.deep and (not dist[l] or nd < dist[l]) then
					dist[l] = nd
					prev[l] = cur
				end
			end
		end
		local ea, eb = nodes[B.ia], nodes[B.ib]
		local da, db = (dist[ea] or math.huge) + flatD(B.a, B.p), (dist[eb] or math.huge) + flatD(B.b, B.p)
		if math.min(da, db) == math.huge then return nil end
		local out, n = { B.p }, da < db and ea or eb
		while n do
			table.insert(out, 1, n.pos)
			n = prev[n]
		end
		table.insert(out, 1, A.p)
		for i = #out, 2, -1 do
			if flatD(out[i], out[i - 1]) < 1 then table.remove(out, i) end
		end
		return out
	end
	fn.OnInvoke = function(what, a, b)
		if what == "near" then return near(a, b or 3) end
		return path(a, b)
	end
	fn.Parent = ServerStorage
end

---------------------------------------------------------------- МОДЕЛИ из гаража (NPCVehicles)
local lib = Instance.new("Folder")
lib.Name = "NPCVehicles"
local templates = { Civilian = {}, Police = {}, Fire = {}, Rescue = {} }

local function classify(name)
	local n = string.lower(name)
	for _, w in ipairs({ "brandweer", "fire", "пожар", "feuerwehr" }) do
		if string.find(n, w, 1, true) then return "Fire" end
	end
	for _, w in ipairs({ "ambu", "скор", "rescue" }) do
		if string.find(n, w, 1, true) then return "Rescue" end
	end
	for _, w in ipairs({ "politie", "police", "полиц", "sheriff", "polizei", "rijkswaterstaat", "skoda" }) do
		if string.find(n, w, 1, true) then return "Police" end
	end
	return "Civilian"
end

local BEACON = {
	Police = { Color3.fromRGB(40, 90, 255), Color3.fromRGB(255, 40, 40) },
	Fire = { Color3.fromRGB(255, 40, 40), Color3.fromRGB(255, 40, 40) },
	Rescue = { Color3.fromRGB(40, 90, 255), Color3.fromRGB(255, 40, 40) },
}

local function addBeacons(m, kind)
	local cf, size = m:GetBoundingBox()
	for i, name in ipairs({ "NPCBeaconA", "NPCBeaconB" }) do
		local b = Instance.new("Part")
		b.Name = name
		b.Size = Vector3.new(math.clamp(size.X * 0.22, 0.7, 1.6), 0.45, 0.85)
		b.Material = Enum.Material.Neon
		b.Color = BEACON[kind][i]
		b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch = true, false, false, false
		b.Transparency = 0.85
		b.CFrame = cf * CFrame.new((i == 1 and -1 or 1) * math.clamp(size.X * 0.16, 0.55, 1.3), size.Y * 0.5 + 0.4, 0)
		local l = Instance.new("PointLight")
		l.Color = b.Color
		l.Range = 18
		l.Brightness = 3
		l.Enabled = false
		l.Parent = b
		b.Parent = m
	end
end

local function makeTemplate(src, kind, name)
	local m = src:Clone()
	m.Name = name
	local siren
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("Seat") or d:IsA("VehicleSeat") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector")
			or d:IsA("LuaSourceContainer") or d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Constraint") then
			d:Destroy()
		elseif d:IsA("Sound") then
			local n = string.lower(d.Name)
			if not siren and (string.find(n, "siren", 1, true) or string.find(n, "wail", 1, true) or string.find(n, "yelp", 1, true)) then
				siren = d
			else
				d:Destroy()
			end
		elseif d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
		end
	end
	local core = m:FindFirstChild("Core")
	if core then core:Destroy() end
	if not m.PrimaryPart then
		m:Destroy()
		return nil
	end
	local sirenKey = src:GetAttribute("FCSirenSound")
	if sirenKey and (kind == "Police" or kind == "Fire" or kind == "Rescue") then
		local libS = ReplicatedStorage:FindFirstChild("FlyCrashSounds")
		local srcSnd = libS and libS:FindFirstChild(sirenKey)
		if srcSnd and srcSnd:IsA("Sound") and (srcSnd.SoundId ~= "" or srcSnd:GetAttribute("SndId")) then
			if siren then siren:Destroy() end
			siren = srcSnd:Clone()
			siren.Parent = m.PrimaryPart or m
		end
	end
	if siren then
		siren.Name = "NPCSiren"
		-- файл сирены скачается, только когда её включат
		if siren.SoundId ~= "" then
			siren:SetAttribute("SndId", siren.SoundId)
			siren.SoundId = ""
		end
		siren.Looped = true
		siren.RollOffMaxDistance = 300
		siren.Volume = 0.75
		siren.Playing = false
	end
	if kind ~= "Civilian" then addBeacons(m, kind) end
	local ext = m:GetExtentsSize()
	m:SetAttribute("NPCSource", src:GetAttribute("NPCSource") or src.Name)
	m:SetAttribute("NPCType", kind)
	m:SetAttribute("NPCLen", ext.Z)
	m:SetAttribute("NPCWidth", ext.X)
	m.Parent = lib
	table.insert(templates[kind], m)
	return m
end

local function loadTemplates()
	local hangar = ReplicatedStorage:WaitForChild("FlyCrashHangar", 120)
	if not hangar then return false end
	-- ждём, пока сервер полётов подготовит машины
	local t0 = os.clock()
	local cars = {}
	repeat
		task.wait(2)
		table.clear(cars)
		for _, m in ipairs(hangar:GetChildren()) do
			if m:IsA("Model") and m:GetAttribute("FCCar") == true and m.PrimaryPart then table.insert(cars, m) end
		end
	until #cars > 0 and os.clock() - t0 > 6 or os.clock() - t0 > 120
	for _, src in ipairs(cars) do
		local ext = src:GetExtentsSize()
		if math.max(ext.X, ext.Z) <= CFG.MAX_LEN then
			local ok, err = pcall(makeTemplate, src, classify(src.Name), src.Name)
			if not ok then warn("FlyCrash трафик: " .. src.Name .. ": " .. tostring(err)) end
		end
	end
	-- нет полицейской / пожарной модели — делаем из гражданской с мигалками
	local civ = templates.Civilian
	if #civ > 0 then
		if #templates.Police == 0 then pcall(makeTemplate, civ[1], "Police", civ[1].Name .. " Police") end
		if #templates.Fire == 0 and #templates.Rescue == 0 then
			pcall(makeTemplate, civ[math.min(2, #civ)], "Fire", civ[math.min(2, #civ)].Name .. " Fire")
		end
	end
	lib.Parent = ReplicatedStorage
	print(("FlyCrash трафик: узлов %d, моделей: гражданских %d, полиция %d, пожарные %d, скорая %d"):format(
		#nodes, #templates.Civilian, #templates.Police, #templates.Fire, #templates.Rescue))
	return #templates.Civilian > 0
end

---------------------------------------------------------------- МАШИНЫ
local cars = {}
local pool = {}
local roomAt -- ниже: свободно ли место под новую машину
local wrecks = 0
local api = ServerStorage:WaitForChild("FlyCrashAPI", 60)
local spawnCivs -- BindableEvent из OutbreakServer: пассажиры в аэропорту

local function players()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local ch = p.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		if r then table.insert(list, r.Position) end
	end
	return list
end

-- кто куда смотрит: позиция и горизонтальное направление персонажа (в машине — по сиденью)
local function viewers()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local ch = p.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		if r then
			local lv = r.CFrame.LookVector
			local flat = Vector3.new(lv.X, 0, lv.Z)
			table.insert(list, { pos = r.Position, look = flat.Magnitude > 0.1 and flat.Unit or nil })
		end
	end
	return list
end

local VIEW_COS = math.cos(math.rad(CFG.VIEW_ANGLE))
local function seenBy(vlist, pos, deep)
	for _, v in ipairs(vlist) do
		local to = Vector3.new(pos.X - v.pos.X, 0, pos.Z - v.pos.Z)
		local d = to.Magnitude
		if deep and deep < -15 and v.pos.Y > -8 and d > 60 then continue end -- игрок наверху, под землю не заглянет
		if d < CFG.HIDE_NEAR then return true end
		if d < CFG.VIEW_DIST and (not v.look or v.look:Dot(to / d) > VIEW_COS) then return true end
	end
	return false
end

local function getGhost()
	local g = table.remove(pool)
	if not g then
		g = Instance.new("Part")
		g.Name = "NPCCar"
		g.Anchored = true
		g.CanCollide, g.CanQuery, g.CanTouch = false, false, false
		g.Transparency = 1
		local box = Instance.new("Part")
		box.Name = "Hitbox"
		box.Size = Vector3.new(6, 5, 12)
		box.Transparency = 1
		box.Anchored = true
		box.CanCollide = true
		box.CanQuery = false
		box.CanTouch = false
		box.Parent = g
		local att = Instance.new("Attachment")
		att.Name = "Spray"
		att.Parent = g
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "Water"
		pe.Enabled = false
		pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(200, 230, 255))
		pe.Transparency = NumberSequence.new(0.2, 1)
		pe.Size = NumberSequence.new(1.2, 5)
		pe.Lifetime = NumberRange.new(0.8, 1.2)
		pe.Rate = 80
		pe.Speed = NumberRange.new(60, 75)
		pe.SpreadAngle = Vector2.new(6, 6)
		pe.Acceleration = Vector3.new(0, -40, 0)
		pe.EmissionDirection = Enum.NormalId.Front
		pe.Parent = att
	end
	return g
end

local function releaseCar(c)
	local i = table.find(cars, c)
	if i then table.remove(cars, i) end
	local g = c.ghost
	g:SetAttribute("Siren", false)
	g.Spray.Water.Enabled = false
	g.Parent = nil
	table.insert(pool, g)
end

local function pickTemplate(kind)
	local list = templates[kind]
	if #list == 0 and kind == "Fire" then list = templates.Rescue end
	if #list == 0 and kind == "Rescue" then list = templates.Fire end
	if #list == 0 then return nil end
	return list[math.random(#list)]
end

local function spawnCar(kind, at, nextNode)
	local tmpl = pickTemplate(kind)
	if not tmpl or not at or #at.links == 0 then return nil end
	nextNode = nextNode or at.links[math.random(#at.links)]
	if not nextNode then return nil end
	local sp = CFG.SPEED[kind] or CFG.SPEED.Civilian
	local g = getGhost()
	g.Size = Vector3.new(tmpl:GetAttribute("NPCWidth") or 6, 2, tmpl:GetAttribute("NPCLen") or 14)
	g.CFrame = CFrame.new(at.pos.X, at.deep or CFG.ROAD_Y, at.pos.Z) -- призрак из запаса стоял на старом месте
	g:SetAttribute("Model", tmpl.Name)
	g:SetAttribute("Source", tmpl:GetAttribute("NPCSource") or tmpl.Name)
	g:SetAttribute("Type", kind)
	local box = g:FindFirstChild("Hitbox")
	if box then
		box.Size = Vector3.new(math.max(4, g.Size.X * 0.9), 5, math.max(7, g.Size.Z * 0.85))
	end
	g:SetAttribute("Siren", false)
	g:SetAttribute("DentN", 0)
	g:SetAttribute("Broken", false)
	local c = {
		ghost = g, kind = kind, path = { at, nextNode }, idx = 1, t = 0,
		cruise = math.random(sp[1], sp[2]), speed = 0, state = "Cruise",
		capacity = math.random(CFG.CAPACITY[1], CFG.CAPACITY[2]), len = tmpl:GetAttribute("NPCLen") or 14,
		born = os.clock(),
	}
	c.speed = c.cruise
	table.insert(cars, c)
	g.Parent = folder
	return c
end

-- точка на полосе: extra — сколько студов смотреть вперёд, через перекрёстки тоже
local function pathPoint(c, extra)
	local dist = (c.t or 0) + (extra or 0)
	local idx = c.idx
	for _ = 1, 8 do
		local a = c.path[idx]
		local b = c.path[idx + 1]
		if not a then break end
		if not b then
			local prev = c.path[idx - 1]
			local delta = prev and (a.pos - prev.pos) or Vector3.new(0, 0, -1)
			local flat = Vector3.new(delta.X, 0, delta.Z)
			local dir = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(0, 0, -1)
			return a.pos + dir:Cross(Vector3.yAxis) * CFG.LANE, dir
		end
		local flat = Vector3.new(b.pos.X - a.pos.X, 0, b.pos.Z - a.pos.Z)
		local seg = flat.Magnitude
		if seg < 0.1 then
			idx += 1
		elseif dist <= seg then
			local dir = flat.Unit
			return a.pos + dir * dist + dir:Cross(Vector3.yAxis) * CFG.LANE, dir
		else
			dist -= seg
			idx += 1
		end
	end
	local a = c.path[c.idx]
	return (a and a.pos or Vector3.zero), Vector3.new(0, 0, -1)
end

local function carPos(c)
	return pathPoint(c, 0)
end

local function currentNode(c)
	local a, b = c.path[c.idx], c.path[c.idx + 1]
	if b and c.t > (b.pos - a.pos).Magnitude * 0.5 then return b end
	return a
end

local function routeTo(c, target)
	local a, b = c.path[c.idx], c.path[c.idx + 1]
	-- доезжаем текущий участок, дальше — по кратчайшему пути
	local from = b or a
	local p = findPath(from, target)
	if not p then return false end
	local newPath = { a }
	for _, n in ipairs(p) do
		if n ~= a then table.insert(newPath, n) end
	end
	if #newPath < 2 then table.insert(newPath, a.links[1]) end
	c.path, c.idx = newPath, 1
	return true
end

local function setSiren(c, on)
	c.ghost:SetAttribute("Siren", on)
end

---------------------------------------------------------------- АВАРИЯ: машина улетает по физике и исчезает
local function wreck(c, vel)
	if c.state == "Wrecked" then return end
	c.state = "Wrecked"
	local cf = c.ghost.CFrame
	local tmpl = lib:FindFirstChild(c.ghost:GetAttribute("Model") or "")
	releaseCar(c)
	if not tmpl or wrecks >= CFG.MAX_WRECKS then return end
	wrecks += 1
	local m = tmpl:Clone()
	m:PivotTo(cf)
	local main, mv = nil, -1
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > mv then main, mv = d, v end
		end
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			if d ~= main then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = main, d
				w.Parent = main
			end
			d.CanCollide = d.Transparency < 0.9 and d == main
			d.Anchored = false
		end
	end
	main.CanCollide = true
	m.Parent = wreckFolder
	pcall(function() main:SetNetworkOwner(nil) end)
	main.AssemblyLinearVelocity = vel * 0.7 + Vector3.new(math.random(-15, 15), 45, math.random(-15, 15))
	main.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-4, 4), math.random(-6, 6))
	local fire = Instance.new("Fire")
	fire.Size = 8
	fire.Parent = main
	task.delay(CFG.WRECK_LIFE, function()
		wrecks -= 1
		if m.Parent then m:Destroy() end
	end)
end

---------------------------------------------------------------- СОБЫТИЯ
local function extinguish(pos)
	local sites = workspace:FindFirstChild("CrashSites")
	if not sites then return end
	for _, s in ipairs(sites:GetChildren()) do
		if s:IsA("BasePart") and (s.Position - pos).Magnitude < 200 then
			for _, e in ipairs(s:GetChildren()) do
				if e:IsA("Fire") or e:IsA("Smoke") then e.Enabled = false end
			end
			Debris:AddItem(s, 4)
		end
	end
end

local function dispatch(kind, count, pos, task_)
	local target = nearestNode(pos)
	if not target then return end
	local sent = 0
	-- сначала свободные машины этого типа, потом новые — подальше, чтобы приехали
	for _, c in ipairs(cars) do
		if sent >= count then break end
		if c.kind == kind and (c.state == "Cruise") then
			if routeTo(c, target) then
				c.state, c.event, c.task = "Respond", pos, task_
				setSiren(c, true)
				sent += 1
			end
		end
	end
	local need = count - sent
	if need <= 0 then return end
	task.spawn(function()
		for _ = 1, 20 do -- выезжают из разных мест или по очереди, а не все из одной точки
			if need <= 0 or #cars >= CFG.MAX_CARS + 4 then return end
			local at, bd = nil, math.huge
			for _, n in ipairs(nodes) do
				local d = n.deep and math.huge or Vector3.new(n.pos.X - pos.X, 0, n.pos.Z - pos.Z).Magnitude
				if d >= 300 and d < 1400 and d < bd and #n.links > 0 and roomAt(n) then at, bd = n, d end
			end
			local c = at and spawnCar(kind, at)
			if c then
				need -= 1
				if routeTo(c, target) then
					c.state, c.event, c.task = "Respond", pos, task_
					setSiren(c, true)
				end
			elseif at then
				return -- нет моделей этого типа
			end
			task.wait(1.2)
		end
	end)
end

local function onPlaneCrash(pos)
	dispatch("Fire", CFG.RESPOND.Fire, pos, "extinguish")
	dispatch("Rescue", CFG.RESPOND.Rescue, pos, "stand")
	dispatch("Police", CFG.RESPOND.Police, pos, "block")
end

local function onHorde(pos)
	local airport = airportNode
	for _, c in ipairs(cars) do
		if c.kind == "Civilian" and (c.state == "Cruise") and airport then
			local p = carPos(c)
			if (p - pos).Magnitude < CFG.FLEE_RADIUS and routeTo(c, airport) then
				c.state = "Flee"
			end
		end
	end
	dispatch("Police", 1, pos, "block")
end

---------------------------------------------------------------- ДВИЖЕНИЕ
local function arrive(c)
	if c.state == "Flee" then
		-- высадка у аэропорта: люди идут на рейс, машина уезжает со сцены
		if spawnCivs then spawnCivs:Fire(c.capacity, c.ghost.Position) end
		releaseCar(c)
		return
	elseif c.state == "Respond" then
		c.state = "Work"
		c.workUntil = os.clock() + CFG.WORK_TIME
		c.speed = 0
		if c.task == "extinguish" and c.event then
			local att = c.ghost.Spray
			att.WorldCFrame = CFrame.lookAt(c.ghost.Position + Vector3.new(0, 7, 0), c.event + Vector3.new(0, 4, 0))
			att.Water.Enabled = true
			local ev = c.event
			task.delay(CFG.EXTINGUISH_TIME, function()
				extinguish(ev)
				if c.ghost.Parent then c.ghost.Spray.Water.Enabled = false end
			end)
		end
		return
	end
	-- Cruise: дальше по случайной дороге, без разворотов (кроме тупиков)
	local cur = c.path[#c.path]
	local prev = c.path[#c.path - 1]
	local options = {}
	for _, l in ipairs(cur.links) do
		if l ~= prev and #l.links > 1 then table.insert(options, l) end -- в тупик не едем: там разворачивались на месте
	end
	if #options == 0 then
		for _, l in ipairs(cur.links) do
			if l ~= prev then table.insert(options, l) end
		end
	end
	if #options == 0 then options = cur.links end
	c.path, c.idx, c.t = { cur, options[math.random(#options)] }, 1, 0
end

-- пешеход впереди или у двери: машина останавливается, сквозь человека не едет
local function playerBlocks(c)
	local g = c.ghost
	local look, right = g.CFrame.LookVector, g.CFrame.RightVector
	for _, p in ipairs(Players:GetPlayers()) do
		local ch = p.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if r and hum and hum.Health > 0 and not hum.SeatPart then
			local d = r.Position - g.Position
			local ahead = d:Dot(look)
			if ahead > -3 and ahead < c.len * 0.5 + 7 and math.abs(d:Dot(right)) < g.Size.X * 0.5 + 2.5 and math.abs(d.Y) < 8 then
				return true
			end
		end
	end
	return false
end

-- МАШИНЫ НЕ НАКЛАДЫВАЮТСЯ: прямоугольники кузовов на земле, проверка по четырём осям
local playerCars = {} -- техника игроков (обновляет hazardTick)
local function rectsTouch(ap, al, aLen, aW, bp, bl, bLen, bW, gap)
	local dx, dz = bp.X - ap.X, bp.Z - ap.Z
	local reach = (aLen + aW + bLen + bW) / 2 + gap
	if dx * dx + dz * dz > reach * reach then return false end
	local co = math.abs(al.X * bl.X + al.Z * bl.Z)
	local si = math.abs(al.X * bl.Z - al.Z * bl.X)
	if math.abs(dx * al.X + dz * al.Z) > (aLen + bLen * co + bW * si) / 2 + gap then return false end
	if math.abs(dx * al.Z - dz * al.X) > (aW + bLen * si + bW * co) / 2 + gap then return false end
	if math.abs(dx * bl.X + dz * bl.Z) > (bLen + aLen * co + aW * si) / 2 + gap then return false end
	if math.abs(dx * bl.Z - dz * bl.X) > (bW + aLen * si + aW * co) / 2 + gap then return false end
	return true
end
local function flatLook(v)
	local f = Vector3.new(v.X, 0, v.Z)
	return f.Magnitude > 0.01 and f.Unit or Vector3.new(0, 0, -1)
end
-- кто мешает машине продвинуться на move вперёд. Тот, кто сзади, не мешает: так слипшиеся разъезжаются
local function blockedBy(c, at, look, move, players, way)
	way = way or look
	local nose = at + way * (move + 0.8)
	local wA = math.min(c.ghost.Size.X, 9)
	for _, o in ipairs(cars) do
		if o ~= c and o.state ~= "Wrecked" then
			local g = o.ghost
			local op = g.Position
			if math.abs(op.Y - at.Y) < 8 and (op.X - at.X) * way.X + (op.Z - at.Z) * way.Z > 0.5
				and rectsTouch(nose, look, c.len, wA, op, flatLook(g.CFrame.LookVector), o.len, math.min(g.Size.X, 9), 0.4) then
				return o
			end
		end
	end
	if players then
		for _, v in ipairs(playerCars) do
			if math.abs(v.pos.Y - at.Y) < 8 and (v.pos.X - at.X) * way.X + (v.pos.Z - at.Z) * way.Z > 0.5
				and rectsTouch(nose, look, c.len, wA, v.pos, flatLook(v.look), v.len, v.car and v.width or math.min(v.width, 10), 1) then
				return v
			end
		end
	end
	return nil
end
-- свободно ли место под новую машину
roomAt = function(n, len)
	local y = n.deep or nil
	for _, o in ipairs(cars) do
		local d = o.ghost.Position - n.pos
		if Vector3.new(d.X, 0, d.Z).Magnitude < (o.len + (len or 30)) / 2 + 14 and (not y or math.abs(o.ghost.Position.Y - y) < 14) then return false end
	end
	for _, v in ipairs(playerCars) do
		if Vector3.new(v.pos.X - n.pos.X, 0, v.pos.Z - n.pos.Z).Magnitude < v.len / 2 + 30 then return false end
	end
	return true
end

-- дистанция и перекрёсток: не въезжать в чужой кузов, на повороте сбрасывать скорость
local function trafficLimit(c, want)
	local pos, dir = carPos(c)
	local right = dir:Cross(Vector3.yAxis)
	local a, b = c.path[c.idx], c.path[c.idx + 1]
	local remain, node = math.huge, b
	if b then
		remain = Vector3.new(b.pos.X - a.pos.X, 0, b.pos.Z - a.pos.Z).Magnitude - c.t
		local nxt = c.path[c.idx + 2]
		if remain < 42 then
			if nxt then
				local d2 = Vector3.new(nxt.pos.X - b.pos.X, 0, nxt.pos.Z - b.pos.Z)
				if d2.Magnitude > 1 then
					local turn = math.acos(math.clamp(dir:Dot(d2.Unit), -1, 1))
					if turn > 0.45 then want = math.min(want, 22) end
				end
			else
				if remain < 30 then want = math.min(want, 24) end
			end
		end
	end
	for _, o in ipairs(cars) do
		if o ~= c and o.state ~= "Wrecked" and o.state ~= "Hunt" and o.state ~= "Leave"
			and math.abs(o.ghost.Position.Y - c.ghost.Position.Y) < 14 then -- тоннель проходит под дорогами
			local op, odir = carPos(o)
			local d = Vector3.new(op.X - pos.X, 0, op.Z - pos.Z)
			local ahead = d:Dot(dir)
			local side = math.abs(d:Dot(right))
			local same = odir:Dot(dir) > 0.65
			if same and ahead > 0 and side < 7 then
				-- тормозим заранее: чем быстрее едем, тем раньше (сирена — 96, раньше не успевала)
				local room = ahead - (c.len + o.len) * 0.5 - 6
				if room < CFG.GAP + c.speed * c.speed / 100 then
					want = math.min(want, room <= 0 and 0 or o.speed * 0.9 + math.sqrt(room * 2 * 45))
				end
			elseif not same and ahead > -2 and ahead < 32 and side < 10 then
				local oa, ob = o.path[o.idx], o.path[o.idx + 1]
				local orem = math.huge
				if oa and ob then
					orem = Vector3.new(ob.pos.X - oa.pos.X, 0, ob.pos.Z - oa.pos.Z).Magnitude - o.t
				end
				if node and ob == node and remain < 36 and orem < 36 then
					local theyFirst = orem + 3 < remain or (math.abs(orem - remain) <= 3 and (o.born or 0) < (c.born or 0))
					if theyFirst then want = math.min(want, remain < 16 and 0 or 16) end
				elseif ahead > 4 and side < 7 then
					want = 0
				end
			end
		end
	end
	return want
end

local function step(c, dt)
	if c.state == "Work" then
		if os.clock() > (c.workUntil or 0) then
			c.state = "Cruise"
			setSiren(c, false)
			c.ghost.Spray.Water.Enabled = false
			c.speed = 0
			if c.queued and c.path[c.idx + 1] then -- стоял в очереди, не доехав: едет дальше с этого же места
				c.queued = nil
			else
				c.queued = nil
				arrive(c)
			end
		end
		return
	end
	local want = c.cruise
	if c.state == "Flee" then want = CFG.FLEE_SPEED elseif c.state == "Respond" then want = CFG.RESPOND_SPEED end
	if os.clock() < (c.brakeUntil or 0) or playerBlocks(c) then want = 0 end
	want = trafficLimit(c, want)
	c.speed += math.clamp(want - c.speed, -80 * dt, 28 * dt)
	-- последний рубеж: если шаг вперёд упирается в чужой кузов, стоим
	local g = c.ghost
	local drawn = c.draw or g.Position
	drawn = Vector3.new(drawn.X, g.Position.Y, drawn.Z)
	local look = flatLook(g.CFrame.LookVector)
	-- на повороте кузов смещается не туда, куда смотрит: проверяем и настоящее направление хода
	local lane = carPos(c)
	local slide = Vector3.new(lane.X - drawn.X, 0, lane.Z - drawn.Z)
	slide = slide.Magnitude > 0.6 and slide.Unit or nil
	local far = c.speed * dt + c.speed * c.speed / 160
	local blocker = blockedBy(c, drawn, look, far, true) or (slide and blockedBy(c, drawn, look, math.min(far, 5), true, slide))
	c.hold = false
	if blocker then
		c.speed = math.max(0, c.speed - 160 * dt)
		if blockedBy(c, drawn, look, c.speed * dt, true) or (slide and blockedBy(c, drawn, look, c.speed * dt, true, slide)) then
			c.speed = 0
			c.hold = true -- и кузов не доползает до полосы
		end
		-- приехали на вызов, а место занято: встаём в очередь за своими
		if c.state == "Respond" and c.speed < 1 and c.event
			and (blocker.state == "Work" or Vector3.new(c.event.X - drawn.X, 0, c.event.Z - drawn.Z).Magnitude < 140) then
			c.queued = true
			arrive(c)
			return
		end
	end
	if c.speed < 1 then c.still = (c.still or 0) + dt else c.still = math.max(0, (c.still or 0) - dt * 3) end
	if c.speed < 1 then c.jam = (c.jam or 0) + dt elseif c.speed > 15 then c.jam = 0 end
	if c.still > 12 and not c.broken then -- пробка надолго
		if c.jam > 45 or not seenBy(viewers(), g.Position, g.Position.Y) then
			releaseCar(c)
			return
		end
		local a, b = c.path[c.idx], c.path[c.idx + 1]
		if c.still > 22 and a and b then -- на глазах не исчезает, а разворачивается
			c.t = math.max(0, Vector3.new(b.pos.X - a.pos.X, 0, b.pos.Z - a.pos.Z).Magnitude - c.t)
			c.path, c.idx, c.still = { b, a }, 1, 0
			if c.state == "Respond" then c.state = "Cruise" setSiren(c, false) end
		end
	end
	if c.speed < 0.8 and c.state ~= "Work" then
		c.waitT = (c.waitT or 0) + dt
		-- оба стоят друг напротив друга: этот получает приоритет и проезжает
		if c.waitT > 4 then
			c.waitT = 0
			c.born = (c.born or 0) - 100
		end
	else
		c.waitT = 0
	end
	c.t += c.speed * dt
	local a, b = c.path[c.idx], c.path[c.idx + 1]
	while b and c.t >= (b.pos - a.pos).Magnitude do
		c.t -= (b.pos - a.pos).Magnitude
		c.idx += 1
		if c.idx >= #c.path then
			c.t = 0
			arrive(c)
			if not table.find(cars, c) or c.state == "Work" then return end
		end
		a, b = c.path[c.idx], c.path[c.idx + 1]
	end
end

-- высота асфальта под колёсами: дороги лежат по рельефу
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
local roadParams = RaycastParams.new()
roadParams.FilterType = Enum.RaycastFilterType.Include
local groundRoads, groundCity, groundAp
local deepParams = RaycastParams.new()
deepParams.FilterType = Enum.RaycastFilterType.Include
local deepReady = false
-- высота дороги тоннеля под машиной; nil — машина на обычной дороге
local function tunnelY(c)
	local a, b = c.path[c.idx], c.path[c.idx + 1]
	local ya, yb = a and a.deep, b and b.deep
	if ya or yb then
		ya, yb = ya or yb, yb or ya
		local seg = b and Vector3.new(b.pos.X - a.pos.X, 0, b.pos.Z - a.pos.Z).Magnitude or 0
		c.deepY = seg > 1 and ya + (yb - ya) * math.clamp(c.t / seg, 0, 1) or ya
		c.deepAt = os.clock()
	elseif os.clock() - (c.deepAt or -9) > 1.5 then -- кузов чуть отстаёт от точки: на выезде ещё миг держим съезд
		return nil
	end
	return c.deepY
end
local function groundY(p, deep)
	local roads = workspace:FindFirstChild("Roads")
	if deep then -- луч из-под свода вниз: сверху он упёрся бы в холм
		if not deepReady then
			local list = { workspace:FindFirstChild("BaseTunnel") }
			if roads then table.insert(list, roads) end
			deepParams.FilterDescendantsInstances = list
			deepReady = true
		end
		local hit = workspace:Raycast(Vector3.new(p.X, deep + 10, p.Z), Vector3.new(0, -26, 0), deepParams)
		return hit and hit.Position.Y or deep
	end
	local city = workspace:FindFirstChild("City")
	local ap = workspace:FindFirstChild("CityAirport")
	if roads ~= groundRoads or city ~= groundCity or ap ~= groundAp then
		groundRoads, groundCity, groundAp = roads, city, ap
		local list = { workspace.Terrain }
		if roads then table.insert(list, roads) end
		if city then table.insert(list, city) end
		if ap then table.insert(list, ap) end
		groundParams.FilterDescendantsInstances = list
	end
	-- сначала сама дорога: в тоннеле луч сверху упирался в холм, и машины ехали по нему
	if roads then
		if roadParams.FilterDescendantsInstances[1] ~= roads then roadParams.FilterDescendantsInstances = { roads } end
		local onRoad = workspace:Raycast(Vector3.new(p.X, 400, p.Z), Vector3.new(0, -460, 0), roadParams)
		if onRoad and onRoad.Instance.Name ~= "Pier" then return onRoad.Position.Y end
	end
	local hit = workspace:Raycast(Vector3.new(p.X, 400, p.Z), Vector3.new(0, -460, 0), groundParams)
	return hit and hit.Position.Y or CFG.ROAD_Y
end

local function place(c, dt)
	dt = dt or 0.03
	local lane, dir = carPos(c)
	local lookDist = math.clamp(14 + c.speed * 0.45, 16, 34)
	local ahead = pathPoint(c, lookDist)
	local flat = Vector3.new(ahead.X - lane.X, 0, ahead.Z - lane.Z)
	if flat.Magnitude < 1 then flat = Vector3.new(dir.X, 0, dir.Z) end
	local desired = math.atan2(-flat.X, -flat.Z)
	if c.state == "Work" and c.task == "block" then
		-- поперёк дороги полиция встаёт, только если рядом никого: иначе развернулась бы прямо в соседа
		if c.across == nil then
			c.across = true
			for _, o in ipairs(cars) do
				if o ~= c and (o.ghost.Position - c.ghost.Position).Magnitude < (c.len + o.len) / 2 + 8 then c.across = false break end
			end
		end
		if c.across then desired += math.pi / 2 end
	else
		c.across = nil
	end
	if not c.yaw then c.yaw = desired end
	local diff = math.atan2(math.sin(desired - c.yaw), math.cos(desired - c.yaw))
	local rate = c.hold and 0 or 3.6 / (1 + c.speed / 34)
	c.yaw += math.clamp(diff, -rate * dt, rate * dt)
	-- руль: чем больше ещё доворачивать, тем сильнее вывернуты передние колёса
	local steer = math.clamp(diff / 0.55, -1, 1)
	if math.abs(steer - (c.steer or 0)) > 0.04 then
		c.steer = steer
		c.ghost:SetAttribute("Steer", steer)
	end
	c.draw = c.draw or lane
	local draw0 = c.draw
	local to = Vector3.new(lane.X - c.draw.X, 0, lane.Z - c.draw.Z)
	local dist = to.Magnitude
	if dist > 30 and not c.hold then
		c.draw = lane
	elseif dist > 0.05 and not c.hold then
		-- догоняем полосу не быстрее хода: на прямом это незаметно, на углу получается дуга
		local follow = math.max(c.speed, 6) * dt + dist * math.min(0.2, dt * 2)
		c.draw += to.Unit * math.min(dist, follow)
	end
	local look = CFrame.Angles(0, c.yaw, 0).LookVector
	-- новое положение не должно задеть соседа, которого старое не задевало: иначе остаёмся как стояли
	if c.yaw0 then
		local look0 = CFrame.Angles(0, c.yaw0, 0).LookVector
		local w = math.min(c.ghost.Size.X, 9)
		local y = c.ghost.Position.Y
		for _, o in ipairs(cars) do
			if o ~= c and math.abs(o.ghost.Position.Y - y) < 8 then
				local ol, ow = flatLook(o.ghost.CFrame.LookVector), math.min(o.ghost.Size.X, 9)
				if rectsTouch(c.draw, look, c.len, w, o.ghost.Position, ol, o.len, ow, 0.1)
					and not rectsTouch(draw0, look0, c.len, w, o.ghost.Position, ol, o.len, ow, 0.1) then
					c.draw, c.yaw, look = draw0, c.yaw0, look0
					c.speed = 0
					break
				end
			end
		end
	end
	c.yaw0 = c.yaw
	local hl = c.len * 0.35
	local deep = tunnelY(c)
	local yf, yb = groundY(c.draw + look * hl, deep), groundY(c.draw - look * hl, deep)
	local y = math.max((yf + yb) / 2, groundY(c.draw, deep)) + 0.05
	local pos = Vector3.new(c.draw.X, y, c.draw.Z)
	local cf = CFrame.lookAt(pos, pos + Vector3.new(look.X * hl * 2, yf - yb, look.Z * hl * 2))
	c.ghost.CFrame = cf
	local box = c.ghost:FindFirstChild("Hitbox")
	if box then box.CFrame = cf * CFrame.new(0, box.Size.Y * 0.5 + 0.2, 0) end
end

---------------------------------------------------------------- СПАВН / УБОРКА / ТАРАН
-- скрытые точки появления: детали TrafficSpawn* (тоннель, ворота гаража, депо, ангар).
-- Машина появляется прямо в точке детали (её кладут на дорогу внутри тоннеля) и едет
-- туда, куда смотрит перед детали (LookVector). Такие точки можно брать даже на глазах у игрока.
local hiddenNodes = nil
local hiddenScanAt = 0
local function getHiddenNodes()
	-- пустой результат не кэшируем навсегда: тоннель WorldBuilder ставит точки в конце старта
	if hiddenNodes and (#hiddenNodes > 0 or os.clock() - hiddenScanAt < 4) then return hiddenNodes end
	hiddenScanAt = os.clock()
	hiddenNodes = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and string.sub(d.Name, 1, 12) == "TrafficSpawn" then
			local sp = Vector3.new(d.Position.X, 0, d.Position.Z)
			local look = Vector3.new(d.CFrame.LookVector.X, 0, d.CFrame.LookVector.Z)
			-- ближайший участок дороги между двумя соседними узлами
			local best, bd, bpos = nil, 60, nil
			for _, a in ipairs(nodes) do
				for _, b in ipairs(a.links) do
					local pa, pb = Vector3.new(a.pos.X, 0, a.pos.Z), Vector3.new(b.pos.X, 0, b.pos.Z)
					local ab = pb - pa
					local len = ab.Magnitude
					if len > 1 then
						local t = math.clamp((sp - pa):Dot(ab) / (len * len), 0, 1)
						local proj = pa + ab * t
						local dd = (sp - proj).Magnitude
						if dd < bd then best, bd, bpos = { a, b }, dd, proj end
					end
				end
			end
			if best then
				local a, b = best[1], best[2]
				-- выезжаем в сторону, куда смотрит деталь
				local toB = Vector3.new(b.pos.X - bpos.X, 0, b.pos.Z - bpos.Z)
				local target = (look.Magnitude > 0.1 and toB.Magnitude > 0.1 and look:Dot(toB) < 0) and a or b
				table.insert(hiddenNodes, {
					pos = Vector3.new(bpos.X, CFG.ROAD_Y, bpos.Z), links = { target }, hidden = true,
				})
			else
				warn("FlyCrash трафик: " .. d.Name .. " дальше 60 studs от дороги, пропускаю")
			end
		end
	end
	if #hiddenNodes > 0 then print("FlyCrash трафик: скрытых точек появления — " .. #hiddenNodes) end
	return hiddenNodes
end

local function spawnTick()
	local plist = players()
	local vlist = viewers()
	-- уборка дальних: только когда никто не смотрит (или совсем далеко)
	for i = #cars, 1, -1 do
		local c = cars[i]
		if c.state == "Cruise" then
			local p = c.ghost.Position
			local nearest = math.huge
			for _, pp in ipairs(plist) do
				nearest = math.min(nearest, (pp - p).Magnitude)
			end
			if nearest > CFG.DESPAWN * 2 or (nearest > CFG.DESPAWN and not seenBy(vlist, p, p.Y)) then
				releaseCar(c)
			end
		end
	end
	-- новые рядом с игроками
	for _, pp in ipairs(plist) do
		if #cars >= CFG.MAX_CARS then break end
		local around = 0
		for _, c in ipairs(cars) do
			if (c.ghost.Position - pp).Magnitude < CFG.DESPAWN then around += 1 end
		end
		if around < CFG.MAX_PER_PLAYER then
			local free = roomAt
			-- сначала тоннели/гаражи в округе
			local hidden = {}
			for _, n in ipairs(getHiddenNodes()) do
				local d = Vector3.new(n.pos.X - pp.X, 0, n.pos.Z - pp.Z).Magnitude
				if d >= 60 and d <= CFG.DESPAWN and free(n) then table.insert(hidden, n) end
			end
			local cands = {}
			if #hidden > 0 and math.random() < CFG.HIDDEN_SHARE then
				cands = hidden
			else
				-- обычные узлы дороги, которых сейчас никто не видит
				for _, n in ipairs(nodes) do
					local d = n.deep and math.huge or Vector3.new(n.pos.X - pp.X, 0, n.pos.Z - pp.Z).Magnitude
					if d >= CFG.SPAWN_MIN and d <= CFG.SPAWN_MAX and #n.links > 0
						and not seenBy(vlist, n.pos) and free(n) then
						table.insert(cands, n)
					end
				end
				if #cands == 0 then cands = hidden end
			end
			-- тоннель на базу: пока игрок рядом, держим в нём встречные и попутные машины
			local inside, spots = 0, {}
			for _, c in ipairs(cars) do
				if os.clock() - (c.deepAt or -9) < 2 then inside += 1 end
			end
			if inside < CFG.TUNNEL_CARS then
				for _, n in ipairs(tunnelNodes) do
					local d = Vector3.new(n.pos.X - pp.X, 0, n.pos.Z - pp.Z).Magnitude
					if d >= CFG.SPAWN_MIN and d <= CFG.DESPAWN - 100 and not seenBy(vlist, n.pos, n.deep) and free(n) then
						table.insert(spots, n)
					end
				end
			end
			if #spots > 0 and (#cands == 0 or math.random() < 0.6) then cands = spots end
			if #cands > 0 then
				local r = math.random()
				local kind = r < CFG.SHARE_POLICE and "Police" or (r < CFG.SHARE_POLICE + CFG.SHARE_FIRE and "Fire" or "Civilian")
				spawnCar(kind, cands[math.random(#cands)])
			end
		end
	end
end

-- машина игрока въехала в NPC: обе мнутся, NPC встаёт; после трёх ударов — сломана и дымит
local function carHit(c, v)
	if v.taxi or v.walker then return false end -- такси само держит дистанцию, а грабителя пешком не давим
	local hunting = c.state == "Hunt"
	if c.state == "Wrecked" or os.clock() - (c.hitT or 0) < (hunting and 1.8 or 0.6) then return false end
	local g = c.ghost
	local d = g.Position - v.pos
	if math.abs(d.Y) > 10 then return false end
	local look = Vector3.new(v.look.X, 0, v.look.Z)
	if look.Magnitude < 0.1 then return false end
	look = look.Unit
	local right = look:Cross(Vector3.yAxis)
	local gl, gr = g.CFrame.LookVector, g.CFrame.RightVector
	local w = g.Size.X
	local extA = math.abs(gl:Dot(look)) * c.len / 2 + math.abs(gr:Dot(look)) * w / 2
	local extS = math.abs(gl:Dot(right)) * c.len / 2 + math.abs(gr:Dot(right)) * w / 2
	if math.abs(d:Dot(look)) > v.len / 2 + extA or math.abs(d:Dot(right)) > v.width / 2 + extS then return false end
	local strength = (v.vel - gl * c.speed).Magnitude
	if strength < 3 then return false end
	c.hitT = os.clock()
	local point = (g.Position + v.pos) / 2 + Vector3.new(0, 1.5, 0)
	c.dents = (c.dents or 0) + 1
	g:SetAttribute("DentAt", g.CFrame:PointToObjectSpace(point))
	g:SetAttribute("DentS", math.clamp(strength / 25, 0.25, 1.5))
	g:SetAttribute("DentN", (g:GetAttribute("DentN") or 0) + 1)
	c.speed = hunting and c.speed * 0.5 or 0
	if c.dents >= (hunting and 5 or 3) and not c.broken then
		c.broken = true
		c.brakeUntil = math.huge
		g:SetAttribute("Broken", true)
		setSiren(c, false)
		task.delay(CFG.WRECK_LIFE, function()
			if table.find(cars, c) then releaseCar(c) end
		end)
	elseif not c.broken then
		c.brakeUntil = os.clock() + (hunting and 0.5 or 4)
	end
	if api then
		task.spawn(function() pcall(function() api:Invoke("bump", v.uid, point, strength) end) end)
	end
	return true
end

local huntTick -- ниже: погоня за угонщиком
local function hazardTick()
	-- самолёт или машина игрока на скорости сносит NPC
	if api then
		local ok, list = pcall(function() return api:Invoke("vehicles") end)
		if ok and type(list) == "table" then
			playerCars = list
			local okH, errH = pcall(huntTick, list, 0.15)
			if not okH then warn("FlyCrash трафик: погоня: " .. tostring(errH)) end
			for _, v in ipairs(list) do
				if v.car then
					for i = #cars, 1, -1 do
						if carHit(cars[i], v) then break end
					end
				elseif v.speed > CFG.RAM_SPEED then
					for i = #cars, 1, -1 do
						local c = cars[i]
						local d = c.ghost.Position - v.pos
						-- фюзеляж задел машину: взрывается и самолёт (раньше — только машина)
						local fl = Vector3.new(v.look.X, 0, v.look.Z)
						if fl.Magnitude > 0.1 and d.Y > -6 and d.Y < (v.height or 12) * 0.6 then
							fl = fl.Unit
							local along, across = math.abs(d:Dot(fl)), math.abs(d:Dot(fl:Cross(Vector3.yAxis)))
							if along < v.len / 2 + c.len / 2 and across < (v.span or 30) * 0.05 + 4 then
								wreck(c, v.vel)
								task.spawn(function() pcall(function() api:Invoke("crash", v.uid, "Столкновение с машиной") end) end)
								continue
							end
						end
						if math.abs(d.Y) < 20 and Vector3.new(d.X, 0, d.Z).Magnitude < v.radius + c.len * 0.5 then
							wreck(c, v.vel)
						end
					end
				end
			end
		end
	end
	-- зомби на дороге: гражданские резко тормозят, иногда — авария
	local zf = workspace:FindFirstChild("ZombiesLive")
	if zf then
		for i = #cars, 1, -1 do
			local c = cars[i]
			if c.kind == "Civilian" and c.speed > 5 then
				local g = c.ghost
				for _, z in ipairs(zf:GetChildren()) do
					local r = z:FindFirstChild("HumanoidRootPart") or z:FindFirstChild("Torso")
					if r then
						local d = r.Position - g.Position
						local ahead = d:Dot(g.CFrame.LookVector)
						if ahead > 0 and ahead < c.len * 0.5 + 14 and math.abs(d:Dot(g.CFrame.RightVector)) < 5 then
							c.brakeUntil = os.clock() + 2
							if math.random() < 0.15 then wreck(c, g.CFrame.LookVector * c.speed) end
							break
						end
					end
				end
			end
		end
	end
end

---------------------------------------------------------------- УГОН МАШИНЫ: часто жать B, как с самолётом бота
-- Клиент (BotRace) шлёт StealBot("car", призрак) или StealBot("parked", техника на базе).
local STEAL = { PRESSES = 8, DECAY = 1.5 } -- сколько нажатий и сколько «забывается» за секунду
local tries = {}

-- водитель вылетает из машины и возмущается
local function ejectDriver(cf)
	local m = Instance.new("Model")
	m.Name = "AngryDriver"
	local shirt = Color3.fromHSV(math.random(), 0.6, 0.8)
	local at = cf * CFrame.new(-7, 3.2, 0)
	local torso
	for _, d in ipairs({ { "Torso", 2, 2, 1, 0, 0, shirt }, { "Head", 1.25, 1.25, 1.25, 0, 1.65, Color3.fromRGB(234, 190, 150) },
		{ "Arm", 1, 2, 1, -1.5, 0, Color3.fromRGB(234, 190, 150) }, { "Arm", 1, 2, 1, 1.5, 0, Color3.fromRGB(234, 190, 150) },
		{ "Leg", 1, 2, 1, -0.5, -2, Color3.fromRGB(45, 50, 70) }, { "Leg", 1, 2, 1, 0.5, -2, Color3.fromRGB(45, 50, 70) } }) do
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color = d[1], Vector3.new(d[2], d[3], d[4]), d[7]
		p.Material = Enum.Material.SmoothPlastic
		p.CFrame = at * CFrame.new(d[5], d[6], 0)
		p.CanQuery = false
		p.Parent = m
		if torso then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = torso, p
			w.Parent = torso
		else
			torso = p
		end
	end
	local bb = Instance.new("BillboardGui")
	bb.Size, bb.StudsOffset, bb.AlwaysOnTop = UDim2.fromOffset(220, 30), Vector3.new(0, 4, 0), true
	bb.Parent = torso
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	l.Font, l.TextSize, l.TextColor3, l.TextStrokeTransparency = Enum.Font.GothamBold, 17, Color3.new(1, 1, 1), 0.3
	local say = { "Эй! Это моя машина!", "Полиция! Угоняют!", "Стой! Куда?!", "Я за неё ещё кредит не выплатил!" }
	l.Text = say[math.random(#say)]
	l.Parent = bb
	m.Parent = workspace:FindFirstChild("FlyCrashDebris") or workspace
	torso.AssemblyLinearVelocity = cf.RightVector * -16 + Vector3.new(0, 18, 0)
	torso.AssemblyAngularVelocity = Vector3.new(0, 2, 3)
	Debris:AddItem(m, 5)
end

local function ghostCar(g)
	for _, c in ipairs(cars) do
		if c.ghost == g then return c end
	end
	return nil
end
local function takeGhost(g, plr)
	local c = ghostCar(g)
	if not c or not api then return end
	local srcName, cf = g:GetAttribute("Source") or g:GetAttribute("Model"), g.CFrame
	-- сразу убрать NPC, иначе клиент рисует её поверх машины игрока
	g:SetAttribute("Taken", true)
	table.remove(cars, table.find(cars, c))
	g.Parent = nil
	local ok, done = pcall(function() return api:Invoke("take", plr.UserId, srcName, cf) end)
	if ok and done and c.kind == "Civilian" then
		local out = ServerStorage:FindFirstChild("FlyCrashDriverOut")
		if out then out:Fire(cf, plr) else ejectDriver(cf) end
	end
	task.defer(function() g:Destroy() end)
end

task.spawn(function()
	local net = game:GetService("ReplicatedStorage"):WaitForChild("FlyCrash")
	local ev = net:WaitForChild("StealBot", 300)
	if not ev then return end
	Players.PlayerRemoving:Connect(function(p) tries[p] = nil end)
	ev.OnServerEvent:Connect(function(p, what, obj)
		if (what ~= "car" and what ~= "parked") or typeof(obj) ~= "Instance" or not obj.Parent then return end
		local now = os.clock()
		local try = tries[p]
		if try and now - try.last < 0.05 then return end -- быстрее 20 раз в секунду не нажать
		local ch = p.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		if not (h and r and h.Health > 0) or h.SeatPart or p:GetAttribute("FCInLobby") == true then return end
		if what == "car" then
			local car = ghostCar(obj)
			if not car or car.state == "Hunt" or (obj.Position - r.Position).Magnitude > car.len / 2 + 14 then return end
			car.brakeUntil = now + 2.5 -- водитель растерялся и стоит
		else
			local park = workspace:FindFirstChild("MilitaryPark")
			if obj.Parent ~= park or obj:GetAttribute("Stealable") == nil then return end
			local size = math.max(obj:GetAttribute("FCLength") or 24, obj:GetAttribute("FCSpan") or 12)
			if (obj:GetPivot().Position - r.Position).Magnitude > size / 2 + 18 then return end
		end
		if not try or try.obj ~= obj then try = { obj = obj, n = 0, at = now } end
		try.n = math.max(0, try.n - (now - try.at) * STEAL.DECAY) + 1
		try.at, try.last = now, now
		tries[p] = try
		if try.n >= STEAL.PRESSES then
			tries[p] = nil
			p:SetAttribute("FCSteal", nil)
			p:SetAttribute("FCStole", true) -- ещё по инерции жмёт B: шасси и мигалку не трогаем
			task.delay(3, function() if p.Parent then p:SetAttribute("FCStole", nil) end end)
			if what == "car" then
				takeGhost(obj, p)
			else
				pcall(function() api:Invoke("takeParked", p.UserId, obj) end)
			end
		else
			p:SetAttribute("FCSteal", try.n / STEAL.PRESSES)
		end
	end)
	while true do -- полоска сползает, если перестал жать
		task.wait(0.15)
		for p, try in pairs(tries) do
			local n = math.max(0, try.n - (os.clock() - try.at) * STEAL.DECAY)
			if n <= 0 then tries[p] = nil end
			p:SetAttribute("FCSteal", n > 0 and n / STEAL.PRESSES or nil)
		end
	end
end)

---------------------------------------------------------------- ПОГОНЯ: угнал машину — за тобой едет полиция
local HUNT = {
	DELAY = 5,                -- через сколько секунд после угона появляется первая машина
	SECOND = 22,              -- и вторая
	TIME = 75,                -- дольше не гоняются
	LOSE_DIST = 330, LOSE_TIME = 4, -- оторвался: так далеко и так долго
	CATCH_TIME = 3.5,         -- столько можно простоять рядом с полицией
	MIN_TIME = 25,            -- раньше этого не отстают, даже от спортивной машины
	MAX = 92,                 -- предел скорости полиции (обычная машина едет ~55, спортивная ~115)
	HITS = 5,                 -- после стольких таранов полицейская машина ломается
}
local hunts = {} -- [userId] = погоня
local wallRay = RaycastParams.new()
wallRay.FilterType = Enum.RaycastFilterType.Include
wallRay.RespectCanCollide = true
local floorRay = RaycastParams.new()
floorRay.FilterType = Enum.RaycastFilterType.Include
floorRay.RespectCanCollide = true
local function huntFilters()
	local SOLID = { City = true, Cottages = true, Villages = true, Buildings = true, MapFeatures = true, MilitaryBase = true, DealerGarage = true, PoliceStation = true,
		HangarBuilding = true, Airport = true, CityAirport = true, PassengerGate = true }
	local FLOOR = { Roads = true, Runway = true, Taxiways = true, BaseTunnel = true }
	local walls, floors = {}, { workspace.Terrain }
	for _, o in ipairs(workspace:GetChildren()) do
		if SOLID[o.Name] then table.insert(walls, o) end
		if SOLID[o.Name] or FLOOR[o.Name] then table.insert(floors, o) end
	end
	wallRay.FilterDescendantsInstances = walls
	floorRay.FilterDescendantsInstances = floors
end
local function floorY(p, y)
	local hit = workspace:Raycast(Vector3.new(p.X, y + 7, p.Z), Vector3.new(0, -70, 0), floorRay)
	return hit and hit.Position.Y
end

-- где появиться: на дороге позади игрока, если её нет — просто сзади
local function huntSpot(h)
	local best, bs = nil, math.huge
	for _, n in ipairs(nodes) do
		local d = Vector3.new(n.pos.X - h.pos.X, 0, n.pos.Z - h.pos.Z)
		local m = n.deep and 0 or d.Magnitude
		if m > 110 and m < 300 and #n.links > 0 then
			local s = m + (d.Unit:Dot(h.look) > 0.2 and 400 or 0)
			if s < bs then best, bs = n, s end
		end
	end
	if best and bs < 300 then return Vector3.new(best.pos.X, h.pos.Y, best.pos.Z), best end
	return h.pos - h.look * 150, nearestNode(h.pos)
end
local function join(h, car)
	car.state, car.hunt, car.yaw = "Hunt", h, car.yaw or 0
	car.draw = car.draw or car.ghost.Position
	car.stuck, car.brakeUntil = 0, 0
	setSiren(car, true)
	table.insert(h.cops, car)
end
local function sendCop(h)
	for _, o in ipairs(cars) do -- патруль, который уже рядом
		if o.kind == "Police" and o.state == "Cruise" and not o.broken and (o.ghost.Position - h.pos).Magnitude < 450 then
			join(h, o)
			return
		end
	end
	local at, node = huntSpot(h)
	local car = node and spawnCar("Police", node)
	if not car then return end
	local to = Vector3.new(h.pos.X - at.X, 0, h.pos.Z - at.Z)
	car.draw = Vector3.new(at.X, floorY(at, h.pos.Y + 30) or h.pos.Y, at.Z)
	car.yaw = math.atan2(-to.X, -to.Z)
	car.speed = 40
	car.ghost.CFrame = CFrame.new(car.draw) * CFrame.Angles(0, car.yaw, 0)
	join(h, car)
end

-- свободная езда не по рельсам дороги: к точке goal, в обход стен
local function freeDrive(car, goal, want, dt)
	local pos = car.draw
	local to = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
	local aim = to.Magnitude > 1 and math.atan2(-to.X, -to.Z) or car.yaw
	local eye = pos + Vector3.new(0, 2.5, 0)
	local reach = math.min(math.max(16, car.speed * 0.55), math.max(to.Magnitude, 6)) + car.len / 2
	local function open(yaw)
		local hit = workspace:Raycast(eye, CFrame.Angles(0, yaw, 0).LookVector * reach, wallRay)
		return hit == nil or hit.Normal.Y > 0.5
	end
	if not open(aim) then
		local found = nil
		for _, a in ipairs({ 0.45, 0.9, 1.4, 2 }) do
			local first = (car.side or 1) * a
			if open(aim + first) then found = aim + first elseif open(aim - first) then found, car.side = aim - first, -(car.side or 1) end
			if found then break end
		end
		aim = found or car.yaw + 1.5
		want = math.min(want, found and 38 or 8)
	end
	local diff = math.atan2(math.sin(aim - car.yaw), math.cos(aim - car.yaw))
	local rate = 2.6 / (1 + car.speed / 60)
	car.yaw += math.clamp(diff, -rate * dt, rate * dt)
	if math.abs(diff) > 0.7 then want = math.min(want, 30) end
	car.speed += math.clamp(want - car.speed, -70 * dt, 34 * dt)
	local look = CFrame.Angles(0, car.yaw, 0).LookVector
	local nxt = pos + look * car.speed * dt
	local wall = car.speed > 1 and workspace:Raycast(eye, look * (car.len / 2 + 2 + car.speed * dt), wallRay)
	if (wall and wall.Normal.Y < 0.5) or (car.speed > 0.5 and blockedBy(car, pos, look, car.speed * dt, false)) then
		car.speed = 0
		car.stuck = (car.stuck or 0) + dt
		nxt = pos
	else
		car.stuck = math.max(0, (car.stuck or 0) - dt)
	end
	local hl = car.len * 0.35
	local yf, yb = floorY(nxt + look * hl, pos.Y), floorY(nxt - look * hl, pos.Y)
	yf, yb = yf or yb or pos.Y, yb or yf or pos.Y
	local y = pos.Y + ((yf + yb) / 2 + 0.05 - pos.Y) * math.min(1, dt * 12)
	car.draw = Vector3.new(nxt.X, y, nxt.Z)
	local tilt = math.clamp(yf - yb, -hl, hl)
	car.ghost.CFrame = CFrame.lookAt(car.draw, car.draw + Vector3.new(look.X * hl * 2, tilt, look.Z * hl * 2))
	local steer = math.clamp(diff / 0.5, -1, 1)
	if math.abs(steer - (car.steer or 0)) > 0.06 then
		car.steer = steer
		car.ghost:SetAttribute("Steer", steer)
	end
	local box = car.ghost:FindFirstChild("Hitbox")
	if box then box.CFrame = car.ghost.CFrame * CFrame.new(0, box.Size.Y * 0.5 + 0.2, 0) end
end

local function huntDrive(car, dt)
	local h = car.hunt
	if car.broken or os.clock() < (car.brakeUntil or 0) then
		car.speed = 0
		return
	end
	if car.state == "Leave" then -- погоня кончилась: спокойно возвращается на дорогу
		local node = car.home
		local to = node and Vector3.new(node.pos.X - car.draw.X, 0, node.pos.Z - car.draw.Z)
		if to and to.Magnitude < 20 and #node.links > 0 then
			car.path, car.idx, car.t = { node, node.links[math.random(#node.links)] }, 1, 0
			car.state, car.hunt, car.home = "Cruise", nil, nil
			car.yaw0 = nil
			return
		end
		if os.clock() > car.leaveAt + 40 or (os.clock() > car.leaveAt + 8 and not seenBy(viewers(), car.draw)) then
			releaseCar(car)
			return
		end
		freeDrive(car, node and node.pos or car.draw, 42, dt)
		return
	end
	local ahead = os.clock() - h.at
	local tgt = h.pos + h.vel * math.min(ahead, 0.3)
	local d = Vector3.new(tgt.X - car.draw.X, 0, tgt.Z - car.draw.Z).Magnitude
	local v = h.vel.Magnitude
	local touch = car.len / 2 + h.len / 2
	local want
	if d > 150 then
		want = HUNT.MAX
	elseif d > touch + 12 then
		want = math.clamp(v + 12, 34, HUNT.MAX)
	elseif v > 8 then
		-- прижимается и подталкивает, но внутрь машины не заезжает
		want = d < touch * 0.85 and math.max(0, v - 12) or math.min(v + 3, HUNT.MAX)
	else
		want = d > touch + 3 and 14 or 0
	end
	for _, o in ipairs(h.cops) do -- вторая машина не едет сквозь первую
		if o ~= car and not o.broken then
			local s = Vector3.new(o.draw.X - car.draw.X, 0, o.draw.Z - car.draw.Z)
			if s.Magnitude < car.len and s:Dot(CFrame.Angles(0, car.yaw, 0).LookVector) > 0 then want = math.min(want, o.speed * 0.6) end
		end
	end
	freeDrive(car, tgt + h.vel * math.clamp(d / 110, 0, 1.1), want, dt)
	if d < touch * 0.75 and d > 0.1 then -- въехала по инерции: мягко выталкиваем назад
		local away = Vector3.new(car.draw.X - h.pos.X, 0, car.draw.Z - h.pos.Z)
		if away.Magnitude > 0.1 then car.draw += away.Unit * 14 * dt end
	end
	if (car.stuck or 0) > 3 and d > 70 then -- упёрлась: объезжает за кадром
		local at = huntSpot(h)
		car.stuck, car.speed = 0, 30
		car.draw = Vector3.new(at.X, floorY(at, h.pos.Y + 30) or h.pos.Y, at.Z)
		car.yaw = math.atan2(-(h.pos.X - at.X), -(h.pos.Z - at.Z))
	end
end

local function endHunt(uid, how)
	local h = hunts[uid]
	if not h or h.over then return end
	h.over = true
	for _, car in ipairs(h.cops) do
		if table.find(cars, car) and not car.broken then
			setSiren(car, false)
			car.state, car.leaveAt, car.home = "Leave", os.clock(), nearestNode(car.draw)
		end
	end
	task.spawn(function()
		pcall(function()
			api:Invoke("wanted", uid, nil)
			if how then api:Invoke(how, uid, h.driver) end
		end)
	end)
end

local netFolder = game:GetService("ReplicatedStorage"):WaitForChild("FlyCrash")
huntTick = function(list, dt)
	local now = os.clock()
	local here = {}
	for _, v in ipairs(list) do
		if v.car and v.stolen then
			here[v.uid] = true
			local h = hunts[v.uid]
			if (not h or h.id ~= v.stolen) and (v.heist or netFolder:GetAttribute("EnemyMode") ~= "off") then
				if h then endHunt(v.uid) end
				h = { id = v.stolen, start = now, cops = {}, sent = 0, lost = 0, catch = 0 }
				hunts[v.uid] = h
				huntFilters()
			end
			if h and not h.over then
				local look = Vector3.new(v.look.X, 0, v.look.Z)
				h.pos, h.len, h.at, h.driver = v.pos, v.len, now, v.driver
				h.look = look.Magnitude > 0.1 and look.Unit or Vector3.new(0, 0, -1)
				h.vel = Vector3.new(v.vel.X, 0, v.vel.Z)
				local age = now - h.start
				if (h.sent == 0 and age > HUNT.DELAY) or (h.sent == 1 and age > HUNT.SECOND) then
					h.sent += 1
					sendCop(h)
				end
				local near, alive = math.huge, 0
				for _, car in ipairs(h.cops) do
					if table.find(cars, car) and not car.broken then
						alive += 1
						near = math.min(near, (Vector3.new(car.draw.X, h.pos.Y, car.draw.Z) - h.pos).Magnitude - car.len / 2)
					end
				end
				if h.sent > 0 then
					h.lost = (near > HUNT.LOSE_DIST and age > HUNT.MIN_TIME) and h.lost + dt or 0
					if near < h.len / 2 + (v.walker and 14 or 10) and h.vel.Magnitude < (v.walker and 24 or 5) then h.catch += dt else h.catch = math.max(0, h.catch - dt * 1.5) end
					if h.catch >= HUNT.CATCH_TIME then
						endHunt(v.uid, "busted")
					elseif age > HUNT.TIME or h.lost > HUNT.LOSE_TIME or (alive == 0 and h.sent >= 2) then
						endHunt(v.uid, "escaped")
					else
						local left, caught = math.ceil(HUNT.TIME - age), math.floor(h.catch / HUNT.CATCH_TIME * 10) / 10
						if left ~= h.told or caught ~= h.toldC then
							h.told, h.toldC = left, caught
							task.spawn(function() pcall(function() api:Invoke("wanted", v.uid, left, caught) end) end)
						end
					end
				end
			end
		end
	end
	for uid in pairs(hunts) do
		if not here[uid] then
			endHunt(uid) -- машину сдали, бросили или разбили
			hunts[uid] = nil
		end
	end
end

---------------------------------------------------------------- СТАРТ
task.spawn(function()
	if #nodes == 0 then
		warn("FlyCrash трафик: нет дорог")
		return
	end
	if not loadTemplates() then
		warn("FlyCrash трафик: нет машин в гараже — трафика не будет")
		return
	end
	spawnCivs = ServerStorage:WaitForChild("FlyCrashSpawnCivs", 30)
	local events = ServerStorage:WaitForChild("GameEvents", 30)
	if events then
		events.Event:Connect(function(name, pos)
			if (name == "PlaneCrash" or name == "FuelFire") and typeof(pos) == "Vector3" then onPlaneCrash(pos) end
		end)
	end
	local horde = ServerStorage:WaitForChild("FlyCrashHorde", 30)
	if horde then
		horde.Event:Connect(function(pos)
			if typeof(pos) == "Vector3" then onHorde(pos) end
		end)
	end

	local spawnT, hazardT = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)
		spawnT += dt
		hazardT += dt
		if spawnT > 1 then
			spawnT = 0
			spawnTick()
		end
		if hazardT > 0.15 then
			hazardT = 0
			hazardTick()
		end
		for i = #cars, 1, -1 do
			local c = cars[i]
			if c then
				if c.state == "Hunt" or c.state == "Leave" then
					huntDrive(c, dt)
				else
					step(c, dt)
					if table.find(cars, c) then place(c, dt) end
				end
			end
		end
	end)
end)
