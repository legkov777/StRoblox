-- Build ПоследнийРейс_v189.rbxl from v188: этап 1 «город для взрослых» —
-- общий каталог товаров, сумка в DataStore, окно «Мои вещи», общий прилавок продавца.
-- Запуск: lune run tools/_build_v189.luau
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local ROOT = "C:/stROBLOX"
local SRC = ROOT .. "/ПоследнийРейс_v188.rbxl"
local DST = ROOT .. "/ПоследнийРейс_v189.rbxl"

local function read(path: string): string
	assert(fs.isFile(path), "missing " .. path)
	return fs.readFile(path)
end

local function findService(game: any, className: string): any
	local s = game:FindFirstChildOfClass(className)
	if s then
		return s
	end
	for _, c in game:GetChildren() do
		if c.ClassName == className then
			return c
		end
	end
	error("missing service " .. className)
end

local function findDescendant(root: any, className: string, name: string): any?
	for _, d in root:GetDescendants() do
		if d.ClassName == className and d.Name == name then
			return d
		end
	end
	return nil
end

print("reading", SRC)
local game = roblox.deserializePlace(read(SRC))

local sss = findService(game, "ServerScriptService")
local rs = findService(game, "ReplicatedStorage")
local sps = findService(game, "StarterPlayer"):FindFirstChild("StarterPlayerScripts")
assert(sps, "StarterPlayerScripts missing")

local patches = {
	{ rs, "ModuleScript", "ShopCatalog", ROOT .. "/src/shared/ShopCatalog.lua" },
	{ sss, "ModuleScript", "ShopService", ROOT .. "/src/server/ShopService.lua" },
	{ sss, "Script", "FlyCrashServer", ROOT .. "/src/server/FlyCrashServer.lua" },
	{ sss, "Script", "OutbreakServer", ROOT .. "/src/server/OutbreakServer.lua" },
	{ sps, "LocalScript", "BotRace", ROOT .. "/src/client/BotRace.lua" },
	{ sps, "LocalScript", "FlyCrashClient", ROOT .. "/src/client/FlyCrashClient.lua" },
}

for _, p in patches do
	local parent, className, name, path = p[1], p[2], p[3], p[4]
	local src = read(path)
	local inst = findDescendant(parent, className, name)
	if inst then
		inst.Source = src
		if className ~= "ModuleScript" then inst.Disabled = false end
		print("updated", name, #src)
	else
		inst = roblox.Instance.new(className)
		inst.Name = name
		inst.Source = src
		inst.Parent = parent
		print("added", name, #src)
	end
end

local cat = findDescendant(rs, "ModuleScript", "ShopCatalog")
local shop = findDescendant(sss, "ModuleScript", "ShopService")
local fcs = findDescendant(sss, "Script", "FlyCrashServer")
local obs = findDescendant(sss, "Script", "OutbreakServer")
local race = findDescendant(sps, "LocalScript", "BotRace")
local fcc = findDescendant(sps, "LocalScript", "FlyCrashClient")
assert(cat and shop and fcs and obs and race and fcc, "scripts missing after patch")

assert(string.find(cat.Source, "Catalog.ITEMS", 1, true), "catalog items missing")
assert(string.find(shop.Source, "function Shop.stand", 1, true), "seller stand missing")
assert(string.find(fcs.Source, "UpdateAsync", 1, true), "UpdateAsync save missing")
assert(string.find(fcs.Source, "Shop.load(p, saved and saved.inv)", 1, true), "inventory load missing")
assert(not string.find(fcs.Source, "store:SetAsync", 1, true), "old SetAsync save still present")
assert(string.find(obs.Source, "Shop.stand(", 1, true), "cafe not on shared seller")
assert(string.find(race.Source, "МОИ ВЕЩИ", 1, true), "inventory window missing")
assert(string.find(fcc.Source, 'Text = "v189"', 1, true), "version bump missing")

print("writing", DST)
fs.writeFile(DST, roblox.serializePlace(game))
print("done bytes", #fs.readFile(DST))
print("v188 kept at", SRC)
