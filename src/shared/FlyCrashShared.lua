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



return Shared

