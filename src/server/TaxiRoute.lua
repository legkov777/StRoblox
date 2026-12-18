-- Остановки такси и маршрутки. Подъехал и стоишь — люди садятся.
-- Довёз до их остановки и остановился — выходят и платят.
-- На маршрутке иногда садится преступник, и за ней едет полиция.

-- Остановки выключены: стояли не там, где надо. Вернуть — поставить true (и поправить точки в SPECS).
local ENABLED = false
if not ENABLED then return end

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local FARE_CAB = 45
local FARE_BUS = 28
local BOUNTY = 90
local FINE = 150
local BOARD_SPEED = 8
local BOARD_DIST = 26
local CATCH_DIST = 18
local POLICE_SPEED = 40

local SHIRTS = {
	Color3.fromRGB(40, 90, 180),
	Color3.fromRGB(200, 60, 50),
	Color3.fromRGB(240, 180, 40),
	Color3.fromRGB(60, 140, 90),
	Color3.fromRGB(230, 230, 235),
	Color3.fromRGB(120, 60, 160),
}
local PANTS = Color3.fromRGB(35, 40, 55)
local SKIN = Color3.fromRGB(255, 214, 180)

local SPECS = {
	{ name = "Вокзал", x = -3200, z = 2291, off = 16 },
	{ name = "Рынок", x = -3050, z = 2573, off = -16 },
	{ name = "Школа", x = -2900, z = 2714, off = 16 },
	{ name = "Бульвар", x = -2750, z = 2432, off = 26 },
	{ name = "Площадь", x = -2600, z = 2855, off = 28, axis = "z" },
	{ name = "Больница", x = -2450, z = 2996, off = -16 },
	{ name = "Парк", x = -2300, z = 3137, off = 16 },
	{ name = "Порт", x = -3200, z = 3278, off = -16 },
	{ name = "Конечная", x = -2150, z = 3419, off = -16 },
	{ name = "Мост", x = 1840, z = 40, off = 14 },
	{ name = "Башня", x = 1980, z = -80, off = 14 },
	{ name = "Набережная", x = 1900, z = -220, off = -14 },
	{ name = "Квартал", x = 2060, z = -80, off = 14, axis = "z" },
}

local folder = Instance.new("Folder")
folder.Name = "TaxiStops"
folder.Parent = workspace

local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude
ray.FilterDescendantsInstances = { folder }

local stops = {}
local riders = {}
local chases = {}

local function flat(a, b)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function person(shirt, criminal)
	local m = Instance.new("Model")
	m.Name = "Пассажир"
	local function part(name, size, cf, color, ball)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if ball then p.Shape = Enum.PartType.Ball end
		p.CFrame = cf
		p.Parent = m
		return p
	end
	local torso = part("Torso", Vector3.new(1.5, 1.6, 0.7), CFrame.new(0, 2.35, 0), shirt, false)
	part("Head", Vector3.new(1.05, 1.05, 1.05), CFrame.new(0, 3.55, 0), criminal and Color3.fromRGB(40, 40, 40) or SKIN, true)
	part("LegL", Vector3.new(0.5, 1.5, 0.5), CFrame.new(-0.38, 0.75, 0), PANTS, false)
	part("LegR", Vector3.new(0.5, 1.5, 0.5), CFrame.new(0.38, 0.75, 0), PANTS, false)
	m.PrimaryPart = torso
	if criminal then
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(90, 22)
		bb.StudsOffset = Vector3.new(0, 2.2, 0)
		bb.AlwaysOnTop = false
		bb.MaxDistance = 80
		bb.Parent = torso
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.GothamBlack
		t.TextSize = 14
		t.TextColor3 = Color3.fromRGB(255, 70, 70)
		t.Text = "???"
		t.Parent = bb
	end
	return m
end

local function placePerson(m, pos, lookAt)
	local feet = pos + Vector3.new(0, 0, 0)
	local face = Vector3.new(lookAt.X, feet.Y, lookAt.Z)
	if (face - feet).Magnitude < 0.5 then face = feet + Vector3.new(0, 0, -1) end
	m:PivotTo(CFrame.lookAt(feet + Vector3.new(0, 2.35, 0), face + Vector3.new(0, 2.35, 0)))
