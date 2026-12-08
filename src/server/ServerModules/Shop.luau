-- Shop: everything you can buy or claim.
--   Frost purchases (buckets, upgrades), the daily reward,
--   world prompts (bucket pedestals, Ice Coach, stalls) and Robux purchases.
--   Manor shop items and trails live in Items; their actions run through here.
-- Nothing the client sends is trusted: it only names an action and an item id,
-- the server checks types, prices, ownership and balances itself.
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Format = require(Shared.Format)
local Remotes = Shared:WaitForChild("Remotes")

local Modules = script.Parent
local PlayerData = require(Modules.PlayerData)
local Buckets = require(Modules.Buckets)
local Items = require(Modules.Items)

local Shop = {}

local Map = workspace:WaitForChild("Map")

---------------------------------------------------------------- Frost actions
-- each returns ok, message
local actions = {}

function actions.BuyBucket(plr, st, id)
	local d = st.data
	local b = GameMath.findById(Config.BUCKETS, id)
	if not b then return false, "Unknown item" end
	if d.owned[b.id] then return false, "Already owned" end
	if d.frost < b.price then return false, "Not enough Frost" end
	d.frost -= b.price
	d.owned[b.id] = true
	d.equipped = b.id
	PlayerData.sync(plr, st)
	if plr.Character then Buckets.give(plr.Character, b.id) end
	return true, "Bought " .. b.name .. "!"
end

function actions.Equip(plr, st, id)
	if type(id) ~= "string" or not st.data.owned[id] then return false, "Not owned" end
	st.data.equipped = id
	PlayerData.sync(plr, st)
	if plr.Character then Buckets.give(plr.Character, id) end
	return true, "Equipped " .. GameMath.getBucket(id).name
end

function actions.BuyUpgrade(plr, st, id)
	local d = st.data
	local u = GameMath.findById(Config.UPGRADES, id)
	if not u then return false, "Unknown upgrade" end
	local level = d.up[u.id] or 0
	if level >= u.max then return false, "Maxed out" end
	local cost = GameMath.upgradeCost(u, level)
	if d.frost < cost then return false, "Not enough Frost" end
	d.frost -= cost
	d.up[u.id] = level + 1
	PlayerData.sync(plr, st)
	return true, u.name .. " level " .. (level + 1) .. "!"
end

-- daily reward: the streak grows if you come back within 48 h
function actions.ClaimDaily(plr, st)
	local d, daily, t = st.data, Config.DAILY, os.time()
	if t < d.dailyLast + daily.cooldown then return false, "Come back later" end
	d.dailyStreak = (t - d.dailyLast <= daily.window) and math.min(d.dailyStreak + 1, daily.maxStreak) or 1
	local reward = GameMath.dailyReward(d.dailyStreak)
	d.dailyLast = t
	d.frost += reward
	d.totalFrost += reward
	PlayerData.sync(plr, st)
	return true, "Day " .. d.dailyStreak .. " reward: +" .. Format.number(reward) .. " Frost"
end

local ACTION_RATE = 8 -- actions per second on average
local ACTION_BURST = 16 -- a quick burst of clicks is fine

function Shop.doAction(plr, action, arg)
	-- the remote's arguments come from the client: only short strings are accepted
	if type(action) ~= "string" or (arg ~= nil and type(arg) ~= "string") or #action > 32 or (arg and #arg > 40) then
		return false, "Bad request"
	end
	local st = PlayerData.state[plr]
	if not st or not st.loaded then return false, "Still loading..." end
	-- token bucket: spamming the remote does nothing but waste the spammer's tokens
	local t = os.clock()
	st.actionTokens = math.min(ACTION_BURST, (st.actionTokens or ACTION_BURST) + (t - (st.actionAt or t)) * ACTION_RATE)
	st.actionAt = t
	if st.actionTokens < 1 then return false, "Slow down!" end
	st.actionTokens -= 1
	local handler = actions[action] or Items.actions[action]
	if not handler then return false, "Unknown action" end
	return handler(plr, st, arg)
end

---------------------------------------------------------------- world prompts
-- bucket pedestals (E = buy or equip) and the Ice Coach (E = upgrade)
local function hookBucketShop()
	for _, prompt in ipairs(Map.BucketShop:GetDescendants()) do
		if prompt:IsA("ProximityPrompt") then
			prompt.Triggered:Connect(function(plr)
				local st = PlayerData.state[plr]
				if not st then return end
				local ok, msg
				local bucketId = prompt:GetAttribute("BucketId")
				local upgradeId = prompt:GetAttribute("Upgrade")
				if bucketId then
					ok, msg = Shop.doAction(plr, st.data.owned[bucketId] and "Equip" or "BuyBucket", bucketId)
				elseif upgradeId then
					ok, msg = Shop.doAction(plr, "BuyUpgrade", upgradeId)
				end
				if msg then PlayerData.notify(plr, msg, ok and "claim" or "error") end
			end)
		end
	end
end

local function findPass(key)
	for _, gp in ipairs(Config.GAMEPASSES) do
		if gp.key == key then return gp end
	end
	return nil
end

