-- MapFeatures: постройки вдоль новых дорог и реки, въезд в аэропорт, город.
--   • въезд в главный аэропорт: серпантин с холма, подпорные стенки, отбойники, фонари, КПП со шлагбаумами
--   • у аэропорта: забор по периметру, топливный склад, пожарная часть, вертолётная площадка
--   • мосты там, где старые дороги пересекают реку
--   • горная дорога с красно-белыми отбойниками, тоннелем и эстакадами
--   • город: сетка улиц, бульвары, небоскрёбы в центре, кварталы, жилые дома, парки, площадь с фонтаном
-- Вызывается из WorldBuilder после дорог: require(MapFeatures).build(NaturalTerrain)

local MF = {}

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

---------------------------------------------------------------- ГОРОД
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
		if w > 30 then
			P(streets, "Median", Vector3.new(6, 1.2, Z1 - Z0 - 20), CFrame.new(x, 0.3, (Z0 + Z1) / 2), rgb(90, 140, 70), Mat.Grass)
			for z = Z0 + 30, Z1 - 30, 46 do tree(streets, Vector3.new(x, 0.9, z), 0.8) end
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
			P(streets, "Median", Vector3.new(X1 - X0 - 20, 1.2, 6), CFrame.new((X0 + X1) / 2, 0.3, z), rgb(90, 140, 70), Mat.Grass)
			for x = X0 + 30, X1 - 30, 46 do tree(streets, Vector3.new(x, 0.9, z), 0.8) end
		end
	end
	-- с северной трассы в город и от города к ангару аэропорта (рампa вверх на перрон)
	clearRoad(-2300, SY, 2005, 22 + SL * 2, 280)
	P(streets, "Street", Vector3.new(24, SH, 280), CFrame.new(-2300, SY, 1990), C_ASPH, Mat.Asphalt)
	shoulderNS(-2300, 24, 280, 1990, SY)
	Terrain:FillBlock(CFrame.new(-2055, 6, 2855), Vector3.new(240, 10, 56), Enum.Material.Air)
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
		P(blk, "House", Vector3.new(w, h, d), cf * CFrame.new(0, h / 2, 0), midCols[rng:NextInteger(1, #midCols)], Mat.Plaster)
		local rc = roofCols[rng:NextInteger(1, #roofCols)]
		for _, s in ipairs({ -1, 1 }) do
			W(blk, "Roof", Vector3.new(w + 1, 5, d / 2 + 0.5), cf * CFrame.new(0, h + 2.5, s * d / 4) * CFrame.Angles(0, (s > 0) and math.pi or 0, 0), rc)
		end
		deco(blk, "Door", Vector3.new(3, 6, 0.3), cf * CFrame.new(0, 3, -d / 2 - 0.1), rgb(90, 60, 40), Mat.Wood)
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
			if not plazaDone and abs(bx - CX) < 100 and abs(bz - CZ) < 90 then
				-- центральная площадь с фонтаном
				plazaDone = true
				P(blk, "Plaza", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), rgb(205, 196, 178), Mat.Pavement)
				P(blk, "FountainBasin", Vector3.new(2, 34, 34), CFrame.new(bx, 1.4, bz) * CFrame.Angles(0, 0, math.pi / 2), rgb(190, 186, 178), Mat.Marble,
					{ Shape = Enum.PartType.Cylinder })
				deco(blk, "FountainWater", Vector3.new(0.4, 30, 30), CFrame.new(bx, 2.3, bz) * CFrame.Angles(0, 0, math.pi / 2), rgb(70, 150, 200), Mat.Glass)
					.Shape = Enum.PartType.Cylinder
				P(blk, "FountainColumn", Vector3.new(3, 10, 3), CFrame.new(bx, 6, bz), rgb(220, 216, 208), Mat.Marble)
				for _, s in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
					tree(blk, Vector3.new(bx + s[1] * (bw / 2 - 12), 0.9, bz + s[2] * (bd / 2 - 12)), 1)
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
				P(blk, "Sidewalk", Vector3.new(bw, 0.9, bd), CFrame.new(bx, 0.45, bz), C_CONC, Mat.Pavement)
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
							tree(blk, Vector3.new(hx + 12, 0.9, hz + qz * 12), 0.8)
							stats.houses = stats.houses + 1
						end
					end
				end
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
	-- тоннели прорубаем, когда горы уже построены
	task.spawn(function()
		NT.waitDone()
		for _, c in ipairs(tunnelCarve) do Terrain:FillBlock(c[1], c[2], Mat.Air) end
		print(("MapFeatures: тоннели прорублены (%d участков), всё за %.1f с"):format(#tunnelCarve, os.clock() - t0))
	end)
end

return MF
