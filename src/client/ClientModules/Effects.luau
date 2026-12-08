-- Effects: everything that is just for looks.
--   screen frost + color + blur + shake as you get colder (no shake/blur/flash in VR)
--   splash sound the moment you hit the water
--   snow around your camera, light mode for slow devices
--   frosty breath, sauna steam and ice crystals on every player
--   far-away players: no particles and no trail
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)

local UI = require(script.Parent.UI)
local Sound = require(script.Parent.Sound)
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local Effects = {}

-- light mode: phones start in it, anything under ~35 FPS switches to it
local lowQuality = UI.IS_PHONE
function Effects.isLowQuality() return lowQuality end

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

---------------------------------------------------------------- screen cold effects
-- frost creeping in from the four screen edges (drawn under the HUD)
local vignette = UI.new("Frame", { Name = "Frost", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0 }, UI.gui)
local edges = {}
for i, spec in ipairs({
	{ UDim2.new(0, 0, 0, 0), UDim2.new(0.28, 0, 1, 0), 0 },
	{ UDim2.new(0.72, 0, 0, 0), UDim2.new(0.28, 0, 1, 0), 180 },
	{ UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0.3, 0), 90 },
	{ UDim2.new(0, 0, 0.7, 0), UDim2.new(1, 0, 0.3, 0), 270 },
}) do
	local edge = UI.new("Frame", { Position = spec[1], Size = spec[2], BackgroundColor3 = Color3.fromRGB(215, 240, 255), BorderSizePixel = 0, BackgroundTransparency = 1, ZIndex = 0 }, vignette)
	UI.new("UIGradient", { Rotation = spec[3], Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.55, 0.75), NumberSequenceKeypoint.new(1, 1),
	}) }, edge)
	edges[i] = edge
end
local flash = UI.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(230, 245, 255), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0 }, UI.gui)
local colorFx = Lighting:FindFirstChild("AvantoColdCC") or UI.new("ColorCorrectionEffect", { Name = "AvantoColdCC" }, Lighting)
local blur = Lighting:FindFirstChild("AvantoColdBlur") or UI.new("BlurEffect", { Name = "AvantoColdBlur", Size = 0 }, Lighting)

local lastCold, shakeTime, wasInWater, lastZone = 0, 0, false, nil
local shownCold -- cold the screen effects were last drawn for

-- client-side water check so the splash sound plays instantly (the server zone lags ~0.2 s)
local function inAnyHole(position)
	for _, hole in ipairs(Config.HOLES) do
		local flat = Vector2.new(position.X, position.Z)
		if position.Y < hole.waterY + 2 and (flat - hole.center).Magnitude < hole.radius then
			return true
		end
	end
	return false
end

-- every frame
function Effects.update(dt, zone, cold)
	-- Cold comes in whole percents: redraw the screen effects only when it changes
	if cold ~= shownCold then
		shownCold = cold
		local k = math.clamp(cold / 100, 0, 1)
		for _, edge in ipairs(edges) do edge.BackgroundTransparency = 1 - k * 0.85 end
		colorFx.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(185, 215, 255), k)
		colorFx.Saturation = -0.45 * k
		blur.Size = (cold > 85 and not UI.IS_VR) and (cold - 85) * 0.5 or 0
		blur.Enabled = blur.Size > 0 -- a blur of 0 still costs a pass on some phones
	end

	-- a quick white flash when a splash hits you
	if cold - lastCold > 1.5 and not UI.IS_VR then
		flash.BackgroundTransparency = 0.45
		TweenService:Create(flash, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
	end
	lastCold = cold

	if zone ~= lastZone then
		lastZone = zone
		Sound.setZone(zone)
	end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		local inWater = inAnyHole(root.Position)
		if inWater and not wasInWater and zone ~= "Frozen" then Sound.play2D(Sound.ids.splash, 0.8) end
		wasInWater = inWater
	end

	-- shivering camera when you're close to freezing
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		if zone == "Avanto" and cold > 65 and not UI.IS_VR then
			shakeTime += dt
			local amp = (cold - 65) / 35 * 0.12
			hum.CameraOffset = Vector3.new(math.noise(shakeTime * 18, 1) * amp, math.noise(shakeTime * 18, 2) * amp, 0)
		elseif hum.CameraOffset ~= Vector3.zero then
			hum.CameraOffset = Vector3.zero
		end
	end
end

---------------------------------------------------------------- snow + quality
local snowPart = UI.new("Part", { Name = "LocalSnow", Size = Vector3.new(150, 1, 150), Transparency = 1, Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false }, nil)
local snow = UI.new("ParticleEmitter", {
	Texture = SPARKLE, EmissionDirection = Enum.NormalId.Bottom, Speed = NumberRange.new(5, 6.5),
	SpreadAngle = Vector2.new(4, 4), Lifetime = NumberRange.new(9, 9), Size = NumberSequence.new(0.35),
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.08, 0.15), NumberSequenceKeypoint.new(0.9, 0.15), NumberSequenceKeypoint.new(1, 1) }),
	LightEmission = 0.2, LightInfluence = 0, RotSpeed = NumberRange.new(-90, 90),
}, snowPart)

