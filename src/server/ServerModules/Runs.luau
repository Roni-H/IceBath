-- Runs: the core loop, ticked 10 times a second for every player.
--   In the water: Cold rises, unclaimed Frost grows. Climb out = Frost banked.
--   Cold reaches 100%: you freeze and the unclaimed Frost is lost.
--   Sauna/outside: Cold melts away. Training bench: Sisu grows.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Format = require(Shared.Format)

local Modules = script.Parent
local PlayerData = require(Modules.PlayerData)
local Zones = require(Modules.Zones)
local Rounds = require(Modules.Rounds)
local Ranked = require(Modules.Ranked)

local Runs = {}

local function now()
	return workspace:GetServerTimeNow()
end

---------------------------------------------------------------- start / end
function Runs.start(plr, st, hole)
	st.runStart = now()
	st.runHole = hole
	st.unclaimed = 0
	plr:SetAttribute("RunStart", st.runStart)
	plr:SetAttribute("Unclaimed", 0)
	plr:SetAttribute("Hole", hole)
	if Config.HOLES[hole].ranked then
		Ranked.enter(plr)
	else
		Rounds.enter(plr)
	end
end

-- claim = true: you climbed out alive and keep the Frost
function Runs.finish(plr, st, claim)
	if not st.runStart then return 0 end
	local runTime = now() - st.runStart
	local amount = math.floor(st.unclaimed)
	st.runStart = nil
	st.unclaimed = 0
	plr:SetAttribute("RunStart", nil)
	plr:SetAttribute("Unclaimed", 0)
	if claim then
		local d = st.data
		d.frost += amount
		d.totalFrost += amount
		local newBest = st.runHole == 1 and runTime > d.best -- best time counts in the main hole only
		if newBest then d.best = runTime end
		PlayerData.sync(plr, st)
		if amount > 0 then
			PlayerData.notify(plr, "+" .. Format.number(amount) .. " Frost claimed  ·  " .. Format.time(runTime), "claim")
		end
		if newBest and runTime >= 5 then
			PlayerData.notify(plr, "New personal best: " .. Format.time(runTime) .. "!", "best")
		end
	end
	Rounds.leave(plr)
	Ranked.leave(plr)
	return amount
end

---------------------------------------------------------------- freezing
local function iceBlock(cframe)
	local ice = Instance.new("Part")
	ice.Name = "FrozenBlock"
	ice.Size = Vector3.new(5, 7, 5)
	ice.CFrame = cframe * CFrame.new(0, 0.5, 0)
	ice.Anchored = true
	ice.CanCollide = false
	ice.Material = Enum.Material.Ice
	ice.Color = Color3.fromRGB(170, 220, 255)
	ice.Transparency = 0.35
	ice.Parent = workspace
	return ice
end

function Runs.freeze(plr, st)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	st.frozen = true
	local lost = Runs.finish(plr, st, false)
	st.zone = "Frozen"
	plr:SetAttribute("Zone", "Frozen")
	plr:SetAttribute("LastLost", lost)
	PlayerData.notify(plr, lost > 0 and ("You froze! " .. Format.number(lost) .. " unclaimed Frost sank.") or "You froze!", "freeze")

	-- stand up from a training bench first, or the seat weld drags us back
	if hum and hum.SeatPart then
		local weld = hum.SeatPart:FindFirstChild("SeatWeld")
		if weld then weld:Destroy() end
		hum.Sit = false
	end
	local ice
	if hrp then
		hrp.Anchored = true
		ice = iceBlock(hrp.CFrame)
	end
	task.delay(Config.FREEZE_TIME, function()
		if ice then ice:Destroy() end
		if plr.Parent and plr.Character == char and hrp and hrp.Parent then
			local spot = Zones.thawSpot()
			st.serverMoved = true -- AntiCheat: this jump is ours, not a teleport hack
			char:PivotTo(CFrame.lookAt(spot, spot + Vector3.new(0, 0, 1)))
			hrp.Anchored = false
		end
		st.frozen = false
	end)
end

