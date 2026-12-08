-- Map border: red moving diagonal stripes on the invisible edge wall when you walk up to it.
-- Event-driven, so it costs nothing while you are away from the edge:
--   * each wall in Workspace.Map.Border has a thin "Trigger" slab on its inner side
--   * only when your character's root part touches a slab does a per-frame loop start
--   * the loop moves the stripes to where you stand and fades them in as you get closer
--   * it removes the stripes and stops itself as soon as you step out of the slab
-- Each stripe is a Beam: a flat ribbon with a built-in fade along its length.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Border = {}

local SHOW_AT = 7.5 -- studs from the wall (about 2 m): the stripes start to appear
local FULL_AT = 3.5 -- studs from the wall (about 1 m): fully visible
local LEAVE_AT = 11 -- a bit past the slab depth (10): you have left, stop the loop
local COLOR = Color3.fromRGB(255, 40, 40)
local COUNT = 16 -- stripes
local GAP = 3 -- studs between stripes along the wall
local HEIGHT = 22 -- studs each stripe spans vertically (it runs at 45 degrees)
local HALF_WIDTH = COUNT * GAP / 2
local SPEED = 1.5 -- studs per second the stripes slide

local player = Players.LocalPlayer
local active = {} -- wall -> { host, stripes, plane, inward }
local loop

local function makeStripes()
	-- an invisible host part on the wall face; local X runs along the wall, -Z into the map
	local host = Instance.new("Part")
	host.Name = "BorderStripes"
	host.Anchored = true
	host.CanCollide = false
	host.CanTouch = false
	host.CanQuery = false
	host.Transparency = 1
	host.Size = Vector3.new(1, 1, 1)
	local stripes = {}
	for i = 1, COUNT do
		local a0 = Instance.new("Attachment")
		local a1 = Instance.new("Attachment")
		a0.Parent = host
		a1.Parent = host
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.FaceCamera = false
		beam.Segments = 10 -- enough points for the fade along its length
		beam.Width0 = 1.2
		beam.Width1 = 1.2
		beam.Color = ColorSequence.new(COLOR)
		beam.LightInfluence = 0
		beam.Transparency = NumberSequence.new(1)
		beam.Parent = host
		stripes[i] = { a0 = a0, a1 = a1, beam = beam, shown = -1 }
	end
	host.Parent = workspace.CurrentCamera -- local only
	return host, stripes
end

local function release(wall)
	local a = active[wall]
	if a then
		a.host:Destroy() -- also removes its beams
		active[wall] = nil
	end
end

local function step()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local slide = (os.clock() * SPEED) % GAP
	for wall, a in pairs(active) do
		local d = root and (root.Position - a.plane):Dot(a.inward) -- distance to the wall face
		if not d or d > LEAVE_AT then
			release(wall)
		else
			local t = math.clamp((SHOW_AT - d) / (SHOW_AT - FULL_AT), 0, 1)
			local onWall = root.Position - a.inward * (d - 0.05)
			-- stay on whole-GAP steps along the wall so the stripes don't drift as you walk
			local along = Vector3.new(-a.inward.Z, 0, a.inward.X)
			local u = onWall:Dot(along)
			local snapped = onWall + along * (math.floor(u / GAP) * GAP - u)
			a.host.CFrame = CFrame.lookAt(snapped, snapped + a.inward)
			local shift = u - math.floor(u / GAP) * GAP -- where you stand inside one gap
			for i, s in ipairs(a.stripes) do
				local x = (i - 0.5 - COUNT / 2) * GAP + slide
				s.a0.Position = Vector3.new(x - HEIGHT / 2, -HEIGHT / 2, 0)
				s.a1.Position = Vector3.new(x + HEIGHT / 2, HEIGHT / 2, 0)
				-- fade toward the left and right ends of the set, and with distance
				local e = math.clamp((1 - math.abs(x - shift) / HALF_WIDTH) / 0.5, 0, 1)
				local alpha = math.floor(t * e * 20 + 0.5) / 20 -- 20 steps: rebuild only on change
				if alpha ~= s.shown then
					s.shown = alpha
					local tr = 1 - 0.8 * alpha
					s.beam.Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.3, tr),
						NumberSequenceKeypoint.new(0.7, tr),
						NumberSequenceKeypoint.new(1, 1),
					})
				end
			end
		end
	end
	if next(active) == nil then
		loop:Disconnect()
		loop = nil
	end
end

local function onTouched(wall, hit)
	if active[wall] or hit.Name ~= "HumanoidRootPart" or hit.Parent ~= player.Character then
		return
	end
	local inward = wall:GetAttribute("Inward")
	local half = math.abs(wall.Size:Dot(inward)) / 2
	local host, stripes = makeStripes()
	active[wall] = { host = host, stripes = stripes, plane = wall.Position + inward * half, inward = inward }
	if not loop then
		loop = RunService.RenderStepped:Connect(step)
	end
end

local function watch(wall)
	local trigger = wall:WaitForChild("Trigger")
	trigger.Touched:Connect(function(hit)
		onTouched(wall, hit)
	end)
end

function Border.start()
	task.spawn(function() -- the Border model streams in as one persistent model
		local model = workspace:WaitForChild("Map"):WaitForChild("Border")
		model.ChildAdded:Connect(function(wall)
			task.spawn(watch, wall)
		end)
		for _, wall in ipairs(model:GetChildren()) do
			task.spawn(watch, wall)
		end
	end)
end

return Border
