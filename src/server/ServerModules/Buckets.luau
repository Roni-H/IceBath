-- Buckets: the ice-water bucket in your hand and splashing other players.
-- The server picks the target and applies the cold, so it can't be cheated.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Remotes = Shared:WaitForChild("Remotes")
local PlayerData = require(script.Parent.PlayerData)

local Buckets = {}

---------------------------------------------------------------- bucket model
local CYLINDER_UP = CFrame.Angles(0, 0, math.rad(90))
local METAL = Color3.fromRGB(70, 75, 85)

local function addPart(model, root, grip, name, size, offset, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = grip * offset
	p.Color = color
	p.Material = material
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.CastShadow = false, false, false, true, false
	for k, v in pairs(props or {}) do p[k] = v end
	p.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = root, p
	weld.Parent = p
	return p
end

-- builds the bucket and welds it to the right hand (R15 or R6)
function Buckets.give(char, bucketId)
	local old = char:FindFirstChild("Bucket")
	if old then old:Destroy() end
	local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
	if not hand then return end
	local b = GameMath.getBucket(bucketId)
	local model = Instance.new("Model")
	model.Name = "Bucket"
	local grip = hand.CFrame * CFrame.new(0, hand.Name == "Right Arm" and -1 or -0.25, 0)

	-- invisible root welded to the hand; tilting the weld tips the bucket
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.CanCollide, root.CanQuery, root.CanTouch, root.Massless = false, false, false, true
	root.CFrame = grip
	root.Parent = model
	local hold = Instance.new("Weld")
	hold.Name = "Hold"
	hold.Part0, hold.Part1 = hand, root
	hold.C0 = hand.CFrame:ToObjectSpace(grip)
	hold.Parent = root

	local cylinder = { Shape = Enum.PartType.Cylinder }
	local bodyMaterial = b.id == "SlushTub" and Enum.Material.Metal or Enum.Material.Wood
	addPart(model, root, grip, "Body", Vector3.new(1.3, 1.4, 1.4), CFrame.new(0, -1.15, -0.2) * CYLINDER_UP, b.wood, bodyMaterial, cylinder)
	for _, y in ipairs({ -0.7, -1.6 }) do
		addPart(model, root, grip, "Band", Vector3.new(0.12, 1.48, 1.48), CFrame.new(0, y, -0.2) * CYLINDER_UP, METAL, Enum.Material.Metal, cylinder)
	end
	local water = addPart(model, root, grip, "Water", Vector3.new(0.08, 1.25, 1.25), CFrame.new(0, -0.52, -0.2) * CYLINDER_UP,
		b.water, Enum.Material.Glass, { Shape = Enum.PartType.Cylinder, Transparency = 0.15 })
	if b.id ~= "WoodenBucket" then -- better buckets have ice cubes floating in them
		for i, off in ipairs({ Vector3.new(0.25, 0, 0.1), Vector3.new(-0.2, 0.05, -0.35), Vector3.new(0.05, 0.1, -0.05) }) do
			addPart(model, root, grip, "IceCube", Vector3.new(0.35, 0.35, 0.35), CFrame.new(off + Vector3.new(0, -0.45, -0.2)) * CFrame.Angles(i, i * 2, 0),
				Color3.fromRGB(220, 245, 255), Enum.Material.Ice, { Transparency = 0.2 })
		end
	end
	addPart(model, root, grip, "Handle", Vector3.new(1.25, 0.22, 0.22), CFrame.new(0, -0.25, 0.42) * CYLINDER_UP, b.wood, Enum.Material.Wood, cylinder)
	if b.reflect then
		-- glowing water instead of a PointLight: 20 dynamic lights would be heavy on phones
		water.Material = Enum.Material.Neon
		water.Transparency = 0.1
	end
	model.Parent = char
end

-- lift the bucket forward and tip it so the water pours out
-- (the weld replicates to everyone and works for every avatar rig)
local function heave(char)
	local bucket = char:FindFirstChild("Bucket")
	local hold = bucket and bucket:FindFirstChild("Root") and bucket.Root:FindFirstChild("Hold")
	if not hold then return end
	local base = hold:GetAttribute("BaseCF")
	if not base then
		base = hold.C0
		hold:SetAttribute("BaseCF", base)
	end
	local tipped = CFrame.new(base.Position + Vector3.new(0, 2.2, -1.6)) * CFrame.Angles(math.rad(-115), 0, 0) * base.Rotation
	local function tween(to, duration)
		local from, t0 = hold.C0, os.clock()
		while hold.Parent do
			local a = math.min((os.clock() - t0) / duration, 1)
			hold.C0 = from:Lerp(to, 1 - (1 - a) ^ 2)
			if a >= 1 then break end
			RunService.Heartbeat:Wait()
		end
	end
	task.spawn(function()
		tween(tipped, 0.12)
		task.wait(0.2)
		tween(base, 0.22)
	end)
end

---------------------------------------------------------------- splashing
local function applyHit(thrower, target, bucket)
	local tst = PlayerData.state[target]
	if not tst or tst.frozen or tst.zone ~= "Avanto" then return end
	if tst.data.shieldUntil > os.time() then
		PlayerData.notify(thrower, target.DisplayName .. "'s Splash Shield blocked it!", "info")
		return
	end
	-- the Glacier Bucket blocks one splash every few seconds and sends it back
	if GameMath.getBucket(tst.data.equipped).reflect and os.clock() >= (tst.reflectReadyAt or 0) then
		tst.reflectReadyAt = os.clock() + Config.REFLECT_COOLDOWN
		PlayerData.notify(target, "Glacier Bucket blocked " .. thrower.DisplayName .. "'s splash!", "info")
		local st = PlayerData.state[thrower]
		if st and st.zone == "Avanto" and not st.frozen then
			st.cold = math.min(100, st.cold + bucket.cold)
			PlayerData.notify(thrower, "Splashed back! The cold came back at you.", "freeze")
		end
		return
	end
	tst.cold = math.min(100, tst.cold + bucket.cold)
	PlayerData.notify(target, "+" .. bucket.cold .. "% cold · " .. thrower.DisplayName .. " splashed you", "hit")
end

-- nearest player who can be splashed (in the water, not frozen) inside a wide arc in
-- front of `origin`; someone standing on the ice in between no longer eats the splash
local function findTarget(thrower, origin, look, range)
	local best, bestScore
	for other, ost in pairs(PlayerData.state) do
		local canHit = other ~= thrower and ost.loaded and ost.zone == "Avanto" and not ost.frozen
		local char = canHit and other.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 then
			local offset = hrp.Position - origin
			local flat = offset * Vector3.new(1, 0, 1)
			if offset.Magnitude <= range and flat.Magnitude > 0.3 then
				local dot = flat.Unit:Dot(look)
				local score = offset.Magnitude * (2 - dot)
				if dot > 0.2 and (not bestScore or score < bestScore) then
					best, bestScore = other, score
				end
			end
		end
	end
	return best
end

-- aim: the client's camera / VR hand direction if it is sane, else the body's facing
local function aimDirection(hrp, aim)
	local look = hrp.CFrame.LookVector * Vector3.new(1, 0, 1)
	if typeof(aim) == "Vector3" and aim == aim then -- aim == aim rules out NaN
		local flat = aim * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.1 and flat.Magnitude < 2 then look = flat end
	end
	return look.Magnitude > 0 and look.Unit or Vector3.new(0, 0, -1)
end

local function onSwing(plr, aim)
	local st = PlayerData.state[plr]
	if not st or not st.loaded or st.frozen then return end
	local bucket = GameMath.getBucket(st.data.equipped)
	if os.clock() - (st.lastSwing or 0) < bucket.cooldown - 0.05 then return end -- refill time
	st.lastSwing = os.clock()
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	local target = findTarget(plr, hrp.Position, aimDirection(hrp, aim), bucket.range)
	heave(char)
	Remotes.SwingFx:FireAllClients(plr, target, bucket.id)
	if target then
		task.delay(0.22, applyHit, plr, target, bucket) -- when the water lands
	end
end

function Buckets.start()
	Remotes.Swing.OnServerEvent:Connect(onSwing)
end

return Buckets
