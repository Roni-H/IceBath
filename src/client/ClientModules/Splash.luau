-- Splash: throwing ice water with your bucket.
-- F / RT / R1 / the on-screen button sends the aim to the server, which
-- picks the target; SwingFx then draws the water arc for everyone.
-- With 20 players splashing, only splashes near your camera are drawn, light mode
-- draws fewer drops, and at most a few arcs fly at once (yours always do).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VRService = game:GetService("VRService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameMath = require(Shared.GameMath)
local Remotes = Shared:WaitForChild("Remotes")

local UI = require(script.Parent.UI)
local Sound = require(script.Parent.Sound)
local Effects = require(script.Parent.Effects)
local COL = UI.COLORS
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local Splash = {}

local lastThrow = 0
local DRAW_RANGE = 80 -- studs from the camera (light mode: half)
local MAX_ARCS = 6 -- other players' arcs in the air at once
local arcsInAir = 0

local function bucket()
	return GameMath.getBucket(player:GetAttribute("Equipped"))
end

---------------------------------------------------------------- button
local button = UI.button(UI.gui, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.new(0, 210, 0, 58), BackgroundColor3 = Color3.fromRGB(60, 150, 230), Text = "" })
UI.stroke(button, COL.white, 2).Transparency = 0.3
UI.gradient(button, 90, COL.white, Color3.fromRGB(180, 200, 220))
local label = UI.text(button, { Position = UDim2.new(0, 0, 0, 6), Size = UDim2.new(1, 0, 0, 28), Text = "💦 SPLASH · F", TextSize = 22, Font = Enum.Font.FredokaOne })
UI.outline(label, 2)
local bucketName = UI.text(button, { Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 14), Text = "", TextSize = 12, Font = Enum.Font.GothamBlack })
local cooldownShade = UI.new("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5, BorderSizePixel = 0, ZIndex = 5, Visible = false }, button)
UI.corner(cooldownShade, 10)

---------------------------------------------------------------- throwing
local function throw()
	local b = bucket()
	if os.clock() - lastThrow < b.cooldown then return end
	if player:GetAttribute("Zone") == "Frozen" then return end
	if not (player.Character and player.Character:FindFirstChild("HumanoidRootPart")) then return end
	lastThrow = os.clock()
	Sound.play2D(Sound.ids.swing, 0.5, 1.6) -- right away, no waiting for the server
	-- aim where you look; in VR where your right hand points
	local aim = camera.CFrame.LookVector
	if UI.IS_VR then
		local ok, hand = pcall(VRService.GetUserCFrame, VRService, Enum.UserCFrame.RightHand)
		if ok and hand then aim = (camera.CFrame * hand).LookVector end
	end
	Remotes.Swing:FireServer(aim)
end

local function splashPuff(position, color)
	local anchor = UI.new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Transparency = 1, Size = Vector3.one, Position = position }, workspace)
	UI.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds", Rate = 0, Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(8, 16), SpreadAngle = Vector2.new(70, 70), Color = ColorSequence.new(color), EmissionDirection = Enum.NormalId.Top,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.2) }),
		Transparency = NumberSequence.new(0.15, 1), Acceleration = Vector3.new(0, -40, 0),
	}, anchor):Emit(22)
	task.delay(1.2, function() anchor:Destroy() end)
end

-- a stream of ice-water drops arcing from the bucket to the target
local function drawSplash(thrower, target, bucketId)
	local b = GameMath.getBucket(bucketId)
	local root = thrower.Character and thrower.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	if thrower == player then lastThrow = os.clock() end
	local low = Effects.isLowQuality()
	local mine = thrower == player or target == player
	if not mine then
		local range = low and DRAW_RANGE / 2 or DRAW_RANGE
		if (root.Position - camera.CFrame.Position).Magnitude > range or arcsInAir >= MAX_ARCS then return end
	end
	arcsInAir += 1
	local look = root.CFrame.LookVector
	local origin = root.Position + look * 1.2 + Vector3.new(0, 2.2, 0)
	local targetRoot = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
	local goal = targetRoot and (targetRoot.Position + Vector3.new(0, 1.5, 0)) or (root.Position + look * 7 + Vector3.new(0, -1.5, 0))
	if thrower ~= player then Sound.play3D(Sound.ids.swing, origin, 0.6, 1.6) end
	task.wait(0.08)

	local drops = {}
	for i = 1, low and 6 or 14 do
		local part = UI.new("Part", {
			Shape = Enum.PartType.Ball, Size = Vector3.one * (0.35 + math.random() * 0.4), Color = b.water,
			Material = Enum.Material.Glass, Transparency = 0.25, Anchored = true, CanCollide = false,
			CanQuery = false, CanTouch = false, CastShadow = false, Position = origin,
		}, workspace)
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 1.6
		table.insert(drops, { part = part, delay = i * 0.012, offset = offset })
	end
	local FLIGHT = 0.28
	local startTime = os.clock()
	local arcHeight = (goal - origin).Magnitude * 0.18 + 1
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local done = true
		for _, d in ipairs(drops) do
			local a = math.clamp((os.clock() - startTime - d.delay) / FLIGHT, 0, 1)
			if a < 1 then done = false end
			d.part.Position = origin:Lerp(goal + d.offset, a) + Vector3.new(0, math.sin(a * math.pi) * arcHeight, 0)
		end
		if done then
			connection:Disconnect()
			arcsInAir -= 1
			for _, d in ipairs(drops) do d.part:Destroy() end
			splashPuff(goal, b.water)
			Sound.play3D(Sound.ids.hit, goal, target and 0.9 or 0.5)
		end
	end)
end

-- every frame: label for the current device + refill shade
function Splash.update()
	local text
	if UI.IS_VR then
		text = "💦 SPLASH · TRIGGER"
	elseif UI.usingGamepad() then
		text = "💦 SPLASH · RT"
	elseif UI.IS_PHONE then
		text = "💦 SPLASH"
	else
		text = "💦 SPLASH · F"
	end
	if label.Text ~= text then label.Text = text end
	local b = bucket()
	bucketName.Text = b.name
	local left = b.cooldown - (os.clock() - lastThrow)
	cooldownShade.Visible = left > 0
	if left > 0 then cooldownShade.Size = UDim2.new(left / b.cooldown, 0, 1, 0) end
end

function Splash.start()
	button.MouseButton1Click:Connect(throw)
	-- X / ButtonX stays free for E-prompts on controllers
	ContextActionService:BindAction("AvantoThrow", function(_, state)
		if state == Enum.UserInputState.Begin then throw() end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.F, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonR1)
	Remotes.SwingFx.OnClientEvent:Connect(drawSplash)
end

return Splash
