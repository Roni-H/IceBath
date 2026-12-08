-- UI: colors, small helpers for building GUI in code, and the root ScreenGui.
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)
local Sound = require(script.Parent.Sound)

local UI = {}

UI.COLORS = {
	panel = Color3.fromRGB(14, 24, 42),
	panel2 = Color3.fromRGB(24, 38, 64),
	ice = Color3.fromRGB(120, 210, 255),
	frost = Color3.fromRGB(150, 225, 255),
	sisu = Color3.fromRGB(255, 185, 80),
	win = Color3.fromRGB(255, 210, 90),
	good = Color3.fromRGB(110, 225, 140),
	bad = Color3.fromRGB(255, 95, 95),
	warm = Color3.fromRGB(255, 140, 60),
	ranked = Color3.fromRGB(215, 160, 40),
	buy = Color3.fromRGB(40, 170, 90),
	white = Color3.new(1, 1, 1),
	dim = Color3.fromRGB(160, 180, 210),
}
local COL = UI.COLORS

-- zone pill text + color in the top panel
UI.ZONES = {
	Outside = { text = "OUTSIDE · SAFE", color = Color3.fromRGB(110, 140, 180) },
	Avanto = { text = Config.AVANTO_TEMP .. " °C AVANTO", color = Color3.fromRGB(50, 160, 255) },
	Sauna = { text = "SAUNA · WARMING UP", color = COL.warm },
	Manor = { text = "MANOR · +" .. Config.MANOR_BONUS.frost .. " ❄️ / " .. Config.MANOR_BONUS.every .. " s", color = Color3.fromRGB(70, 190, 120) },
	Training = { text = "TRAINING", color = Color3.fromRGB(130, 110, 255) },
	Frozen = { text = "FROZEN!", color = Color3.fromRGB(150, 90, 255) },
}

---------------------------------------------------------------- devices
UI.IS_VR = VRService.VREnabled
UI.IS_PHONE = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

-- true while the player is using a controller (console, or a pad on PC)
function UI.usingGamepad()
	return UserInputService:GetLastInputType().Name:find("Gamepad") ~= nil
end

-- the server's clock in whole seconds; timers the server sends (daily reward, shield,
-- boosts) are compared against this, never against the phone's own clock, which can be wrong
function UI.serverTime()
	return math.floor(workspace:GetServerTimeNow())
end

-- write a property only when it really changes (text layout is the costly part on phones)
function UI.set(obj, prop, value)
	if obj[prop] ~= value then obj[prop] = value end
end

---------------------------------------------------------------- builders
-- UI.new("Frame", { Size = ... }, parent)
function UI.new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local new = UI.new

function UI.corner(o, radius)
	new("UICorner", { CornerRadius = UDim.new(0, radius or 12) }, o)
end

function UI.stroke(o, color, thickness)
	return new("UIStroke", {
		Color = color or Color3.fromRGB(60, 90, 130),
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, o)
end

-- dark outline around text
function UI.outline(label, thickness)
	new("UIStroke", { Thickness = thickness or 2, Color = Color3.fromRGB(8, 14, 28) }, label)
end

function UI.text(parent, props)
	local label = new("TextLabel", { BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = COL.white, TextSize = 14 }, parent)
	for k, v in pairs(props) do label[k] = v end
	return label
end

function UI.button(parent, props)
	local b = new("TextButton", { AutoButtonColor = true, Font = Enum.Font.GothamBlack, TextColor3 = COL.white, TextSize = 15, BorderSizePixel = 0 }, parent)
	for k, v in pairs(props) do b[k] = v end
	UI.corner(b, 10)
	b.MouseButton1Click:Connect(Sound.click)
	return b
end

function UI.gradient(o, rotation, top, bottom)
	new("UIGradient", { Rotation = rotation, Color = ColorSequence.new(top, bottom) }, o)
end

---------------------------------------------------------------- root
local camera = workspace.CurrentCamera
UI.gui = new("ScreenGui", {
	Name = "AvantoHUD",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, Players.LocalPlayer:WaitForChild("PlayerGui"))

---------------------------------------------------------------- screen layout
-- The HUD is designed at 1400 x 820 and scaled with one UIScale. There are three layouts:
--   desktop  scale from the screen size (PC, console, VR)
--   tablet   bigger touch UI, scaled from the short side of the screen
--   phone    compact: smaller left cards and top panel, menu buttons in a column at the
--            right edge, no Live Runs panel
-- UI.layout holds the current one. w / h = screen size in design units,
-- top = height of Roblox's own top bar (its buttons sit in the top-left corner).
-- topScale = size of the top panel (470 x 104), panelBottom = where it ends.
local scale = new("UIScale", {}, UI.gui)
UI.layout = { mode = "desktop", scale = 1, w = 1400, h = 820, top = 0, topScale = 1, panelBottom = 112 }
local listeners = {}

-- fn(layout) runs now and again whenever the screen size or layout changes
function UI.onLayout(fn)
	table.insert(listeners, fn)
	fn(UI.layout)
end

local function relayout()
	local size = UI.gui.AbsoluteSize
	if size.X < 2 or size.Y < 2 then size = camera.ViewportSize end
	local short = math.min(size.X, size.Y)
	local touch = UserInputService.TouchEnabled and not UI.IS_VR
	local mode, s
	if short < 560 and (touch or short < 420) then
		mode, s = "phone", math.clamp(short / 470, 0.6, 1)
	elseif touch then
		mode, s = "tablet", math.clamp(short / 700, 0.75, 1.15)
	else
		mode, s = "desktop", math.clamp(math.min(size.X / 1400, size.Y / 820), 0.5, 1.2)
	end
	scale.Scale = s
	local L = UI.layout
	L.mode, L.scale, L.w, L.h = mode, s, size.X / s, size.Y / s
	L.top = math.max(GuiService.TopbarInset.Max.Y, 0) / s
	-- phones: a smaller top panel (and smaller still if needed to clear the left cards, which end at x 206)
	L.topScale = mode == "phone" and math.clamp((L.w / 2 - 216) / 235, 0.7, 0.8) or 1
	L.panelBottom = 8 + 104 * L.topScale
	for _, fn in ipairs(listeners) do task.spawn(fn, L) end
end
relayout()
UI.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
camera:GetPropertyChangedSignal("ViewportSize"):Connect(relayout)
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(relayout)

return UI
