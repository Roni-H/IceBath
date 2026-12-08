-- PlayerData: what we keep per player, saving/loading it, and showing it
-- to the client (player attributes + leaderstats).
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Remotes = Shared:WaitForChild("Remotes")

local PlayerData = {}

-- [Player] = runtime state; `state.data` is the part that gets saved
PlayerData.state = {}
-- set to true when the world leaderboards should refresh soon
PlayerData.boardsDirty = false

-- main save + one world-top list per saved field
local store
local topStores = {} -- [data field] = OrderedDataStore
pcall(function()
	store = DataStoreService:GetDataStore("AvantoData_v1")
	topStores.best = DataStoreService:GetOrderedDataStore("AvantoBest_v1")
	topStores.wins = DataStoreService:GetOrderedDataStore("AvantoWins_v1")
	topStores.trophies = DataStoreService:GetOrderedDataStore("AvantoTrophies_v1")
end)
PlayerData.topStores = topStores

local function defaults()
	return {
		frost = 0, sisu = 0, wins = 0, best = 0, totalFrost = 0,
		trophies = 0, rankedWins = 0,
		owned = { WoodenBucket = true }, equipped = "WoodenBucket",
		up = {}, dailyLast = 0, dailyStreak = 0, shieldUntil = 0,
		items = {},   -- [item id] = how many you carry
		effects = {}, -- [item id] = os.time() when its effect ends
		trails = {},  -- [trail id] = true when owned
		trail = "",   -- equipped trail id ("" = none)
		receipts = {}, -- ids of the latest Robux purchases, so one is never granted twice
	}
end

-- fix up saves made by older versions of the game
local function migrate(d)
	d.owned.Kiulu = nil -- the Wooden Bucket used to have a Finnish id
	if d.equipped == "Kiulu" then d.equipped = "WoodenBucket" end
	d.owned.WoodenBucket = true
	if GameMath.getBucket(d.equipped).id ~= d.equipped then d.equipped = "WoodenBucket" end
	d.items, d.effects, d.trails, d.trail = d.items or {}, d.effects or {}, d.trails or {}, d.trail or ""
	d.receipts = d.receipts or {}
end

---------------------------------------------------------------- messages
function PlayerData.notify(plr, text, kind)
	Remotes.Notify:FireClient(plr, text, kind or "info")
end

function PlayerData.notifyAll(text, kind)
	Remotes.Notify:FireAllClients(text, kind or "info")
end

---------------------------------------------------------------- values
-- game-pass multipliers: frost, sisu, sauna warm-up
function PlayerData.passMult(st)
	local frost, sisu, warm = 1, 1, 1
	if st.passes.DoubleFrost then frost *= 2 end
	if st.passes.VIP then frost *= 1.25; warm *= 1.25 end
	if st.passes.DoubleSisu then sisu *= 2 end
	return frost, sisu, warm
end

-- multipliers from items that are active right now: frost, sisu, cold rise
function PlayerData.boostMult(st)
	local frost, sisu, cold, t = 1, 1, 1, os.time()
	for id, ends in pairs(st.data.effects) do
		local item = ends > t and GameMath.findById(Config.ITEMS, id)
		if item then
			frost *= item.frostMult or 1
			sisu *= item.sisuMult or 1
			cold *= item.coldMult or 1
		end
	end
	return frost, sisu, cold
end

-- copy the saved values to attributes the client UI reads
function PlayerData.sync(plr, st)
	local d = st.data
	plr:SetAttribute("Frost", math.floor(d.frost))
	plr:SetAttribute("Sisu", math.floor(d.sisu))
	plr:SetAttribute("Wins", d.wins)
	plr:SetAttribute("BestTime", math.floor(d.best))
	plr:SetAttribute("Trophies", d.trophies)
	plr:SetAttribute("RankedWins", d.rankedWins)
	plr:SetAttribute("Equipped", d.equipped)
	plr:SetAttribute("ShieldUntil", d.shieldUntil)
	plr:SetAttribute("DailyNext", d.dailyLast + Config.DAILY.cooldown)
	plr:SetAttribute("DailyStreak", d.dailyStreak)
	for _, b in ipairs(Config.BUCKETS) do
		plr:SetAttribute("Own_" .. b.id, d.owned[b.id] == true)
	end
	for _, u in ipairs(Config.UPGRADES) do
		plr:SetAttribute("Up_" .. u.id, d.up[u.id] or 0)
	end
	for _, gp in ipairs(Config.GAMEPASSES) do
		plr:SetAttribute("Pass_" .. gp.key, st.passes[gp.key] == true)
	end
	for _, item in ipairs(Config.ITEMS) do
		plr:SetAttribute("Item_" .. item.id, d.items[item.id] or 0)
		plr:SetAttribute("Effect_" .. item.id, d.effects[item.id] or 0)
	end
	for _, trail in ipairs(Config.TRAILS) do
		plr:SetAttribute("OwnTrail_" .. trail.id, d.trails[trail.id] == true)
	end
	plr:SetAttribute("Trail", d.trail)
	local stats = plr:FindFirstChild("leaderstats")
	if stats then
		stats.Frost.Value = math.floor(d.frost)
		stats.Resistance.Value = math.floor(d.sisu)
		stats.Wins.Value = d.wins
		stats.Trophies.Value = d.trophies
	end
	st.shownSisu = math.floor(d.sisu)
