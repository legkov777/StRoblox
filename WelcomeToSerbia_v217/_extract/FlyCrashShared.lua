-- FlyCrash: общие данные для сервера и клиента (ливреи, единицы)

local Shared = {}



Shared.KMH = 5.5      -- studs/сек -> км/ч на приборах у самолётов (больше — медленнее земля при тех же цифрах)
Shared.CAR_KMH = 3.75 -- то же для машин: их скорость не менялась

Shared.ALT = 0.5      -- studs -> метры высоты на приборах

Shared.REAL_M = 0.28  -- studs -> метры для характеристик в ангаре



-- a = цвет вместо основного цвета модели, b = вместо второго по площади

Shared.LIVERIES = {

	{ name = "Стандартный" },

	{ name = "Хакки", a = Color3.fromRGB(92, 108, 58), b = Color3.fromRGB(62, 74, 40), tex = "rbxassetid://113996091485817" },

	{ name = "Песочный хакки", a = Color3.fromRGB(186, 156, 96), b = Color3.fromRGB(140, 116, 70), tex = "rbxassetid://96110936490639" },

	{ name = "Золотой", a = Color3.fromRGB(214, 176, 58), b = Color3.fromRGB(92, 64, 22) },

	{ name = "Чёрный", a = Color3.fromRGB(16, 16, 18), b = Color3.fromRGB(64, 64, 68) },

	{ name = "Ржавый", a = Color3.fromRGB(140, 78, 42), b = Color3.fromRGB(72, 40, 26), tex = "rbxassetid://71643635040498" },

}



function Shared.applyLivery(model, idx)

	local L = Shared.LIVERIES[idx]

	if not L or not L.a then return end

	local p1 = model:GetAttribute("FCPrimary")

	local p2 = model:GetAttribute("FCSecondary")

	local h1 = typeof(p1) == "Color3" and p1:ToHex() or nil

	local h2 = typeof(p2) == "Color3" and p2:ToHex() or nil

	local function paint(d, color)

		for _, ch in ipairs(d:GetChildren()) do

			if ch:IsA("Texture") and ch.Name == "FCSkin" then ch:Destroy() end

		end

		local skin = d:FindFirstChildOfClass("SurfaceAppearance")

		local mesh = d:FindFirstChildOfClass("SpecialMesh")

		if L.tex then

			d.Color = Color3.new(1, 1, 1)

			-- SurfaceAppearance перекрывает TextureID и часто приезжает на клиент пустой.

			-- Картинку кладём прямо в сетку, её клиент точно рисует.

			if skin then skin:Destroy() end

			if d:IsA("MeshPart") then

				d.TextureID = L.tex

			elseif mesh then

				mesh.TextureId = L.tex

			else

				for _, face in ipairs(Enum.NormalId:GetEnumItems()) do

					local t = Instance.new("Texture")

					t.Name = "FCSkin"

					t.Face = face

					t.Texture = L.tex

					t.StudsPerTileU = 10

					t.StudsPerTileV = 10

					t.Parent = d

				end

			end

		else

			d.Color = color

			if skin then skin:Destroy() end

			if d:IsA("MeshPart") and d.TextureID ~= "" then d.TextureID = "" end

			if mesh and mesh.TextureId ~= "" then mesh.TextureId = "" end

		end

	end

	local function isGlass(d)

		if d.Material == Enum.Material.Glass or d.Material == Enum.Material.ForceField then return true end

		if d.Transparency >= 0.25 then return true end

		local a = d

		for _ = 1, 4 do

			if not a or a == model then break end

			local n = string.lower(a.Name)

			if string.find(n, "glass", 1, true) or string.find(n, "window", 1, true)

				or string.find(n, "windshield", 1, true) or string.find(n, "windscreen", 1, true)

				or string.find(n, "canopy", 1, true) or string.find(n, "cockpit", 1, true)

				or string.find(n, "стекл", 1, true) or string.find(n, "окн", 1, true) then

				return true

			end

			a = a.Parent

		end

		return false

	end

	for _, d in ipairs(model:GetDescendants()) do

		if d:IsA("BasePart") and not d:GetAttribute("FCWheel") and not d:GetAttribute("FCBeacon") and not isGlass(d) then

			local h = d.Color:ToHex()

			if h1 and h == h1 then

				paint(d, L.a)

			elseif h2 and h == h2 then

				paint(d, L.b)

			end

		end

	end

end