local baseRates = {} -- map emitters' original rates
local function applyQuality()
	snow.Rate = lowQuality and 22 or 45
	for _, name in ipairs({ "Bloom", "SunRays" }) do
		local effect = Lighting:FindFirstChild(name)
		if effect then effect.Enabled = not lowQuality end
	end
	local map = workspace:FindFirstChild("Map")
	for _, e in ipairs(map and map:GetDescendants() or {}) do
		if e:IsA("ParticleEmitter") then
			baseRates[e] = baseRates[e] or e.Rate
			e.Rate = lowQuality and baseRates[e] * 0.5 or baseRates[e]
		end
	end
end

local function startSnow()
	snowPart.Parent = camera
	applyQuality()
	task.delay(10, applyQuality) -- again once the map has streamed in

	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	local roofTimer = 0
	local frames, fpsTimer, slowWindows = 0, 0, 0
	RunService.RenderStepped:Connect(function(dt)
		-- keep the snow box a little ahead of the camera
		local cf = camera.CFrame
		local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
		if look.Magnitude > 0.01 then look = look.Unit end
		snowPart.CFrame = CFrame.new(cf.Position + look * 35 + Vector3.new(0, 42, 0))

		-- no snow under a roof or in the sauna
		roofTimer += dt
		if roofTimer > 0.5 then
			roofTimer = 0
			ray.FilterDescendantsInstances = { player.Character, camera }
			local hit = workspace:Raycast(cf.Position, Vector3.new(0, 60, 0), ray)
			local underRoof = hit ~= nil and hit.Instance ~= workspace.Terrain
			snow.Enabled = not (underRoof or player:GetAttribute("Zone") == "Sauna")
		end

		-- two slow 5-second windows in a row -> light mode
		if not lowQuality then
			frames += 1
			fpsTimer += dt
			if fpsTimer >= 5 then
				local fps = frames / fpsTimer
				frames, fpsTimer = 0, 0
				slowWindows = fps < 35 and slowWindows + 1 or 0
				if slowWindows >= 2 then
					lowQuality = true
					applyQuality()
				end
			end
		end
	end)
end

---------------------------------------------------------------- body effects
local bodies = {} -- [Player] = { char, breath, steam, ice }

local function emitter(parent, props)
	props.Rate = 0
	return UI.new("ParticleEmitter", props, parent)
end

local function buildBody(plr, char)
	local head = char:WaitForChild("Head", 10)
	local torso = char:WaitForChild("UpperTorso", 10) or char:FindFirstChild("Torso")
	if not head or not torso then return end
	local mouth = UI.new("Attachment", { Name = "BreathFx", Position = Vector3.new(0, -0.25, -0.65) }, head)
	local crown = UI.new("Attachment", { Name = "SteamFx", Position = Vector3.new(0, 0.6, 0) }, head)
	bodies[plr] = {
		char = char,
		head = head,
		breath = emitter(mouth, {
			Texture = SMOKE, Lifetime = NumberRange.new(0.9, 1.3), Speed = NumberRange.new(1.2, 2),
			EmissionDirection = Enum.NormalId.Front, SpreadAngle = Vector2.new(15, 15), Acceleration = Vector3.new(0, 0.8, 0), Drag = 1.5,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1.1) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(Color3.fromRGB(235, 245, 255)), LightInfluence = 0.6,
		}),
		steam = emitter(crown, {
			Texture = SMOKE, Lifetime = NumberRange.new(1.5, 2.2), Speed = NumberRange.new(1, 2),
			EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(25, 25), Drag = 0.8,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1.6) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(Color3.fromRGB(255, 240, 230)), LightInfluence = 0.5,
		}),
		ice = emitter(torso, {
			Texture = SPARKLE, Lifetime = NumberRange.new(0.6, 1.1), Speed = NumberRange.new(0.2, 0.6), SpreadAngle = Vector2.new(180, 180),
			Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) }),
			Color = ColorSequence.new(Color3.fromRGB(160, 225, 255)), LightEmission = 0.6, RotSpeed = NumberRange.new(-90, 90),
		}),
	}
end

local function updateBodies()
	for plr, fx in pairs(bodies) do
		if not fx.char.Parent or not fx.breath.Parent then
			bodies[plr] = nil
		else
			local zone = plr:GetAttribute("Zone")
			local cold = plr:GetAttribute("Cold") or 0
			-- far-away players get no particles at all
			local far = plr ~= player and (fx.head.Position - camera.CFrame.Position).Magnitude > (lowQuality and 45 or 90)
			local k = far and 0 or (lowQuality and 0.5 or 1)
			local indoors = zone == "Sauna" or zone == "Manor"
			fx.breath.Rate = (indoors or zone == "Frozen") and 0 or (1.2 + cold / 40) * k
			fx.steam.Rate = zone == "Sauna" and 5 * k or 0
			fx.ice.Rate = (cold >= 55 or zone == "Frozen") and math.clamp((cold - 45) / 2, 4, 30) * k or 0
			-- other players' trails only near you
			local trail = plr ~= player and fx.char:FindFirstChild("HumanoidRootPart")
			trail = trail and trail:FindFirstChild("StyleTrail")
			if trail and trail.Enabled == far then trail.Enabled = not far end
		end
	end
end

local function startBodies()
	local function watch(plr)
		if plr.Character then task.spawn(buildBody, plr, plr.Character) end
		plr.CharacterAdded:Connect(function(char) task.spawn(buildBody, plr, char) end)
	end
	for _, plr in ipairs(Players:GetPlayers()) do watch(plr) end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(plr) bodies[plr] = nil end)
	task.spawn(function()
		while true do
			updateBodies()
			task.wait(0.4)
		end
	end)
end

function Effects.start()
	startSnow()
	startBodies()
end

return Effects
