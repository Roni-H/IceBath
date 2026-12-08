-- Server entry point. Loads the modules and handles players joining/leaving.
-- The game logic itself lives in ServerModules:
--   PlayerData   saving, loading, stats shown to the client
--   Zones        where a player is (water, sauna, training, ...)
--   Runs         the core loop: cold, Frost, freezing, training
--   Rounds       "last one in the avanto" in the main ice hole
--   Ranked       3+ player matches in the ranked pool
--   Buckets      ice-water splashing
--   Shop         buying, daily reward, Robux purchases
--   Items        Manor shops: one-use items, boosts, trails
--   Leaderboards world boards and the champion statue
--   AntiCheat    pulls back impossible movement (speed, teleport, flying, leaving the map)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)

local Modules = script.Parent:WaitForChild("ServerModules")
local PlayerData = require(Modules.PlayerData)
local Runs = require(Modules.Runs)
local Rounds = require(Modules.Rounds)
local Ranked = require(Modules.Ranked)
local Buckets = require(Modules.Buckets)
local Shop = require(Modules.Shop)
local Items = require(Modules.Items)
local Leaderboards = require(Modules.Leaderboards)
local AntiCheat = require(Modules.AntiCheat)

---------------------------------------------------------------- characters
-- tell the player what they get when they sit on a training bench
local function onSeated(plr, st, hum)
	local tier = hum.SeatPart and hum.SeatPart:GetAttribute("TrainTier")
	if not tier then return end
	local d = st.data
	local _, sisuMult = PlayerData.passMult(st)
	local level = GameMath.trainLevel(d.sisu)
	local rate = GameMath.trainRate(level, d.up.Coach or 0) * sisuMult
	PlayerData.notify(plr, "Training level " .. level .. " (" .. Config.TRAINING[level].name .. ")  ·  +" .. rate .. " Resistance/s", "info")
end

local function onCharacter(plr, st, char)
	Runs.finish(plr, st, false)
	st.zone = "Outside"
	st.frozen = false
	plr:SetAttribute("Zone", "Outside")
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum then return end

	task.spawn(function()
		if not plr:HasAppearanceLoaded() then plr.CharacterAppearanceLoaded:Wait() end
		if plr.Character == char then
			Buckets.give(char, st.data.equipped)
			Items.applyTrail(plr, st)
		end
	end)
	hum.Died:Connect(function()
		Runs.finish(plr, st, false)
	end)
	hum:GetPropertyChangedSignal("SeatPart"):Connect(function()
		onSeated(plr, st, hum)
	end)
end

---------------------------------------------------------------- players
local function onPlayerAdded(plr)
	local st = PlayerData.load(plr)
	if not st then return end -- left while loading
	plr.CharacterAdded:Connect(function(char) onCharacter(plr, st, char) end)
	if plr.Character then onCharacter(plr, st, plr.Character) end
end

local function onPlayerRemoving(plr)
	local st = PlayerData.state[plr]
	if not st then return end
	Runs.finish(plr, st, false)
	Rounds.leave(plr)
	Ranked.leave(plr)
	PlayerData.save(plr)
	PlayerData.state[plr] = nil
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, plr in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, plr)
end

-- save everyone when the server shuts down, and every 2 minutes.
-- On shutdown, wait until every save has really finished (Roblox allows up to 30 s):
-- with 20 players a fixed short wait could cut the last saves off.
game:BindToClose(function()
	PlayerData.saveAll()
	task.wait(0.2) -- PlayerRemoving saves start too
	local deadline = os.clock() + (RunService:IsStudio() and 3 or 25)
	while PlayerData.pending > 0 and os.clock() < deadline do
		task.wait(0.25)
	end
end)
task.spawn(function()
	while true do
		task.wait(120)
		PlayerData.saveAll()
	end
end)

---------------------------------------------------------------- start the systems
Shop.start()
Buckets.start()
Ranked.start()
Runs.start10HzLoop()
Leaderboards.start()
AntiCheat.start()

---------------------------------------------------------------- Studio test hook
-- ServerStorage.AvantoDebug:Invoke(player, field, value) changes a saved value.
-- "_cold" sets cold %, "_rankedMin" lets a ranked match start with fewer players.
if RunService:IsStudio() then
	local debugHook = Instance.new("BindableFunction")
	debugHook.Name = "AvantoDebug"
	debugHook.OnInvoke = function(plr, field, value)
		if field == "_rankedMin" then
			Config.RANKED.minPlayers = value
			return "ok"
		end
		local st = PlayerData.state[plr]
		if not st then return "no state" end
		if field == "_cold" then
			st.cold = value
		else
			st.data[field] = value
			PlayerData.sync(plr, st)
			PlayerData.boardsDirty = true
		end
		return "ok"
	end
	debugHook.Parent = ServerStorage
end
