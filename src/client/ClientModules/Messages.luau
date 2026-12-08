-- Messages: small toasts under the top panel and big center banners
-- (FROZEN!, LAST IN THE AVANTO!, ranked match start / win / sudden death).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Remotes = Shared:WaitForChild("Remotes")

local UI = require(script.Parent.UI)
local Sound = require(script.Parent.Sound)
local COL = UI.COLORS
local player = Players.LocalPlayer

local Messages = {}

---------------------------------------------------------------- toasts
local holder = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 122), Size = UDim2.new(0, 460, 0, 200), BackgroundTransparency = 1 }, UI.gui)
UI.new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, holder)
-- below the item bag, so toasts never cover your items
UI.onLayout(function(L)
	holder.Position = UDim2.new(0.5, 0, 0, L.panelBottom + 76)
end)

local KIND_COLORS = {
	info = COL.ice, claim = COL.frost, best = COL.good, freeze = Color3.fromRGB(170, 120, 255),
	error = COL.bad, win = COL.win, hit = Color3.fromRGB(200, 230, 255),
}
local count = 0

function Messages.toast(text, kind)
	count += 1
	local color = KIND_COLORS[kind] or COL.ice
	local frame = UI.new("Frame", { LayoutOrder = count, Size = UDim2.new(0, 0, 0, 34), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = COL.panel, BackgroundTransparency = 0.1 }, holder)
	UI.corner(frame, 17)
	local border = UI.stroke(frame, color, 2)
	UI.new("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) }, frame)
	local label = UI.text(frame, { Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = text, TextSize = 16, TextColor3 = color, Font = Enum.Font.GothamBlack })

	-- keep at most 4 on screen: drop the oldest (lowest LayoutOrder; GetChildren has no set order)
	local shown, oldest = 0, nil
	for _, c in ipairs(holder:GetChildren()) do
		if c:IsA("Frame") then
			shown += 1
			if not oldest or c.LayoutOrder < oldest.LayoutOrder then oldest = c end
		end
	end
	if shown > 4 then oldest:Destroy() end

	task.delay(kind == "hit" and 1.6 or 3.2, function()
		if not frame.Parent then return end
		TweenService:Create(frame, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(label, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
		border.Transparency = 1
		task.wait(0.4)
		frame:Destroy()
	end)
end

---------------------------------------------------------------- big banner
local big = UI.text(UI.gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.42, 0), Size = UDim2.new(0, 700, 0, 90), Text = "", TextSize = 72, Font = Enum.Font.FredokaOne, TextColor3 = Color3.fromRGB(190, 230, 255), TextTransparency = 1 })
local bigStroke = UI.new("UIStroke", { Thickness = 4, Color = Color3.fromRGB(20, 40, 90), Transparency = 1 }, big)
local bigSub = UI.text(big, { Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 30), Text = "", TextSize = 24, Font = Enum.Font.GothamBlack, TextTransparency = 1 })

local bigShown = 0 -- counts banners, so an older banner's fade can't hide a newer one
local fadeTweens = {}

function Messages.showBig(text, sub, color, duration)
	bigShown += 1
	local mine = bigShown
	for _, t in ipairs(fadeTweens) do t:Cancel() end
	fadeTweens = {}
	big.Text, bigSub.Text = text, sub or ""
	big.TextColor3 = color or big.TextColor3
	big.TextTransparency, bigSub.TextTransparency, bigStroke.Transparency = 0, 0, 0
	big.Size = UDim2.new(0, 500, 0, 70)
	TweenService:Create(big, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Size = UDim2.new(0, 700, 0, 90) }):Play()
	task.delay(duration or 2.2, function()
		if mine ~= bigShown then return end -- a newer banner took over
		local fade = TweenInfo.new(0.5)
		fadeTweens = {
			TweenService:Create(big, fade, { TextTransparency = 1 }),
			TweenService:Create(bigSub, fade, { TextTransparency = 1 }),
			TweenService:Create(bigStroke, fade, { Transparency = 1 }),
		}
		for _, t in ipairs(fadeTweens) do t:Play() end
	end)
end

-- new personal best: a quiet burst of sparkles, no sound, no banner
local function sparkle()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local attachment = UI.new("Attachment", { Position = Vector3.new(0, 1, 0) }, root)
	UI.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds", Rate = 0, Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(4, 9), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -6, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) }),
		Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(160, 230, 255)),
		LightEmission = 0.6, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-180, 180),
	}, attachment):Emit(28)
	task.delay(2, function() attachment:Destroy() end)
end

-- messages from the server
local function onNotify(text, kind)
	Messages.toast(text, kind)
	if kind == "claim" then
		Sound.play2D(Sound.ids.claim, 0.6)
	elseif kind == "freeze" and text:find("You froze") then
		Sound.play2D(Sound.ids.freeze, 0.9)
		local lost = player:GetAttribute("LastLost") or 0
		Messages.showBig("FROZEN!", lost > 0 and ("-" .. Format.number(lost) .. " unclaimed Frost") or "Warm up in the sauna", Color3.fromRGB(170, 220, 255), 2.4)
	elseif kind == "win" and text:find("You won") then
		Messages.showBig("LAST IN THE AVANTO!", "+1 WIN", COL.win, 2.6)
	elseif kind == "best" and text:find("personal best") then
		sparkle()
	end
end

---------------------------------------------------------------- ranked banners
local function watchRanked()
	local lastPhase = workspace:GetAttribute("RankedState")
	local suddenShown = false
	workspace:GetAttributeChangedSignal("RankedState"):Connect(function()
		local phase = workspace:GetAttribute("RankedState")
		if phase == lastPhase then return end
		lastPhase = phase
		if phase == "live" then
			suddenShown = false
			task.wait(0.3) -- RankedIn replicates right after the phase
			if player:GetAttribute("RankedIn") then
				Messages.showBig("RANKED MATCH!", "Last one in the water wins", COL.win, 2.4)
			end
		elseif phase == "ended" and workspace:GetAttribute("RankedWinnerId") == player.UserId then
			local beaten = math.max(1, (workspace:GetAttribute("RankedTotal") or 2) - 1)
			Messages.showBig("🏆 RANKED WIN!", "+" .. Config.RANKED.trophiesPerOpponent * beaten .. " TROPHIES", COL.win, 2.8)
		end
	end)
	RunService.Heartbeat:Connect(function()
		if suddenShown or workspace:GetAttribute("RankedState") ~= "live" or not player:GetAttribute("RankedIn") then return end
		local matchTime = workspace:GetServerTimeNow() - (workspace:GetAttribute("RankedStart") or 0)
		if matchTime > Config.RANKED.grace then
			suddenShown = true
			Messages.showBig("SUDDEN DEATH!", "The water is getting colder", Color3.fromRGB(140, 200, 255), 2.2)
		end
	end)
end

function Messages.start()
	Remotes.Notify.OnClientEvent:Connect(onNotify)
	watchRanked()
end

return Messages
