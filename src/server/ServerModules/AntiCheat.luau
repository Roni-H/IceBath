-- AntiCheat: catches impossible movement and puts the player back where they were.
-- It never kicks or bans. On Roblox your character's position comes from your own
-- device, so lag spikes, physics flings and slow phones can look like cheating for a
-- moment. A wrong correction costs a legit player one step; a wrong ban would cost
-- them the game. Pulling cheaters back is enough to make the cheat useless.
--   * speed / teleport: a distance budget that refills a bit faster than walking and
--     can save up 2 seconds, so catching up after a short lag spike is still fine
--   * flying: staying in the air, not falling, high above any ground for seconds
--   * leaving the map (noclip through the border): back inside
-- A correction moves you back and holds your character on the server for one second
-- (the server takes over its physics), because a cheat that keeps writing positions
-- would otherwise overwrite the move straight away.
-- Runs on the server 4 times a second per player and asks nothing of the client.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PlayerData = require(script.Parent.PlayerData)

local AntiCheat = {}

local CHECK_EVERY = 0.25 -- seconds
local SPEED_SLACK = 1.3 -- allowed speed = WalkSpeed * 1.3 + 6 studs/s
local SPEED_EXTRA = 6
local BUDGET_SECONDS = 2 -- movement saved up during a lag spike this long is still allowed
local TELEPORT_GRACE = 4 -- studs over the budget before it counts
local GROUND_PROBE = 18 -- studs below the root that count as "near ground" (a jump is ~7)
local HOVER_LIMIT = 3 -- seconds in the air without falling
local LOG_EVERY = 30 -- seconds between log lines for the same player
local HOLD_TIME = 1 -- seconds the server keeps a corrected character

local watch = {} -- [Player] = { char, last, safe, budget, hover, flags, loggedAt, holdUntil }
local bounds -- inner faces of the border walls

local probeParams = RaycastParams.new()
probeParams.FilterType = Enum.RaycastFilterType.Exclude
probeParams.IgnoreWater = false -- swimming at the surface counts as near ground

local function readBounds()
	local map = workspace:FindFirstChild("Map")
	local border = map and map:FindFirstChild("Border")
	if not border then return end
	bounds = { minX = -math.huge, maxX = math.huge, minZ = -math.huge, maxZ = math.huge }
	for _, wall in ipairs(border:GetChildren()) do
		local inward = wall:GetAttribute("Inward")
		if inward then
			local face = wall.Position + inward * (math.abs(wall.Size:Dot(inward)) / 2)
			if inward.X > 0 then bounds.minX = face.X
			elseif inward.X < 0 then bounds.maxX = face.X
			elseif inward.Z > 0 then bounds.minZ = face.Z
			else bounds.maxZ = face.Z end
		end
	end
end

local function outsideMap(pos)
	return bounds ~= nil and (pos.X < bounds.minX - 1 or pos.X > bounds.maxX + 1
		or pos.Z < bounds.minZ - 1 or pos.Z > bounds.maxZ + 1)
end

-- a wide box swept down from the root, so standing on an edge still counts
local function nearGround(char, pos)
	probeParams.FilterDescendantsInstances = { char }
	return workspace:Blockcast(CFrame.new(pos), Vector3.new(3, 1, 3), Vector3.new(0, -GROUND_PROBE, 0), probeParams) ~= nil
end

local function report(plr, w, reason)
	w.flags += 1
	if os.clock() - w.loggedAt >= LOG_EVERY then
		w.loggedAt = os.clock()
		warn(("[AntiCheat] %s (%d): %s, pulled back (%d corrections this session)")
			:format(plr.Name, plr.UserId, reason, w.flags))
	end
end

local function check(plr, w, dt)
	local st = PlayerData.state[plr]
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not st or not hrp or not hum or hum.Health <= 0 then
		w.char = nil
		return
	end
	local pos = hrp.Position

	-- held after a correction: give the character back to its player when the time is up
	if w.holdUntil then
		if os.clock() < w.holdUntil then return end
		w.holdUntil = nil
		if hrp:CanSetNetworkOwnership() then hrp:SetNetworkOwner(plr) end
		w.last, w.budget = hrp.Position, 0
		return
	end

	-- new character, moved by the server, frozen or sitting: start over from here
	if w.char ~= char or st.serverMoved or st.frozen or hrp.Anchored or hum.SeatPart then
		st.serverMoved = false
		w.char, w.last, w.safe, w.budget, w.hover = char, pos, pos, 0, 0
		return
	end

	local reason
	-- speed / teleport (sideways only: falling fast is fine)
	local maxSpeed = hum.WalkSpeed * SPEED_SLACK + SPEED_EXTRA
	w.budget = math.min(w.budget + maxSpeed * dt, maxSpeed * BUDGET_SECONDS)
	local moved = ((pos - w.last) * Vector3.new(1, 0, 1)).Magnitude
	if moved > w.budget + TELEPORT_GRACE then
		reason = ("moved %d studs in %.2f s"):format(moved, dt)
	end
	w.budget = math.max(0, w.budget - moved)

	-- flying: in the air and not coming down
	local grounded = nearGround(char, pos)
	if grounded then
		w.hover = 0
	elseif pos.Y > w.last.Y - 0.5 then
		w.hover += dt
		if w.hover > HOVER_LIMIT then reason = reason or "flying" end
	else
		w.hover = math.max(0, w.hover - dt) -- falling
	end

	if not reason and outsideMap(pos) then reason = "outside the map" end

	if reason then
		if hrp:CanSetNetworkOwnership() then
			hrp:SetNetworkOwner(nil) -- the server holds it, so the client can't undo the move
			w.holdUntil = os.clock() + HOLD_TIME
		end
		char:PivotTo(CFrame.new(w.safe) * hrp.CFrame.Rotation)
		hrp.AssemblyLinearVelocity = Vector3.zero
		w.last, w.hover = w.safe, 0
		report(plr, w, reason)
	else
		w.last = pos
		if grounded then w.safe = pos end -- only real ground becomes the place to go back to
	end
end

function AntiCheat.start()
	readBounds()
	Players.PlayerRemoving:Connect(function(plr)
		watch[plr] = nil
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < CHECK_EVERY then return end
		local step = math.min(acc, 1)
		acc = 0
		for plr, st in pairs(PlayerData.state) do
			if st.loaded then
				local w = watch[plr]
				if not w then
					w = { flags = 0, loggedAt = -math.huge }
					watch[plr] = w
				end
				local ok, err = pcall(check, plr, w, step)
				if not ok then warn("[AntiCheat] check error: " .. tostring(err)) end
			end
		end
	end)
end

return AntiCheat