-- game-pass signs in the world (E = buy)
local function hookPassSigns()
	for _, prompt in ipairs(Map.Stalls:GetDescendants()) do
		if prompt:IsA("ProximityPrompt") and prompt.Name == "PassPrompt" then
			local gp = findPass(prompt.Parent:GetAttribute("PassKey"))
			prompt.Triggered:Connect(function(plr)
				local st = PlayerData.state[plr]
				if not st or not gp then return end
				if st.passes[gp.key] then
					PlayerData.notify(plr, "You already own " .. gp.name .. "!", "info")
				elseif gp.id == 0 then
					PlayerData.notify(plr, gp.name .. ": coming soon!", "info")
				else
					MarketplaceService:PromptGamePassPurchase(plr, gp.id)
				end
			end)
		end
	end
end

-- stations: parts named PromptPart with a StationType open a menu on the client
local STATION_TEXT = { Shop = "Bucket Shop", Upgrades = "Upgrades", Rewards = "Daily Reward",
	Gamepasses = "Passes & Boosts", FrostPacks = "Frost Packs", SisuPacks = "Resistance Training",
	WarmUp = "Warm-Up Shop", Boosts = "Boost Bar", Style = "Style Shop" }

local function hookStations()
	local parts = Map.Manor.Stations:GetDescendants()
	for _, p in ipairs(Map.Stalls:GetDescendants()) do table.insert(parts, p) end
	for _, part in ipairs(parts) do
		if part:IsA("BasePart") and part.Name == "PromptPart" then
			local kind = part:GetAttribute("StationType")
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Open"
			prompt.ObjectText = STATION_TEXT[kind] or kind
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 12
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			prompt.Triggered:Connect(function(plr)
				Remotes.OpenStation:FireClient(plr, kind)
			end)
		end
	end
end

---------------------------------------------------------------- Robux
-- Robux rewards are only ever given from Roblox's own purchase signals below,
-- never from a remote, so a client can't ask for them.

-- does Roblox say this player owns the pass? (a few tries: the web call can fail)
local function ownsPass(plr, passId)
	for attempt = 1, 4 do
		local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, plr.UserId, passId)
		if ok and owns then return true end
		if not plr.Parent then return false end
		task.wait(attempt * 2)
	end
	return false
end

local function onPassBought(plr, passId, purchased)
	local st = PlayerData.state[plr]
	if not purchased or not st or type(passId) ~= "number" then return end
	for _, gp in ipairs(Config.GAMEPASSES) do
		if gp.id ~= 0 and gp.id == passId and not st.passes[gp.key] then
			-- double-check with Roblox before turning the pass on
			if ownsPass(plr, passId) then
				st.passes[gp.key] = true
				PlayerData.sync(plr, st)
				PlayerData.notify(plr, "Thanks! " .. gp.name .. " is active.", "best")
			elseif plr.Parent then
				-- a real buyer still gets it: passes are checked again every time you join
				PlayerData.notify(plr, "Thanks! " .. gp.name .. " will be active the next time you join.", "info")
			end
		end
	end
end

-- gives what a developer product contains; returns its name (nil = unknown product)
local function grantProduct(plr, st, productId)
	for _, p in ipairs(Config.PRODUCTS) do
		if p.id ~= 0 and p.id == productId then
			local d = st.data
			if p.frost then d.frost += p.frost end
			if p.sisuSeconds then
				local _, sisuMult = PlayerData.passMult(st)
				d.sisu += p.sisuSeconds * GameMath.trainRate(1, d.up.Coach or 0) * sisuMult
			end
			if p.shield then d.shieldUntil = math.max(d.shieldUntil, os.time()) + p.shield end
			return p.name
		end
	end
	return Items.grantProduct(plr, st, productId)
end

local RECEIPTS_KEPT = 50

-- developer products (Frost packs, Resistance packs, Splash Shield, Manor items, trails)
local function processReceipt(info)
	local plr = Players:GetPlayerByUserId(info.PlayerId)
	local st = plr and PlayerData.state[plr]
	-- not here or not loaded yet: Roblox asks again later (also on their next join)
	if not st or not st.loaded then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- their save didn't load this session: anything given now would be lost, so wait
	if st.noSave and not RunService:IsStudio() then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local d = st.data
	-- Roblox can send the same receipt twice (retries, server crash): never grant twice
	if table.find(d.receipts, info.PurchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local name = grantProduct(plr, st, info.ProductId)
	if not name then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	table.insert(d.receipts, info.PurchaseId)
	if #d.receipts > RECEIPTS_KEPT then table.remove(d.receipts, 1) end
	PlayerData.sync(plr, st)
	PlayerData.notify(plr, "Thanks! " .. name .. " delivered.", "best")
	-- only tell Roblox it's done once the save went through; if it didn't, Roblox retries
	-- and the receipt id above stops a second grant
	if not RunService:IsStudio() and not PlayerData.save(plr) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function Shop.start()
	Remotes.Action.OnServerInvoke = Shop.doAction
	hookBucketShop()
	hookPassSigns()
	hookStations()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onPassBought)
	MarketplaceService.ProcessReceipt = processReceipt
end

return Shop