end

local function makeStop(spec)
	local center = Vector3.new(spec.x, 0, spec.z)
	local sign = (spec.axis == "z") and Vector3.new(spec.x, 90, spec.z + spec.off) or Vector3.new(spec.x + spec.off, 90, spec.z)
	local hit = workspace:Raycast(sign, Vector3.new(0, -220, 0), ray)
	if not hit then return end
	local g = hit.Position
	local m = Instance.new("Model")
	m.Name = spec.name
	local function part(name, size, cf, color, mat)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Material = mat or Enum.Material.SmoothPlastic
		p.Color = color
		p.CFrame = cf
		p.Parent = m
		return p
	end
	part("Pole", Vector3.new(0.35, 7, 0.35), CFrame.new(g + Vector3.new(0, 3.5, 0)), Color3.fromRGB(30, 30, 34))
	local board = part("Sign", Vector3.new(3.4, 1.5, 0.22), CFrame.new(g + Vector3.new(0, 6.5, 0)), Color3.fromRGB(255, 206, 40), Enum.Material.Neon)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 46)
	bb.StudsOffset = Vector3.new(0, 2.2, 0)
	bb.MaxDistance = 700
	bb.Parent = board
	local lab = Instance.new("TextLabel")
	lab.Size = UDim2.fromScale(1, 1)
	lab.BackgroundColor3 = Color3.fromRGB(255, 206, 40)
	lab.Font = Enum.Font.GothamBlack
	lab.TextSize = 16
	lab.TextColor3 = Color3.fromRGB(20, 20, 20)
	lab.Text = "ОСТАНОВКА\n" .. spec.name
	lab.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = lab
	m.Parent = folder
	table.insert(stops, { name = spec.name, pos = g, road = Vector3.new(center.X, g.Y, center.Z), queue = {} })
end

local function standAt(stop, i)
	local toRoad = stop.road - stop.pos
	toRoad = Vector3.new(toRoad.X, 0, toRoad.Z)
	if toRoad.Magnitude < 1 then toRoad = Vector3.new(1, 0, 0) end
	local side = Vector3.new(-toRoad.Unit.Z, 0, toRoad.Unit.X)
	return stop.pos + toRoad.Unit * 3.2 + side * ((i - 2.5) * 1.7)
end

