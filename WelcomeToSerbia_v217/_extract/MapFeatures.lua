-- MapFeatures: постройки вдоль новых дорог и реки, въезд в аэропорт, город.
--   • въезд в главный аэропорт: серпантин с холма, подпорные стенки, отбойники, фонари, КПП со шлагбаумами
--   • у аэропорта: забор по периметру, топливный склад, пожарная часть, вертолётная площадка
--   • мосты там, где старые дороги пересекают реку
--   • горная дорога с красно-белыми отбойниками, тоннелем и эстакадами
--   • город: сетка улиц, бульвары, небоскрёбы в центре, кварталы, жилые дома, парки, площадь с фонтаном
-- Вызывается из WorldBuilder после дорог: require(MapFeatures).build(NaturalTerrain)

local MF = {}

local CollectionService = game:GetService("CollectionService")
local Terrain = workspace.Terrain
local Mat = Enum.Material
local abs, max, min, floor, sqrt = math.abs, math.max, math.min, math.floor, math.sqrt
local rgb = Color3.fromRGB

local C_ASPH = rgb(58, 60, 64)
local C_LINE = rgb(235, 235, 235)
local C_YEL = rgb(255, 205, 60)
local C_CONC = rgb(186, 184, 178)
local C_STONE = rgb(128, 124, 116)
local C_STEEL = rgb(170, 175, 180)
local C_RED = rgb(200, 40, 36)
local C_WHITE = rgb(242, 242, 242)

