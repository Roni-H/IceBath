-- Controls: controller shortcuts (console + pads) and the button hint bar.
--   RT / R1 splash (in Splash), X = prompts, Y = Live Runs,
--   D-pad Up = Guide, Left = Records, Right = Daily, B = close the window.
-- While a menu button is selected, the D-pad moves through the menu instead.
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")

local UI = require(script.Parent.UI)
local Menus = require(script.Parent.Menus)
local LiveRuns = require(script.Parent.LiveRuns)
local COL = UI.COLORS

local Controls = {}

local hints = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -90), Size = UDim2.new(0, 620, 0, 26), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.25, Visible = false }, UI.gui)
UI.corner(hints, 13)
UI.text(hints, { Size = UDim2.fromScale(1, 1), Text = "RT Splash   ·   X Use   ·   Y Live   ·   D-pad: Up Guide, Left Records, Right Daily   ·   B Close", TextSize = 13, Font = Enum.Font.GothamBlack })

local SHORTCUTS = {
	[Enum.KeyCode.ButtonY] = LiveRuns.toggle,
	[Enum.KeyCode.DPadUp] = function() Menus.toggle("Guide") end,
	[Enum.KeyCode.DPadLeft] = function() Menus.toggle("Best") end,
	[Enum.KeyCode.DPadRight] = function() Menus.toggle("Rewards") end,
}

local function onShortcut(_, state, input)
	if state ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Pass end
	if input.KeyCode ~= Enum.KeyCode.ButtonY and GuiService.SelectedObject then
		return Enum.ContextActionResult.Pass -- navigating a menu
	end
	SHORTCUTS[input.KeyCode]()
	return Enum.ContextActionResult.Sink
end

local function onClose(_, state)
	if state == Enum.UserInputState.Begin and Menus.isOpen() then
		Menus.close()
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

-- ~7 times a second
function Controls.update()
	hints.Visible = UI.usingGamepad() and not UI.IS_VR
end

function Controls.start()
	ContextActionService:BindAction("AvantoPadMenus", onShortcut, false,
		Enum.KeyCode.ButtonY, Enum.KeyCode.DPadUp, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight)
	ContextActionService:BindAction("AvantoPadClose", onClose, false, Enum.KeyCode.ButtonB)
end

return Controls