---------------------------------------------------------------- tick
local function setAttr(plr, name, value)
	if plr:GetAttribute(name) ~= value then plr:SetAttribute(name, value) end
end

-- cold moves towards an equilibrium: rise pushes up, body heat (Sisu) pulls down
local function coldStep(st, rise, dt)
	st.cold = math.max(0, st.cold + (rise - GameMath.coldRegen(st.data.sisu) * st.cold / 100) * dt)
end

local function tickPlayer(plr, st, dt)
	if st.frozen then return end
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 then return end

	local d = st.data
	local thick = d.up.ThickSkin or 0
	local zone, hole, tier = Zones.find(char, hum, hrp.Position)

	-- entering / leaving / switching ice holes
	local wasInWater = st.zone == "Avanto"
	if zone == "Avanto" and wasInWater and st.runHole ~= hole then
		Runs.finish(plr, st, true)
		Runs.start(plr, st, hole)
	elseif zone == "Avanto" and not wasInWater then
		Runs.start(plr, st, hole)
	elseif zone ~= "Avanto" and wasInWater then
		Runs.finish(plr, st, true)
	end
	if zone ~= st.zone then
		st.zone = zone
		plr:SetAttribute("Zone", zone)
	end

	local frostMult, sisuMult, warmMult = PlayerData.passMult(st)
	local boostFrost, boostSisu, boostCold = PlayerData.boostMult(st)
	local ranked = zone == "Avanto" and Config.HOLES[hole] and Config.HOLES[hole].ranked
	if ranked and not Ranked.inMatch(plr) then
		-- ranked pool before a match (or during one you didn't start in): no cold, no Frost
	elseif zone == "Avanto" then
		local itemCold = ranked and 1 or boostCold -- warm-up items are off in Ranked
		coldStep(st, GameMath.coldRise(d.sisu, thick) * Ranked.coldMult(plr) * itemCold, dt)
		local runTime = now() - st.runStart
		st.unclaimed += GameMath.frostPerSec(runTime, d.up.FrostGreed or 0, frostMult * boostFrost * GameMath.sisuFrostMult(d.sisu)) * dt
		-- attributes go to every client: send at most 4 times a second
		if os.clock() - (st.unclaimedSentAt or 0) >= 0.25 then
			st.unclaimedSentAt = os.clock()
			setAttr(plr, "Unclaimed", math.floor(st.unclaimed))
		end
	else
		local warm = Config.WARM[zone] or Config.WARM.Outside
		if zone == "Sauna" then
			warm *= (1 + 0.2 * (d.up.SaunaLover or 0)) * warmMult
		end
		st.cold = math.max(0, st.cold - warm * dt)
	end

	-- Manor: +5 Frost every 2 s while you're inside
	if zone == "Manor" then
		local bonus = Config.MANOR_BONUS
		st.manorTimer = (st.manorTimer or 0) + dt
		if st.manorTimer >= bonus.every then
			st.manorTimer -= bonus.every
			d.frost += bonus.frost
			d.totalFrost += bonus.frost
			PlayerData.syncFrost(plr, st)
		end
	else
		st.manorTimer = 0
	end

	local sisuRate = 0
	if zone == "Training" and tier then
		-- any bench works: your own training level sets the speed
		sisuRate = GameMath.trainRate(GameMath.trainLevel(d.sisu), d.up.Coach or 0) * sisuMult * boostSisu
		d.sisu += sisuRate * dt
		PlayerData.syncSisu(plr, st)
	end
	setAttr(plr, "SisuRate", sisuRate)

	st.cold = math.min(st.cold, 100)
	setAttr(plr, "Cold", math.floor(st.cold)) -- whole percents keep network traffic low
	if zone == "Avanto" and st.cold >= 100 then
		Runs.freeze(plr, st)
	end
end

function Runs.start10HzLoop()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then return end
		local step = math.min(acc, 0.5)
		acc = 0
		for plr, st in pairs(PlayerData.state) do
			if st.loaded then
				local ok, err = pcall(tickPlayer, plr, st, step)
				if not ok then warn("[Runs] tick error: " .. tostring(err)) end
			end
		end
	end)
end

return Runs
