-- Items: the Manor shops.
--   Warm-Up Shop + Boost Bar: one-use items. Buying puts them in your bag,
--   using one removes it and starts its effect (see PlayerData.boostMult).
--   Style Shop: trails, bought once, shown behind your character.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Format = require(Shared.Format)

local PlayerData = require(script.Parent.PlayerData)

local Items = {}

local MAX_STACK = 99

-- warm-up items are off in the Ranked pool so matches stay fair
local function inRanked(st)
	local hole = st.runStart and Config.HOLES[st.runHole]
	return hole and hole.ranked
end

---------------------------------------------------------------- trails
function Items.applyTrail(plr, st)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	for _, name in ipairs({ "StyleTrail", "TrailTop", "TrailBottom" }) do
		local old = hrp:FindFirstChild(name)
		if old then old:Destroy() end
	end
	local def = GameMath.findById(Config.TRAILS, st.data.trail)
	if not def then return end

	local top = Instance.new("Attachment")
	top.Name = "TrailTop"
	top.Position = Vector3.new(0, 0.8, 0)
	top.Parent = hrp
	local bottom = Instance.new("Attachment")
	bottom.Name = "TrailBottom"
	bottom.Position = Vector3.new(0, -1.2, 0)
	bottom.Parent = hrp

	local trail = Instance.new("Trail")
	trail.Name = "StyleTrail"
	trail.Attachment0, trail.Attachment1 = top, bottom
	trail.Color = ColorSequence.new(def.colors[1], def.colors[2])
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Lifetime = 0.6
	trail.LightEmission = 0.5
	trail.FaceCamera = true
	trail.Parent = hrp
end

---------------------------------------------------------------- shop actions
-- each returns ok, message (called through Shop.doAction)
Items.actions = {}
local actions = Items.actions

function actions.BuyItem(plr, st, id)
	local item = GameMath.findById(Config.ITEMS, id)
	if not item or not item.price then return false, "Unknown item" end
	local d = st.data
	if (d.items[id] or 0) >= MAX_STACK then return false, "Your bag is full" end
	if d.frost < item.price then return false, "Not enough Frost" end
	d.frost -= item.price
	d.items[id] = (d.items[id] or 0) + 1
	PlayerData.sync(plr, st)
	return true, "Bought " .. item.name .. "! Use it from your bag."
end

function actions.UseItem(plr, st, id)
	local item = GameMath.findById(Config.ITEMS, id)
	local d = st.data
	if not item or (d.items[id] or 0) <= 0 then return false, "You don't have that" end
	if st.frozen then return false, "You're frozen solid!" end
	if (item.warmNow or item.coldMult) and inRanked(st) then
		return false, "Warm-up items don't work in Ranked"
	end
	if item.warmNow then
		if st.cold < 1 then return false, "You're already warm" end
		st.cold = math.max(0, st.cold - item.warmNow)
		plr:SetAttribute("Cold", math.floor(st.cold))
	end
	if item.time then
		d.effects[id] = math.max(d.effects[id] or 0, os.time()) + item.time
	end
	d.items[id] -= 1
	-- forget effects that ended long ago
	for effectId, ends in pairs(d.effects) do
		if ends < os.time() then d.effects[effectId] = nil end
	end
	PlayerData.sync(plr, st)
	return true, item.icon .. " " .. item.name .. (item.time and (" · " .. Format.time(item.time)) or "")
end

function actions.BuyTrail(plr, st, id)
	local def = GameMath.findById(Config.TRAILS, id)
	if not def or not def.price then return false, "Unknown trail" end
	local d = st.data
	if d.trails[id] then return false, "Already owned" end
	if d.frost < def.price then return false, "Not enough Frost" end
	d.frost -= def.price
	d.trails[id] = true
	d.trail = id
	PlayerData.sync(plr, st)
	Items.applyTrail(plr, st)
	return true, "Bought " .. def.name .. "!"
end

-- id = "" takes the trail off
function actions.EquipTrail(plr, st, id)
	local d = st.data
	if type(id) ~= "string" or (id ~= "" and not d.trails[id]) then return false, "Not owned" end
	d.trail = id
	PlayerData.sync(plr, st)
	Items.applyTrail(plr, st)
	local def = GameMath.findById(Config.TRAILS, id)
	return true, def and ("Equipped " .. def.name) or "Trail off"
end

---------------------------------------------------------------- Robux
-- a developer product was bought: give it and return its name (nil = not an item)
function Items.grantProduct(plr, st, productId)
	local d = st.data
	for _, item in ipairs(Config.ITEMS) do
		if item.productId and item.productId ~= 0 and item.productId == productId then
			d.items[item.id] = (d.items[item.id] or 0) + 1
			return item.name
		end
	end
	for _, def in ipairs(Config.TRAILS) do
		if def.productId and def.productId ~= 0 and def.productId == productId then
			d.trails[def.id] = true
			d.trail = def.id
			Items.applyTrail(plr, st)
			return def.name
		end
	end
	return nil
end

return Items
