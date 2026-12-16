-- Build ПоследнийРейс_v139.rbxl from v138: lobby HUD layering, Neon pads, ambient persist, streaming.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local ROOT = "C:/stROBLOX"
local SRC = ROOT .. "/ПоследнийРейс_v138.rbxl"
local DST = ROOT .. "/ПоследнийРейс_v139.rbxl"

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

assert(fs.isFile(SRC), "missing v138")
print("reading", SRC)
local game = roblox.deserializePlace(read(SRC))

local sss = findService(game, "ServerScriptService")
local starterPlayer = findService(game, "StarterPlayer")
local sps = starterPlayer:FindFirstChild("StarterPlayerScripts")
assert(sps, "StarterPlayerScripts missing")

local patches = {
	{ sss, "Script", "BotPilots", ROOT .. "/src/server/BotPilots.lua" },
	{ sps, "LocalScript", "BotRace", ROOT .. "/src/client/BotRace.lua" },
	{ sps, "LocalScript", "FlyCrashClient", ROOT .. "/src/client/FlyCrashClient.lua" },
}

for _, p in patches do
	local parent, className, name, path = p[1], p[2], p[3], p[4]
	local src = read(path)
	local inst = findDescendant(parent, className, name)
	if inst then
		inst.Source = src
		inst.Disabled = false
		print("updated", name, #src)
	else
		inst = roblox.Instance.new(className)
		inst.Name = name
		inst.Source = src
		inst.Parent = parent
		print("added", name, #src)
	end
end

local bot = findDescendant(sss, "Script", "BotPilots")
local race = findDescendant(sps, "LocalScript", "BotRace")
local fcc = findDescendant(sps, "LocalScript", "FlyCrashClient")
assert(bot and race and fcc, "scripts missing after patch")

assert(string.find(bot.Source, "LobbyPads", 1, true), "LobbyPads missing")
assert(string.find(bot.Source, "МЕСТА", 1, true), "pad cap tag missing")
assert(string.find(bot.Source, "Beacon", 1, true), "pad beacon missing")
assert(string.find(bot.Source, "AmbientAir", 1, true), "ambient air missing")
assert(string.find(bot.Source, "IsAmbient", 1, true), "IsAmbient missing")
assert(string.find(bot.Source, "ModelStreamingMode", 1, true), "Persistent streaming missing")
assert(string.find(bot.Source, "StreamingEnabled", 1, true), "StreamingEnabled missing")
assert(string.find(bot.Source, "AMBIENT_MAX_PARTS", 1, true), "ambient slim missing")
assert(string.find(race.Source, "ЛОББИ:", 1, true) or string.find(race.Source, "светящиеся пады", 1, true), "compact lobby tip missing")
assert(string.find(race.Source, "Зомби:", 1, true), "zombie toggle UI missing")
assert(string.find(race.Source, "DisplayOrder = 15", 1, true) or string.find(race.Source, "DisplayOrder = 25", 1, true), "low DisplayOrder missing")
assert(not string.find(race.Source, "KeyCode.Return", 1, true), "must not sink Return")
assert(string.find(fcc.Source, "DisplayOrder = 80", 1, true), "FlyCrashUI DisplayOrder missing")
assert(string.find(fcc.Source, 'Text = "v139"', 1, true), "version bump missing")
assert(string.find(fcc.Source, "FCHangarOpen", 1, true), "hangar open attr missing")
assert(string.find(fcc.Source, "IsAmbient", 1, true), "ambient pose skip missing")
assert(not string.find(fcc.Source, "ПЛОЩАДКА СПАВНА", 1, true), "old fake spawn pad title still present")

-- enable streaming on place Workspace as default too
local ws = findService(game, "Workspace")
pcall(function()
	ws.StreamingEnabled = true
end)
print("Workspace.StreamingEnabled set")

print("writing", DST)
fs.writeFile(DST, roblox.serializePlace(game))
print("done bytes", #fs.readFile(DST))
print("v138 kept at", SRC, "size", #fs.readFile(SRC))