local function P(parent, name, size, cf, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color or C_CONC
	p.Material = mat or Mat.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then for k, v in pairs(props) do p[k] = v end end
	p.Parent = parent
	return p
end
local function W(parent, name, size, cf, color, mat)
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Mat.SmoothPlastic
	p.Parent = parent
	return p
end
local function deco(parent, name, size, cf, color, mat)
	return P(parent, name, size, cf, color, mat, { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
end
local function folder(name, parent)
	local f = Instance.new("Model")
	f.Name = name
	f.Parent = parent or workspace
	return f
end
local function light(part, range, bright, color)
	local l = Instance.new("PointLight")
	l.Range = range or 40
	l.Brightness = bright or 1.2
	l.Color = color or rgb(255, 236, 200)
	l.Shadows = false
	l.Parent = part
	return l
end
local function sign(part, face, text, color, bg)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 20
	g.Parent = part
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = bg or rgb(20, 60, 120)
	t.BackgroundTransparency = bg and 0 or 1
	t.TextColor3 = color or C_WHITE
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.Text = text
	t.Parent = g
end

-- фонарь: столб, вынос над дорогой, светильник
local function lamp(parent, base, dir, h)
	h = h or 18
	deco(parent, "LampPole", Vector3.new(0.7, h, 0.7), CFrame.new(base + Vector3.new(0, h / 2, 0)), rgb(90, 94, 100), Mat.Metal)
	local tip = base + Vector3.new(0, h, 0) + dir * 5
	deco(parent, "LampArm", Vector3.new(0.4, 0.4, 5.4), CFrame.lookAt(base + Vector3.new(0, h, 0) + dir * 2.6, tip), rgb(90, 94, 100), Mat.Metal)
	local head = deco(parent, "LampHead", Vector3.new(1.6, 0.5, 2.8), CFrame.lookAt(tip, tip + dir) , rgb(255, 244, 214), Mat.Neon)
	light(head, 46, 1.1)
end

-- дерево как в деревнях: ствол и крона
local function tree(parent, pos, s)
	s = s or 1
	deco(parent, "Trunk", Vector3.new(1.4 * s, 8 * s, 1.4 * s), CFrame.new(pos + Vector3.new(0, 4 * s, 0)), rgb(105, 74, 50), Mat.Wood)
	local leaf = P(parent, "Leaves", Vector3.new(9 * s, 9 * s, 9 * s), CFrame.new(pos + Vector3.new(0, 11 * s, 0)), rgb(62, 120, 54), Mat.Grass,
		{ Shape = Enum.PartType.Ball, CanCollide = false, CastShadow = true })
	return leaf
end

---------------------------------------------------------------- УБРАТЬ ДЕРЕВЬЯ С ДОРОГ И ИЗ РЕКИ
local function clearCorridors(NT)
	local removed = 0
	for _, fname in ipairs({ "Vegetation", "Villages" }) do
		local f = workspace:FindFirstChild(fname)
		if f then
			for _, p in ipairs(f:GetDescendants()) do
				if p:IsA("BasePart") and p.Parent then
					local pos = p.Position
					for _, C in ipairs(NT.CORRIDORS) do
						local d = NT.nearest(C, pos.X, pos.Z)
						local lim = (C.kind == "river") and (C.w / 2 + 14) or (C.w / 2 + 9)
						if d < lim then
							p:Destroy()
							removed = removed + 1
							break
						end
					end
				end
			end
		end
	end
	return removed
end

---------------------------------------------------------------- ДОРОГА ПО КРИВОЙ
local tunnelCarve = {}

local function buildRoad(NT, C, root)
	local m = folder(C.name, root)
	local S = C.samples
	local hw = C.w / 2
	local nS = #S
	local up = Vector3.new(0, 1, 0)
	local lampAcc, lampSide = 0, 1
	local walls, rails, tunnels, viaducts = 0, 0, 0, 0
	local function side(k)
		local p = S[k]
		return Vector3.new(p.tz, 0, -p.tx) -- вправо от направления
	end
	-- высота естественной земли сбоку дороги (без дороги)
	local function groundSide(k, s, off)
		local p = S[k]
		local n = side(k)
		return (NT.baseHeight(p.x + n.X * s * off, p.z + n.Z * s * off))
	end
	local inTunnel = false
	for k = 1, nS - 1 do
		local a, b = S[k], S[k + 1]
		local A, B = Vector3.new(a.x, a.y, a.z), Vector3.new(b.x, b.y, b.z)
		local len = (B - A).Magnitude
		if len > 0.05 then
			local cf = CFrame.lookAt((A + B) / 2, B)
			-- на поворотах удлиняем плиту, чтобы не было щелей с внешней стороны
			local turn = 0
			if k < nS - 1 then
				local c = S[k + 2]
				local d1x, d1z = b.x - a.x, b.z - a.z
				local d2x, d2z = c.x - b.x, c.z - b.z
				local l1, l2 = sqrt(d1x * d1x + d1z * d1z), sqrt(d2x * d2x + d2z * d2z)
				if l1 > 0 and l2 > 0 then turn = abs((d1x * d2z - d1z * d2x) / (l1 * l2)) end
			end
			local ext = 0.6 + C.w * turn
			-- плита выше травы: верх на +1.65, обочина остаётся съездом
			if not a.tunnel and not b.tunnel and not a.viaduct and not b.viaduct then
				-- земля под плитой заметно ниже асфальта: издали грубая сетка рельефа вылезала сквозь дорогу
				Terrain:FillBlock(cf * CFrame.new(0, -0.4, 0), Vector3.new(C.w + 8, 7, len + ext), Mat.Air)
			end
			P(m, "Road", Vector3.new(C.w, 1.6, len + ext), cf * CFrame.new(0, 0.85, 0), C_ASPH, Mat.Asphalt)
			for _, s in ipairs({ -1, 1 }) do
				deco(m, "RoadEdge", Vector3.new(0.5, 0.06, len + ext), cf * CFrame.new(s * (hw - 1.2), 1.68, 0), C_LINE)
			end
			if k % 2 == 0 then
				deco(m, "RoadDash", Vector3.new(0.5, 0.06, min(len, 6)), cf * CFrame.new(0, 1.68, 0), C_LINE)
			end

			local tun = (a.tunnel and b.tunnel) or false -- nil давал лишний портал в начале каждой дороги
			local via = a.viaduct and b.viaduct
			if tun then
				tunnels = tunnels + 1
				-- воздух только до свода: гора над дорогой остаётся, иначе тоннеля не видно
				table.insert(tunnelCarve, { cf * CFrame.new(0, 7.2, 0), Vector3.new(C.w + 18, 15, len + 2) })
				for _, s in ipairs({ -1, 1 }) do
					P(m, "TunnelWall", Vector3.new(2.2, 15, len + ext), cf * CFrame.new(s * (hw + 7), 6.6, 0), rgb(150, 148, 142), Mat.Concrete)
					deco(m, "TunnelCurb", Vector3.new(1.6, 0.6, len + ext), cf * CFrame.new(s * (hw + 4.2), 1.7, 0), rgb(230, 200, 60))
				end
				P(m, "TunnelCeiling", Vector3.new(C.w + 16, 2, len + ext), cf * CFrame.new(0, 15.2, 0), rgb(120, 118, 114), Mat.Concrete)
				if k % 3 == 0 then
					local l = deco(m, "TunnelLight", Vector3.new(C.w * 0.5, 0.3, 1.2), cf * CFrame.new(0, 14.05, 0), rgb(255, 238, 190), Mat.Neon)
					if k % 6 == 0 then light(l, 34, 1.4) end
				end
			elseif via then
				viaducts = viaducts + 1
				P(m, "ViaductDeck", Vector3.new(C.w + 3, 2.4, len + ext), cf * CFrame.new(0, -2.2, 0), C_CONC, Mat.Concrete)
				for _, s in ipairs({ -1, 1 }) do
					P(m, "Parapet", Vector3.new(1, 2.4, len + ext), cf * CFrame.new(s * (hw + 1), 1.2, 0), C_CONC, Mat.Concrete)
					if C.rail == "redwhite" then
						deco(m, "ParapetStripe", Vector3.new(1.05, 0.6, len + ext), cf * CFrame.new(s * (hw + 1), 1.8, 0), (k % 2 == 0) and C_RED or C_WHITE)
					end
				end
				if k % 5 == 0 then
					local g = min(a.g, (NT.baseHeight(a.x, a.z)))
					local H = a.y - 3.4 - g + 4
					if H > 2 then
						P(m, "Pier", Vector3.new(C.w * 0.55, H, 5), CFrame.new(a.x, g - 4 + H / 2, a.z) * (cf - cf.Position), C_CONC, Mat.Concrete)
					end
				end
			else
				local slope = 10
				for _, s in ipairs({ -1, 1 }) do
					W(m, "Shoulder", Vector3.new(len + ext, 1.6, slope),
						cf * CFrame.new(s * (hw + slope / 2), 0.85, 0) * CFrame.Angles(0, s > 0 and -math.pi / 2 or math.pi / 2, 0),
						C_ASPH, Mat.Asphalt)
				end
				-- по сторонам: подпорная стенка там, где склон выше дороги, отбойник — где ниже
				local cuts = {}
				for _, s in ipairs({ -1, 1 }) do
					local off = hw + 3 + 7
					local ga = groundSide(k, s, off)
					local gb = groundSide(k + 1, s, off)
					local cut = max(ga - a.y, gb - b.y)
					local fill = max(a.y - ga, b.y - gb)
					cuts[s] = cut
					local wallHere = (s > 0) and (a.wallR or b.wallR) or (a.wallL or b.wallL)
					-- стенка только на высоком косогоре и далеко от кромки, чтобы не зажимать машину
					if wallHere and cut > 20 then
						local place = hw + 22
						local H = min(cut + 1, 24)
						P(m, "RetainingWall", Vector3.new(2.6, H, len + ext), cf * CFrame.new(s * place, H / 2 - 1, 0), C_STONE, Mat.Cobblestone)
						deco(m, "WallCap", Vector3.new(3, 0.8, len + ext), cf * CFrame.new(s * place, H - 0.6, 0), rgb(160, 156, 148), Mat.Concrete)
						walls = walls + 1
					elseif fill > 6 and (C.rail == "redwhite" or C.rail == "steel") then
						rails = rails + 1
						if C.rail == "redwhite" then
							P(m, "Barrier", Vector3.new(1.2, 1.7, len + ext), cf * CFrame.new(s * (hw + 7), 2.5, 0), (k % 2 == 0) and C_RED or C_WHITE, Mat.SmoothPlastic)
						else
							P(m, "GuardRail", Vector3.new(0.3, 0.9, len + ext), cf * CFrame.new(s * (hw + 7), 2.6, 0), C_STEEL, Mat.Metal)
							if k % 2 == 0 then
								deco(m, "RailPost", Vector3.new(0.4, 2.6, 0.4), cf * CFrame.new(s * (hw + 7.4), 2.2, 0), rgb(120, 124, 128), Mat.Metal)
							end
						end
					end
				end
				-- фонари с одной стороны (вынос над дорогой)
				if C.lamps and C.lamps > 0 then
					lampAcc = lampAcc + len
					if lampAcc >= C.lamps then
						lampAcc = 0
						local n = side(k)
						lampSide = (cuts[1] > 4.5 and cuts[-1] <= 4.5) and -1 or 1
						local off = hw + 10
						local base = A + n * off * lampSide + Vector3.new(0, 0.4, 0)
						lamp(m, base, -n * lampSide, 17)
					end
				end
			end
			-- порталы тоннеля
			if tun ~= inTunnel then
				local at = tun and A or A
				local dir = Vector3.new(a.tx, 0, a.tz)
				local pcf = CFrame.lookAt(at, at + dir)
				local face = P(m, "TunnelPortal", Vector3.new(C.w + 18, 5, 3.2), pcf * CFrame.new(0, 17.6, 0), rgb(140, 138, 132), Mat.Concrete)
				for _, s in ipairs({ -1, 1 }) do
					P(m, "PortalPier", Vector3.new(6, 18, 3.2), pcf * CFrame.new(s * (hw + 13), 8, 0), rgb(140, 138, 132), Mat.Concrete)
				end
				deco(m, "PortalStripe", Vector3.new(C.w + 8, 1.2, 3.4), pcf * CFrame.new(0, 15.4, 0), C_YEL)
				sign(face, Enum.NormalId.Back, "ТОННЕЛЬ", C_WHITE, rgb(30, 90, 160))
				inTunnel = tun
			end
		end
	end
	return walls, rails, tunnels, viaducts
end

---------------------------------------------------------------- КПП И ЗАБОР ГЛАВНОГО АЭРОПОРТА
local function buildGate(NT, C, root)
	local m = folder("AirportGate", root)
	local S = C.samples
	local e = S[#S]
	local y = e.y
	local gx = e.x - 34
	local cz = e.z
	local hw = C.w / 2
	-- площадка перед ангаром: от КПП до здания
	P(m, "GatePlaza", Vector3.new(76, 2, 120), CFrame.new(-612, y - 1.03, cz), C_ASPH, Mat.Asphalt)
	for i = -1, 1, 2 do
		deco(m, "LaneLine", Vector3.new(30, 0.06, 0.5), CFrame.new(gx, y + 0.03, cz + i * 0.1), C_LINE)
	end
	-- навес над полосами
	for _, s in ipairs({ -1, 1 }) do
		for _, dx in ipairs({ -9, 9 }) do
			P(m, "CanopyColumn", Vector3.new(1.4, 11, 1.4), CFrame.new(gx + dx, y + 5.5, cz + s * (hw + 10)), rgb(210, 212, 216), Mat.Metal)
		end
	end
	local canopy = P(m, "Canopy", Vector3.new(26, 1.6, C.w + 28), CFrame.new(gx, y + 11.8, cz), rgb(225, 228, 232), Mat.Metal)
	deco(m, "CanopyStripe", Vector3.new(26.2, 0.6, C.w + 28.2), CFrame.new(gx, y + 11.2, cz), C_YEL)
	local signP = P(m, "GateSign", Vector3.new(0.6, 4, 26), CFrame.new(gx - 13.4, y + 14.6, cz), rgb(20, 60, 120))
	sign(signP, Enum.NormalId.Left, "АЭРОПОРТ · КПП", C_WHITE, rgb(20, 60, 120))
	-- будки охраны по сторонам и на островке
	for _, s in ipairs({ -1, 1 }) do
		local bz = cz + s * (hw + 7)
		P(m, "GuardBooth", Vector3.new(10, 8, 8), CFrame.new(gx + 4, y + 4, bz), rgb(205, 208, 212), Mat.Concrete)
		deco(m, "BoothWindow", Vector3.new(10.2, 3, 8.2), CFrame.new(gx + 4, y + 5, bz), rgb(70, 110, 140), Mat.Glass)
		P(m, "BoothRoof", Vector3.new(11, 0.8, 9), CFrame.new(gx + 4, y + 8.4, bz), rgb(70, 72, 78))
	end
	P(m, "Island", Vector3.new(18, 0.6, 3), CFrame.new(gx, y + 0.3, cz), rgb(230, 200, 60), Mat.Concrete)
	-- шлагбаумы (не мешают проезду: стрела без столкновений)
	for _, s in ipairs({ -1, 1 }) do
		local px = gx - 6
		local pz = cz + s * (hw + 4)
		P(m, "BarrierPost", Vector3.new(1.4, 3.6, 1.4), CFrame.new(px, y + 1.8, pz), rgb(230, 200, 60))
		for i = 0, 4 do
			local seg = (hw - 2) / 5
			deco(m, "BarrierArm", Vector3.new(0.4, 0.5, seg), CFrame.new(px, y + 3.1, pz + s * (seg * (i + 0.5) + 0.6)),
				(i % 2 == 0) and C_RED or C_WHITE)
		end
	end
	-- лежачий полицейский перед КПП
	deco(m, "SpeedBump", Vector3.new(1.4, 0.35, C.w), CFrame.new(gx - 22, y + 0.17, cz), C_YEL)

	-- забор по западной границе аэропорта (декоративный: зомби и машины проходят, как раньше)
	local fence = folder("PerimeterFence", root)
	local FX = -656
	local z = -1340
	while z <= 1490 do
		if abs(z - cz) > hw + 14 then
			deco(fence, "FencePost", Vector3.new(0.5, 9, 0.5), CFrame.new(FX, 4.5, z), rgb(110, 114, 118), Mat.Metal)
			deco(fence, "FenceMesh", Vector3.new(0.15, 7.5, 12), CFrame.new(FX, 4.2, z + 6), rgb(150, 155, 160), Mat.Metal).Transparency = 0.55
			deco(fence, "FenceTop", Vector3.new(0.25, 0.25, 12), CFrame.new(FX, 8.6, z + 6), rgb(120, 124, 128), Mat.Metal)
		end
		z = z + 12
	end
end

---------------------------------------------------------------- ТОПЛИВО, ПОЖАРНАЯ ЧАСТЬ, ВЕРТОЛЁТНАЯ ПЛОЩАДКА
local function buildAirportServices(root)
	local m = folder("AirportServices", root)
	-- топливный склад
	local fx, fz = -500, -760
	P(m, "FuelYard", Vector3.new(130, 0.6, 90), CFrame.new(fx, 0.3, fz), rgb(150, 150, 146), Mat.Concrete)
	-- обвалование вокруг резервуаров
	for _, s in ipairs({ -1, 1 }) do
		P(m, "FuelBund", Vector3.new(2, 3, 90), CFrame.new(fx + s * 64, 1.5, fz), rgb(170, 168, 162), Mat.Concrete)
		P(m, "FuelBund", Vector3.new(130, 3, 2), CFrame.new(fx, 1.5, fz + s * 44), rgb(170, 168, 162), Mat.Concrete)
	end
	for i = -1, 1 do
		local c = Vector3.new(fx + i * 38, 0, fz - 6)
		local tank = P(m, "FuelTank", Vector3.new(22, 28, 28), CFrame.new(c + Vector3.new(0, 11, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			C_WHITE, Mat.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
		tank.Size = Vector3.new(22, 28, 28)
		deco(m, "TankBand", Vector3.new(3, 28.4, 28.4), CFrame.new(c + Vector3.new(0, 15, 0)) * CFrame.Angles(0, 0, math.pi / 2), C_RED)
			.Shape = Enum.PartType.Cylinder
		deco(m, "TankRoof", Vector3.new(1.2, 26, 26), CFrame.new(c + Vector3.new(0, 22.6, 0)) * CFrame.Angles(0, 0, math.pi / 2), rgb(200, 202, 206))
			.Shape = Enum.PartType.Cylinder
		deco(m, "TankLadder", Vector3.new(1.4, 22, 0.4), CFrame.new(c + Vector3.new(14.2, 11, 0)), rgb(120, 124, 128), Mat.Metal)
	end
	P(m, "PipeRack", Vector3.new(110, 1.6, 1.6), CFrame.new(fx, 4, fz + 26), rgb(190, 160, 40), Mat.Metal)
	P(m, "PipeRack", Vector3.new(110, 1.6, 1.6), CFrame.new(fx, 6.4, fz + 26), rgb(160, 162, 166), Mat.Metal)
	for i = -2, 2 do P(m, "PipeSupport", Vector3.new(1, 7, 1), CFrame.new(fx + i * 26, 3.5, fz + 26), rgb(120, 124, 128), Mat.Metal) end
	local fs = P(m, "FuelOffice", Vector3.new(20, 9, 12), CFrame.new(fx + 40, 4.5, fz + 36), rgb(220, 222, 226), Mat.Concrete)
	sign(fs, Enum.NormalId.Right, "ТОПЛИВО", C_WHITE, rgb(200, 40, 36))

	-- пожарная часть: красное здание, ворота на рулёжку, вышка
	local hx, hz = -440, -420
	P(m, "FireStation", Vector3.new(40, 18, 64), CFrame.new(hx, 9, hz), rgb(178, 34, 30), Mat.Brick)
	P(m, "FireStationRoof", Vector3.new(42, 1.2, 66), CFrame.new(hx, 18.6, hz), rgb(70, 72, 76))
	for i = -1, 1 do
		deco(m, "GarageDoor", Vector3.new(0.4, 13, 16), CFrame.new(hx + 20.1, 6.5, hz + i * 20), rgb(225, 226, 230), Mat.CorrodedMetal)
		deco(m, "DoorWindows", Vector3.new(0.5, 1.6, 15), CFrame.new(hx + 20.2, 9.5, hz + i * 20), rgb(60, 90, 120), Mat.Glass)
	end
	P(m, "FireTower", Vector3.new(12, 34, 12), CFrame.new(hx - 10, 17, hz - 38), rgb(178, 34, 30), Mat.Brick)
	P(m, "FireTowerTop", Vector3.new(14, 6, 14), CFrame.new(hx - 10, 36, hz - 38), rgb(225, 226, 230), Mat.Concrete)
	deco(m, "FireTowerWindow", Vector3.new(14.2, 2.4, 14.2), CFrame.new(hx - 10, 36.4, hz - 38), rgb(60, 90, 120), Mat.Glass)
	local fsign = P(m, "FireSign", Vector3.new(0.4, 3.4, 30), CFrame.new(hx + 20.3, 15.6, hz), rgb(178, 34, 30))
	sign(fsign, Enum.NormalId.Right, "ПОЖАРНАЯ ЧАСТЬ 01", C_WHITE, rgb(178, 34, 30))
	P(m, "FireApron", Vector3.new(60, 0.5, 70), CFrame.new(hx + 50, 0.25, hz), rgb(150, 150, 146), Mat.Concrete)

	-- вертолётная площадка
	local px, pz = -450, -1080
	local pad = P(m, "Helipad", Vector3.new(1, 50, 50), CFrame.new(px, 0.5, pz) * CFrame.Angles(0, 0, math.pi / 2), rgb(120, 122, 126), Mat.Concrete,
		{ Shape = Enum.PartType.Cylinder })
	deco(m, "HelipadRing", Vector3.new(0.2, 42, 42), CFrame.new(px, 1.02, pz) * CFrame.Angles(0, 0, math.pi / 2), C_YEL).Shape = Enum.PartType.Cylinder
	deco(m, "HelipadInner", Vector3.new(0.2, 38, 38), CFrame.new(px, 1.06, pz) * CFrame.Angles(0, 0, math.pi / 2), rgb(120, 122, 126)).Shape = Enum.PartType.Cylinder
	deco(m, "H_Left", Vector3.new(2.4, 0.1, 16), CFrame.new(px - 5, 1.12, pz), C_WHITE)
	deco(m, "H_Right", Vector3.new(2.4, 0.1, 16), CFrame.new(px + 5, 1.12, pz), C_WHITE)
	deco(m, "H_Bar", Vector3.new(8, 0.1, 2.4), CFrame.new(px, 1.12, pz), C_WHITE)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local l = deco(m, "HelipadLight", Vector3.new(0.8, 0.5, 0.8), CFrame.new(px + math.cos(a) * 26, 1.2, pz + math.sin(a) * 26), rgb(90, 255, 120), Mat.Neon)
		if i == 0 then light(l, 30, 0.8, rgb(90, 255, 120)) end
	end
	-- ветроуказатель
	P(m, "WindsockPole", Vector3.new(0.6, 14, 0.6), CFrame.new(px + 34, 7, pz - 30), rgb(200, 202, 206), Mat.Metal)
	deco(m, "Windsock", Vector3.new(1.6, 1.6, 6), CFrame.new(px + 34, 13.4, pz - 33), rgb(255, 120, 30), Mat.Fabric)
	return pad
end

---------------------------------------------------------------- МОСТЫ СТАРЫХ ДОРОГ ЧЕРЕЗ РЕКУ
local function buildGridBridges(NT, root, roadsStr)
	local m = folder("RiverBridges", root)
	local river
	for _, C in ipairs(NT.CORRIDORS) do if C.kind == "river" then river = C end end
	if not river then return 0 end
	local S = river.samples
	local n = 0
	local done = {}
	for a1, b1, c1, d1 in string.gmatch(roadsStr, "(-?%d+),(-?%d+),(-?%d+),(-?%d+)") do
		local sx, sz, ex, ez = tonumber(a1), tonumber(b1), tonumber(c1), tonumber(d1)
		for k = 1, #S - 1 do
			local a, b = S[k], S[k + 1]
			local hit
			if sz == ez then -- дорога вдоль X
				if (a.z - sz) * (b.z - sz) <= 0 and a.z ~= b.z then
					local t = (sz - a.z) / (b.z - a.z)
					local x = a.x + (b.x - a.x) * t
					if x >= min(sx, ex) and x <= max(sx, ex) then hit = { x, sz, Vector3.new(1, 0, 0), t } end
				end
			else -- вдоль Z
				if (a.x - sx) * (b.x - sx) <= 0 and a.x ~= b.x then
					local t = (sx - a.x) / (b.x - a.x)
					local z = a.z + (b.z - a.z) * t
					if z >= min(sz, ez) and z <= max(sz, ez) then hit = { sx, z, Vector3.new(0, 0, 1), t } end
				end
			end
			if hit then
				for _, b in ipairs(done) do
					if (b[1] - hit[1]) ^ 2 + (b[2] - hit[2]) ^ 2 < 60 * 60 then hit = nil break end
				end
			end
			if hit then
				table.insert(done, hit)
				n = n + 1
				local level = a.level + (b.level - a.level) * hit[4]
				local deck = level + 6 + 1.2 -- верх асфальта дороги над рекой
				local dir = hit[3]
				local rx, rz = b.x - a.x, b.z - a.z
				local rl = sqrt(rx * rx + rz * rz)
				local sinA = abs((dir.X * rz - dir.Z * rx) / rl)
				local span = (river.w + 34) / max(sinA, 0.35)
				local c = Vector3.new(hit[1], deck, hit[2])
				local cf = CFrame.lookAt(c, c + dir)
				local RW = 24
				P(m, "BridgeDeck", Vector3.new(RW + 4, 2.6, span), cf * CFrame.new(0, -2.5, 0), C_CONC, Mat.Concrete)
				for _, s in ipairs({ -1, 1 }) do
					P(m, "BridgeParapet", Vector3.new(1, 1.2, span), cf * CFrame.new(s * (RW / 2 + 1.5), 0.6, 0), C_CONC, Mat.Concrete)
					P(m, "BridgeRail", Vector3.new(0.4, 0.4, span), cf * CFrame.new(s * (RW / 2 + 1.5), 3.4, 0), C_STEEL, Mat.Metal)
					for i = -3, 3 do
						deco(m, "BridgeBaluster", Vector3.new(0.4, 2.2, 0.4), cf * CFrame.new(s * (RW / 2 + 1.5), 2.3, i * span / 7), C_STEEL, Mat.Metal)
					end
					local lp = cf * Vector3.new(s * (RW / 2 + 7), 0, s * span * 0.25)
					lamp(m, lp, (cf:VectorToWorldSpace(Vector3.new(-s, 0, 0))), 14)
				end
				local bed = level - 0.6 - river.depth
				for _, f in ipairs({ -0.22, 0.22 }) do
					local pc = cf * Vector3.new(0, 0, span * f)
					local H = (deck - 3.8) - (bed - 2)
					P(m, "BridgePier", Vector3.new(RW * 0.8, H, 5), CFrame.new(pc.X, bed - 2 + H / 2, pc.Z) * (cf - cf.Position), C_CONC, Mat.Concrete)
				end
			end
		end
	end
	return n
end

---------------------------------------------------------------- ДОМА, В КОТОРЫЕ МОЖНО ЗАЙТИ
-- Был сплошной кубик с нарисованной дверью. Увеличиваем в k раз, вместо кубика — стены, пол и потолок, дверь открыта, внутри мебель.
-- parts — все детали одного дома, первая из них «House»; dy — насколько приподнять пол над землёй.
local WALLS = { -- цвет и материал стен: соседние дома всегда разные
	{ rgb(236, 226, 204), "Plaster" }, { rgb(168, 92, 70), "Brick" }, { rgb(150, 186, 206), "Plaster" }, { rgb(240, 208, 130), "Plaster" },
	{ rgb(134, 100, 70), "WoodPlanks" }, { rgb(178, 204, 160), "Plaster" }, { rgb(228, 170, 150), "Plaster" }, { rgb(214, 214, 218), "Brick" },
	{ rgb(120, 150, 170), "WoodPlanks" }, { rgb(222, 150, 96), "Plaster" }, { rgb(196, 180, 214), "Plaster" }, { rgb(200, 176, 140), "Limestone" },
	{ rgb(110, 140, 104), "WoodPlanks" },
}
local ROOFS = { rgb(170, 62, 46), rgb(74, 78, 88), rgb(112, 72, 48), rgb(52, 92, 72), rgb(58, 86, 128), rgb(120, 44, 54), rgb(196, 112, 60) }
local DOORS = { rgb(90, 60, 40), rgb(170, 44, 40), rgb(34, 90, 140), rgb(40, 110, 72), rgb(230, 226, 214), rgb(222, 160, 40), rgb(50, 52, 60), rgb(60, 140, 150) }
local painted = 0
local function openHouse(parts, parent, k, dy)
	local body = parts[1]
	local w, h, d = body.Size.X * k, body.Size.Y * k, body.Size.Z * k
	local foot = body.CFrame * CFrame.new(0, -body.Size.Y / 2, 0)
	local unit = folder("HouseUnit", parent)
	painted = painted + 1
	local look = WALLS[(painted * 5) % #WALLS + 1]
	local col, mat = look[1], Mat[look[2]]
	local roofC, doorC = ROOFS[(painted * 3 + painted // 7) % #ROOFS + 1], DOORS[(painted * 3 + painted // 8) % #DOORS + 1]
	local gap, dh = 5.4, min(8.6, h - 1) -- проём двери
	local base = foot + Vector3.new(0, dy, 0)
	local T = 0.8
	for i = 2, #parts do
		local q = parts[i]
		local rel = foot:ToObjectSpace(q.CFrame)
		local p = rel.Position
		q.Size = q.Size * k
		if q.Name == "Door" then
			-- закрыта; подошёл игрок — распахивается наружу у левого косяка (MF.doors)
			local shut = base * CFrame.new(0, dh / 2, -d / 2 + T / 2)
			q.Size, q.Color = Vector3.new(gap - 0.1, dh, 0.45), doorC
			q:SetAttribute("Shut", shut)
			q:SetAttribute("Ajar", base * CFrame.new(-gap / 2 + 0.3, dh / 2, -d / 2 - gap / 2) * CFrame.Angles(0, math.pi / 2, 0))
			q.CFrame, q.CanCollide, q.CanQuery = shut, true, true
			CollectionService:AddTag(q, "HouseDoor")
		else
			q.CFrame = base * (rel - p + p * k)
			if q.Name == "Roof" then q.Color = roofC end
			if q.Name == "Window" then -- окно видно и снаружи, и изнутри
				local s, r = q.Size, rel - p
				local n = (abs(p.X) / body.Size.X > abs(p.Z) / body.Size.Z) and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
				local inner = r:VectorToObjectSpace(n)
				q.Size = abs(inner.X) > 0.7 and Vector3.new(T + 0.5, s.Y, s.Z) or Vector3.new(s.X, s.Y, T + 0.5)
				q.CFrame = q.CFrame - base:VectorToWorldSpace(n * (n:Dot(p) > 0 and T / 2 or -T / 2))
			end
		end
		q.Parent = unit
	end
	local function B(name, x, y, z, sx, sy, sz, c, m, soft)
		return (soft and deco or P)(unit, name, Vector3.new(sx, sy, sz), base * CFrame.new(x, y, z), c or col, m or mat)
	end
	B("HousePorch", 0, dh + 0.5, -d / 2 - 1.6, gap + 2, 0.5, 3.2, roofC, Mat.Wood)
	local skirt = 4 -- стены уходят в землю: на склоне под домом не видно щели
	local H = h + skirt
	local cy = (h - skirt) / 2
	B("House", 0, cy, d / 2 - T / 2, w, H, T)
	B("House", -w / 2 + T / 2, cy, 0, T, H, d - T * 2)
	B("House", w / 2 - T / 2, cy, 0, T, H, d - T * 2)
	local side = (w - gap) / 2
	B("House", -(gap + side) / 2, cy, -d / 2 + T / 2, side, H, T)
	B("House", (gap + side) / 2, cy, -d / 2 + T / 2, side, H, T)
	B("House", 0, dh + (h - dh) / 2, -d / 2 + T / 2, gap, h - dh, T)
	B("HouseFloor", 0, -1.8, 0, w - T, 4, d - T, rgb(150, 108, 70), Mat.WoodPlanks)
	local top = min(h, 13)
	B("HouseCeiling", 0, top - 0.3, 0, w - T * 2, 0.6, d - T * 2, rgb(235, 230, 220), Mat.SmoothPlastic)
	B("HouseStep", 0, -1.9, -d / 2 - 1.2, gap + 1, 3.6, 2.4, C_CONC, Mat.Concrete)
	-- мебель
	local f = 0.2
	local bx, bz = -w / 2 + 3.4, d / 2 - 5
	B("Bed", bx, f + 0.9, bz, 4.4, 1.8, 7.4, rgb(120, 80, 50), Mat.Wood)
	B("Bed", bx, f + 2.05, bz - 0.8, 4.2, 0.5, 5.6, rgb(70, 120, 180), Mat.Fabric)
	B("Bed", bx, f + 2.1, bz + 2.7, 3.4, 0.6, 1.4, C_WHITE, Mat.Fabric, true)
	local tx, tz = w / 2 - 4.2, d / 2 - 4.6
	B("Table", tx, f + 2.8, tz, 4, 0.4, 3.4, rgb(140, 95, 60), Mat.Wood)
	B("Table", tx, f + 1.3, tz, 0.8, 2.6, 0.8, rgb(140, 95, 60), Mat.Wood)
	local seat = Instance.new("Seat")
	seat.Name, seat.Anchored, seat.Size, seat.Color, seat.Material = "Stool", true, Vector3.new(2.2, 1.8, 2.2), rgb(190, 70, 50), Mat.Fabric
	seat.CFrame = base * CFrame.new(tx, f + 0.9, tz - 3.2) * CFrame.Angles(0, math.pi, 0)
	seat.Parent = unit
	B("Rug", 0, f + 0.04, -1, w * 0.36, 0.08, d * 0.3, rgb(170, 60, 60), Mat.Fabric, true)
	light(B("Lamp", 0, top - 0.8, 0, 2, 0.4, 2, rgb(255, 236, 200), Mat.Neon, true), 26, 0.9)
	return unit
end

-- двери домов: открываются перед игроком и закрываются за ним
function MF.doors()
	local Players = game:GetService("Players")
	local list, scanAt = {}, 0
	local open = {}
	while true do
		task.wait(0.25)
		if os.clock() > scanAt then
			scanAt = os.clock() + 4
			list = {}
			for _, q in ipairs(CollectionService:GetTagged("HouseDoor")) do
				local shut = q:GetAttribute("Shut")
				if shut and q.Anchored and q:IsDescendantOf(workspace) then table.insert(list, { q, shut.Position, shut, q:GetAttribute("Ajar") }) end
			end
		end
		local at = {}
		for _, p in ipairs(Players:GetPlayers()) do
			local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if r then table.insert(at, r.Position) end
		end
		for _, it in ipairs(list) do
			local near = false
			for _, p in ipairs(at) do
				if abs(p.X - it[2].X) < 9 and abs(p.Z - it[2].Z) < 9 and abs(p.Y - it[2].Y) < 9 then near = true end
			end
			local q = it[1]
			if near ~= (open[q] == true) and q.Parent and q.Anchored then
				open[q] = near or nil
				q.CFrame = near and it[4] or it[3]
				q.CanCollide = not near
			end
		end
	end
end

-- деревни: каждый дом — «House» и детали сразу за ним. Увеличиваем, сколько позволяют дорога и соседи.
function MF.openVillages()
	local vf = workspace:FindFirstChild("Villages")
	if not vf then return 0 end
	local HOUSE = { Roof = true, Chimney = true, Door = true, Window = true }
	local list, cur = {}, nil
	for _, q in ipairs(vf:GetChildren()) do
		if q.Name == "House" and q:IsA("BasePart") then
			cur = { q }
			table.insert(list, cur)
		elseif cur and HOUSE[q.Name] and (q.Position - cur[1].Position).Magnitude < 30 then
			table.insert(cur, q)
		else
			cur = nil
		end
	end
	local busy = OverlapParams.new()
	busy.FilterType = Enum.RaycastFilterType.Include
	local solid = { vf }
	for _, n in ipairs({ "Roads", "MapFeatures", "City", "MilitaryBase", "BaseTunnel" }) do
		local o = workspace:FindFirstChild(n)
		if o then table.insert(solid, o) end
	end
	busy.FilterDescendantsInstances = solid
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = { Terrain }
	ray.IgnoreWater = true
	local done, t0 = 0, os.clock()
	for _, parts in ipairs(list) do
		local body = parts[1]
		local mine = {}
		for _, q in ipairs(parts) do mine[q] = true end
		local k
		for _, try in ipairs({ 1.6, 1.45, 1.3 }) do
			local size = Vector3.new(body.Size.X * try + 1, 6, body.Size.Z * try + 4)
			local free = true
			for _, q in ipairs(workspace:GetPartBoundsInBox(body.CFrame, size, busy)) do
				if not mine[q] and q.Name ~= "Leaves" and q.Name ~= "Trunk" and q.Name ~= "Fence" then free = false break end
			end
			if free then k = try break end
		end
		if k and body.Size.Y * k < 10.5 then k = 10.5 / body.Size.Y end
		if k and body.Parent then
			-- деревья и забор, которые окажутся внутри стен, убираем
			for _, q in ipairs(workspace:GetPartBoundsInBox(body.CFrame, Vector3.new(body.Size.X * k + 2, 30, body.Size.Z * k + 8), busy)) do
				if q.Parent == vf and (q.Name == "Trunk" or q.Name == "Fence" or q.Name == "Leaves") then q:Destroy() end
			end
			local low = body.Position.Y - body.Size.Y / 2
			local ground = low
			for _, sx in ipairs({ -0.45, 0, 0.45 }) do
				for _, sz in ipairs({ -0.45, 0, 0.45 }) do
					local at = body.CFrame * Vector3.new(body.Size.X * k * sx, 0, body.Size.Z * k * sz)
					local hit = workspace:Raycast(Vector3.new(at.X, low + 14, at.Z), Vector3.new(0, -24, 0), ray)
					if hit then ground = max(ground, hit.Position.Y) end
				end
			end
			openHouse(parts, vf, k, min(ground - low, 5) + 0.3)
			body:Destroy()
			done = done + 1
		end
		if os.clock() - t0 > 0.05 then
			task.wait()
			t0 = os.clock()
		end
	end
	print(("MapFeatures: домов, куда можно зайти: %d из %d"):format(done, #list))
	return done
end

---------------------------------------------------------------- КОТТЕДЖИ: гараж, кухня, санузел, до 10 этажей
-- Этажи достраиваются по одному. Координаты: a — вдоль фасада, b — вглубь от фасада, h — вверх от пола первого этажа.
MF.HOUSE_MAX = 10
local HF = 15 -- высота этажа
-- участки: { столбец, строка } квартала города, фасад на восток. Первый столбец — улица с баром (бар в 5-м ряду), второй — улица от трассы
local LOTS = {
	{ 8, 4 }, { 8, 6 }, { 8, 3 }, { 8, 7 }, { 8, 2 }, { 8, 8 }, { 8, 1 }, { 8, 9 }, { 8, 10 },
	{ 7, 5 }, { 7, 4 }, { 7, 6 }, { 7, 3 }, { 7, 7 },
}
local LOT_TOP = 1.5
local function lotAt(i, j) -- x фасада и z середины участка
	local z = 2150 + 141 * (j - 0.5)
	if j == 5 then z = z - 4.5 elseif j == 6 then z = z + 4.5 end -- бульвар шире обычной улицы
	return -3350 + 150 * i - 31, z
end
local function isLot(i, j)
	for _, l in ipairs(LOTS) do
		if l[1] == i and l[2] == j then return true end
	end
	return false
end
local ACCENT = { rgb(176, 62, 48), rgb(38, 92, 150), rgb(60, 130, 78), rgb(206, 140, 30), rgb(120, 70, 150), rgb(30, 130, 135), rgb(190, 84, 120) }

local function cottage(index, root)
	local LOT_X, ZC = lotAt(LOTS[index][1], LOTS[index][2])
	local accent = ACCENT[(index - 1) % #ACCENT + 1]
	local model = folder("Cottage" .. index, root)
	local C = { index = index, model = model, level = 0, floors = {} }
	local DARK, WOOD, PLASTER, TILE = rgb(44, 46, 54), rgb(150, 104, 66), rgb(236, 230, 218), rgb(205, 222, 228)
	local METAL = rgb(170, 176, 184)
	local into = model
	local function at(a, h, b) return Vector3.new(LOT_X - b, LOT_TOP + h, ZC + a) end
	local function B(name, a0, a1, h0, h1, b0, b1, col, mat, soft)
		return (soft and deco or P)(into, name, Vector3.new(b1 - b0, h1 - h0, a1 - a0),
			CFrame.new(at((a0 + a1) / 2, (h0 + h1) / 2, (b0 + b1) / 2)), col, mat)
	end
	local function glass(...)
		local q = B(...)
		q.Color, q.Material, q.Transparency = rgb(160, 205, 222), Mat.Glass, 0.55
		return q
	end
	local ROT = { front = -math.pi / 2, back = math.pi / 2, left = math.pi, right = 0 } -- куда лицом: left — в сторону +a
	local function seat(a, h, b, face, col, w)
		local s = Instance.new("Seat")
		s.Name, s.Anchored, s.Size, s.Color, s.Material = "Seat", true, Vector3.new(w or 2.6, 0.6, 2.6), col or accent, Mat.Fabric
		s.CFrame = CFrame.new(at(a, h, b)) * CFrame.Angles(0, ROT[face], 0)
		s.Parent = into
		return s
	end
	local function rel(a, h, b, face, name, size, off, col, mat, soft)
		return (soft and deco or P)(into, name, size, CFrame.new(at(a, h, b)) * CFrame.Angles(0, ROT[face], 0) * CFrame.new(off), col, mat)
	end
	local function chair(a, h, b, face, col)
		seat(a, h + 1.9, b, face, col)
		rel(a, h, b, face, "ChairBack", Vector3.new(2.6, 3, 0.4), Vector3.new(0, 3.6, 1.3), WOOD, Mat.Wood)
		rel(a, h, b, face, "ChairLeg", Vector3.new(1.4, 1.6, 1.4), Vector3.new(0, 0.8, 0), DARK, Mat.Metal)
	end
	local function sofa(a, h, b, face, n, col)
		n = n or 3
		local w = n * 3 + 1.6
		rel(a, h, b, face, "Sofa", Vector3.new(w, 1.6, 3.4), Vector3.new(0, 0.8, 0.2), col or accent, Mat.Fabric)
		rel(a, h, b, face, "Sofa", Vector3.new(w, 4, 0.9), Vector3.new(0, 2, 2), col or accent, Mat.Fabric)
		local cf = CFrame.Angles(0, ROT[face], 0)
		for i = 1, n do
			local o = cf * Vector3.new((i - (n + 1) / 2) * 3, 0, 0)
			local s = Instance.new("Seat")
			s.Name, s.Anchored, s.Size, s.Color, s.Material = "Seat", true, Vector3.new(2.8, 0.5, 2.8), col or accent, Mat.Fabric
			s.CFrame = CFrame.new(at(a, h + 1.85, b) + o) * cf
			s.Parent = into
		end
	end
	local function bed(a, h, b, face, w, col)
		rel(a, h, b, face, "Bed", Vector3.new(w, 1.6, 9), Vector3.new(0, 0.8, 0), WOOD, Mat.Wood)
		rel(a, h, b, face, "Bed", Vector3.new(w - 0.4, 0.7, 6.4), Vector3.new(0, 1.95, -1.1), col, Mat.Fabric)
		rel(a, h, b, face, "Pillow", Vector3.new(w - 1.4, 0.8, 1.8), Vector3.new(0, 2, 3.2), C_WHITE, Mat.Fabric, true)
		rel(a, h, b, face, "BedHead", Vector3.new(w, 4.4, 0.5), Vector3.new(0, 2.2, 4.7), WOOD, Mat.Wood)
	end
	local function plant(a, h, b)
		B("Pot", a - 1, a + 1, h, h + 2, b - 1, b + 1, accent)
		deco(into, "Plant", Vector3.new(4.4, 4.4, 4.4), CFrame.new(at(a, h + 4, b)), rgb(62, 120, 54), Mat.Grass).Shape = Enum.PartType.Ball
	end
	local function lampAt(a, h, b, r)
		light(B("Lamp", a - 1.4, a + 1.4, h + HF - 1.5, h + HF - 1, b - 1.4, b + 1.4, rgb(255, 238, 206), Mat.Neon, true), r or 36, 0.9)
	end
	local function tv(a, h, b, w, text) -- экран на задней стене, смотрит к фасаду
		local q = B("TV", a - w / 2, a + w / 2, h + 3.4, h + 3.4 + w * 0.5, b, b + 0.4, rgb(18, 20, 28))
		sign(q, Enum.NormalId.Right, text, rgb(120, 220, 255), rgb(18, 30, 60))
	end
	local function prompt(part, obj, act, dist)
		local pr = Instance.new("ProximityPrompt")
		pr.ObjectText, pr.ActionText = obj, act
		pr.MaxActivationDistance, pr.RequiresLineOfSight = dist or 8, false
		pr.Parent = part
		return pr
	end
	-- сумка, сытость и тренировки — в ShopService; владельца дома пишет FlyCrashServer в атрибут FCOwner модели
	local function shopSvc()
		local ok, svc = pcall(function() return require(game:GetService("ServerScriptService"):WaitForChild("ShopService", 10)) end)
		return ok and svc or nil
	end
	local function train(part, obj, kind, cf)
		local pr = prompt(part, obj, kind == "run" and "Бег · выносливость" or "Тренировка · сила", 7)
		pr.HoldDuration = 0.3
		pr.Triggered:Connect(function(p)
			local svc = shopSvc()
			if svc then svc.train(p, kind, cf) end
		end)
	end
	local function tag(part, text, col, up)
		local bb = Instance.new("BillboardGui")
		bb.Size, bb.StudsOffset, bb.MaxDistance = UDim2.fromOffset(170, 30), Vector3.new(0, up or 2.5, 0), 40
		bb.AlwaysOnTop = true
		bb.Parent = part
		local l = Instance.new("TextLabel")
		l.Size, l.BackgroundTransparency = UDim2.fromScale(1, 1), 1
		l.Font, l.TextScaled, l.TextColor3, l.TextStrokeTransparency, l.Text = Enum.Font.GothamBlack, true, col or rgb(255, 220, 90), 0.2, text
		l.Parent = bb
		return l
	end

	-- санузел: a0..a1 × b0..b1, дверь со стороны фасада
	local function bathroom(h, a0, a1, b0, b1)
		local H = h + HF - 1
		B("BathTile", a0, a1, h, h + 0.08, b0, b1, TILE, Mat.Marble, true)
		B("BathWall", a0, a0 + 0.5, h, H, b0, b1, TILE, Mat.SmoothPlastic)
		B("BathWall", a1 - 0.5, a1, h, H, b0, b1, TILE, Mat.SmoothPlastic)
		local m = a0 + 4
		B("BathWall", a0 + 0.5, m - 2.6, h, H, b0, b0 + 0.5, TILE, Mat.SmoothPlastic)
		B("BathWall", m + 2.6, a1 - 0.5, h, H, b0, b0 + 0.5, TILE, Mat.SmoothPlastic)
		local lintel = B("BathWall", m - 2.6, m + 2.6, h + 8.6, H, b0, b0 + 0.5, TILE, Mat.SmoothPlastic)
		sign(lintel, Enum.NormalId.Right, "САНУЗЕЛ", C_WHITE, accent)
		-- унитаз
		B("Toilet", a0 + 2.6, a0 + 5.4, h, h + 1.5, b1 - 4.4, b1 - 1.6, C_WHITE, Mat.SmoothPlastic)
		B("Toilet", a0 + 2.4, a0 + 5.6, h, h + 4, b1 - 1.6, b1 - 0.6, C_WHITE, Mat.SmoothPlastic)
		seat(a0 + 4, h + 1.8, b1 - 3, "front", C_WHITE)
		-- раковина и зеркало
		B("Sink", a1 - 3, a1 - 0.5, h + 2.6, h + 3.4, b0 + 2, b0 + 6, C_WHITE, Mat.SmoothPlastic)
		B("Sink", a1 - 2.2, a1 - 0.5, h, h + 2.6, b0 + 3.2, b0 + 4.8, WOOD, Mat.Wood)
		B("Mirror", a1 - 0.65, a1 - 0.5, h + 4.4, h + 8.4, b0 + 2, b0 + 6, rgb(200, 225, 235), Mat.Glass).Reflectance = 0.4
		-- ванна и душ
		local x0, x1, y0, y1 = a1 - 9, a1 - 0.8, b1 - 5, b1 - 0.6
		B("Bath", x0, x1, h, h + 2.4, y0, y0 + 0.4, C_WHITE, Mat.SmoothPlastic)
		B("Bath", x0, x1, h, h + 2.4, y1 - 0.4, y1, C_WHITE, Mat.SmoothPlastic)
		B("Bath", x0, x0 + 0.4, h, h + 2.4, y0, y1, C_WHITE, Mat.SmoothPlastic)
		B("Bath", x1 - 0.4, x1, h, h + 2.4, y0, y1, C_WHITE, Mat.SmoothPlastic)
		B("BathWater", x0 + 0.4, x1 - 0.4, h + 0.2, h + 1.7, y0 + 0.4, y1 - 0.4, rgb(90, 170, 215), Mat.Glass, true).Transparency = 0.3
		local head = B("ShowerHead", x1 - 2.6, x1 - 1.4, h + 8.6, h + 8.9, y0 + 1.4, y0 + 2.8, METAL, Mat.Metal, true)
		B("ShowerPipe", x1 - 1, x1 - 0.8, h + 2.4, h + 8.9, y0 + 2, y0 + 2.2, METAL, Mat.Metal, true)
		local drops = Instance.new("ParticleEmitter")
		drops.Rate, drops.Lifetime, drops.Speed = 70, NumberRange.new(0.7), NumberRange.new(9)
		drops.EmissionDirection = Enum.NormalId.Bottom
		drops.SpreadAngle = Vector2.new(9, 9)
		drops.Size = NumberSequence.new(0.14)
		drops.Color = ColorSequence.new(rgb(150, 210, 255))
		drops.Enabled = false
		drops.Parent = head
		local tap = B("ShowerTap", x1 - 2.3, x1 - 1.7, h + 4, h + 4.6, y0 - 0.2, y0 + 0.2, METAL, Mat.Metal, true)
		local pr = prompt(tap, "Душ", "Включить", 7)
		pr.Triggered:Connect(function()
			drops.Enabled = not drops.Enabled
			pr.ActionText = drops.Enabled and "Выключить" or "Включить"
		end)
		lampAt((a0 + a1) / 2, h, (b0 + b1) / 2, 24)
	end

	-- плита, фритюр и холодильник: еда появляется в руках (OutbreakServer), съесть — Y / F
	local function kitchen(h, a0, a1, b1)
		local food = game:GetService("ServerStorage"):FindFirstChild("HomeFood")
		local b0 = b1 - 4
		B("KitchenBase", a0, a1 - 5, h, h + 3.2, b0, b1, accent, Mat.Wood)
		B("KitchenTop", a0, a1 - 5, h + 3.2, h + 3.6, b0 - 0.2, b1, DARK, Mat.Marble)
		B("KitchenShelf", a0, a1 - 14, h + 7.4, h + 10.4, b1 - 2, b1, accent, Mat.Wood)
		local fridge = B("Fridge", a1 - 4.6, a1 - 0.4, h, h + 8.4, b0, b1, rgb(225, 230, 235), Mat.Metal)
		B("FridgeHandle", a1 - 4.2, a1 - 3.9, h + 3, h + 6.4, b0 - 0.3, b0, DARK, Mat.Metal, true)
		B("KitchenSink", a0 + 1, a0 + 4.6, h + 3.6, h + 3.7, b0 + 0.6, b1 - 0.8, METAL, Mat.Metal, true)
		B("KitchenTap", a0 + 2.6, a0 + 3, h + 3.6, h + 5.2, b1 - 1, b1 - 0.6, METAL, Mat.Metal, true)
		local function cooker(a, obj, act, kind, raw, done)
			B("Stove", a - 2, a + 2, h + 3.6, h + 3.75, b0 + 0.3, b1 - 0.5, rgb(20, 20, 24), Mat.Metal, true)
			local pan = B("Pan", a - 1.2, a + 1.2, h + 3.75, h + 4.1, b0 + 0.9, b0 + 3.2, DARK, Mat.Metal, true)
			local meal = B("Meal", a - 0.8, a + 0.8, h + 4.1, h + 4.4, b0 + 1.3, b0 + 2.8, raw, Mat.SmoothPlastic, true)
			meal.Transparency = 1
			local pr, l = prompt(pan, obj, act, 7), tag(pan, obj)
			local state = 0
			pr.Triggered:Connect(function(p)
				if state == 0 then
					state = 1
					pr.Enabled = false
					meal.Transparency, meal.Color = 0, raw
					for i = 5, 1, -1 do
						l.Text = "Жарится… " .. i
						task.wait(1)
						meal.Color = raw:Lerp(done, (6 - i) / 5)
					end
					l.Text = "ГОТОВО!"
					pr.ActionText, pr.Enabled = "Взять", true
					state = 2
				elseif state == 2 and p:GetAttribute("FCHold") == nil then
					state = 0
					meal.Transparency = 1
					l.Text, pr.ActionText = obj, act
					if food then food:Fire(p, kind) end
				end
			end)
		end
		cooker(a0 + 8.5, "Плита", "Приготовить бургер", "burger", rgb(225, 120, 120), rgb(95, 55, 35))
		cooker(a0 + 14.5, "Фритюр", "Пожарить картошку", "fries", rgb(250, 240, 195), rgb(255, 200, 60))
		-- холодильник: E — положить еду из сумки, F / Y — забрать в сумку. Только хозяин дома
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
	end

	local function rail(a0, a1, h, b0, b1)
		local low = B("Rail", a0, a1, h, h + 3.2, b0, b1, DARK, Mat.Metal)
		low.Transparency = 0.35
		return low, B("RailTop", a0 - 0.05, a1 + 0.05, h + 3.2, h + 3.6, b0 - 0.05, b1 + 0.05, accent, Mat.Metal)
	end
	local function wall(h, a0, a1, b0, b1) -- наружная стена: низ, стекло, верх
		local H = h + HF - 1
		B("Wall", a0, a1, h, h + 3, b0, b1, PLASTER, Mat.Concrete)
		glass("Window", a0, a1, h + 3, h + 11, b0, b1)
		B("Wall", a0, a1, h + 11, H, b0, b1, PLASTER, Mat.Concrete)
	end

	local function shell(n)
		local h = (n - 1) * HF
		if n > 1 then -- перекрытие с проёмом под лестницу и сама лестница
			for _, r in ipairs({ { -38, 30, 0, 64 }, { 30, 38, 0, 20 }, { 30, 38, 44, 64 } }) do
				B("Slab", r[1], r[2], h - 1, h, r[3], r[4], rgb(170, 128, 88), Mat.WoodPlanks)
			end
			for i = 1, HF do
				local s = h - HF + i
				B("Step", 30.6, 37.2, s - 1.6, s, 20 + (i - 1) * 1.6, 20 + i * 1.6, WOOD, Mat.Wood)
			end
			rail(29.7, 30, h, 20, 44)
			C.floors[n].front = { rail(30, 37.2, h, 19.7, 20) } -- мешают подняться выше: убираем, когда сверху есть этаж
			wall(h, -38, 38, 0, 0.8)
			B("Belt", -38.4, 38.4, h - 1.4, h + 0.4, -0.4, 0, accent, Mat.SmoothPlastic)
		else
			B("Slab", -38, 38, -3, 0, 0, 64, rgb(170, 128, 88), Mat.WoodPlanks)
		end
		wall(h, -38, -37.2, 0.8, 63.2)
		wall(h, 37.2, 38, 0.8, 63.2)
		wall(h, -38, 38, 63.2, 64)
		for _, p in ipairs({ { -38, 0 }, { 38, 0 }, { -38, 64 }, { 38, 64 } }) do
			B("Pillar", p[1] - 0.9, p[1] + 0.9, h - (n == 1 and 3 or 0), h + HF, p[2] - 0.9, p[2] + 0.9, DARK, Mat.Concrete)
		end
		-- лифт: светящаяся площадка, вверх и вниз
		local pad = B("LiftPad", 31, 37, h, h + 0.15, 51, 59, rgb(90, 200, 255), Mat.Neon, true)
		pad.Transparency = 0.35
		B("LiftWall", 31, 37, h, h + 11, 62.4, 63.2, METAL, Mat.Metal)
		local face = B("LiftSign", 32, 36, h + 7.6, h + 10, 62.1, 62.4, DARK)
		sign(face, Enum.NormalId.Right, n .. " ЭТАЖ", C_WHITE, DARK)
		local btn = B("LiftButton", 33.4, 34.6, h + 3.4, h + 4.6, 62.1, 62.4, accent, Mat.Neon, true)
		local function ride(up)
			local pr = prompt(btn, "Лифт", up and "Вверх" or "Вниз", 12)
			pr.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
			pr.KeyboardKeyCode, pr.GamepadKeyCode = up and Enum.KeyCode.E or Enum.KeyCode.Q, up and Enum.KeyCode.ButtonX or Enum.KeyCode.ButtonB
			pr.UIOffset = Vector2.new(0, up and -40 or 40)
			pr.Triggered:Connect(function(p)
				local to = n + (up and 1 or -1)
				local ch = p.Character
				local hum = ch and ch:FindFirstChildOfClass("Humanoid")
				if to < 1 or not hum or hum.SeatPart then return end
				if to > C.level then -- с последнего этажа — на крышу, к вертолётной площадке
					if n == C.level and C.roofSpot then ch:PivotTo(C.roofSpot) end
					return
				end
				ch:PivotTo(ch:GetPivot() + Vector3.new(0, (to - n) * HF + 0.3, 0))
			end)
			return pr
		end
		if n > 1 then ride(false) end
		C.floors[n].up = ride(true)
		lampAt(34, h, 54, 22)
	end

	local ROOMS = {}
	ROOMS[1] = function(h)
		-- фасад: ворота гаража и вход
		B("Wall", -38, -36, 0, 14, 0, 0.8, PLASTER, Mat.Concrete)
		B("Wall", -2, 0, 0, 14, 0, 0.8, PLASTER, Mat.Concrete)
		local gate = B("GarageBeam", -36, -2, 11, 14, 0, 0.8, accent, Mat.SmoothPlastic)
		sign(gate, Enum.NormalId.Right, "ГАРАЖ", C_WHITE, accent)
		B("Wall", 0, 12, 0, 3, 0, 0.8, PLASTER, Mat.Concrete)
		glass("Window", 0, 12, 3, 11, 0, 0.8)
		B("Wall", 20, 38, 0, 3, 0, 0.8, PLASTER, Mat.Concrete)
		glass("Window", 20, 38, 3, 11, 0, 0.8)
		B("Wall", 0, 38, 11, 14, 0, 0.8, PLASTER, Mat.Concrete)
		B("Porch", 11, 21, 11, 11.6, -5, 0, accent, Mat.SmoothPlastic)
		-- подъезд к воротам и дорожка к двери: плавно спускаются к тротуару
		for _, r in ipairs({ { -36, -2, C_ASPH }, { 12, 20, rgb(200, 190, 170) } }) do
			P(into, "Drive", Vector3.new(16, 1, r[2] - r[1]), CFrame.new(at((r[1] + r[2]) / 2, -0.72, -7.9)) * CFrame.Angles(0, 0, -math.rad(1.6)), r[3], Mat.Asphalt)
		end
		-- ворота и дверь: закрыты, пока к ним не подойдёт тот, кому можно (замком управляет FlyCrashServer)
		C.gate = { B("GarageGate", -36, -2, 0, 11, 0.2, 0.6, rgb(206, 210, 216), Mat.CorrodedMetal) }
		C.gate[1].Material = Mat.Metal
		for i = 1, 4 do table.insert(C.gate, B("GateLine", -36, -2, i * 2.2 - 0.1, i * 2.2 + 0.1, 0.1, 0.2, DARK, Mat.Metal, true)) end
		C.door = { B("HouseDoor", 12, 20, 0, 11, 0.2, 0.6, WOOD, Mat.Wood), B("DoorKnob", 13, 13.5, 4, 4.5, -0.1, 0.2, C_YEL, Mat.Metal, true) }
		-- гараж на три машины
		B("GarageFloor", -37.2, -0.6, 0, 0.06, 0.8, 40, rgb(112, 114, 120), Mat.Concrete, true)
		B("Wall", -37.2, -0.6, 0, 14, 40, 40.6, PLASTER, Mat.Concrete)
		B("Wall", -0.6, 0, 0, 14, 0.8, 28, PLASTER, Mat.Concrete)
		B("Wall", -0.6, 0, 0, 14, 35, 40.6, PLASTER, Mat.Concrete)
		B("Wall", -0.6, 0, 9, 14, 28, 35, PLASTER, Mat.Concrete)
		for _, a in ipairs({ -25.2, -13 }) do deco(into, "BayLine", Vector3.new(34, 0.08, 0.4), CFrame.new(at(a, 0.1, 20)), C_YEL) end
		B("ToolShelf", -30, -8, 5, 5.4, 38, 40, WOOD, Mat.Wood)
		lampAt(-19, h, 12)
		lampAt(-19, h, 30)
		kitchen(h, -37, -7, 63.2)
		B("KitchenTile", -37.2, -6, 0, 0.07, 40.6, 63.2, TILE, Mat.Marble, true)
		B("DinnerTable", -27, -17, 3, 3.4, 47, 52, WOOD, Mat.Wood)
		B("TableLeg", -23, -21, 0, 3, 48.5, 50.5, DARK, Mat.Metal)
		for _, a in ipairs({ -25, -19 }) do
			chair(a, h, 45.4, "back")
			chair(a, h, 53.6, "front")
		end
		lampAt(-22, h, 50)
		bathroom(h, -4, 14, 47, 63.2)
		-- гостиная
		B("Rug", 4, 26, 0, 0.08, 14, 34, accent, Mat.Fabric, true)
		sofa(13, h, 16, "back", 4)
		B("CoffeeTable", 10, 16, 1.6, 2, 21, 24, WOOD, Mat.Wood)
		local unitTv = B("TVStand", 7, 19, 0, 2.2, 36, 38, DARK, Mat.Wood)
		tv(13, h, 36.8, 10, "МУЛЬТИКИ")
		plant(26, h, 5)
		plant(3, h, 42)
		lampAt(14, h, 22, 40)
		C.slots = {}
		for i, a in ipairs({ -31, -19, -7 }) do C.slots[i] = at(a, 0.1, 20) end
	end
	ROOMS[2] = function(h) -- спальни
		for _, b in ipairs({ { 0.8, 24 }, { 31, 38 } }) do B("Wall", -8, -7.4, h, h + 14, b[1], b[2], PLASTER, Mat.Concrete) end
		B("Wall", -8, -7.4, h, h + 14, 45, 63.2, PLASTER, Mat.Concrete)
		for _, b in ipairs({ { 24, 31 }, { 38, 45 } }) do B("Wall", -8, -7.4, h + 9, h + 14, b[1], b[2], PLASTER, Mat.Concrete) end
		B("Wall", -37.2, -8, h, h + 14, 34, 34.6, PLASTER, Mat.Concrete)
		bed(-26, h, 12, "left", 7.4, rgb(120, 60, 90))
		B("Wardrobe", -36.8, -30, h, h + 9, 30, 33.6, WOOD, Mat.Wood)
		plant(-12, h, 5)
		lampAt(-22, h, 16)
		for i, c in ipairs({ rgb(60, 130, 200), rgb(220, 120, 50) }) do bed(-32, h, 41 + i * 9 - 4, "left", 4.6, c) end
		B("ToyBox", -14, -10, h, h + 2.4, 58, 62, rgb(230, 80, 80), Mat.SmoothPlastic)
		for i, c in ipairs({ rgb(240, 200, 60), rgb(80, 180, 90), rgb(70, 130, 220) }) do B("Block", -20 + i * 1.8, -18.4 + i * 1.8, h, h + 1.6, 59, 60.6, c) end
		lampAt(-22, h, 49)
		bathroom(h, -4, 14, 47, 63.2)
		sofa(10, h, 12, "back", 3)
		plant(26, h, 6)
		lampAt(11, h, 22, 40)
	end
	ROOMS[3] = function(h) -- игровая
		B("PoolTable", -30, -16, h + 2.4, h + 3.4, 12, 20, rgb(30, 120, 70), Mat.Fabric)
		B("PoolTable", -30.6, -15.4, h + 2.2, h + 3.2, 11.4, 20.6, WOOD, Mat.Wood)
		B("TableLeg", -27, -19, h, h + 2.2, 14, 18, DARK, Mat.Wood)
		for i = 0, 5 do
			local q = deco(into, "Ball", Vector3.new(0.6, 0.6, 0.6), CFrame.new(at(-28 + i * 2, h + 3.7, 14 + (i * 3) % 5)), Color3.fromHSV(i / 6, 0.8, 0.95))
			q.Shape = Enum.PartType.Ball
		end
		for i = 0, 4 do -- автоматы
			local a = -34 + i * 7
			B("Arcade", a - 1.8, a + 1.8, h, h + 8, 59.6, 63, Color3.fromHSV(i / 5, 0.7, 0.8))
			local s = B("ArcadeScreen", a - 1.4, a + 1.4, h + 4, h + 6.6, 59.4, 59.6, rgb(20, 30, 60), Mat.Neon)
			sign(s, Enum.NormalId.Right, ({ "ТАНКИ", "ЗОМБИ", "ГОНКИ", "ПОЛЁТ", "ЛУНА" })[i + 1], C_YEL, rgb(20, 30, 70))
			chair(a, h, 56, "back", DARK)
		end
		sofa(14, h, 14, "back", 4)
		tv(14, h, 40, 16, "ИГРАЕМ!")
		B("TVWall", 4, 24, h, h + 14, 40.4, 41, DARK, Mat.Concrete)
		lampAt(-22, h, 16, 40)
		lampAt(-18, h, 50, 40)
		lampAt(14, h, 24, 40)
	end
	ROOMS[4] = function(h) -- спортзал
		B("GymFloor", -37, 29, h, h + 0.06, 1, 63, rgb(60, 64, 74), Mat.Rubber, true)
		for i = 0, 2 do
			local a = -32 + i * 8
			local belt = B("Treadmill", a - 2, a + 2, h, h + 0.8, 5, 14, DARK, Mat.Metal)
			train(belt, "Беговая дорожка", "run", CFrame.lookAt(at(a, h + 3.8, 10), at(a, h + 3.8, 4)))
			B("Treadmill", a - 2, a + 2, h + 4.2, h + 5.2, 4.4, 5, accent, Mat.Metal)
			B("Treadmill", a - 1.8, a - 1.5, h, h + 4.4, 4.6, 5, METAL, Mat.Metal)
			B("Treadmill", a + 1.5, a + 1.8, h, h + 4.4, 4.6, 5, METAL, Mat.Metal)
		end
		for i = 0, 1 do
			local b = 36 + i * 14
			local bench = B("Bench", -30, -22, h + 1.4, h + 2, b, b + 3, accent, Mat.Fabric)
			train(bench, "Штанга", "lift", CFrame.lookAt(at(-26, h + 3, b - 2), at(-26, h + 3, b + 6)))
			B("Bench", -27, -25, h, h + 1.4, b + 1, b + 2, DARK, Mat.Metal)
			B("Barbell", -30, -29.7, h + 4, h + 4.3, b - 4, b + 7, METAL, Mat.Metal, true)
			for _, e in ipairs({ -4, 6.4 }) do
				deco(into, "Weight", Vector3.new(0.6, 3, 3), CFrame.new(at(-29.85, h + 4.15, b + e + 0.3)), DARK, Mat.Metal).Shape = Enum.PartType.Cylinder
			end
		end
		for _, b in ipairs({ 24, 34 }) do -- груши
			B("BagRope", -2.1, -1.9, h + 9, h + 14, b - 0.1, b + 0.1, DARK, nil, true)
			local bag = B("Bag", -3.4, -0.6, h + 3, h + 9, b - 1.4, b + 1.4, rgb(170, 40, 40), Mat.Fabric)
			train(bag, "Боксёрская груша", "bag", CFrame.lookAt(at(1.6, h + 3, b), at(-2, h + 3, b)))
		end
		B("Ring", 4, 22, h, h + 0.5, 22, 38, rgb(40, 90, 170), Mat.Fabric)
		bathroom(h, -4, 14, 47, 63.2)
		lampAt(-22, h, 18, 42)
		lampAt(-18, h, 46, 42)
		lampAt(14, h, 40, 42)
	end
	ROOMS[5] = function(h) -- кинотеатр
		B("Carpet", -37, 29, h, h + 0.06, 1, 63, rgb(90, 24, 34), Mat.Fabric, true)
		local s = B("Screen", -32, 22, h + 1.5, h + 13, 62.6, 63.1, C_WHITE)
		sign(s, Enum.NormalId.Right, "WELCOME TO SERBIA", C_YEL, rgb(16, 26, 52))
		light(s, 40, 0.7, rgb(150, 190, 255))
		for r = 0, 3 do
			local b, up = 42 - r * 9, r * 1.2
			if r > 0 then B("Riser", -33, 23, h, h + up, b - 4.5, b + 4.5, rgb(70, 22, 30), Mat.Fabric) end
			for _, a in ipairs({ -22, -5, 12 }) do sofa(a, h + up, b, "back", 4, rgb(170, 40, 46)) end
		end
		lampAt(-5, h, 8, 30)
	end
	ROOMS[6] = function(h) -- кабинет и библиотека
		for i = 0, 4 do
			local b = 4 + i * 12
			B("Bookcase", -37.2, -34.6, h, h + 11, b, b + 10, WOOD, Mat.Wood)
			for k = 0, 3 do
				B("Books", -34.7, -34.4, h + 1 + k * 2.5, h + 2.8 + k * 2.5, b + 0.5, b + 9.5, Color3.fromHSV(((i * 4 + k) * 0.17) % 1, 0.5, 0.6), nil, true)
			end
		end
		B("Desk", -14, 0, h + 3, h + 3.5, 44, 50, WOOD, Mat.Wood)
		B("Desk", -13.6, -12.8, h, h + 3, 44.4, 49.6, WOOD, Mat.Wood)
		B("Desk", -1.2, -0.4, h, h + 3, 44.4, 49.6, WOOD, Mat.Wood)
		chair(-7, h, 53, "front", DARK)
		B("Monitor", -9.4, -4.6, h + 4, h + 7, 45, 45.3, DARK)
		B("Globe", 20, 21, h, h + 3, 52, 53, WOOD, Mat.Wood)
		deco(into, "Globe", Vector3.new(4, 4, 4), CFrame.new(at(20.5, h + 5, 52.5)), rgb(50, 120, 190), Mat.SmoothPlastic).Shape = Enum.PartType.Ball
		sofa(-20, h, 14, "back", 3, rgb(90, 60, 40))
		sofa(8, h, 14, "back", 3, rgb(90, 60, 40))
		plant(24, h, 6)
		lampAt(-18, h, 20, 42)
		lampAt(-8, h, 46, 42)
		lampAt(14, h, 24, 42)
	end
	ROOMS[7] = function(h) -- музыка и танцы
		for i = 0, 5 do
			for j = 0, 4 do
				local tile = B("Dance", -26 + i * 6, -20 + i * 6, h, h + 0.12, 20 + j * 6, 26 + j * 6, Color3.fromHSV(((i * 2 + j * 3) % 10) / 10, 0.75, 0.95), Mat.Neon, true)
				tile.Transparency = 0.25
				tile:SetAttribute("I", i)
				tile:SetAttribute("J", j)
				game:GetService("CollectionService"):AddTag(tile, "FCDance") -- цвета и музыку крутит клиент (BotRace)
			end
		end
		B("Stage", -24, 14, h, h + 1.5, 53, 63, DARK, Mat.Wood)
		B("Piano", -20, -12, h + 1.5, h + 5.6, 57, 61, rgb(20, 20, 22), Mat.SmoothPlastic)
		B("PianoKeys", -19.6, -12.4, h + 4.6, h + 4.9, 56, 57, C_WHITE, nil, true)
		for _, a in ipairs({ 0, 3.4, 7 }) do
			local q = P(into, "Drum", Vector3.new(2.2, 3, 3), CFrame.new(at(a, h + 2.6, 58)) * CFrame.Angles(0, 0, math.pi / 2), accent, Mat.SmoothPlastic)
			q.Shape = Enum.PartType.Cylinder
		end
		for _, a in ipairs({ -27, 15 }) do B("Speaker", a, a + 3, h, h + 8, 58, 62, rgb(24, 24, 28), Mat.SmoothPlastic) end
		local ball = deco(into, "DiscoBall", Vector3.new(4, 4, 4), CFrame.new(at(-8, h + 11, 34)), rgb(220, 225, 235), Mat.Glass)
		ball.Shape, ball.Reflectance = Enum.PartType.Ball, 0.5
		light(ball, 46, 1, rgb(220, 150, 255))
		game:GetService("CollectionService"):AddTag(ball, "FCDiscoBall")
		sofa(-14, h, 8, "back", 4)
		sofa(12, h, 8, "back", 4)
		lampAt(-6, h, 10, 36)
	end
	ROOMS[8] = function(h) -- бассейн: борт по колено, внутри вода
		local W = rgb(80, 170, 215)
		B("PoolTile", -37, 29, h, h + 0.06, 1, 63, TILE, Mat.Marble, true)
		for _, r in ipairs({ { -33, 13, 20, 21 }, { -33, 13, 55, 56 }, { -33, -32, 21, 55 }, { 12, 13, 21, 55 } }) do
			B("PoolEdge", r[1], r[2], h, h + 2.4, r[3], r[4], C_WHITE, Mat.Marble)
		end
		B("PoolWater", -32, 12, h + 0.1, h + 1.9, 21, 55, W, Mat.Glass, true).Transparency = 0.35
		for i = 0, 3 do
			local a = -28 + i * 12
			rel(a, h, 10, "back", "Lounger", Vector3.new(3, 1.2, 7), Vector3.new(0, 0.6, 0), C_WHITE, Mat.Wood)
			seat(a, h + 1.5, 10, "back", accent)
			rel(a, h, 10, "back", "Lounger", Vector3.new(3, 3, 0.5), Vector3.new(0, 2.6, 2.4), accent, Mat.Fabric)
		end
		plant(24, h, 8)
		plant(20, h, 58)
		lampAt(-10, h, 12, 42)
		light(B("Lamp", -12, -8, h + 13.5, h + 14, 36, 40, rgb(200, 235, 255), Mat.Neon, true), 46, 1, rgb(170, 225, 255))
	end
	ROOMS[9] = function(h) -- зимний сад
		B("Lawn", -37, 29, h, h + 0.1, 1, 63, rgb(96, 150, 70), Mat.Grass, true)
		B("Path", -37, 29, h + 0.1, h + 0.14, 28, 34, rgb(205, 190, 150), Mat.Ground, true)
		for _, p in ipairs({ { -30, 10 }, { -14, 16 }, { 2, 9 }, { 18, 15 }, { -32, 46 }, { -16, 54 }, { 4, 47 }, { 20, 56 } }) do
			B("Trunk", p[1] - 0.6, p[1] + 0.6, h, h + 6, p[2] - 0.6, p[2] + 0.6, rgb(105, 74, 50), Mat.Wood)
			deco(into, "Leaves", Vector3.new(7, 7, 7), CFrame.new(at(p[1], h + 9, p[2])), rgb(70, 135, 60), Mat.Grass).Shape = Enum.PartType.Ball
		end
		for i = 0, 9 do
			local q = deco(into, "Flower", Vector3.new(1.2, 1.2, 1.2), CFrame.new(at(-34 + i * 6.4, h + 0.9, i % 2 == 0 and 25.5 or 36.5)), Color3.fromHSV(i / 10, 0.7, 1), Mat.SmoothPlastic)
			q.Shape = Enum.PartType.Ball
		end
		sofa(-6, h, 39, "front", 3, WOOD)
		sofa(-22, h, 23, "back", 2, WOOD)
		lampAt(-20, h, 20, 44)
		lampAt(6, h, 46, 44)
	end
	ROOMS[10] = function(h) -- пентхаус
		B("Rug", -30, 0, h, h + 0.08, 14, 44, rgb(60, 50, 90), Mat.Fabric, true)
		sofa(-15, h, 18, "back", 5, rgb(235, 230, 220))
		sofa(-15, h, 40, "front", 5, rgb(235, 230, 220))
		B("CoffeeTable", -20, -10, h + 1.6, h + 2, 27, 31, DARK, Mat.Marble)
		bed(-28, h, 56, "left", 8.4, rgb(210, 170, 60))
		bathroom(h, -4, 14, 47, 63.2)
		-- телескоп у окна: смотрит на луну
		B("Tripod", 13.6, 14.4, h, h + 4, 7.6, 8.4, DARK, Mat.Metal)
		deco(into, "Telescope", Vector3.new(6, 1.4, 1.4), CFrame.new(at(14, h + 5, 7)) * CFrame.Angles(0, 0, math.rad(35)), C_WHITE, Mat.Metal).Shape = Enum.PartType.Cylinder
		for _, p in ipairs({ { -34, 6 }, { 0, 6 }, { 24, 6 }, { -34, 34 } }) do plant(p[1], h, p[2]) end
		lampAt(-15, h, 29, 46)
		lampAt(14, h, 24, 42)
	end

	-- крыша: переезжает вверх вместе с последним этажом
	local function roof(n)
		if C.roof then C.roof:Destroy() end
		C.roof = folder("RoofTop", model)
		into = C.roof
		local h = n * HF
		B("Roof", -39, 39, h - 1, h, -1, 65, DARK, Mat.Concrete)
		for _, r in ipairs({ { -39, 39, -1, -0.2 }, { -39, 39, 64.2, 65 }, { -39, -38.2, -0.2, 64.2 }, { 38.2, 39, -0.2, 64.2 } }) do
			B("Parapet", r[1], r[2], h, h + 2, r[3], r[4], accent, Mat.SmoothPlastic)
		end
		-- будка выхода над лифтом: дверь смотрит на площадку, внутри кнопка «Спуститься»
		local EX = { a0 = 29.6, a1 = 38.2, b0 = 49.4, b1 = 64.2, top = h + 10 }
		B("ExitWall", EX.a1 - 0.6, EX.a1, h, EX.top, EX.b0, EX.b1, PLASTER, Mat.Concrete)
		B("ExitWall", EX.a0, EX.a1, h, EX.top, EX.b0, EX.b0 + 0.6, PLASTER, Mat.Concrete)
		B("ExitWall", EX.a0, EX.a1, h, EX.top, EX.b1 - 0.6, EX.b1, PLASTER, Mat.Concrete)
		B("ExitWall", EX.a0, EX.a0 + 0.6, h, EX.top, EX.b0, 53, PLASTER, Mat.Concrete)
		B("ExitWall", EX.a0, EX.a0 + 0.6, h, EX.top, 60, EX.b1, PLASTER, Mat.Concrete)
		local lintel = B("ExitWall", EX.a0, EX.a0 + 0.6, h + 8, EX.top, 53, 60, accent, Mat.SmoothPlastic)
		sign(lintel, Enum.NormalId.Front, "ВЫХОД", C_WHITE, accent) -- дверь смотрит в сторону −a, это −Z
		B("ExitRoof", EX.a0 - 0.4, EX.a1 + 0.4, EX.top, EX.top + 0.8, EX.b0 - 0.4, EX.b1 + 0.4, DARK, Mat.Concrete)
		lampAt(34, h - HF + 9, 57, 24)
		local down = B("ExitButton", 37, 37.6, h + 3.4, h + 4.6, 56, 58, accent, Mat.Neon, true)
		local pr = prompt(down, "Лифт", "Спуститься", 10)
		pr.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
		pr.Triggered:Connect(function(p)
			local ch = p.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if not hum or hum.SeatPart or C.level < 1 then return end
			ch:PivotTo(CFrame.lookAt(at(33, (C.level - 1) * HF + 3.5, 55), at(20, (C.level - 1) * HF + 3.5, 55)))
		end)
		C.roofSpot = CFrame.lookAt(at(25, h + 3.5, 56.5), at(0, h + 3.5, 40)) -- вышел из будки, смотрит на площадку

		-- вертолётная площадка: круг, буква H и огни по кругу. Садиться можно на всю крышу — это обычная плита
		local PA, PB, R = -9, 31, 22
		local function disc(name, r, y, col, mat)
			local q = deco(into, name, Vector3.new(0.1, r * 2, r * 2), CFrame.new(at(PA, y, PB)) * CFrame.Angles(0, 0, math.pi / 2), col, mat or Mat.SmoothPlastic)
			q.Shape = Enum.PartType.Cylinder
			return q
		end
		disc("PadRing", R, h + 0.03, C_YEL)
		disc("Helipad", R - 1.6, h + 0.06, rgb(46, 48, 56), Mat.Concrete)
		for _, r in ipairs({ { PA - 7, PA - 4, PB - 9, PB + 9 }, { PA + 4, PA + 7, PB - 9, PB + 9 }, { PA - 4, PA + 4, PB - 1.5, PB + 1.5 } }) do
			B("PadH", r[1], r[2], h + 0.08, h + 0.12, r[3], r[4], C_WHITE, Mat.SmoothPlastic, true)
		end
		for i = 0, 7 do
			local t = i / 8 * math.pi * 2
			local a, b = PA + math.cos(t) * (R + 1.2), PB + math.sin(t) * (R + 1.2)
			local q = B("PadLight", a - 0.5, a + 0.5, h, h + 0.6, b - 0.5, b + 0.5, rgb(90, 255, 140), Mat.Neon, true)
			if i % 2 == 0 then light(q, 14, 0.8, rgb(90, 255, 140)) end
		end
		into = model
	end

	function C.setLevel(n)
		n = max(0, min(MF.HOUSE_MAX, n))
		for i = C.level, n + 1, -1 do
			C.floors[i].model:Destroy()
			C.floors[i] = nil
		end
		for i = C.level + 1, n do
			local m = folder("Floor" .. i, model)
			C.floors[i] = { model = m }
			into = m
			shell(i)
			ROOMS[i]((i - 1) * HF)
			into = model
		end
		C.level = n
		for i = 1, n do
			C.floors[i].up.Enabled = true
			C.floors[i].up.ActionText = i < n and "Вверх" or "На крышу"
			for k, q in ipairs(C.floors[i].front or {}) do
				q.Transparency = i < n and 1 or (k == 1 and 0.35 or 0)
				q.CanCollide, q.CanQuery = i == n, i == n
			end
		end
		roof(n)
	end
	-- открыть или закрыть: спрятанная створка никого не держит
	function C.setOpen(door, gate)
		for list, open in pairs({ [C.door] = door, [C.gate] = gate }) do
			for k, q in ipairs(list) do
				q.Transparency = open and 1 or 0
				if k == 1 then
					q.CanCollide = not open
					q.CanQuery = not open
				end
			end
		end
	end
	function C.spot(pos) -- место в осях дома: вдоль фасада, вглубь, высота
		return pos.Z - ZC, LOT_X - pos.X, pos.Y - LOT_TOP
	end
	function C.inside(pos)
		local a, b, h = C.spot(pos)
		return abs(a) < 37.6 and b > 0.9 and b < 63.6 and h > -2 and h < C.level * HF - 1
	end
	C.outside = CFrame.lookAt(at(16, 3.4, -13), at(16, 3.4, 0)) -- куда выставляем незваных
	C.street = at(-19, 0.1, -30)
	function C.inGarage(pos)
		local a, b = pos.Z - ZC, LOT_X - pos.X
		return a > -37 and a < -1 and b > 3 and b < 40 and abs(pos.Y - LOT_TOP) < 8
	end

	-- табличка у дорожки: купить или достроить
	local post = B("HousePost", 24, 24.6, -0.6, 5, -5.4, -4.8, DARK, Mat.Metal)
	local desk = B("HouseSign", 19.6, 29, 3.6, 8, -5.3, -4.9, accent, Mat.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.SizingMode, gui.PixelsPerStud, gui.LightInfluence = Enum.NormalId.Right, Enum.SurfaceGuiSizingMode.PixelsPerStud, 40, 0.3
	gui.Parent = desk
	local text = Instance.new("TextLabel")
	text.Size, text.BackgroundTransparency, text.TextScaled = UDim2.fromScale(1, 1), 1, true
	text.Font, text.TextColor3 = Enum.Font.GothamBlack, C_WHITE
	text.Parent = gui
	C.prompt = prompt(desk, "Коттедж", "Купить", 11)
	-- звонок у двери. Чью кнопку показать, решает BotRace по атрибуту Owner
	local bell = B("DoorBell", 10.6, 11.4, 4, 5, -0.3, 0, C_YEL, Mat.Neon)
	C.bell = prompt(bell, "Звонок", "Попроситься в гости", 9)
	C.bell:SetAttribute("For", "guest")
	C.bell.Enabled = false
	-- кнопки хозяина: снаружи у звонка и внутри у двери
	local panel = B("DoorPanel", 10.6, 11.4, 4, 5, 0.8, 1.1, C_YEL, Mat.Neon)
	C.locks, C.keys = {}, {}
	for _, part in ipairs({ bell, panel }) do
		local lock, key = prompt(part, "Замок", "", 7), prompt(part, "Ключи", "Забрать у гостей", 7)
		key.KeyboardKeyCode, key.GamepadKeyCode = Enum.KeyCode.G, Enum.KeyCode.ButtonY
		key.UIOffset = Vector2.new(0, 76)
		for _, q in ipairs({ lock, key }) do
			q:SetAttribute("For", "owner")
			q.Enabled = false
		end
		table.insert(C.locks, lock)
		table.insert(C.keys, key)
	end
	local state = tag(bell, "", C_YEL, 5)
	function C.showLock(owned, shut)
		state.Text = not owned and "" or shut and "ВХОД ПО ЗВОНКУ" or "ХОЗЯИН ДОМА — ОТКРЫТО"
		state.TextColor3 = shut and C_YEL or rgb(120, 255, 150)
		for _, q in ipairs(C.locks) do
			q.ActionText = shut and "Пускать всех, пока я дома" or "Никого не пускать без звонка"
		end
	end
	-- двор: фонарь, номер дома, живая изгородь и деревья за домом
	local num = B("HouseNumber", 21.5, 24.5, 8.2, 10.6, -0.3, 0, accent)
	sign(num, Enum.NormalId.Right, "№ " .. index, C_WHITE, accent)
	lamp(model, at(7, -0.6, -12), Vector3.new(1, 0, 0), 14)
	for _, r in ipairs({ { -38, 38, 82, 84 }, { -38, -36, 65, 82 }, { 36, 38, 65, 82 } }) do
		B("Hedge", r[1], r[2], -0.8, 3, r[3], r[4], rgb(58, 112, 52), Mat.Grass)
	end
	for _, a in ipairs({ -24, 0, 24 }) do tree(model, at(a, -0.6, 74), 0.9) end
	local far = tag(desk, "", C_YEL, 7)
	far.Parent.MaxDistance, far.Parent.Size, far.Parent.AlwaysOnTop = 260, UDim2.fromOffset(200, 34), false
	function C.label(big, above, act)
		text.Text, far.Text, C.prompt.ActionText = big, above, act
	end
	C.setLevel(2)
	C.setOpen(true, true)
	return C
end

-- парковка на несколько машин перед зданием (улица / фасад −b)
local function cityParking(parent, X0, ZC, tag)
	local pad = folder("Parking_" .. tag, parent)
	local function at(a, h, b) return Vector3.new(X0 - b, LOT_TOP + h, ZC + a) end
	-- асфальт: 4–5 мест вдоль фасада
	P(pad, "Lot", Vector3.new(28, 0.35, 52), CFrame.new(at(0, -0.05, -28)), C_ASPH, Mat.Asphalt)
	for i = -2, 2 do
		local a = i * 10
		deco(pad, "StallLine", Vector3.new(0.18, 0.08, 16), CFrame.new(at(a, 0.12, -28)), C_LINE, Mat.SmoothPlastic)
		deco(pad, "StallEnd", Vector3.new(8.5, 0.08, 0.18), CFrame.new(at(a, 0.12, -20)), C_YEL, Mat.SmoothPlastic)
	end
	deco(pad, "LotEdge", Vector3.new(0.25, 0.2, 52), CFrame.new(at(-26, 0.15, -28)), C_YEL, Mat.SmoothPlastic)
	deco(pad, "LotEdge", Vector3.new(0.25, 0.2, 52), CFrame.new(at(26, 0.15, -28)), C_YEL, Mat.SmoothPlastic)
	return pad
end

-- мэрия: здесь просят разрешение на третий и четвёртый дом (условия проверяет FlyCrashServer)
local HALL = { 5, 5 } -- фасадом на восток, через улицу — центральная площадь (квартал SQUARE)
local function cityHall(root)
	local X0, ZC = lotAt(HALL[1], HALL[2])
	X0 = X0 - 10
	local model = folder("CityHall", root)
	local WHITE, STONE, BLUE, WOOD = rgb(238, 234, 224), rgb(206, 200, 188), rgb(38, 84, 150), rgb(120, 78, 46)
	local GOLD = rgb(222, 178, 70)
	local function at(a, h, b) return Vector3.new(X0 - b, LOT_TOP + h, ZC + a) end
	local function B(name, a0, a1, h0, h1, b0, b1, col, mat, soft)
		return (soft and deco or P)(model, name, Vector3.new(b1 - b0, h1 - h0, a1 - a0),
			CFrame.new(at((a0 + a1) / 2, (h0 + h1) / 2, (b0 + b1) / 2)), col, mat)
	end
	B("Floor", -35, 35, -3, 0, -9, 48, STONE, Mat.Marble)
	local function wall(a0, a1, b0, b1)
		B("Wall", a0, a1, 0, 4, b0, b1, WHITE, Mat.Marble)
		local g = B("Window", a0, a1, 4, 13, b0, b1, rgb(150, 200, 222), Mat.Glass)
		g.Transparency = 0.5
		B("Wall", a0, a1, 13, 18, b0, b1, WHITE, Mat.Marble)
	end
	wall(-35, -6, 0, 1)
	wall(6, 35, 0, 1)
	B("Wall", -6, 6, 12, 18, 0, 1, WHITE, Mat.Marble)
	wall(-35, -34, 1, 47)
	wall(34, 35, 1, 47)
	B("Wall", -35, 35, 0, 18, 47, 48, WHITE, Mat.Marble)
	for _, a in ipairs({ -34.5, -20, 20, 34.5 }) do
		for _, b in ipairs({ 0.5, 47.5 }) do B("Pilaster", a - 1, a + 1, 0, 18, b - 1, b + 1, STONE, Mat.Marble) end
	end
	B("Roof", -36, 36, 18, 19.4, -9.5, 49, STONE, Mat.Marble)
	for _, a in ipairs({ -30, -19, -9, 9, 19, 30 }) do -- колонны
		local c = P(model, "Column", Vector3.new(17, 2.6, 2.6), CFrame.new(at(a, 8.5, -6.5)) * CFrame.Angles(0, 0, math.pi / 2), WHITE, Mat.Marble)
		c.Shape = Enum.PartType.Cylinder
		B("ColumnTop", a - 1.8, a + 1.8, 17, 18, -8.3, -4.7, STONE, Mat.Marble)
	end
	for _, s in ipairs({ -1, 1 }) do -- фронтон: два ската к середине
		W(model, "Pediment", Vector3.new(6, 8, 36), CFrame.new(at(s * 18, 23.4, -6.5)) * CFrame.Angles(0, s > 0 and math.pi or 0, 0), WHITE, Mat.Marble)
	end
	local board = B("HallSign", -13, 13, 14.2, 17.6, -0.4, 0, BLUE)
	board.CFrame = CFrame.new(at(0, 20.6, -9.7))
	sign(board, Enum.NormalId.Right, "МЭРИЯ", C_WHITE, BLUE)
	light(board, 36, 0.8)
	B("Tower", -5, 5, 19.4, 34, 18, 28, WHITE, Mat.Marble)
	local clock = B("Clock", -3, 3, 27.6, 33.4, 17.7, 18, C_WHITE)
	sign(clock, Enum.NormalId.Right, "12:00", rgb(30, 30, 40), C_WHITE)
	B("TowerTop", -6, 6, 34, 35.2, 17, 29, BLUE, Mat.Metal)
	B("Spire", -0.3, 0.3, 35.2, 46, 22.7, 23.3, GOLD, Mat.Metal, true)

	-- внутри: ковёр, стойка, скамейки, правила на стене
	B("Carpet", -4, 4, 0, 0.08, 1, 32, rgb(150, 34, 40), Mat.Fabric, true)
	local desk = B("HallDesk", -12, 12, 0, 3.4, 33, 36, WOOD, Mat.Wood)
	B("HallDeskTop", -12.4, 12.4, 3.4, 3.8, 32.6, 36.4, rgb(50, 40, 34), Mat.Marble)
	local rules = B("HallRules", -13, 13, 6, 15, 46.6, 47, BLUE)
	sign(rules, Enum.NormalId.Right, "ДО 2 ДОМОВ — БЕЗ РАЗРЕШЕНИЯ\n3-й И 4-й ДОМ — ЧЕРЕЗ МЭРИЮ", C_WHITE, BLUE)
	for _, s in ipairs({ -1, 1 }) do
		for _, b in ipairs({ 12, 22 }) do
			B("Bench", s * 20 - 5, s * 20 + 5, 1.5, 2, b, b + 2.6, WOOD, Mat.Wood)
			B("BenchLeg", s * 20 - 4, s * 20 + 4, 0, 1.5, b + 0.8, b + 1.8, STONE, Mat.Marble)
		end
		B("FlagPole", s * 17 - 0.15, s * 17 + 0.15, 0, 12, 44, 44.3, GOLD, Mat.Metal, true)
		B("Flag", s * 17 - 2.4, s * 17 + 2.4, 7, 11.6, 43.9, 44, BLUE, Mat.Fabric, true)
		light(B("Lamp", s * 16 - 2, s * 16 + 2, 17.4, 18, 14, 18, rgb(255, 238, 206), Mat.Neon, true), 44, 0.9)
		lamp(model, at(s * 33, -0.6, -11), Vector3.new(1, 0, 0), 14)
	end
	light(B("Lamp", -2, 2, 17.4, 18, 36, 40, rgb(255, 238, 206), Mat.Neon, true), 40, 0.9)
	cityParking(root, X0, ZC, "Hall")
	local spot = B("ClerkSpot", -0.5, 0.5, 0, 0.1, 39, 40, STONE, nil, true) -- чиновника ставит OutbreakServer
	spot.Transparency = 1
	local call = B("HallBell", -0.5, 0.5, 3.8, 4.4, 33.2, 34.2, GOLD, Mat.Metal, true)
	local pr = Instance.new("ProximityPrompt")
	pr.ObjectText, pr.ActionText = "Мэрия", "Участок или разрешение на дом"
	pr.MaxActivationDistance, pr.RequiresLineOfSight = 10, false
	pr.Parent = call
	local bb = Instance.new("BillboardGui")
	bb.Size, bb.StudsOffsetWorldSpace, bb.MaxDistance = UDim2.fromOffset(150, 34), Vector3.new(0, 30, 0), 700
	bb.Parent = board
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	l.Font, l.TextScaled, l.TextColor3, l.TextStrokeTransparency, l.Text = Enum.Font.GothamBlack, true, C_WHITE, 0.2, "МЭРИЯ"
	l.Parent = bb
	return pr
end


-- МУП: стеклянное здание — очередь, стойки, распахивающиеся двери, инспектор
local MUP = { 5, 6 }
local function mupHouse(root)
	local X0, ZC = lotAt(MUP[1], MUP[2])
	X0 = X0 - 10
	local model = folder("MupOffice", root)
	local WHITE, STONE, BLUE, WOOD = rgb(236, 240, 246), rgb(200, 204, 212), rgb(32, 72, 140), rgb(110, 74, 44)
	local GOLD, GLASS = rgb(222, 178, 70), rgb(150, 205, 230)
	local function at(a, h, b) return Vector3.new(X0 - b, LOT_TOP + h, ZC + a) end
	local function B(name, a0, a1, h0, h1, b0, b1, col, mat, soft)
		return (soft and deco or P)(model, name, Vector3.new(b1 - b0, h1 - h0, a1 - a0),
			CFrame.new(at((a0 + a1) / 2, (h0 + h1) / 2, (b0 + b1) / 2)), col, mat)
	end
	local function glassWin(name, a0, a1, h0, h1, b0, b1)
		local g = B(name, a0, a1, h0, h1, b0, b1, GLASS, Mat.Glass)
		g.Transparency = 0.48
		return g
	end
	local function wall(a0, a1, b0, b1)
		B("Wall", a0, a1, 0, 3.2, b0, b1, WHITE, Mat.SmoothPlastic)
		glassWin("Window", a0, a1, 3.2, 14, b0, b1)
		B("Wall", a0, a1, 14, 18, b0, b1, WHITE, Mat.SmoothPlastic)
	end

	B("Floor", -36, 36, -3, 0, -12, 52, STONE, Mat.Marble)
	wall(-36, -8, -12, -11.2)
	wall(8, 36, -12, -11.2)
	B("Wall", -8, 8, 12, 18, -12, -11.2, WHITE, Mat.SmoothPlastic)
	wall(-36, -35.2, -11.2, 51.2)
	wall(35.2, 36, -11.2, 51.2)
	B("Wall", -36, 36, 0, 18, 51.2, 52, WHITE, Mat.SmoothPlastic)
	B("Roof", -37, 37, 18, 19.5, -13, 53, STONE, Mat.Concrete)
	B("Canopy", -14, 14, 11.5, 12.4, -16, -11.5, WHITE, Mat.SmoothPlastic)
	for _, a in ipairs({ -12, -4, 4, 12 }) do
		B("Column", a - 0.7, a + 0.7, 0, 12.4, -15.2, -13.8, STONE, Mat.Marble)
	end
	-- проём без сплошного DoorGap: две створки с HouseDoor (MF.doors открывает по приближению)
	local gap, dh, T = 11.6, 11.0, 0.45
	local baseL = CFrame.new(at(-3, 0, -11.6))
	local baseR = CFrame.new(at(3, 0, -11.6))
	local shutL = baseL * CFrame.new(0, dh / 2, 0)
	local shutR = baseR * CFrame.new(0, dh / 2, 0)
	local ajarL = baseL * CFrame.new(-gap / 4, dh / 2, -gap / 3) * CFrame.Angles(0, math.rad(85), 0)
	local ajarR = baseR * CFrame.new(gap / 4, dh / 2, -gap / 3) * CFrame.Angles(0, math.rad(-85), 0)
	for _, it in ipairs({
		{ "MupDoorL", shutL, ajarL, Vector3.new(gap / 2 - 0.15, dh, T) },
		{ "MupDoorR", shutR, ajarR, Vector3.new(gap / 2 - 0.15, dh, T) },
	}) do
		local q = P(model, it[1], it[4], it[2], GLASS, Mat.Glass)
		q.Transparency = 0.35
		q.CanCollide, q.CanQuery = true, true
		q:SetAttribute("Shut", it[2])
		q:SetAttribute("Ajar", it[3])
		CollectionService:AddTag(q, "HouseDoor")
	end
	-- косяки по бокам проёма
	B("DoorJamb", -8, -6, 0, 11.2, -12, -11.2, WHITE, Mat.SmoothPlastic)
	B("DoorJamb", 6, 8, 0, 11.2, -12, -11.2, WHITE, Mat.SmoothPlastic)
	B("DoorHeader", -6, 6, 11.2, 12, -12, -11.2, WHITE, Mat.SmoothPlastic)

	local board = B("MupSign", -16, 16, 14.2, 17.8, -12.4, -11.6, BLUE)
	sign(board, Enum.NormalId.Right, "МУП", C_WHITE, BLUE)
	light(board, 32, 0.85)
	B("SignStrip", -16.4, 16.4, 17.8, 18.3, -12.5, -11.5, GOLD, Mat.Metal, true)

	B("Carpet", -2.8, 2.8, 0, 0.08, -8, 34, rgb(150, 34, 40), Mat.Fabric, true)
	for i, z in ipairs({ 2, 8, 14, 20, 26 }) do
		local side = (i % 2 == 1) and -1 or 1
		B("QueueRail", side * 10 - 0.2, side * 10 + 0.2, 0, 2.8, z, z + 5.5, GOLD, Mat.Metal, true)
		B("QueuePost", side * 10 - 0.35, side * 10 + 0.35, 0, 3.1, z - 0.35, z + 0.35, STONE, Mat.Metal, true)
	end
	for _, a in ipairs({ -22, -16, 16, 22 }) do
		for _, z in ipairs({ 6, 16 }) do
			B("Bench", a - 3.2, a + 3.2, 1.4, 2, z, z + 2.4, WOOD, Mat.Wood)
			B("BenchLeg", a - 2.6, a + 2.6, 0, 1.4, z + 0.7, z + 1.7, STONE, Mat.Marble)
		end
	end

	for i, a in ipairs({ -20, 0, 20 }) do
		B("Desk" .. i, a - 7, a + 7, 0, 3.2, 36, 40, WOOD, Mat.Wood)
		B("DeskTop" .. i, a - 7.3, a + 7.3, 3.2, 3.55, 35.6, 40.4, rgb(40, 44, 54), Mat.Marble)
		local g = glassWin("DeskGlass" .. i, a - 7, a + 7, 3.55, 8.2, 37.8, 38.2)
		g.Transparency = 0.55
		local num = B("DeskNum" .. i, a - 2.4, a + 2.4, 8.2, 10.2, 37.6, 38.4, BLUE)
		sign(num, Enum.NormalId.Right, "ОКНО " .. i, C_WHITE, BLUE)
		local spot = B("ClerkSpot" .. i, a - 0.5, a + 0.5, 0, 0.1, 43, 44, STONE, nil, true)
		spot.Transparency = 1
		if i == 2 then
			local main = B("ClerkSpot", -0.5, 0.5, 0, 0.1, 43, 44, STONE, nil, true)
			main.Transparency = 1
		end
	end
	local rules = B("MupRules", -18, 18, 6, 14, 50.4, 51, BLUE)
	sign(rules, Enum.NormalId.Right, "ПРОПИСКА · ГРАЖДАНСТВО · ПАСПОРТ\nОЧЕРЕДЬ К ОКНУ · ИНСПЕКТОР У ВХОДА", C_WHITE, BLUE)

	-- точки очереди (динамические NPC идут по ним)
	for i, z in ipairs({ 4, 10, 16, 22, 28, 32 }) do
		local q = B("QueueSpot" .. i, -0.4, 0.4, 0, 0.08, z, z + 0.8, STONE, nil, true)
		q.Transparency = 1
	end
	-- вход / выход для живой очереди
	local enter = B("QueueEnter", -0.5, 0.5, 0, 0.08, -18, -17, STONE, nil, true)
	enter.Transparency = 1
	local leave = B("QueueLeave", 12, 13, 0, 0.08, -18, -17, STONE, nil, true)
	leave.Transparency = 1


	-- свет над стойками: лица и столы сотрудников, не силуэты
	for _, a in ipairs({ -20, 0, 20 }) do
		local ceil = B("MupDeskLamp" .. a, a - 1.4, a + 1.4, 9.4, 9.7, 37.2, 39.4, rgb(255, 248, 230), Mat.Neon, true)
		light(ceil, 22, 2.4, rgb(255, 236, 210))
		local face = B("MupFaceLamp" .. a, a - 0.5, a + 0.5, 6.1, 6.5, 40.6, 41.2, rgb(255, 244, 220), Mat.Neon, true)
		light(face, 14, 2.1, rgb(255, 228, 196))
	end
	for _, spot in ipairs({ { -16, 12 }, { 0, 12 }, { 16, 12 }, { -16, 26 }, { 0, 26 }, { 16, 26 } }) do
		local hallL = B("MupHallLamp", spot[1] - 1.6, spot[1] + 1.6, 16.6, 16.95, spot[2] - 0.5, spot[2] + 0.5, rgb(255, 246, 226), Mat.Neon, true)
		light(hallL, 28, 1.5, rgb(255, 232, 200))
	end
	local gateL = B("MupGateLamp", -1.2, 1.2, 8.6, 9.0, -9.4, -8.6, rgb(255, 244, 220), Mat.Neon, true)
	light(gateL, 18, 1.8, rgb(255, 230, 200))

	cityParking(root, X0, ZC, "Mup")
	local guardSpot = B("GuardSpot", -10.5, -9.5, 0, 0.1, -9, -8, STONE, nil, true)
	guardSpot.Transparency = 1
	-- промпты на неколлидящих частях (не блокируются створками)
	local call = deco(model, "MupBell", Vector3.new(1, 0.6, 0.8), CFrame.new(at(0, 3.85, 36.8)), GOLD, Mat.Metal)
	call.CanQuery = true
	local pr = Instance.new("ProximityPrompt")
	pr.ObjectText, pr.ActionText = "Инспектор МУП", "Документы"
	pr.MaxActivationDistance, pr.RequiresLineOfSight = 14, false
	pr.Parent = call
	local gate = deco(model, "GuardBell", Vector3.new(1.2, 1, 0.8), CFrame.new(at(0, 1.7, -10.1)), GOLD, Mat.Metal)
	gate.CanQuery = true
	local pr2 = Instance.new("ProximityPrompt")
	pr2.ObjectText, pr2.ActionText = "Инспектор МУП", "Поговорить"
	pr2.MaxActivationDistance, pr2.RequiresLineOfSight = 16, false
	pr2.Parent = gate
	pr:SetAttribute("MupLink", true)
	pr2:SetAttribute("MupLink", true)

	local bb = Instance.new("BillboardGui")
	bb.Size, bb.StudsOffsetWorldSpace, bb.MaxDistance = UDim2.fromOffset(140, 36), Vector3.new(0, 26, 0), 800
	bb.Parent = board
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	l.Font, l.TextScaled, l.TextColor3, l.TextStrokeTransparency, l.Text = Enum.Font.GothamBlack, true, C_WHITE, 0.2, "МУП"
	l.Parent = bb
	return { pr, pr2 }
end

-- банк «Золотой рейс»: касса, сейф, места охраны. Деньги и ограбление ведёт FlyCrashServer, охрану — OutbreakServer
local BANK = { 6, 6 }
local function bankHouse(root)
	local X0, ZC = lotAt(BANK[1], BANK[2])
	X0 = X0 - 10
	local model = folder("Bank", root)
	local STONE, GREEN, GOLD, DARK, STEEL, WOOD = rgb(222, 214, 196), rgb(24, 74, 56), rgb(222, 178, 70), rgb(40, 42, 48), rgb(128, 134, 142), rgb(96, 60, 36)
	local function at(a, h, b) return Vector3.new(X0 - b, LOT_TOP + h, ZC + a) end
	local function B(name, a0, a1, h0, h1, b0, b1, col, mat, soft)
		return (soft and deco or P)(model, name, Vector3.new(b1 - b0, h1 - h0, a1 - a0),
			CFrame.new(at((a0 + a1) / 2, (h0 + h1) / 2, (b0 + b1) / 2)), col, mat)
	end
	local C = { model = model }
	B("Floor", -35, 35, -3, 0, -9, 48, rgb(196, 190, 178), Mat.Marble)
	local function wall(a0, a1, b0, b1)
		B("Wall", a0, a1, 0, 5, b0, b1, STONE, Mat.Limestone)
		local g = B("Window", a0, a1, 5, 12, b0, b1, rgb(150, 200, 222), Mat.Glass)
		g.Transparency = 0.5
		B("Wall", a0, a1, 12, 18, b0, b1, STONE, Mat.Limestone)
	end
	wall(-35, -6, 0, 1)
	wall(6, 35, 0, 1)
	B("Wall", -6, 6, 12, 18, 0, 1, STONE, Mat.Limestone)
	wall(-35, -34, 1, 47)
	wall(34, 35, 1, 25)
	B("Wall", 34, 35, 0, 18, 25, 47, STONE, Mat.Limestone)
	B("Wall", -35, 35, 0, 18, 47, 48, STONE, Mat.Limestone)
	B("Roof", -36, 36, 18, 19.6, -9.5, 49, GREEN, Mat.Metal)
	for _, a in ipairs({ -32, -20, -9, 9, 20, 32 }) do
		B("Column", a - 1.5, a + 1.5, 0, 18, -8, -5, STONE, Mat.Marble)
		B("ColumnRing", a - 1.8, a + 1.8, 16.6, 17.4, -8.3, -4.7, GOLD, Mat.Metal)
	end
	local board = B("BankSign", -22, 22, 19.6, 26, -9, -8.4, GREEN)
	sign(board, Enum.NormalId.Right, "БАНК «ЗОЛОТОЙ РЕЙС»", rgb(255, 214, 110), GREEN)
	light(board, 40, 0.9)
	B("SignEdge", -22.6, 22.6, 26, 26.6, -9.2, -8.2, GOLD, Mat.Metal, true)

	-- касса
	B("Carpet", -4, 4, 0, 0.08, 1, 25, GREEN, Mat.Fabric, true)
	local desk = B("BankDesk", -24, 8, 0, 3.6, 26, 28.6, WOOD, Mat.Wood)
	B("BankDeskTop", -24.4, 8.4, 3.6, 4, 25.6, 29, DARK, Mat.Marble)
	local g = B("DeskGlass", -24, 8, 4, 9, 27.2, 27.5, rgb(170, 215, 225), Mat.Glass)
	g.Transparency = 0.6
	for _, a in ipairs({ -24, -13.4, -2.8, 8 }) do B("DeskPost", a - 0.3, a + 0.3, 4, 9.4, 27, 27.7, GOLD, Mat.Metal) end
	for i, a in ipairs({ -18.6, -8, 2.6 }) do
		local t = B("DeskNumber", a - 2, a + 2, 9.4, 11.4, 27, 27.5, GREEN)
		sign(t, Enum.NormalId.Right, "КАССА " .. i, C_WHITE, GREEN)
	end
	local call = B("BankBell", -8.5, -7.5, 4, 4.6, 25.9, 26.7, GOLD, Mat.Metal, true)
	local function prompt(part, obj, act, dist)
		local pr = Instance.new("ProximityPrompt")
		pr.ObjectText, pr.ActionText = obj, act
		pr.MaxActivationDistance, pr.RequiresLineOfSight = dist, false
		pr.Parent = part
		return pr
	end
	cityParking(root, X0, ZC, "Bank")
	C.teller = prompt(call, "Касса банка", "Положить или снять деньги", 11)
	local spot = B("ClerkSpot", -8.5, -7.5, 0, 0.1, 31, 32, STONE, nil, true) -- кассира ставит OutbreakServer
	spot.Transparency = 1
	for _, a in ipairs({ -28, -22 }) do B("Bench", a - 2.4, a + 2.4, 1.4, 2, 6, 9, WOOD, Mat.Wood) end

	-- сейф: стальная комната с круглой дверью
	B("VaultWall", 11, 12, 0, 18, 25, 47, STEEL, Mat.DiamondPlate)
	B("VaultWall", 12, 18, 0, 18, 25, 26.2, STEEL, Mat.DiamondPlate)
	B("VaultWall", 28, 34, 0, 18, 25, 26.2, STEEL, Mat.DiamondPlate)
	B("VaultWall", 18, 28, 10.4, 18, 25, 26.2, STEEL, Mat.DiamondPlate)
	local plug = B("VaultPlug", 18, 28, 0, 10.4, 25.4, 26, DARK, Mat.Metal) -- держит проём, пока дверь закрыта
	local door = P(model, "VaultDoor", Vector3.new(1.6, 10, 10), CFrame.new(at(23, 5.2, 24.8)), rgb(168, 174, 182), Mat.Metal)
	door.Shape = Enum.PartType.Cylinder
	local wheel = P(model, "VaultWheel", Vector3.new(0.6, 4, 4), CFrame.new(at(23, 5.2, 23.8)), GOLD, Mat.Metal)
	wheel.Shape = Enum.PartType.Cylinder
	C.vault = prompt(wheel, "Сейф", "Вскрыть сейф", 11)
	C.vaultAt = door.Position
	local tl = Instance.new("BillboardGui")
	tl.Size, tl.StudsOffset, tl.MaxDistance, tl.AlwaysOnTop = UDim2.fromOffset(220, 34), Vector3.new(0, 4, 0), 60, true
	tl.Parent = wheel
	local text = Instance.new("TextLabel")
	text.Size, text.BackgroundTransparency, text.TextScaled = UDim2.fromScale(1, 1), 1, true
	text.Font, text.TextColor3, text.TextStrokeTransparency, text.Text = Enum.Font.GothamBlack, rgb(255, 214, 110), 0.1, "СЕЙФ"
	text.Parent = tl
	C.vaultText = text
	local loot = {}
	for i = 0, 5 do
		for k = 0, 2 do
			table.insert(loot, B("GoldBar", 14 + i * 3, 16.4 + i * 3, k * 0.9, 0.85 + k * 0.9, 40 + k * 0.4, 45 - k * 0.4, GOLD, Mat.Metal, true))
		end
	end
	for _, a in ipairs({ 14.5, 31.5 }) do table.insert(loot, B("CashPile", a - 1.6, a + 1.6, 0, 2.4, 32, 35, rgb(90, 160, 90), Mat.Fabric, true)) end
	function C.setVault(open, full)
		local list = { plug, door, wheel }
		for _, q in ipairs(list) do
			q.Transparency = open and 1 or 0
			q.CanCollide, q.CanQuery = not open, not open
		end
		for _, q in ipairs(loot) do q.Transparency = full and 0 or 1 end
	end
	-- лампы тревоги и свет
	C.alarm = {}
	for _, a in ipairs({ -20, 20 }) do
		table.insert(C.alarm, B("AlarmLamp", a - 1, a + 1, 16.6, 17.8, 1.2, 2.6, rgb(90, 20, 20), Mat.Neon, true))
		light(B("Lamp", a - 2, a + 2, 17.4, 18, 14, 18, rgb(255, 238, 206), Mat.Neon, true), 44, 0.9)
	end
	light(B("Lamp", 21, 25, 17.4, 18, 36, 40, rgb(255, 238, 206), Mat.Neon, true), 30, 0.8)
	light(B("Lamp", -10, -6, 17.4, 18, 36, 40, rgb(255, 238, 206), Mat.Neon, true), 34, 0.8)
	for i, p in ipairs({ { -13, -3.4 }, { 13, -3.4 }, { -29, 15 }, { 29, 15 }, { 11, 21 } }) do
		local q = B("GuardSpot" .. i, p[1] - 0.5, p[1] + 0.5, 0, 0.1, p[2] - 0.5, p[2] + 0.5, STONE, nil, true)
		q.Transparency = 1
	end
	local bb = Instance.new("BillboardGui")
	bb.Size, bb.StudsOffsetWorldSpace, bb.MaxDistance = UDim2.fromOffset(150, 34), Vector3.new(0, 12, 0), 700
	bb.Parent = board
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	l.Font, l.TextScaled, l.TextColor3, l.TextStrokeTransparency, l.Text = Enum.Font.GothamBlack, true, rgb(255, 214, 110), 0.2, "БАНК"
	l.Parent = bb
	C.center = at(0, 3, 22)
	function C.inside(pos)
		local a, b = pos.Z - ZC, X0 - pos.X
		return abs(a) < 35 and b > -9 and b < 48 and abs(pos.Y - LOT_TOP - 6) < 14
	end
	C.setVault(false, true)
	return C
end

-- банкоматы: { x, z, куда лицом (угол) }
local ATMS = {
	{ -2179, 2803, -90 },   -- у входа в Бруно Бар
	{ -2638.6, 2755.5, -90 }, -- у мэрии (мэрия на квартал западнее, перед центральной площадью)
	{ -252.6, 64, -90 },    -- у Макдоналдса
	{ -266, 438, -90 },     -- у ангара
	{ -1733.5, 2740, 90 },  -- городской аэропорт
	{ -2179, 2322, -90 },   -- улица с домами
}
local function atms(root)
	local list = {}
	for i, d in ipairs(ATMS) do
		local ray = RaycastParams.new()
		ray.FilterType = Enum.RaycastFilterType.Exclude
		ray.FilterDescendantsInstances = { workspace:FindFirstChild("Vegetation"), workspace:FindFirstChild("Flights") }
		local hit = workspace:Raycast(Vector3.new(d[1], 12, d[2]), Vector3.new(0, -40, 0), ray)
		local base = CFrame.new(d[1], hit and hit.Position.Y or 1.5, d[2]) * CFrame.Angles(0, math.rad(d[3]), 0) -- лицо — −Z
		local m = folder("Atm" .. i, root)
		local GREEN = rgb(24, 74, 56)
		P(m, "AtmBody", Vector3.new(3.4, 7, 2.2), base * CFrame.new(0, 3.5, 0), GREEN, Mat.Metal)
		local s = deco(m, "AtmScreen", Vector3.new(2.4, 1.6, 0.2), base * CFrame.new(0, 4.7, -1.1), rgb(90, 200, 255), Mat.Neon)
		deco(m, "AtmKeys", Vector3.new(1.8, 0.3, 0.9), base * CFrame.new(0, 3.3, -1.3), rgb(60, 64, 70), Mat.Metal)
		deco(m, "AtmSlot", Vector3.new(1.6, 0.2, 0.2), base * CFrame.new(0, 2.5, -1.12), rgb(20, 20, 22), Mat.Metal)
		local top = P(m, "AtmTop", Vector3.new(3.8, 1.3, 2.6), base * CFrame.new(0, 7.6, 0), rgb(222, 178, 70), Mat.SmoothPlastic)
		sign(top, Enum.NormalId.Front, "БАНКОМАТ", rgb(20, 40, 30), rgb(222, 178, 70))
		light(s, 14, 0.8, rgb(150, 220, 255))
		local pr = Instance.new("ProximityPrompt")
		pr.ObjectText, pr.ActionText = "Банкомат", "Деньги"
		pr.MaxActivationDistance, pr.RequiresLineOfSight = 9, false
		pr.Parent = s
		table.insert(list, pr)
	end
	return list
end

function MF.cottages()
	local root = workspace:FindFirstChild("Cottages")
	if root then root:Destroy() end
	root = folder("Cottages", workspace)
	local list = {}
	for i = 1, #LOTS do
		list[i] = cottage(i, root)
		task.wait()
	end
	print("MapFeatures: коттеджей " .. #list)
	local okH, hall = pcall(cityHall, root)
	if not okH then warn("MapFeatures: мэрия не построилась: " .. tostring(hall)) end
	local okB, bank = pcall(bankHouse, root)
	if not okB then warn("MapFeatures: банк не построился: " .. tostring(bank)) end
	local okM, mup = pcall(mupHouse, root)
	if not okM then warn("MapFeatures: МУП не построился: " .. tostring(mup)) end
	local okA, machines = pcall(atms, root)
	if not okA then warn("MapFeatures: банкоматы: " .. tostring(machines)) end
	return list, okH and hall or nil, okB and bank or nil, okA and machines or {}, okM and mup or nil
end

---------------------------------------------------------------- БРУНО БАР: два этажа, внизу стойка, наверху зал с длинным столом
-- Стойка, дверь и очередь стоят там же, где в Макдоналдсе (те же координаты × 1.7 от MapO): смену и гостей ведёт OutbreakServer.
local BAR_IMAGE = "" -- номер своей картинки вывески после загрузки в Roblox: "rbxassetid://123"
local function buildBar(parent)
	local b = folder("BrunoBar", parent)
	local S = 1.7
	local O = Vector3.new(-1801.05, 0.65, 2633.8)
	local TOP = O.Y + 0.5 * S -- верх пола
	local YEL, DARK, TEAL, WOOD = rgb(244, 188, 4), rgb(27, 24, 36), rgb(15, 111, 136), rgb(120, 78, 46)
	local BRICK, FLOORC = rgb(150, 84, 62), rgb(96, 66, 44)
	local function X(x) return O.X + x * S end
	local function Z(z) return O.Z + z * S end
	-- коробка: границы по x и z в координатах плана, по высоте — студы от пола первого этажа
	local function B(name, x0, x1, h0, h1, z0, z1, col, mat, soft)
		local f = soft and deco or P
		return f(b, name, Vector3.new((x1 - x0) * S, h1 - h0, (z1 - z0) * S),
			CFrame.new(X((x0 + x1) / 2), TOP + (h0 + h1) / 2, Z((z0 + z1) / 2)), col, mat)
	end
	local X0, X1, Z0, Z1 = -268, -223.5, 64, 108
	local F2, ROOF = 17, 33 -- пол второго этажа, потолок
	local T = 0.5 -- толщина стен

	B("Floor", X0, X1, -1.6, 0, Z0, Z1, FLOORC, Mat.WoodPlanks)
	-- лестница вдоль стены z1: снизу от x -240 вверх к x -254; над ней проём
	local SX0, SX1, SZ = -254, -240, 103.6
	B("Floor2", X0, X1, F2 - 1, F2, Z0, SZ, FLOORC, Mat.WoodPlanks)
	B("Floor2", X0, SX0, F2 - 1, F2, SZ, Z1, FLOORC, Mat.WoodPlanks)
	B("Floor2", SX1, X1, F2 - 1, F2, SZ, Z1, FLOORC, Mat.WoodPlanks)
	local N = 17
	for i = 1, N do
		local w = (SX1 - SX0) / N
		B("Step", SX1 - i * w, SX1 - (i - 1) * w, i - 1.6, i, SZ + 0.2, Z1 - T, WOOD, Mat.Wood)
	end
	for _, r in ipairs({ { SX0, SX1, SZ - 0.15, SZ + 0.05 }, { SX1 - 0.1, SX1 + 0.1, SZ, Z1 - T } }) do
		B("Rail", r[1], r[2], F2, F2 + 3.2, r[3], r[4], DARK, Mat.Metal).Transparency = 0.35
		B("RailTop", r[1], r[2], F2 + 3.2, F2 + 3.6, r[3] - 0.05, r[4] + 0.05, YEL, Mat.Metal)
	end
	B("Roof", X0 - 0.6, X1 + 0.6, ROOF, ROOF + 1.2, Z0 - 0.6, Z1 + 0.6, DARK, Mat.Concrete)

	-- стены: кирпич снизу, стекло, жёлтый пояс
	local function wall(x0, x1, z0, z1, base)
		B("Wall", x0, x1, base, base + 3, z0, z1, BRICK, Mat.Brick)
		local g = B("Window", x0, x1, base + 3, base + 12.5, z0, z1, rgb(150, 200, 215), Mat.Glass)
		g.Transparency = 0.6
		B("Band", x0, x1, base + 12.5, base + 16, z0, z1, base > 1 and DARK or YEL, Mat.SmoothPlastic)
	end
	for _, base in ipairs({ 0, F2 }) do
		wall(X0, X0 + T, Z0, Z1, base)
		wall(X0 + T, X1 - T, Z0, Z0 + T, base)
		wall(X0 + T, X1 - T, Z1 - T, Z1, base)
	end
	wall(X1 - T, X1, Z0, 72.7, 0)
	wall(X1 - T, X1, 79.7, Z1, 0)
	B("Band", X1 - T, X1, 12.5, 16, 72.7, 79.7, YEL, Mat.SmoothPlastic)
	wall(X1 - T, X1, Z0, Z1, F2)
	B("Band", X0, X1, 16, F2 - 1 + 0.02, Z0, Z0 + T, DARK)
	for _, x in ipairs({ X0, -253, -238.5, X1 }) do
		for _, z in ipairs({ Z0, Z1 }) do B("Pillar", x - 0.5, x + 0.5, -1.6, ROOF, z - 0.5, z + 0.5, DARK, Mat.Concrete) end
	end
	for _, z in ipairs({ 72.4, 80, 94 }) do B("Pillar", X1 - 0.6, X1 + 0.3, -1.6, ROOF, z - 0.35, z + 0.35, DARK, Mat.Concrete) end
	B("Awning", X1, X1 + 4, 12.6, 13.2, 71.5, 81, TEAL, Mat.Fabric)
	B("Mat", X1, X1 + 3, -0.6, -0.15, 72.7, 79.7, DARK, Mat.Fabric)

	-- вывеска: жёлтый щит на фасаде и такой же в зале
	local function signBoard(x0, x1, h0, h1, z0, z1, face)
		local q = B("BarSign", x0, x1, h0, h1, z0, z1, YEL, Mat.SmoothPlastic)
		local g = Instance.new("SurfaceGui")
		g.Face = face
		g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		g.CanvasSize = Vector2.new(1000, 300)
		g.LightInfluence = 0.3
		g.Parent = q
		if BAR_IMAGE ~= "" then
			local im = Instance.new("ImageLabel")
			im.Size, im.BackgroundTransparency, im.Image, im.ScaleType = UDim2.fromScale(1, 1), 1, BAR_IMAGE, Enum.ScaleType.Fit
			im.Parent = g
			return q
		end
		local function box(px, py, w, h, col, round, par)
			local f = Instance.new("Frame")
			f.Position, f.Size, f.BackgroundColor3, f.BorderSizePixel = UDim2.fromOffset(px, py), UDim2.fromOffset(w, h), col, 0
			if round then
				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(0, round)
				c.Parent = f
			end
			f.Parent = par or g
			return f
		end
		local ring = box(55, 40, 220, 220, DARK, 110)
		local disc = box(14, 14, 192, 192, rgb(235, 225, 205), 96, ring)
		box(72, 70, 48, 104, TEAL, 12, disc) -- бутылка
		box(86, 24, 20, 56, TEAL, 5, disc)
		for i, t in ipairs({ { "BRUNO", DARK }, { "BAR", TEAL } }) do
			local l = Instance.new("TextLabel")
			l.Position, l.Size, l.BackgroundTransparency = UDim2.fromOffset(320, 22 + (i - 1) * 128), UDim2.fromOffset(640, 128), 1
			l.Font, l.TextScaled, l.TextColor3, l.Text = Enum.Font.Merriweather, true, t[2], t[1]
			pcall(function() l.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Heavy) end)
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Parent = g
		end
		return q
	end
	local s1 = signBoard(X1, X1 + 0.5, F2 + 3.4, F2 + 13.4, 76.2, 95.8, Enum.NormalId.Right)
	light(s1, 40, 1)
	signBoard(X0 + T, X0 + T + 0.2, F2 + 4, F2 + 12, 76, 92, Enum.NormalId.Right)
	signBoard(-246.1, -245.9, 10.6, 14.6, 81.7, 90.3, Enum.NormalId.Right)

	-- стойка и полки за ней
	B("Counter", -239.4, -236.4, 0, 4.4, 79.4, 93.4, WOOD, Mat.Wood)
	B("CounterTop", -239.6, -236.2, 4.4, 4.75, 79.2, 93.6, DARK, Mat.Marble)
	B("BackWall", -246.4, -246, 0, 16, 78, 94, DARK, Mat.Wood)
	local tints = { rgb(250, 210, 60), rgb(120, 200, 90), rgb(255, 140, 60), rgb(230, 90, 110), rgb(110, 60, 30) }
	for k = 0, 2 do
		local h = 3.4 + k * 2.4
		B("Shelf", -246, -245, h, h + 0.25, 79, 93, WOOD, Mat.Wood)
		for i = 0, 11 do
			local z = 79.8 + i * 1.12
			local c = tints[(i + k * 2) % #tints + 1]
			B("Bottle", -245.75, -245.25, h + 0.25, h + 1.35, z, z + 0.5, c, Mat.Glass, true)
			B("Bottle", -245.6, -245.4, h + 1.35, h + 1.85, z + 0.15, z + 0.35, c, Mat.Glass, true)
		end
	end
	for _, z in ipairs({ 82.6, 88.4 }) do -- краны с квасом
		B("Tap", -238.4, -238.1, 4.75, 6.4, z, z + 0.3, YEL, Mat.Metal)
		B("Tap", -238.9, -238.1, 6.2, 6.6, z, z + 0.3, YEL, Mat.Metal)
	end

	-- мебель
	local function chair(x, z, base, rot, col) -- сиденье смотрит по −Z своей рамки
		local cf = CFrame.new(X(x), TOP + base, Z(z)) * CFrame.Angles(0, rot, 0)
		local st = Instance.new("Seat")
		st.Name, st.Anchored, st.Size, st.CFrame = "Seat", true, Vector3.new(2.4, 0.5, 2.4), cf * CFrame.new(0, 1.9, 0)
		st.Color, st.Material = col or TEAL, Mat.Fabric
		st.Parent = b
		P(b, "ChairBack", Vector3.new(2.4, 3, 0.35), cf * CFrame.new(0, 3.6, 1.2), WOOD, Mat.Wood)
		P(b, "ChairLeg", Vector3.new(1.4, 1.65, 1.4), cf * CFrame.new(0, 0.82, 0), DARK, Mat.Metal)
	end
	local function mug(x, z, base)
		B("Mug", x - 0.25, x + 0.25, base, base + 0.95, z - 0.25, z + 0.25, rgb(120, 62, 24), Mat.Glass, true)
		B("Foam", x - 0.28, x + 0.28, base + 0.95, base + 1.2, z - 0.28, z + 0.28, rgb(250, 244, 228), nil, true)
	end
	local function table4(x, z, along) -- столик на двоих–четверых
		B("TableTop", x - 1.3, x + 1.3, 3, 3.35, z - 1.3, z + 1.3, WOOD, Mat.Wood)
		B("TableLeg", x - 0.25, x + 0.25, 0, 3, z - 0.25, z + 0.25, DARK, Mat.Metal)
		mug(x - 0.4, z + 0.5, 3.35)
		if along then
			chair(x, z - 2.4, 0, math.pi)
			chair(x, z + 2.4, 0, 0)
		else
			chair(x - 2.4, z, 0, -math.pi / 2)
			chair(x + 2.4, z, 0, math.pi / 2)
		end
	end
	for _, z in ipairs({ 86.5, 94.5, 101.5 }) do table4(-226, z, true) end
	table4(-226, 67.8, true)
	for _, p in ipairs({ { -263, 69 }, { -254, 69 }, { -263, 78 }, { -253, 78 }, { -263, 87 }, { -253, 87 }, { -263, 96 }, { -253, 96 } }) do table4(p[1], p[2]) end

	-- второй этаж: стол на 16 человек — по семь с боков и по одному с торцов
	local CXt, CZt = -246, 84
	local half = 10.2
	B("BigTable", CXt - 2, CXt + 2, F2 + 2.9, F2 + 3.35, CZt - half, CZt + half, WOOD, Mat.Wood)
	B("Runner", CXt - 0.7, CXt + 0.7, F2 + 3.35, F2 + 3.4, CZt - half, CZt + half, YEL, Mat.Fabric, true)
	for _, z in ipairs({ -8, 0, 8 }) do B("TableLeg", CXt - 1.4, CXt + 1.4, F2, F2 + 2.9, CZt + z - 0.3, CZt + z + 0.3, DARK, Mat.Wood) end
	B("Carpet", CXt - 6.5, CXt + 6.5, F2, F2 + 0.06, CZt - 14, CZt + 14, rgb(130, 34, 40), Mat.Fabric, true)
	for i = -3, 3 do
		local z = CZt + i * 2.8
		chair(CXt - 3, z, F2, -math.pi / 2)
		chair(CXt + 3, z, F2, math.pi / 2)
		for _, s in ipairs({ -1, 1 }) do
			B("Plate", CXt + s * 1.35 - 0.45, CXt + s * 1.35 + 0.45, F2 + 3.35, F2 + 3.45, z - 0.45, z + 0.45, C_WHITE, nil, true)
			mug(CXt + s * 1.1, z + 0.85, F2 + 3.35)
		end
	end
	chair(CXt, CZt - half - 1.2, F2, math.pi, YEL)
	chair(CXt, CZt + half + 1.2, F2, 0, YEL)
	for _, s in ipairs({ -1, 0, 1 }) do -- люстры
		local z = CZt + s * 8
		B("LampRod", CXt - 0.1, CXt + 0.1, F2 + 12, ROOF, z - 0.1, z + 0.1, DARK, Mat.Metal, true)
		light(B("Lamp", CXt - 1, CXt + 1, F2 + 11.4, F2 + 12, z - 1, z + 1, rgb(255, 232, 180), Mat.Neon, true), 34, 1.1)
	end
	for _, p in ipairs({ { -230, 70 }, { -230, 98 }, { -262, 70 }, { -262, 99 } }) do -- пальмы в кадках по углам зала
		B("Pot", p[1] - 0.9, p[1] + 0.9, F2, F2 + 2, p[2] - 0.9, p[2] + 0.9, TEAL, Mat.SmoothPlastic)
		deco(b, "Plant", Vector3.new(4.4, 4.4, 4.4), CFrame.new(X(p[1]), TOP + F2 + 4, Z(p[2])), rgb(62, 120, 54), Mat.Grass).Shape = Enum.PartType.Ball
	end
	for _, p in ipairs({ { -231, 70 }, { -231, 99 }, { -242.5, 86 }, { -258, 74 }, { -258, 92 }, { -247, 101 } }) do
		light(B("Lamp", p[1] - 0.8, p[1] + 0.8, 15.5, 16, p[2] - 0.8, p[2] + 0.8, rgb(255, 236, 200), Mat.Neon, true), 34, 0.9)
	end
	local up = B("UpSign", -239.9, -239.7, 5.5, 8, 103.9, 107.2, TEAL)
	up.CanCollide = false
	sign(up, Enum.NormalId.Right, "ЗАЛ ▲", C_WHITE, TEAL)
	local far = Instance.new("BillboardGui") -- видно издалека, вблизи пропадает само: есть вывеска
	far.Size, far.StudsOffsetWorldSpace, far.MaxDistance = UDim2.fromOffset(170, 34), Vector3.new(0, 24, 0), 900
	far.Parent = s1
	local fl = Instance.new("TextLabel")
	fl.Size, fl.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	fl.Font, fl.TextScaled, fl.TextColor3, fl.TextStrokeTransparency, fl.Text = Enum.Font.GothamBlack, true, YEL, 0.2, "BRUNO BAR"
	fl.Parent = far
	b:SetAttribute("MapO", O)
	b:SetAttribute("MapS", S)
	print("MapFeatures: Бруно Бар построен, мест за большим столом 16")
	return b
end

---------------------------------------------------------------- ЦЕНТРАЛЬНАЯ ПЛОЩАДЬ: напротив мэрии, через улицу
-- западная половина — плитка, фонтан и флаги Сербии напротив входа в мэрию; восточная — небольшой парк со скамейками
local SQUARE = { 6, 5 }
local function centralSquare(blk, bx, bz, bw, bd)
	local x0, x1, z0, z1 = bx - bw / 2, bx + bw / 2, bz - bd / 2, bz + bd / 2
	P(blk, "Plaza", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), rgb(205, 196, 178), Mat.Pavement)
	-- узор плитки: светлые полосы крестом от фонтана
	local fx = x0 + bw * 0.3
	deco(blk, "PlazaBand", Vector3.new(bw * 0.6, 0.06, 4), CFrame.new(x0 + bw * 0.3, 0.93, bz), rgb(228, 222, 206), Mat.Marble)
	deco(blk, "PlazaBand", Vector3.new(4, 0.06, bd - 6), CFrame.new(fx, 0.93, bz), rgb(228, 222, 206), Mat.Marble)
	-- фонтан
	P(blk, "FountainBasin", Vector3.new(2, 30, 30), CFrame.new(fx, 1.4, bz) * CFrame.Angles(0, 0, math.pi / 2), rgb(190, 186, 178), Mat.Marble,
		{ Shape = Enum.PartType.Cylinder })
	deco(blk, "FountainWater", Vector3.new(0.4, 26, 26), CFrame.new(fx, 2.3, bz) * CFrame.Angles(0, 0, math.pi / 2), rgb(70, 150, 200), Mat.Glass)
		.Shape = Enum.PartType.Cylinder
	P(blk, "FountainColumn", Vector3.new(3, 9, 3), CFrame.new(fx, 5.5, bz), rgb(220, 216, 208), Mat.Marble)
	P(blk, "FountainBowl", Vector3.new(1, 9, 9), CFrame.new(fx, 10.3, bz) * CFrame.Angles(0, 0, math.pi / 2), rgb(220, 216, 208), Mat.Marble,
		{ Shape = Enum.PartType.Cylinder })
	local jet = deco(blk, "FountainJet", Vector3.new(1, 1, 1), CFrame.new(fx, 11, bz), rgb(120, 190, 230), Mat.Glass)
	jet.Transparency = 1
	local spray = Instance.new("ParticleEmitter")
	spray.Rate, spray.Lifetime, spray.Speed = 60, NumberRange.new(1.2, 1.6), NumberRange.new(10, 14)
	spray.SpreadAngle, spray.Acceleration = Vector2.new(18, 18), Vector3.new(0, -24, 0)
	spray.Size, spray.Color = NumberSequence.new(0.35), ColorSequence.new(rgb(170, 215, 245))
	spray.Transparency = NumberSequence.new(0.3)
	spray.Parent = jet
	-- флаги Сербии у края площади, напротив входа в мэрию: красный, синий, белый
	for _, s in ipairs({ -1, 1 }) do
		local px, pz = x0 + 7, bz + s * 16
		P(blk, "FlagPole", Vector3.new(0.5, 22, 0.5), CFrame.new(px, 0.9 + 11, pz), rgb(200, 200, 205), Mat.Metal)
		for k, c in ipairs({ rgb(198, 54, 60), rgb(12, 64, 118), rgb(245, 245, 245) }) do
			deco(blk, "Flag", Vector3.new(0.15, 1.6, 7), CFrame.new(px, 0.9 + 21.2 - k * 1.6, pz - s * 3.8), c, Mat.Fabric)
		end
	end
	local plaque = P(blk, "SquareSign", Vector3.new(0.6, 3, 12), CFrame.new(x0 + 4, 0.9 + 1.5, bz), rgb(38, 84, 150), Mat.SmoothPlastic)
	sign(plaque, Enum.NormalId.Left, "ЦЕНТРАЛЬНАЯ ПЛОЩАДЬ", C_WHITE, rgb(38, 84, 150))
	-- парк: газон чуть выше плитки, дорожки крестом, деревья, скамейки, фонари
	local px0 = bx + 4
	local pw, pcx = x1 - 4 - px0, (px0 + x1 - 4) / 2
	P(blk, "Park", Vector3.new(pw, 1.0, bd - 8), CFrame.new(pcx, 0.5, bz), rgb(96, 150, 70), Mat.Grass)
	P(blk, "ParkPath", Vector3.new(pw, 1.05, 5), CFrame.new(pcx, 0.52, bz), rgb(205, 190, 150), Mat.Ground)
	P(blk, "ParkPath", Vector3.new(5, 1.06, bd - 8), CFrame.new(pcx, 0.53, bz), rgb(205, 190, 150), Mat.Ground)
	for _, q in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do -- в каждом углу газона по два дерева
		for k = 0, 1 do
			local tx = pcx + q[1] * (pw / 4 + (k == 0 and -4 or 6))
			local tz = bz + q[2] * ((bd - 8) / 4 + (k == 0 and 6 or -5))
			tree(blk, Vector3.new(tx, 1.0, tz), 0.9 + k * 0.25)
		end
	end
	local function bench(x, z, face) -- face: 1 — смотрит на +z, −1 — на −z
		P(blk, "Bench", Vector3.new(6, 0.4, 2), CFrame.new(x, 2.6, z), rgb(150, 104, 66), Mat.Wood)
		P(blk, "BenchBack", Vector3.new(6, 2.2, 0.4), CFrame.new(x, 3.8, z - face * 1.1), rgb(150, 104, 66), Mat.Wood)
		for _, o in ipairs({ -2.4, 2.4 }) do P(blk, "BenchLeg", Vector3.new(0.4, 1.6, 1.6), CFrame.new(x + o, 1.8, z), rgb(60, 62, 68), Mat.Metal) end
		local seat = Instance.new("Seat")
		seat.Name, seat.Anchored, seat.Size, seat.Transparency = "Seat", true, Vector3.new(5, 0.3, 1.6), 1
		seat.CFrame = CFrame.new(x, 2.95, z) * CFrame.Angles(0, face > 0 and math.pi or 0, 0)
		seat.Parent = blk
	end
	for _, o in ipairs({ -pw / 4, pw / 4 }) do
		bench(pcx + o, bz - 4.5, 1)
		bench(pcx + o, bz + 4.5, -1)
	end
	for _, q in ipairs({ { x0 + 3, z0 + 3 }, { x0 + 3, z1 - 3 }, { bx, z0 + 3 }, { bx, z1 - 3 }, { x1 - 3, z0 + 3 }, { x1 - 3, z1 - 3 } }) do
		lamp(blk, Vector3.new(q[1], 0.9, q[2]), Vector3.new(q[2] < bz and 0 or 0, 0, q[2] < bz and 1 or -1), 14)
	end
end

---------------------------------------------------------------- ГОРОД
---------------------------------------------------------------- ПРОДУКТОВЫЙ МАГАЗИН (квартал южнее площади)
-- Как в супермаркете: товар с полки — в корзину, платишь на кассе у выхода. За кассой бот-кассир,
-- а может встать игрок: он пробивает покупки и получает 15% с каждой. Вышел с неоплаченным — товар вернулся на полку.
-- Деньги и выдача — только на сервере, через ShopService.checkout.
local GROCERY = { 6, 4 }
local GROCERY_GOODS = {
	shelf = { "bread", "burek", "chocolate" },               -- у задней стены
	fruit = { "apple", "banana" },                            -- островок в середине
	fridge = { "milk", "juice", "water", "cheese", "sausage" }, -- холодильники у восточной стены
}
local function grocery(blk, bx, bz, bw, bd)
	P(blk, "Sidewalk", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), C_CONC, Mat.Pavement)
	local m = folder("Grocery", blk)
	local G = 0.9 -- уровень пола
	local W2, BZ, FZ, H = 30, bz - 22, bz + 18, 14 -- полуширина, задняя и передняя стены (фасад на север, к площади), высота
	local x0, x1 = bx - W2, bx + W2
	local WALL, TRIM, GREEN = rgb(236, 232, 222), rgb(44, 46, 54), rgb(40, 140, 80)
	local function box(name, a0, a1, h0, h1, c0, c1, col, mat, soft)
		return (soft and deco or P)(m, name, Vector3.new(a1 - a0, h1 - h0, c1 - c0),
			CFrame.new((a0 + a1) / 2, G + (h0 + h1) / 2, (c0 + c1) / 2), col, mat)
	end
	box("Floor", x0, x1, -0.05, 0.1, BZ, FZ, rgb(226, 226, 220), Mat.Marble)
	box("Wall", x0, x1, 0, H, BZ - 1, BZ, WALL, Mat.Concrete)
	box("Wall", x0 - 1, x0, 0, H, BZ - 1, FZ + 1, WALL, Mat.Concrete)
	box("Wall", x1, x1 + 1, 0, H, BZ - 1, FZ + 1, WALL, Mat.Concrete)
	-- фасад: стеклянные витрины и широкий проём посередине
	local D = 8 -- полуширина входа
	for _, a in ipairs({ { x0, bx - D }, { bx + D, x1 } }) do
		box("Base", a[1], a[2], 0, 1.4, FZ, FZ + 1, TRIM, Mat.Concrete)
		local g = box("Window", a[1], a[2], 1.4, 9, FZ + 0.3, FZ + 0.7, rgb(170, 210, 230), Mat.Glass)
		g.Transparency = 0.55
	end
	box("Lintel", x0, x1, 9, H, FZ, FZ + 1, WALL, Mat.Concrete)
	box("Roof", x0 - 2, x1 + 2, H, H + 1, BZ - 2, FZ + 2, rgb(80, 82, 86))
	local fascia = box("Fascia", bx - 22, bx + 22, H - 4.6, H - 0.6, FZ + 1, FZ + 1.4, GREEN)
	sign(fascia, Enum.NormalId.Back, "ПРОДУКТЫ · PRODAVNICA", C_WHITE, GREEN)
	local awn = box("Awning", bx - D - 1, bx + D + 1, 9.2, 9.6, FZ + 1, FZ + 6, GREEN, Mat.SmoothPlastic)
	light(awn, 26, 1.1)
	-- свет внутри
	for x = bx - 18, bx + 18, 18 do
		for z = BZ + 8, FZ - 8, 14 do
			local l = box("CeilingLight", x - 3, x + 3, H - 0.4, H - 0.1, z - 0.6, z + 0.6, rgb(255, 252, 240), Mat.Neon, true)
			light(l, 30, 1.2)
		end
	end
	local spots = {} -- { id, cf товара }
	-- задняя стена: стеллаж с хлебом, бурекам и шоколадом
	box("Shelf", bx - 16, bx + 16, 0, 3.2, BZ, BZ + 3.4, rgb(150, 104, 66), Mat.Wood)
	box("ShelfBack", bx - 16, bx + 16, 3.2, 8, BZ, BZ + 0.6, rgb(150, 104, 66), Mat.Wood)
	box("ShelfBoard", bx - 16, bx + 16, 5.6, 5.9, BZ, BZ + 2.4, rgb(150, 104, 66), Mat.Wood)
	local bake = box("ShelfSign", bx - 8, bx + 8, 8.4, 10.4, BZ + 0.1, BZ + 0.5, rgb(196, 140, 70))
	sign(bake, Enum.NormalId.Back, "ХЛЕБ · HLEB", C_WHITE, rgb(196, 140, 70))
	for k, id in ipairs(GROCERY_GOODS.shelf) do
		spots[#spots + 1] = { id, CFrame.new(bx + (k - 2) * 8, G + 3.2, BZ + 2) }
	end
	-- островок с фруктами
	box("FruitTable", bx - 6, bx + 6, 0, 3, bz - 4, bz + 2, rgb(150, 104, 66), Mat.Wood)
	box("FruitCrate", bx - 5.5, bx - 0.5, 3, 3.4, bz - 3.5, bz + 1.5, rgb(190, 150, 90), Mat.WoodPlanks)
	box("FruitCrate", bx + 0.5, bx + 5.5, 3, 3.4, bz - 3.5, bz + 1.5, rgb(190, 150, 90), Mat.WoodPlanks)
	local fs = box("FruitSign", bx - 4, bx + 4, 6, 7.6, bz - 1.2, bz - 0.8, rgb(60, 130, 78))
	sign(fs, Enum.NormalId.Back, "ФРУКТЫ · VOĆE", C_WHITE, rgb(60, 130, 78))
	box("FruitSignPost", bx - 0.2, bx + 0.2, 3.4, 6, bz - 1.2, bz - 0.8, TRIM, Mat.Metal)
	spots[#spots + 1] = { GROCERY_GOODS.fruit[1], CFrame.new(bx - 3, G + 3.4, bz - 1) }
	spots[#spots + 1] = { GROCERY_GOODS.fruit[2], CFrame.new(bx + 3, G + 3.4, bz - 1) }
	-- холодильники вдоль восточной стены, открытые спереди (смотрят на запад)
	local FX = x1 - 3.5
	box("Fridge", FX - 0.5, x1, 0, 9, BZ + 4, FZ - 6, rgb(210, 220, 228), Mat.Metal)
	box("FridgeShelf", FX - 1.5, FX - 0.5, 0, 3, BZ + 4, FZ - 6, rgb(210, 220, 228), Mat.Metal)
	local cold = box("FridgeGlow", FX - 0.6, FX - 0.4, 5, 8.6, BZ + 4.5, FZ - 6.5, rgb(140, 200, 255), Mat.Neon, true)
	cold.Transparency = 0.5
	light(cold, 14, 0.8, rgb(170, 215, 255))
	local fsign = box("FridgeSign", FX - 0.7, FX - 0.5, 9.4, 11.4, BZ + 8, FZ - 10, rgb(40, 110, 200))
	sign(fsign, Enum.NormalId.Left, "МОЛОЧКА · ХОЛОДНОЕ", C_WHITE, rgb(40, 110, 200))
	for k, id in ipairs(GROCERY_GOODS.fridge) do
		spots[#spots + 1] = { id, CFrame.new(FX - 1, G + 3, BZ + 2 + k * 5.6) }
	end
	-- касса слева от входа: кассир со стороны витрины (север), покупатель подходит из зала (юг)
	local KX0, KX1, KZ0, KZ1 = bx - 22, bx - 11, FZ - 11, FZ - 8.6
	box("Checkout", KX0, KX1, 0, 3.4, KZ0, KZ1, TRIM, Mat.Metal)
	box("CheckoutTop", KX0 - 0.2, KX1 + 0.2, 3.4, 3.7, KZ0 - 0.2, KZ1 + 0.2, rgb(60, 130, 78), Mat.SmoothPlastic)
	box("Belt", KX0 + 0.5, KX1 - 3, 3.7, 3.8, KZ0 + 0.4, KZ1 - 0.4, rgb(30, 30, 34), Mat.Rubber, true)
	local scanner = box("Scanner", KX1 - 2.6, KX1 - 0.6, 3.7, 4.6, KZ0 + 0.6, KZ1 - 0.6, rgb(200, 40, 40), Mat.Glass, true)
	light(scanner, 5, 0.6, rgb(255, 80, 80))
	local ks = box("CheckoutSign", KX0 + 1.5, KX1 - 1.5, 8, 10, KZ0 + 1, KZ0 + 1.4, rgb(60, 130, 78))
	sign(ks, Enum.NormalId.Front, "КАССА · KASA", C_WHITE, rgb(60, 130, 78))
	box("CheckoutSignRod", (KX0 + KX1) / 2 - 0.15, (KX0 + KX1) / 2 + 0.15, 10, H, KZ0 + 1.1, KZ0 + 1.3, TRIM, Mat.Metal, true)
	local payPart = box("PayHere", KX0 + 3, KX1 - 3, 3.8, 4.8, KZ0 - 1.2, KZ0 - 0.2, C_WHITE, nil, true)
	payPart.Transparency = 1
	local staffPart = box("StaffHere", KX0 + 3, KX1 - 3, 3.8, 4.8, KZ1 + 0.2, KZ1 + 1.2, C_WHITE, nil, true)
	staffPart.Transparency = 1
	local seat = CFrame.lookAt(Vector3.new((KX0 + KX1) / 2, G + 3, KZ1 + 2.2), Vector3.new((KX0 + KX1) / 2, G + 3, KZ0)) -- где стоит кассир
	local inside = { x0 - 1, x1 + 1, BZ - 1, FZ + 1.5 } -- зал магазина: вышел за него с корзиной — товар на полку
	-- товары на полках и кнопки покупки
	local anchors = {}
	for _, s in ipairs(spots) do
		local ok, model = pcall(function()
			local CatalogMod = require(game:GetService("ReplicatedStorage"):WaitForChild("ShopCatalog", 30))
			return CatalogMod.build(s[1], s[2])
		end)
		if ok and model then model.Parent = m end
		local a = deco(m, "GroceryItem_" .. s[1], Vector3.new(2, 2, 2), s[2] * CFrame.new(0, 1, 0), C_WHITE)
		a.Transparency = 1
		anchors[#anchors + 1] = { s[1], a }
	end
	task.spawn(function()
		local ok, Shop = pcall(function()
			return require(game:GetService("ServerScriptService"):WaitForChild("ShopService", 60))
		end)
		if not ok or not Shop then warn("MapFeatures: продуктовый без ShopService") return end
		local Players = game:GetService("Players")
		local Catalog = Shop.Catalog
		local SHOP, CART_MAX, WAGE, SELF_SEC = "grocery", 20, 0.15, 15
		local carts = {}         -- [игрок] = { items = { [id] = штук }, n, total }
		local cashier, bot = nil, nil
		local queue, queueAt = {}, {}
		local function rootOf(p)
			local ch = p.Character
			local h = ch and ch:FindFirstChildOfClass("Humanoid")
			return h and h.Health > 0 and ch:FindFirstChild("HumanoidRootPart") or nil
		end
		local function prompt(part, action, obj, key, pad, dist)
			local pr = Instance.new("ProximityPrompt")
			pr.ActionText, pr.ObjectText = action, obj
			pr.MaxActivationDistance, pr.RequiresLineOfSight = dist or 6, false
			if key then pr.KeyboardKeyCode = key end
			if pad then pr.GamepadKeyCode = pad end
			pr.Parent = part
			return pr
		end
		-- кассир-бот: простая фигура в зелёной форме
		local function makeBot()
			local okB, model = pcall(function()
				local d = Instance.new("HumanoidDescription")
				local skin = rgb(234, 190, 150)
				d.HeadColor, d.LeftArmColor, d.RightArmColor = skin, skin, skin
				d.TorsoColor = rgb(40, 140, 80)
				d.LeftLegColor, d.RightLegColor = rgb(44, 46, 54), rgb(44, 46, 54)
				return Players:CreateHumanoidModelFromDescription(d, Enum.HumanoidRigType.R15)
			end)
			if not okB or not model then return nil end
			model.Name = "Кассир"
			local h = model:FindFirstChildOfClass("Humanoid")
			if h then h.DisplayName, h.NameDisplayDistance = "Кассир", 30 end
			for _, q in ipairs(model:GetDescendants()) do
				if q:IsA("BasePart") then q.Anchored = true end
			end
			model:PivotTo(seat)
			model.Parent = m
			return model
		end
		bot = makeBot()
		local function say(p, t) if p and p.Parent then Shop.say(p, t) end end
		local function nearCounter(p, d)
			local r = rootOf(p)
			return r and (r.Position - payPart.Position).Magnitude < (d or 14)
		end
		local function serve(p, by)
			local c = carts[p]
			if not c or c.n == 0 then say(p, "Корзина пуста — возьми товар с полки") return end
			local okC, res = Shop.checkout(p, c.items, SHOP)
			if not okC then say(p, "Касса: " .. tostring(res)) return end
			carts[p] = nil
			say(p, ("Оплачено $%d. Hvala! Покупки в «Моих вещах»"):format(res))
			if by and by ~= p and by.Parent then
				local wage = math.max(2, math.floor(res * WAGE))
				Shop.pay(by, wage)
				say(by, ("Пробил покупку: %s, $%d. Твои $%d"):format(p.DisplayName, res, wage))
			end
		end
		local function endShift(text)
			local was = cashier
			cashier = nil
			if bot then bot.Parent = m else bot = makeBot() end
			if was then say(was, text or "Смена на кассе окончена") end
			for _, q in ipairs(queue) do task.spawn(serve, q) end -- кто ждал — оплачивают у бота
			table.clear(queue)
			table.clear(queueAt)
		end
		-- полки: только в корзину, без оплаты
		for _, a in ipairs(anchors) do
			local id = a[1]
			local it = Catalog.get(id)
			if it then
				local pr = prompt(a[2], "В корзину", ("%s · $%d"):format(it.name, it.price), nil, nil, 5)
				pr:SetAttribute("ShopItem", id)
				pr.Triggered:Connect(function(p)
					local c = carts[p] or { items = {}, n = 0, total = 0 }
					if c.n >= CART_MAX then say(p, "Корзина полная. Оплати на кассе у выхода") return end
					c.items[id] = (c.items[id] or 0) + 1
					c.n += 1
					c.total += it.price
					carts[p] = c
					Shop.cart(p, it.name, ("Всего %d шт. на $%d. Касса у выхода"):format(c.n, c.total))
					say(p, ("%s — в корзине. Всего %d шт. на $%d. Касса у выхода"):format(it.name, c.n, c.total))
				end)
			end
		end
		-- покупатель у кассы
		local payPr = prompt(payPart, "Оплатить корзину", "Касса", Enum.KeyCode.E, Enum.KeyCode.ButtonX, 7)
		payPr.Triggered:Connect(function(p)
			local c = carts[p]
			if not c or c.n == 0 then say(p, "Корзина пуста — возьми товар с полки") return end
			if cashier and cashier.Parent and cashier ~= p then
				if not table.find(queue, p) then
					table.insert(queue, p)
					queueAt[p] = os.clock()
				end
				say(p, ("К оплате $%d. Кассир %s сейчас пробьёт"):format(c.total, cashier.DisplayName))
				say(cashier, ("На кассе %s: $%d. Жми «Пробить»"):format(p.DisplayName, c.total))
				return
			end
			serve(p)
		end)
		-- место кассира: встать / уйти и «пробить»
		local staffPr = prompt(staffPart, "Встать за кассу", "Работа: кассир (15% с покупки)", Enum.KeyCode.F, Enum.KeyCode.ButtonY, 6)
		staffPr.HoldDuration = 0.8
		local scanPr = prompt(staffPart, "Пробить", "Касса", Enum.KeyCode.E, Enum.KeyCode.ButtonX, 6)
		scanPr.Enabled = false
		staffPr.Triggered:Connect(function(p)
			if cashier == p then endShift() return end
			if cashier and cashier.Parent then say(p, "За кассой уже " .. cashier.DisplayName) return end
			local r = rootOf(p)
			if not r then return end
			cashier = p
			if bot then bot.Parent = nil end
			p.Character:PivotTo(seat)
			say(p, "Ты на кассе! Покупатель подойдёт — жми «Пробить». 15% с каждой покупки твои. Уйти — F / Y")
		end)
		scanPr.Triggered:Connect(function(p)
			if p ~= cashier then return end
			local q = table.remove(queue, 1)
			if not q then return end
			queueAt[q] = nil
			if q.Parent and nearCounter(q) then serve(q, p) else say(p, "Покупатель ушёл от кассы") end
		end)
		Players.PlayerRemoving:Connect(function(p)
			carts[p] = nil
			local i = table.find(queue, p)
			if i then table.remove(queue, i) end
			queueAt[p] = nil
			if p == cashier then task.defer(endShift) end
		end)
		while true do
			task.wait(0.5)
			if cashier then
				local r = rootOf(cashier)
				if not cashier.Parent or not r or (r.Position - seat.Position).Magnitude > 9 then endShift("Ты отошёл от кассы — смена окончена") end
			end
			for i = #queue, 1, -1 do -- кассир не успел за 15 секунд — касса самообслуживания
				local q = queue[i]
				if not q.Parent or not carts[q] then
					table.remove(queue, i)
					queueAt[q] = nil
				elseif os.clock() - (queueAt[q] or 0) > SELF_SEC then
					table.remove(queue, i)
					queueAt[q] = nil
					if nearCounter(q) then
						say(q, "Касса самообслуживания")
						serve(q)
					end
				end
			end
			for p, c in pairs(carts) do -- ушёл из магазина с неоплаченным
				local r = p.Parent and rootOf(p)
				local pos = r and r.Position
				if not pos or pos.X < inside[1] or pos.X > inside[2] or pos.Z < inside[3] or pos.Z > inside[4] then
					carts[p] = nil
					if c.n > 0 then say(p, "Неоплаченный товар вернулся на полку. Платить — на кассе у выхода") end
				end
			end
			staffPr.ActionText = cashier and "Уйти с кассы" or "Встать за кассу"
			staffPr.ObjectText = cashier and ("Кассир: " .. cashier.DisplayName) or "Работа: кассир (15% с покупки)"
			local q = queue[1]
			scanPr.Enabled = cashier ~= nil and q ~= nil
			scanPr.ActionText = q and carts[q] and ("Пробить: %s · $%d"):format(q.DisplayName, carts[q].total) or "Пробить"
			payPr.ObjectText = cashier and ("Касса · кассир " .. cashier.DisplayName) or "Касса"
		end
	end)
end

local function buildCity(root)
	local old = workspace:FindFirstChild("City")
	if old then old:Destroy() end
	local m = folder("City", workspace)
	local rng = Random.new(2026)
	local X0, X1, Z0, Z1 = -3350, -2150, 2150, 3560
	local CX, CZ = -2750, 2855
	local xs, zs = {}, {}
	for x = X0, X1, 150 do xs[#xs + 1] = x end
	local nz = 10
	for i = 0, nz do zs[#zs + 1] = Z0 + (Z1 - Z0) * i / nz end
	local function sw(v, c) return (abs(v - c) < 1) and 40 or 22 end -- ширина улицы (бульвары шире)
	local streets = folder("Streets", m)
	-- улицы
	-- улицы выше травы: газон города и площадка аэропорта их иначе закапывают
	local SY, SH, SL = 1.55, 1.5, 16 -- центр, толщина, длина ската; верх = 2.3
	local function clearRoad(x, y, z, sx, sz)
		Terrain:FillBlock(CFrame.new(x, y + 4, z), Vector3.new(sx, 8, sz), Enum.Material.Air)
	end
	local function shoulderNS(x, w, len, midZ, y)
		for _, s in ipairs({ -1, 1 }) do
			W(streets, "Shoulder", Vector3.new(len, SH, SL),
				CFrame.new(x + s * (w / 2 + SL / 2), y, midZ) * CFrame.Angles(0, s > 0 and -math.pi / 2 or math.pi / 2, 0),
				C_ASPH, Mat.Asphalt)
		end
	end
	local function shoulderEW(z, w, len, midX, y)
		for _, s in ipairs({ -1, 1 }) do
			W(streets, "Shoulder", Vector3.new(len, SH, SL),
				CFrame.new(midX, y, z + s * (w / 2 + SL / 2)) * CFrame.Angles(0, s > 0 and math.pi or 0, 0),
				C_ASPH, Mat.Asphalt)
		end
	end
	for _, x in ipairs(xs) do
		local w = sw(x, CX)
		local len = Z1 - Z0 + 40
		local midZ = (Z0 + Z1) / 2
		clearRoad(x, SY, midZ, w + SL * 2 + 6, len)
		P(streets, "Street", Vector3.new(w, SH, len), CFrame.new(x, SY, midZ), C_ASPH, Mat.Asphalt)
		shoulderNS(x, w, len, midZ, SY)
		deco(streets, "StreetEdge", Vector3.new(0.45, 0.06, len), CFrame.new(x - w / 2 + 1.4, SY + SH / 2 + 0.04, midZ), C_LINE)
		deco(streets, "StreetEdge", Vector3.new(0.45, 0.06, len), CFrame.new(x + w / 2 - 1.4, SY + SH / 2 + 0.04, midZ), C_LINE)
		if w > 30 then -- бульвар: двойная сплошная. Деревья раньше росли из травы под асфальтом — их больше нет
			for _, o in ipairs({ -0.7, 0.7 }) do
				deco(streets, "MedianLine", Vector3.new(0.35, 0.06, len), CFrame.new(x + o, SY + SH / 2 + 0.04, midZ), C_YEL)
			end
		else
			for z = Z0 + 10, Z1 - 10, 30 do deco(streets, "StreetDash", Vector3.new(0.5, 0.06, 12), CFrame.new(x, SY + SH / 2 + 0.04, z), C_LINE) end
		end
	end
	for _, z in ipairs(zs) do
		local w = sw(z, zs[6])
		local len = X1 - X0 + 40
		local midX = (X0 + X1) / 2
		clearRoad(midX, SY, z, len, w + SL * 2 + 6)
		P(streets, "Street", Vector3.new(len, SH, w), CFrame.new(midX, SY, z), C_ASPH, Mat.Asphalt)
		shoulderEW(z, w, len, midX, SY)
		deco(streets, "StreetEdge", Vector3.new(len, 0.06, 0.45), CFrame.new(midX, SY + SH / 2 + 0.04, z - w / 2 + 1.4), C_LINE)
		deco(streets, "StreetEdge", Vector3.new(len, 0.06, 0.45), CFrame.new(midX, SY + SH / 2 + 0.04, z + w / 2 - 1.4), C_LINE)
		if w > 30 then
			for _, o in ipairs({ -0.7, 0.7 }) do
				deco(streets, "MedianLine", Vector3.new(len, 0.06, 0.35), CFrame.new(midX, SY + SH / 2 + 0.04, z + o), C_YEL)
			end
		end
	end
	-- с северной трассы в город и от города к ангару аэропорта (рампa вверх на перрон)
	clearRoad(-2300, SY, 2005, 22 + SL * 2, 280)
	P(streets, "Street", Vector3.new(24, SH, 280), CFrame.new(-2300, SY, 1990), C_ASPH, Mat.Asphalt)
	shoulderNS(-2300, 24, 280, 1990, SY)
	Terrain:FillBlock(CFrame.new(-2055, 6, 2855), Vector3.new(240, 10, 56), Enum.Material.Air)
	-- второй въезд с трассы: прямо на улицу с коттеджами и баром.
	-- Трасса здесь идёт по холмам, её высоту меряем лучом и ведём к улице один ровный пологий съезд
	do
		local x, zA, zB, top = -2150, 1912, 2130, SY + SH / 2
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { workspace:FindFirstChild("Roads") or workspace.Terrain }
		local hit = workspace:Raycast(Vector3.new(x, 400, 1902), Vector3.new(0, -600, 0), rp)
		local yA = hit and hit.Position.Y or 1.2 -- верх асфальта трассы
		local A, B = Vector3.new(x, yA, zA - 2), Vector3.new(x, top, zB)
		local len = (B - A).Magnitude
		local cf = CFrame.lookAt((A + B) / 2, B) * CFrame.new(0, -SH / 2, 0)
		local N = 12 -- земля: насыпь под съездом и пусто над ним, кусками вдоль уклона
		for pass = 1, 2 do -- сейчас и ещё раз, когда горы уже построены
			for k = 0, N - 1 do
				local t = (k + 0.5) / N
				local p = A:Lerp(B, t)
				local seg = (zB - zA + 2) / N + 2
				local air = { CFrame.new(x, p.Y + 20, p.Z), Vector3.new(24 + SL * 2 + 10, 40, seg) }
				if pass == 1 then
					Terrain:FillBlock(CFrame.new(x, p.Y - 8, p.Z), Vector3.new(80, 14, seg), Mat.Grass)
					Terrain:FillBlock(air[1], air[2], Mat.Air)
				else
					table.insert(tunnelCarve, air)
				end
			end
		end
		P(streets, "EntryRoad", Vector3.new(24, SH, len), cf, C_ASPH, Mat.Asphalt)
		for _, sgn in ipairs({ -1, 1 }) do
			W(streets, "Shoulder", Vector3.new(len, SH, SL),
				cf * CFrame.new(sgn * (12 + SL / 2), 0, 0) * CFrame.Angles(0, sgn > 0 and -math.pi / 2 or math.pi / 2, 0), C_ASPH, Mat.Asphalt)
			deco(streets, "StreetEdge", Vector3.new(0.45, 0.06, len), cf * CFrame.new(sgn * 10.6, SH / 2 + 0.04, 0), C_LINE)
			lamp(streets, Vector3.new(x + sgn * 17, A:Lerp(B, sgn > 0 and 0.4 or 0.7).Y - 0.6, sgn > 0 and 2000 or 2070), Vector3.new(-sgn, 0, 0), 16)
		end
		for k = 1, math.floor(len / 30) - 1 do
			deco(streets, "StreetDash", Vector3.new(0.5, 0.06, 12), cf * CFrame.new(0, SH / 2 + 0.04, -len / 2 + k * 30), C_LINE)
		end
		-- невидимая ось для графа дорог (TrafficServer): от трассы до улицы
		local axis = P(streets, "Street", Vector3.new(2, 0.2, zB - 1900), CFrame.new(x, top, (1900 + zB) / 2), C_ASPH)
		axis.Transparency, axis.CanCollide, axis.CanQuery, axis.CanTouch = 1, false, false, false
		print(("MapFeatures: съезд к Бруно: трасса на высоте %.1f, улица %.1f"):format(yA, top))
	end
	local rampA, rampB = Vector3.new(-2130, SY + SH / 2, 2855), Vector3.new(-1980, 4.0, 2855)
	local ramp = (rampA + rampB) / 2
	local rcf = CFrame.lookAt(ramp, rampB)
	local rlen = (rampB - rampA).Magnitude
	P(streets, "Street", Vector3.new(24, 1.2, rlen), rcf, C_ASPH, Mat.Asphalt)
	for _, s in ipairs({ -1, 1 }) do
		W(streets, "Shoulder", Vector3.new(rlen, 1.2, 8),
			rcf * CFrame.new(s * 16, 0, 0) * CFrame.Angles(0, s > 0 and -math.pi / 2 or math.pi / 2, 0),
			C_ASPH, Mat.Asphalt)
	end

	-- фонари на бульварах
	for z = Z0 + 40, Z1 - 40, 90 do
		lamp(streets, Vector3.new(CX - 22, 0.6, z), Vector3.new(1, 0, 0), 16)
		lamp(streets, Vector3.new(CX + 22, 0.6, z + 45), Vector3.new(-1, 0, 0), 16)
	end

	-- кварталы
	local stats = { towers = 0, mid = 0, houses = 0, parks = 0 }
	local towerCols = { rgb(90, 140, 175), rgb(70, 110, 150), rgb(120, 160, 180), rgb(60, 90, 120), rgb(150, 170, 185) }
	local midCols = { rgb(214, 205, 188), rgb(190, 176, 160), rgb(170, 110, 90), rgb(225, 220, 210), rgb(160, 164, 170), rgb(200, 150, 110) }
	local roofCols = { rgb(190, 70, 50), rgb(170, 60, 45), rgb(150, 80, 60) }
	local function building(blk, cx, cz, w, d, h, col, mat, bands)
		P(blk, "Building", Vector3.new(w, h, d), CFrame.new(cx, 0.9 + h / 2, cz), col, mat)
		P(blk, "Roof", Vector3.new(w + 1, 1, d + 1), CFrame.new(cx, 0.9 + h + 0.5, cz), rgb(80, 82, 86))
		if bands then
			for y = 8, h - 4, 9 do
				deco(blk, "Windows", Vector3.new(w + 0.3, 3.4, d + 0.3), CFrame.new(cx, 0.9 + y, cz), rgb(55, 80, 105), Mat.Glass)
			end
		end
	end
	local function house(blk, cx, cz, rot)
		local w, d, h = 18, 16, 11
		local cf = CFrame.new(cx, 0.9, cz) * CFrame.Angles(0, rot, 0)
		local body = P(blk, "House", Vector3.new(w, h, d), cf * CFrame.new(0, h / 2, 0), midCols[rng:NextInteger(1, #midCols)], Mat.Plaster)
		local all = { body }
		local rc = roofCols[rng:NextInteger(1, #roofCols)]
		for _, s in ipairs({ -1, 1 }) do
			table.insert(all, W(blk, "Roof", Vector3.new(w + 1, 5, d / 2 + 0.5), cf * CFrame.new(0, h + 2.5, s * d / 4) * CFrame.Angles(0, (s > 0) and math.pi or 0, 0), rc))
			for _, x in ipairs({ -5.6, 5.6 }) do
				table.insert(all, deco(blk, "Window", Vector3.new(3, 3, 0.3), cf * CFrame.new(x, 5.4, s * d / 2), rgb(90, 160, 210), Mat.Glass))
			end
		end
		table.insert(all, deco(blk, "Door", Vector3.new(3, 6, 0.3), cf * CFrame.new(0, 3, -d / 2 - 0.1), rgb(90, 60, 40), Mat.Wood))
		openHouse(all, blk, 1.5, 0.3)
		body:Destroy()
	end
	local plazaDone = false
	for i = 1, #xs - 1 do
		for j = 1, #zs - 1 do
			local wx0 = xs[i] + sw(xs[i], CX) / 2
			local wx1 = xs[i + 1] - sw(xs[i + 1], CX) / 2
			local wz0 = zs[j] + sw(zs[j], zs[6]) / 2
			local wz1 = zs[j + 1] - sw(zs[j + 1], zs[6]) / 2
			local bw, bd = wx1 - wx0, wz1 - wz0
			local bx, bz = (wx0 + wx1) / 2, (wz0 + wz1) / 2
			local blk = folder("Block", m)
			local r = sqrt(((bx - CX) / ((X1 - X0) / 2)) ^ 2 + ((bz - CZ) / ((Z1 - Z0) / 2)) ^ 2)
			local roll = rng:NextNumber()
			-- газон рельефа поднимался выше тротуара и пола бара: внутри квартала срезаем, землёй служит сам тротуар
			table.insert(tunnelCarve, { CFrame.new(bx, 4, bz), Vector3.new(bw, 16, bd) })
			if not plazaDone and abs(bx - CX) < 100 and abs(bz - CZ) < 90 then
				-- бывшая площадь с фонтаном: теперь сквер. Случайные числа здесь не берём, иначе перестроится весь город
				plazaDone = true
				P(blk, "Park", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), rgb(96, 150, 70), Mat.Grass)
				P(blk, "ParkPath", Vector3.new(bw, 0.95, 5), CFrame.new(bx, 0.48, bz), rgb(205, 190, 150), Mat.Ground)
				P(blk, "ParkPath", Vector3.new(5, 0.96, bd), CFrame.new(bx, 0.48, bz), rgb(205, 190, 150), Mat.Ground)
				for _, q in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
					for k = 0, 2 do
						tree(blk, Vector3.new(bx + q[1] * (14 + k * 15), 0.9, bz + q[2] * (12 + (k % 2) * 18)), 0.9 + k * 0.15)
					end
				end
				stats.parks = stats.parks + 1
			elseif roll < 0.13 then
				-- парк
				P(blk, "Park", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), rgb(96, 150, 70), Mat.Grass)
				P(blk, "ParkPath", Vector3.new(bw, 0.95, 5), CFrame.new(bx, 0.48, bz), rgb(205, 190, 150), Mat.Ground)
				P(blk, "ParkPath", Vector3.new(5, 0.96, bd), CFrame.new(bx, 0.48, bz), rgb(205, 190, 150), Mat.Ground)
				for _ = 1, 10 do
					local tx, tz = bx + rng:NextNumber(-bw / 2 + 8, bw / 2 - 8), bz + rng:NextNumber(-bd / 2 + 8, bd / 2 - 8)
					if abs(tx - bx) > 6 and abs(tz - bz) > 6 then tree(blk, Vector3.new(tx, 0.9, tz), rng:NextNumber(0.8, 1.3)) end
				end
				stats.parks = stats.parks + 1
			else
				local yard = r >= 0.78 -- на окраине во дворах трава, в центре плитка
				P(blk, "Sidewalk", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), yard and rgb(96, 150, 70) or C_CONC, yard and Mat.Grass or Mat.Pavement)
				if r < 0.42 then
					-- центр: небоскрёбы на подиуме
					local n = (bw > 110) and 2 or 1
					for t = 1, n do
						local tw = rng:NextNumber(34, 48)
						local tx = (n == 1) and bx or (bx + (t - 1.5) * bw / 2)
						local h = rng:NextNumber(110, 250) * (1.2 - r)
						local col = towerCols[rng:NextInteger(1, #towerCols)]
						P(blk, "Podium", Vector3.new(min(bw / n - 6, tw + 16), 14, bd - 10), CFrame.new(tx, 0.9 + 7, bz), rgb(170, 172, 176), Mat.Concrete)
						P(blk, "Tower", Vector3.new(tw, h, tw), CFrame.new(tx, 0.9 + h / 2, bz), col, Mat.Glass, { Reflectance = 0.15 })
						for y = 30, h - 10, 30 do
							deco(blk, "TowerBand", Vector3.new(tw + 0.4, 1.2, tw + 0.4), CFrame.new(tx, 0.9 + y, bz), rgb(200, 205, 210), Mat.Metal)
						end
						P(blk, "TowerTop", Vector3.new(tw - 8, 8, tw - 8), CFrame.new(tx, 0.9 + h + 4, bz), rgb(200, 205, 210), Mat.Metal)
						if rng:NextNumber() < 0.5 then
							local ant = deco(blk, "Antenna", Vector3.new(0.6, 22, 0.6), CFrame.new(tx, 0.9 + h + 19, bz), rgb(200, 205, 210), Mat.Metal)
							local tip = deco(blk, "AntennaLight", Vector3.new(1, 1, 1), CFrame.new(tx, 0.9 + h + 30.5, bz), rgb(255, 40, 40), Mat.Neon)
						end
						stats.towers = stats.towers + 1
					end
				elseif r < 0.78 then
					-- средняя застройка: 4 дома в квартале
					for qx = -1, 1, 2 do
						for qz = -1, 1, 2 do
							local w = bw / 2 - 10 - rng:NextNumber(0, 8)
							local d = bd / 2 - 10 - rng:NextNumber(0, 8)
							local h = rng:NextNumber(28, 80) * (1.25 - r * 0.6)
							building(blk, bx + qx * bw / 4, bz + qz * bd / 4, w, d, h, midCols[rng:NextInteger(1, #midCols)], Mat.Concrete, true)
							stats.mid = stats.mid + 1
						end
					end
				else
					-- окраина: частные дома с красными крышами, деревья во дворах
					for qx = -1, 1 do
						for qz = -1, 1, 2 do
							local hx = bx + qx * bw / 3
							local hz = bz + qz * bd / 4
							house(blk, hx, hz, (qz > 0) and math.pi or 0)
							if qx < 1 then tree(blk, Vector3.new(hx + bw / 6, 0.9, hz + qz * 4), 0.8) end
							stats.houses = stats.houses + 1
						end
					end
				end
			end
			if i == SQUARE[1] and j == SQUARE[2] then -- центральная площадь напротив мэрии
				blk:ClearAllChildren()
				centralSquare(blk, bx, bz, bw, bd)
			end
			if i == GROCERY[1] and j == GROCERY[2] then -- продуктовый южнее площади
				blk:ClearAllChildren()
				local okG, errG = pcall(grocery, blk, bx, bz, bw, bd)
				if not okG then warn("MapFeatures: продуктовый не построился: " .. tostring(errG)) end
			end
			if (i == HALL[1] and j == HALL[2]) or (i == BANK[1] and j == BANK[2]) or (i == MUP[1] and j == MUP[2]) then -- под мэрию, банк и МУП
				blk:ClearAllChildren()
				P(blk, "Sidewalk", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), C_CONC, Mat.Pavement)
			end
			if isLot(i, j) then -- участки под коттеджи игроков (MF.cottages)
				blk:ClearAllChildren()
				P(blk, "Sidewalk", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), rgb(96, 150, 70), Mat.Grass)
			end
			if i == #xs - 1 and j == 5 then -- квартал у въезда от городского аэропорта: вместо домов бар
				for _, q in ipairs(blk:GetChildren()) do
					if q.Name ~= "Sidewalk" then q:Destroy() end
				end
				if not blk:FindFirstChild("Sidewalk") then
					P(blk, "Sidewalk", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), C_CONC, Mat.Pavement)
				end
				local okB, errB = pcall(buildBar, blk)
				if not okB then warn("MapFeatures: бар не построился: " .. tostring(errB)) end
			end
		end
	end
	return stats
end

---------------------------------------------------------------- ЛЕСА И ДЕРЕВЬЯ ЗА ГОРОДОМ
-- Сажаем в workspace.Vegetation такими же деталями, как старые деревья (Trunk + Leaves), — тогда самолёты их валят,
-- а лучи полёта их не видят. Только на траву и землю, не ближе FOREST.CLEAR к любой постройке, дороге или полосе.
local FOREST = {
	SEED = 1918,
	BOUNDS = { -4300, 2800, -3300, 3400 }, -- x0, x1, z0, z1: восточнее — море и остров
	ZONES = 16,           -- сколько лесных массивов
	RADIUS = { 160, 340 },
	PER_ZONE = 120,       -- деревьев в массиве (на краю реже)
	SCATTER = 450,        -- одиночных деревьев по полям
	CLEAR = 26,           -- от дерева до любой детали
	ZONE_CLEAR = 120,     -- от центра массива до любой детали
	SKIP = { -- прямоугольники без деревьев: x0, x1, z0, z1
		{ -3420, -2080, 2080, 3640 }, -- город
		{ -2000, -1600, 1840, 4100 }, -- городской аэропорт
		{ 450, 1100, -900, 900 },     -- поля, где бродят зомби
	},
}
function MF.forests(NT)
	local veg = workspace:FindFirstChild("Vegetation")
	if not veg then
		veg = Instance.new("Folder")
		veg.Name = "Vegetation"
		veg.Parent = workspace
	end
	-- старые деревья в городе и на городском аэродроме стояли прямо на асфальте
	local cut = 0
	for _, q in ipairs(veg:GetChildren()) do
		if q:IsA("BasePart") then
			local x, z = q.Position.X, q.Position.Z
			for k = 1, 2 do
				local r = FOREST.SKIP[k]
				if x > r[1] and x < r[2] and z > r[3] and z < r[4] then q:Destroy() cut += 1 break end
			end
		end
	end
	local rng = Random.new(FOREST.SEED)
	local down = RaycastParams.new()
	down.FilterType = Enum.RaycastFilterType.Exclude
	down.FilterDescendantsInstances = { veg }
	down.IgnoreWater = false
	local near = OverlapParams.new()
	near.FilterType = Enum.RaycastFilterType.Exclude
	near.FilterDescendantsInstances = { veg }
	local OK_MAT = { [Mat.Grass] = true, [Mat.LeafyGrass] = true, [Mat.Ground] = true, [Mat.Mud] = true }
	local function skipped(x, z)
		for _, r in ipairs(FOREST.SKIP) do
			if x > r[1] and x < r[2] and z > r[3] and z < r[4] then return true end
		end
		for _, C in ipairs(NT.CORRIDORS or {}) do
			if NT.nearest(C, x, z) < C.w / 2 + (C.kind == "river" and 30 or 24) then return true end
		end
		return false
	end
	local checks = 0
	local function spot(x, z, clear) -- высота земли или nil
		checks += 1
		if checks % 400 == 0 then task.wait() end
		if skipped(x, z) then return nil end
		local hit = workspace:Raycast(Vector3.new(x, 900, z), Vector3.new(0, -1200, 0), down)
		if not hit or hit.Instance ~= Terrain or not OK_MAT[hit.Material] or hit.Normal.Y < 0.82 or hit.Position.Y > 260 then return nil end
		local y = hit.Position.Y
		for _, q in ipairs(workspace:GetPartBoundsInBox(CFrame.new(x, y + 20, z), Vector3.new(clear * 2, 60, clear * 2), near)) do
			-- невидимые служебные детали и огромные плиты-границы — не постройки
			local big = math.max(q.Size.X, q.Size.Y, q.Size.Z) > 1500
			if q.Transparency < 0.98 and not big then return nil end
		end
		return y
	end
	local LEAF = { rgb(62, 120, 54), rgb(54, 108, 48), rgb(76, 132, 58), rgb(88, 128, 52) }
	local PINE = { rgb(40, 84, 52), rgb(34, 76, 46), rgb(46, 92, 58) }
	local planted = 0
	local function part(name, size, cf, color, mat, shape)
		local q = Instance.new("Part")
		q.Name, q.Size, q.CFrame, q.Color, q.Material = name, size, cf, color, mat
		q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch = true, true, true, true
		q.CastShadow = name == "Trunk"
		q.TopSurface, q.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if shape then q.Shape = shape end
		q.Parent = veg
		return q
	end
	local function plant(x, z, y, pine)
		local s = rng:NextNumber(0.8, 1.35)
		if pine then -- ель: высокий ствол и три яруса хвои
			part("Trunk", Vector3.new(1.4 * s, 12 * s, 1.4 * s), CFrame.new(x, y + 6 * s - 0.4, z), rgb(92, 66, 46), Mat.Wood)
			local col = PINE[rng:NextInteger(1, #PINE)]
			for k, d in ipairs({ 10, 7.4, 4.6 }) do
				part("Leaves", Vector3.new(3.4 * s, d * s, d * s), CFrame.new(x, y + (3.5 + k * 3.4) * s, z) * CFrame.Angles(0, 0, math.pi / 2),
					col, Mat.Grass, Enum.PartType.Cylinder)
			end
		else -- лиственное: ствол и одна-две кроны
			part("Trunk", Vector3.new(1.6 * s, 9 * s, 1.6 * s), CFrame.new(x, y + 4.5 * s - 0.4, z), rgb(105, 74, 50), Mat.Wood)
			local col = LEAF[rng:NextInteger(1, #LEAF)]
			local r = rng:NextNumber(9, 12) * s
			part("Leaves", Vector3.new(r, r, r), CFrame.new(x, y + 9 * s + r * 0.3, z), col, Mat.Grass, Enum.PartType.Ball)
			if rng:NextNumber() < 0.45 then
				local o = r * 0.35
				part("Leaves", Vector3.new(r * 0.7, r * 0.7, r * 0.7), CFrame.new(x + rng:NextNumber(-o, o), y + 9 * s + r * 0.65, z + rng:NextNumber(-o, o)), col, Mat.Grass, Enum.PartType.Ball)
			end
		end
		if rng:NextNumber() < 0.18 then -- куст рядом
			local b = rng:NextNumber(2.6, 4)
			part("Bush", Vector3.new(b, b * 0.8, b), CFrame.new(x + rng:NextNumber(-5, 5), y + b * 0.3, z + rng:NextNumber(-5, 5)), rgb(58, 102, 50), Mat.Grass, Enum.PartType.Ball)
		end
		planted += 1
		if planted % 150 == 0 then task.wait() end -- сервер не замирает
	end
	local B = FOREST.BOUNDS
	-- массивы: центр на ровной траве далеко от построек, деревья гуще к середине
	local zones, tries = 0, 0
	while zones < FOREST.ZONES and tries < 400 do
		tries += 1
		local cx, cz = rng:NextNumber(B[1], B[2]), rng:NextNumber(B[3], B[4])
		if spot(cx, cz, FOREST.ZONE_CLEAR) then
			zones += 1
			local R = rng:NextNumber(FOREST.RADIUS[1], FOREST.RADIUS[2])
			local pineShare = rng:NextNumber(0.1, 0.8) -- где-то сосняк, где-то берёзы
			local got, attempt = 0, 0
			while got < FOREST.PER_ZONE and attempt < FOREST.PER_ZONE * 4 do
				attempt += 1
				local a, d = rng:NextNumber(0, math.pi * 2), R * math.sqrt(rng:NextNumber())
				local x, z = cx + math.cos(a) * d, cz + math.sin(a) * d
				local y = spot(x, z, FOREST.CLEAR)
				if y then
					plant(x, z, y, rng:NextNumber() < pineShare)
					got += 1
				end
			end
		end
	end
	-- одиночные деревья по полям и вдоль дорог (не ближе обочины)
	local single = 0
	for _ = 1, FOREST.SCATTER * 3 do
		if single >= FOREST.SCATTER then break end
		local x, z = rng:NextNumber(B[1], B[2]), rng:NextNumber(B[3], B[4])
		local y = spot(x, z, FOREST.CLEAR + 10)
		if y then
			plant(x, z, y, rng:NextNumber() < 0.3)
			single += 1
		end
	end
	print(("MapFeatures: леса — массивов %d, деревьев %d (одиночных %d); убрано старых деревьев в городе %d"):format(zones, planted, single, cut))
end

---------------------------------------------------------------- СБОРКА
function MF.build(NT, roadsStr)
	local t0 = os.clock()
	NT.prepare()
	local root = workspace:FindFirstChild("MapFeatures")
	if root then root:Destroy() end
	root = folder("MapFeatures", workspace)
	local removed = clearCorridors(NT)
	local info = {}
	for _, C in ipairs(NT.CORRIDORS) do
		if C.kind == "road" then
			local w, r, t, v = buildRoad(NT, C, root)
			table.insert(info, ("%s: стенок %d, отбойников %d, тоннель %d, эстакада %d"):format(C.name, w, r, t, v))
			if C.gate then buildGate(NT, C, root) end
		end
	end
	buildAirportServices(root)
	local nb = buildGridBridges(NT, root, roadsStr or NT.ROADS)
	local st = buildCity(root)
	print(("MapFeatures: убрано деревьев с дорог/реки %d; мостов %d; город: башен %d, домов %d, частных %d, парков %d"):format(
		removed, nb, st.towers, st.mid, st.houses, st.parks))
	for _, s in ipairs(info) do print("MapFeatures: " .. s) end
	task.spawn(MF.doors)
	-- тоннели прорубаем, когда горы уже построены
	task.spawn(function()
		NT.waitDone()
		for _, c in ipairs(tunnelCarve) do Terrain:FillBlock(c[1], c[2], Mat.Air) end
		-- полоса и перрон городского аэропорта: под плитами лежал газон, травинки росли прямо сквозь асфальт
		for _, r in ipairs({ { -1900, 3050, 120 + 40, 1900 }, { -1800, 2800, 76, 896 }, { -1710, 2800, 36, 182 } }) do
			Terrain:FillBlock(CFrame.new(r[1], 22, r[2]), Vector3.new(r[3], 44, r[4]), Mat.Air)
			Terrain:FillBlock(CFrame.new(r[1], -5, r[2]), Vector3.new(r[3], 10, r[4]), Mat.Asphalt) -- на асфальте трава не растёт
		end
		print(("MapFeatures: тоннели прорублены (%d участков), всё за %.1f с"):format(#tunnelCarve, os.clock() - t0))
		local okF, errF = pcall(MF.forests, NT)
		if not okF then warn("MapFeatures: леса не посадились: " .. tostring(errF)) end
	end)
end

return MF