local function refill()
	for _, stop in ipairs(stops) do
		local alive = {}
		for _, q in ipairs(stop.queue) do
			if q.Parent then table.insert(alive, q) end
		end
		stop.queue = alive
		if #stop.queue < 4 then
			local criminal = false
			local shirt = SHIRTS[math.random(1, #SHIRTS)]
			if math.random() < 0.14 then
				criminal = true
				shirt = Color3.fromRGB(16, 16, 18)
			end
			local m = person(shirt, criminal)
			m:SetAttribute("Criminal", criminal)
			m.Parent = folder
			local spot = standAt(stop, #stop.queue + 1)
			placePerson(m, spot, stop.road)
			table.insert(stop.queue, m)
			break
		end
	end
end

local function isPoliceModel(m)
	local n = string.lower(m.Name)
	local cat = string.lower(tostring(m:GetAttribute("FCCategory") or ""))
	local label = string.lower(tostring(m:GetAttribute("FCLabel") or ""))
	for _, w in ipairs({ "politie", "police", "полиц", "sheriff", "polizei", "cop", "interceptor" }) do
		if string.find(n, w, 1, true) or string.find(cat, w, 1, true) or string.find(label, w, 1, true) then
			return true
		end
	end
	return m:GetAttribute("FCSirenSound") == "SirenPolice"
end

local policeCache = nil
local function policeTemplate()
	if policeCache and policeCache.Parent then return policeCache end
	policeCache = nil
	local hangar = ReplicatedStorage:FindFirstChild("FlyCrashHangar")
	if hangar then
		local best
		for _, m in ipairs(hangar:GetChildren()) do
			if m:IsA("Model") and m:GetAttribute("FCCar") == true and isPoliceModel(m) then
				best = m
				-- предпочесть «politie» / police в имени
				local n = string.lower(m.Name)
				if string.find(n, "politie", 1, true) or string.find(n, "police", 1, true) then
					policeCache = m
					return policeCache
				end
			end
		end
		policeCache = best
	end
	return policeCache
end

local function policeCar(at, look)
	local src = policeTemplate()
	local m
	local lights = {}
	local halfY = 2.2
	if src then
		m = src:Clone()
		m.Name = "Погоня"
		local siren
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("Seat") or d:IsA("VehicleSeat") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector")
				or d:IsA("LuaSourceContainer") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				local n = string.lower(d.Name)
				if d:GetAttribute("FCBeacon") == true or d.Name == "Lightbar"
					or string.find(n, "beacon", 1, true) or string.find(n, "lightbar", 1, true) then
					local lamp = d:FindFirstChildOfClass("PointLight")
					if not lamp then
						lamp = Instance.new("PointLight")
						lamp.Range = 28
						lamp.Brightness = 4
						lamp.Color = d.Color
						lamp.Parent = d
					end
					table.insert(lights, lamp)
				end
			elseif d:IsA("Sound") then
				local n = string.lower(d.Name)
				if d.Name == "FCSiren" or string.find(n, "siren", 1, true) or string.find(n, "wail", 1, true) then
					siren = d
				else
					d:Destroy()
				end
			end
		end
		if not m.PrimaryPart then
			m.PrimaryPart = m:FindFirstChild("Root") or m:FindFirstChild("Core") or m:FindFirstChildWhichIsA("BasePart", true)
		end
		local _, size = m:GetBoundingBox()
		halfY = math.max(1.2, size.Y * 0.5)
		if #lights == 0 then
			local cf0 = m:GetBoundingBox()
			for i, col in ipairs({ Color3.fromRGB(255, 40, 40), Color3.fromRGB(40, 90, 255) }) do
				local b = Instance.new("Part")
				b.Name = "ChaseBeacon"
				b.Size = Vector3.new(0.7, 0.35, 0.7)
				b.Material = Enum.Material.Neon
				b.Color = col
				b.Anchored = true
				b.CanCollide = false
				b.CanQuery = false
				b.CanTouch = false
				b.CFrame = cf0 * CFrame.new((i == 1 and -0.9 or 0.9), size.Y * 0.5 + 0.2, 0)
				b.Parent = m
				local lamp = Instance.new("PointLight")
				lamp.Color = col
				lamp.Range = 28
				lamp.Brightness = 4
				lamp.Parent = b
				table.insert(lights, lamp)
			end
		end
		if not siren then
			local host = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
			if host then
				local lib = ReplicatedStorage:FindFirstChild("FlyCrashSounds")
				local tmpl = lib and lib:FindFirstChild("SirenPolice")
				if tmpl and tmpl:IsA("Sound") then
					siren = tmpl:Clone()
				else
					siren = Instance.new("Sound")
					siren.SoundId = "rbxassetid://101412813528600"
				end
				siren.Name = "FCSiren"
				siren.Parent = host
			end
		end
		if siren then
			siren.Looped = true
			siren.Volume = 0.75
			siren.RollOffMaxDistance = 320
			if siren.SoundId == "" then siren.SoundId = siren:GetAttribute("SndId") or "rbxassetid://101412813528600" end
			siren:Play()
		end
	else
		-- запасной кубик, если в ангаре ещё нет полиции
		m = Instance.new("Model")
		m.Name = "Погоня"
		local function part(name, size, cf, color, mat)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Color = color
			p.Material = mat or Enum.Material.SmoothPlastic
			p.CFrame = cf
			p.Parent = m
			return p
		end
		local body = part("Body", Vector3.new(6.2, 1.5, 13), CFrame.new(0, 2.2, 0), Color3.fromRGB(236, 236, 240))
		part("Cabin", Vector3.new(5.6, 1.3, 5), CFrame.new(0, 3.3, -0.4), Color3.fromRGB(20, 28, 40))
		part("Stripe", Vector3.new(6.3, 0.35, 13), CFrame.new(0, 2.5, 0), Color3.fromRGB(25, 70, 190))
		local red = part("Red", Vector3.new(0.7, 0.35, 0.7), CFrame.new(-0.8, 4.1, -0.2), Color3.fromRGB(255, 40, 40), Enum.Material.Neon)
		local blue = part("Blue", Vector3.new(0.7, 0.35, 0.7), CFrame.new(0.8, 4.1, -0.2), Color3.fromRGB(40, 90, 255), Enum.Material.Neon)
		for _, host in ipairs({ red, blue }) do
			local lamp = Instance.new("PointLight")
			lamp.Color = host.Color
			lamp.Range = 28
			lamp.Brightness = 4
			lamp.Parent = host
			table.insert(lights, lamp)
		end
		local snd = Instance.new("Sound")
		snd.SoundId = "rbxassetid://101412813528600"
		snd.Looped = true
		snd.Volume = 0.7
		snd.RollOffMaxDistance = 320
		snd.Parent = body
		snd:Play()
		m.PrimaryPart = body
		halfY = 2.2
		warn("FlyCrash такси: в ангаре нет полицейской машины — кубик-заглушка")
	end
	m.Parent = folder
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.2 then flatLook = Vector3.new(0, 0, -1) else flatLook = flatLook.Unit end
	local hit = workspace:Raycast(Vector3.new(at.X, at.Y + 40, at.Z), Vector3.new(0, -120, 0), ray)
	local y = (hit and hit.Position.Y or at.Y) + halfY
	local pos = Vector3.new(at.X, y, at.Z)
	m:PivotTo(CFrame.lookAt(pos, pos + flatLook))
	return { model = m, lights = lights, halfY = halfY, close = 0, lost = 0 }
end

local api

local function dropChase(uid)
	local ch = chases[uid]
	chases[uid] = nil
	if ch and ch.model then ch.model:Destroy() end
end

local function sync(uid, where)
	if not api then return end
	local list = riders[uid] or {}
	api:Invoke("taxiSet", uid, #list, where or "")
	api:Invoke("taxiFlag", uid, chases[uid] ~= nil)
end

local function nearestDest(list)
	local best, nbest = nil, 0
	local tally = {}
	for _, r in ipairs(list) do
		tally[r.dest] = (tally[r.dest] or 0) + 1
	end
	for dest, n in pairs(tally) do
		if n > nbest then best, nbest = dest, n end
	end
	if not best then return "" end
	return stops[best].name
end

local function stepPolice(uid, target, dt)
	local ch = chases[uid]
	if not ch or not ch.model or not ch.model.Parent then return 999 end
	local pos = ch.model:GetPivot().Position
	local aim = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
	local dist = aim.Magnitude
	local tick = math.floor(os.clock() * 5)
	if ch.lights then
		for i, lamp in ipairs(ch.lights) do
			if lamp and lamp.Parent then
				lamp.Enabled = (tick + i) % 2 == 0
			end
		end
	end
	local halfY = ch.halfY or 2.2
	if dist > 2 then
		local dir = aim.Unit
		local step = math.min(math.max(dist - 14, 0), POLICE_SPEED * dt)
		local nxt = pos + dir * step
		local hit = workspace:Raycast(Vector3.new(nxt.X, pos.Y + 25, nxt.Z), Vector3.new(0, -80, 0), ray)
		local y = hit and (hit.Position.Y + halfY) or pos.Y
		local at = Vector3.new(nxt.X, y, nxt.Z)
		ch.model:PivotTo(CFrame.lookAt(at, at + dir))
	end
	return dist
end

local function loop()
	local prev = os.clock()
	while true do
		task.wait(0.25)
		local now = os.clock()
		local dt = math.clamp(now - prev, 0.05, 0.5)
		prev = now
		if not api then
			api = ServerStorage:FindFirstChild("FlyCrashAPI")
			if not api then continue end
		end
		refill()
		local cars = {}
		local ok, list = pcall(function() return api:Invoke("vehicles") end)
		if ok and type(list) == "table" then
			for _, v in ipairs(list) do
				if v.car and v.uid then cars[v.uid] = v end
			end
		end
		for uid, pack in pairs(riders) do
			if not cars[uid] then
				riders[uid] = nil
				dropChase(uid)
			end
		end
		for uid, v in pairs(cars) do
			local mine = riders[uid] or {}
			riders[uid] = mine
			local stopped = (v.speed or 0) < BOARD_SPEED
			if stopped and #mine > 0 then
				for i = #mine, 1, -1 do
					local r = mine[i]
					local stop = stops[r.dest]
					if stop and flat(v.pos, stop.pos) < BOARD_DIST then
						table.remove(mine, i)
						if r.criminal then
							api:Invoke("taxiPay", uid, BOUNTY, "Преступник выскочил на «" .. stop.name .. "». Полиция потеряла след. +$" .. BOUNTY)
							dropChase(uid)
						else
							local fare = (v.kind == "route") and FARE_BUS or FARE_CAB
							api:Invoke("taxiPay", uid, fare, "Высадка «" .. stop.name .. "» +$" .. fare)
						end
						local walker = person(SHIRTS[math.random(1, #SHIRTS)], false)
						walker.Parent = folder
						placePerson(walker, stop.pos + Vector3.new(math.random(-2, 2), 0, math.random(-2, 2)), stop.road)
						Debris:AddItem(walker, 4)
						break
					end
				end
			end
			local cap = 0
			if v.kind == "route" or v.kind == "cab" then cap = v.cap or (v.kind == "route" and 12 or 4) end
			if cap > 0 and stopped and #mine < cap then
				local best, bd = nil, BOARD_DIST
				for _, stop in ipairs(stops) do
					local d = flat(v.pos, stop.pos)
					if d < bd and #stop.queue > 0 then best, bd = stop, d end
				end
				if best then
					local npc = table.remove(best.queue, 1)
					local criminal = npc and npc:GetAttribute("Criminal") == true
					local already = false
					for _, r in ipairs(mine) do
						if r.criminal then already = true break end
					end
					if criminal and (already or v.kind ~= "route") then criminal = false end
					if npc then npc:Destroy() end
					local dest = math.random(1, #stops)
					local here = 1
					for i, s in ipairs(stops) do
						if s == best then here = i break end
					end
					local hop = criminal and math.random(3, 5) or math.random(2, 4)
					dest = (here - 1 + hop) % #stops + 1
					table.insert(mine, { dest = dest, criminal = criminal })
					if criminal and not chases[uid] then
						local look = (v.look and v.look.Magnitude > 0.2) and v.look.Unit or Vector3.new(0, 0, -1)
						local behind = v.pos - look * 70
						chases[uid] = policeCar(behind, look)
						api:Invoke("taxiMsg", uid, "В маршрутке преступник! Полиция уже едет за тобой.")
					else
						api:Invoke("taxiMsg", uid, ("Сел пассажир, в салоне %d. Везти на «%s»."):format(#mine, stops[dest].name))
					end
				end
			end
			sync(uid, nearestDest(mine))
			if chases[uid] then
				local dist = stepPolice(uid, v.pos, dt)
				local ch = chases[uid]
				if ch then
					if dist < CATCH_DIST then
						ch.close += dt
						ch.lost = 0
						if ch.close > 2.4 then
							for i, r in ipairs(mine) do
								if r.criminal then table.remove(mine, i) break end
							end
							dropChase(uid)
							api:Invoke("taxiPay", uid, -FINE, "Полиция догнала маршрутку. Штраф $" .. FINE .. ". Преступника забрали.")
							sync(uid, nearestDest(mine))
						end
					elseif dist > 90 then
						ch.lost += dt
						ch.close = 0
						if ch.lost > 8 then
							dropChase(uid)
							api:Invoke("taxiMsg", uid, "Полиция отстала. Преступник всё ещё в салоне — ссади его на остановке.")
							sync(uid, nearestDest(mine))
						end
					else
						ch.close = 0
						ch.lost = 0
					end
				end
			end
		end
	end
end

task.spawn(function()
	local city = workspace:WaitForChild("City", 180)
	if city then city:WaitForChild("Streets", 60) end
	task.wait(1)
	for _, spec in ipairs(SPECS) do
		makeStop(spec)
	end
	print(("FlyCrash: остановок такси %d"):format(#stops))
	if #stops > 0 then loop() end
end)