-- ВЫСТРЕЛ ТАНКА. Один расчёт и для сервера (куда летит снаряд), и для клиента (где рисовать прицел):
-- поэтому крестик стоит ровно там, куда попадёт снаряд.
Shared.SHELL_SPEED, Shared.SHELL_DROP, Shared.SHELL_LIFE = 320, 28, 1.6
-- откуда и куда смотрит ствол; params — луч без своего танка. Возвращает дуло, направление, захвачен ли враг
function Shared.tankShot(plane, pivot, yaw, pitch, params)
	local mz, br, tp = plane:GetAttribute("Muzzle"), plane:GetAttribute("GunBreech"), plane:GetAttribute("TurretPivot")
	local dir, muzzle
	if typeof(mz) == "Vector3" and typeof(br) == "Vector3" and typeof(tp) == "Vector3" then
		local yawCF = CFrame.new(tp) * CFrame.Angles(0, yaw, 0) * CFrame.new(-tp)
		local fwd = Vector3.new(mz.X - br.X, 0, mz.Z - br.Z)
		local axis = Vector3.xAxis
		if fwd.Magnitude > 0.2 then
			local ax = fwd.Unit:Cross(Vector3.yAxis)
			if ax.Magnitude > 0.1 then axis = ax.Unit end
		end
		local gun = yawCF * CFrame.new(br) * CFrame.fromAxisAngle(axis, pitch) * CFrame.new(-br)
		muzzle = pivot:PointToWorldSpace((gun * CFrame.new(mz)).Position)
		dir = muzzle - pivot:PointToWorldSpace((gun * CFrame.new(br)).Position)
		if dir.Magnitude < 0.4 then dir = pivot.LookVector else dir = dir.Unit end
		muzzle = muzzle + dir * 2
	else
		dir = (pivot * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)).LookVector
		muzzle = pivot.Position + pivot.UpVector * ((plane:GetAttribute("FCHeight") or 8) * 0.62)
			+ dir * ((plane:GetAttribute("FCLength") or 24) * 0.55)
	end
	-- враг почти на линии ствола: снаряд доводится до него
	local flat = Vector3.new(dir.X, 0, dir.Z)
	flat = flat.Magnitude > 0.1 and flat.Unit or pivot.LookVector
	local best, bestScore = nil, math.huge
	local function consider(pt)
		local to = pt - muzzle
		local far = Vector3.new(to.X, 0, to.Z)
		local dist = far.Magnitude
		if dist < 8 or dist > 380 then return end
		local side = math.acos(math.clamp(far.Unit:Dot(flat), -1, 1))
		local lift = math.abs(math.atan2(to.Y, dist) - math.asin(math.clamp(dir.Y, -1, 1)))
		if side > 0.09 + 4 / dist or lift > 0.16 + 4 / dist then return end
		local score = side * 200 + dist * 0.15
		if score < bestScore then
			local wall = workspace:Raycast(muzzle, to * 0.92, params)
			if not wall or (wall.Position - pt).Magnitude < 12 then best, bestScore = pt, score end
		end
	end
	local zombies = workspace:FindFirstChild("ZombiesLive")
	for _, z in ipairs(zombies and zombies:GetChildren() or {}) do
		local h = z:FindFirstChildWhichIsA("Humanoid", true)
		local r = z:FindFirstChild("HumanoidRootPart", true) or (z:IsA("Model") and z.PrimaryPart)
		if h and r and h.Health > 0 then consider(r.Position) end
	end
	local park = workspace:FindFirstChild("MilitaryPark")
	for _, m in ipairs(park and park:GetChildren() or {}) do
		if m:IsA("Model") and m:GetAttribute("FCWrecked") ~= true and m:GetAttribute("FCBlown") ~= true
			and (m:GetPivot().Position - muzzle).Magnitude < 420 then
			consider(m:GetBoundingBox().Position)
		end
	end
	if best then
		local to = best - muzzle
		local t = to.Magnitude / Shared.SHELL_SPEED
		dir = (to + Vector3.new(0, Shared.SHELL_DROP / 2 * t * t, 0)).Unit -- поправка на падение снаряда
	else
		-- высокий ствол (Танк 6, Брэдли) опускаем до линии огня БТР; чем сильнее задран ствол, тем меньше поправка
		local over = muzzle.Y - pivot.Position.Y - 6.4
		local part = math.clamp((0.24 - math.abs(pitch)) / 0.12, 0, 1)
		if over > 0 and part > 0 then dir = (dir * 110 - Vector3.new(0, over * part, 0)).Unit end
	end
	return muzzle, dir, best ~= nil
end
-- куда прилетит снаряд: точка и деталь, в которую он попал (nil — улетел в небо)
function Shared.shellHit(muzzle, dir, params, dt)
	dt = dt or 0.08
	local pos, vel, t = muzzle, dir * Shared.SHELL_SPEED, 0
	while t < Shared.SHELL_LIFE do
		local step = vel * dt - Vector3.new(0, Shared.SHELL_DROP / 2 * dt * dt, 0)
		vel = vel - Vector3.new(0, Shared.SHELL_DROP * dt, 0)
		local hit = workspace:Raycast(pos, step, params)
		if hit and (hit.Position - muzzle).Magnitude > 6 then return hit.Position, hit.Instance end
		pos = pos + step
		t = t + dt
	end
	return pos, nil
end

return Shared

