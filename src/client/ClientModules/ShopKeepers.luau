-- ShopKeepers: the NPCs behind the Manor shop counters turn their heads
-- to look at you. Runs only on your screen; every keeper part is anchored,
-- so we just move the head (and its hat) with CFrames.
local Players = game:GetService("Players")

local player = Players.LocalPlayer

local ShopKeepers = {}

local LOOK_RANGE = 45            -- studs: farther away the keeper looks ahead
local MAX_YAW = math.rad(70)     -- how far the head can turn sideways
local MAX_PITCH = math.rad(30)   -- and up/down
local TURN_SPEED = 6

local keepers = {} -- [Model] = { head, pivot, headRest, gear = { {part, offset} }, yaw, pitch }
local lastScan = -math.huge

local function add(model)
	local head = model:FindFirstChild("Head")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not head or not root then return end
	local headRest = head.CFrame
	-- the neck: bottom of the head, turned like the body
	local neck = headRest * CFrame.new(0, -head.Size.Y / 2, 0)
	local pivot = CFrame.new(neck.Position) * root.CFrame.Rotation
	local entry = { head = head, pivot = pivot, headRest = pivot:ToObjectSpace(headRest), gear = {}, yaw = 0, pitch = 0 }
	local gear = model:FindFirstChild("HeadGear")
	if gear then
		for _, p in ipairs(gear:GetDescendants()) do
			if p:IsA("BasePart") then table.insert(entry.gear, { p, headRest:ToObjectSpace(p.CFrame) }) end
		end
	end
	keepers[model] = entry
end

-- keepers stream in and out with the Manor: look for new ones now and then
local function scan()
	for model, e in pairs(keepers) do
		if not model.Parent or not e.head.Parent then keepers[model] = nil end
	end
	local map = workspace:FindFirstChild("Map")
	local manor = map and map:FindFirstChild("Manor")
	local stations = manor and manor:FindFirstChild("Stations")
	if not stations then return end
	for _, station in ipairs(stations:GetChildren()) do
		local model = station:FindFirstChild("Keeper")
		if model and not keepers[model] then add(model) end
	end
end

-- every frame from the Client loop
function ShopKeepers.update(dt, now)
	if now - lastScan > 2 then
		lastScan = now
		scan()
	end
	local char = player.Character
	local target = char and char:FindFirstChild("Head")
	local alpha = 1 - math.exp(-TURN_SPEED * dt)
	for _, e in pairs(keepers) do
		local yaw, pitch = 0, 0
		if target then
			local rel = e.pivot:PointToObjectSpace(target.Position)
			if rel.Magnitude < LOOK_RANGE and rel.Z < 2 then -- in front of the counter
				yaw = math.clamp(math.atan2(-rel.X, -rel.Z), -MAX_YAW, MAX_YAW)
				pitch = math.clamp(math.atan2(rel.Y, Vector2.new(rel.X, rel.Z).Magnitude), -MAX_PITCH, MAX_PITCH)
			end
		end
		if math.abs(yaw - e.yaw) > 0.001 or math.abs(pitch - e.pitch) > 0.001 then
			e.yaw += (yaw - e.yaw) * alpha
			e.pitch += (pitch - e.pitch) * alpha
			local headCf = e.pivot * CFrame.Angles(0, e.yaw, 0) * CFrame.Angles(e.pitch, 0, 0) * e.headRest
			e.head.CFrame = headCf
			for _, g in ipairs(e.gear) do
				g[1].CFrame = headCf * g[2]
			end
		end
	end
end

return ShopKeepers