end

-- Frost only (cheaper than a full sync)
function PlayerData.syncFrost(plr, st)
	local frost = math.floor(st.data.frost)
	plr:SetAttribute("Frost", frost)
	local stats = plr:FindFirstChild("leaderstats")
	if stats then stats.Frost.Value = frost end
end

-- Resistance (saved as `sisu`) changes every tick while training: update only what changed
function PlayerData.syncSisu(plr, st)
	local sisu = math.floor(st.data.sisu)
	if sisu == st.shownSisu then return end
	st.shownSisu = sisu
	plr:SetAttribute("Sisu", sisu)
	local stats = plr:FindFirstChild("leaderstats")
	if stats then stats.Resistance.Value = sisu end
end

---------------------------------------------------------------- load / save
local function loadSaved(plr)
	if not store then return nil, false end
	for attempt = 1, 3 do
		local ok, result = pcall(store.GetAsync, store, "u" .. plr.UserId)
		if ok then return result, true end
		warn("[PlayerData] load failed (" .. attempt .. "): " .. tostring(result))
		if tostring(result):find("Studio") then break end
		task.wait(1.5)
	end
	return nil, false
end

local function makeLeaderstats(plr)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	for _, name in ipairs({ "Frost", "Resistance", "Wins", "Trophies" }) do
		local v = Instance.new("IntValue")
		v.Name = name
		v.Parent = stats
	end
	stats.Parent = plr
end

-- creates the player's state and loads their save; returns nil if they left
function PlayerData.load(plr)
	makeLeaderstats(plr)
	local st = {
		data = defaults(),
		passes = {},     -- owned game passes
		savedTop = {},   -- last values written to the world-top lists
		cold = 0,        -- 0..100, at 100 you freeze
		unclaimed = 0,   -- Frost earned in the water, banked when you climb out
		zone = "Outside",
		loaded = false,
	}
	PlayerData.state[plr] = st

	local saved, ok = loadSaved(plr)
	if not plr.Parent then
		PlayerData.state[plr] = nil
		return nil
	end
	if type(saved) == "table" then
		for k, v in pairs(saved) do st.data[k] = v end
		migrate(st.data)
		for field in pairs(topStores) do st.savedTop[field] = math.floor(st.data[field]) end
	end
	st.noSave = not ok

	for _, gp in ipairs(Config.GAMEPASSES) do
		if gp.id ~= 0 then
			local okPass, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, plr.UserId, gp.id)
			if okPass and owns then st.passes[gp.key] = true end
		end
	end

	st.loaded = true
	PlayerData.sync(plr, st)
	plr:SetAttribute("Cold", 0)
	plr:SetAttribute("Loaded", true)
	if st.noSave then
		local msg = RunService:IsStudio() and "Studio: saving is off (enable API access to test saves)"
			or "Your data couldn't load. Progress won't save this session."
		task.delay(4, PlayerData.notify, plr, msg, "error")
	end
	return st
end

-- saves still running; BindToClose waits until this is 0
PlayerData.pending = 0

local function write(plr, st)
	local d = st.data
	local ok, err = pcall(store.UpdateAsync, store, "u" .. plr.UserId, function() return d end)
	if not ok then warn("[PlayerData] save failed: " .. tostring(err)) end
	-- world-top lists only need a write when the value went up
	for field, ods in pairs(topStores) do
		local value = math.floor(d[field])
		if value > (st.savedTop[field] or 0) and pcall(ods.SetAsync, ods, tostring(plr.UserId), value) then
			st.savedTop[field] = value
		end
	end
	return ok
end

-- returns true when the main save went through.
-- One write per player at a time: a save asked for while another runs waits and then
-- writes the newer data; if one is already waiting, the new ask simply joins it.
function PlayerData.save(plr)
	local st = PlayerData.state[plr]
	if not st or not st.loaded or st.noSave or not store then return false end
	PlayerData.pending += 1
	if st.saving then
		if st.saveQueued then
			while st.saveQueued or st.saving do task.wait(0.2) end
			PlayerData.pending -= 1
			return st.lastSaveOk == true
		end
		st.saveQueued = true
		while st.saving do task.wait(0.2) end
		st.saveQueued = false
	end
	st.saving = true
	local okCall, ok = pcall(write, plr, st)
	ok = okCall and ok
	st.saving = false
	st.lastSaveOk = ok
	PlayerData.pending -= 1
	return ok
end

function PlayerData.saveAll()
	for plr in pairs(PlayerData.state) do
		task.spawn(PlayerData.save, plr)
	end
end

return PlayerData
