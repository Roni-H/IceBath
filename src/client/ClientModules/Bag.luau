-- Bag: your one-use items as a row of buttons under the top panel.
-- Tap one to use it. Items that are working show their time left.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Remotes = Shared:WaitForChild("Remotes")

local UI = require(script.Parent.UI)
local Messages = require(script.Parent.Messages)
local COL = UI.COLORS
local player = Players.LocalPlayer

local Bag = {}

local row = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 120), Size = UDim2.new(0, 560, 0, 62), BackgroundTransparency = 1 }, UI.gui)
UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, row)
-- right under the top panel (which is a little smaller on phones)
UI.onLayout(function(L)
	row.Position = UDim2.new(0.5, 0, 0, L.panelBottom + 8)
end)

local slots = {} -- [item id] = { button, count, timer }
local busy = false

local function use(item)
	if busy then return end
	busy = true
	local ok, success, message = pcall(Remotes.Action.InvokeServer, Remotes.Action, "UseItem", item.id)
	busy = false
	if ok and message then Messages.toast(message, success and "claim" or "error") end
end

for i, item in ipairs(Config.ITEMS) do
	local color = item.robux and Color3.fromRGB(255, 210, 90) or (item.shop == "Boosts" and COL.good or COL.warm)
	local b = UI.button(row, { LayoutOrder = i, Size = UDim2.new(0, 56, 0, 60), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.12, Text = "", Visible = false })
	UI.stroke(b, color, 2)
	UI.text(b, { Position = UDim2.new(0, 0, 0, 4), Size = UDim2.new(1, 0, 0, 30), Text = item.icon, TextSize = 26 })
	local count = UI.text(b, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 2), Size = UDim2.new(0, 30, 0, 14), Text = "", TextSize = 12, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Right })
	UI.outline(count, 1.5)
	local timer = UI.text(b, { Position = UDim2.new(0, 0, 1, -20), Size = UDim2.new(1, 0, 0, 16), Text = "", TextSize = 11, Font = Enum.Font.GothamBlack, TextColor3 = COL.good })
	b.MouseButton1Click:Connect(function() use(item) end)
	slots[item.id] = { button = b, count = count, timer = timer, item = item }
end

-- ~7 times a second from the Client loop
function Bag.update()
	local t = UI.serverTime()
	for id, s in pairs(slots) do
		local n = player:GetAttribute("Item_" .. id) or 0
		local left = (player:GetAttribute("Effect_" .. id) or 0) - t
		UI.set(s.button, "Visible", n > 0 or left > 0)
		UI.set(s.button, "Active", n > 0)
		UI.set(s.count, "Text", n > 0 and ("x" .. n) or "")
		UI.set(s.timer, "Text", left > 0 and Format.time(left) or "USE")
		UI.set(s.timer, "TextColor3", left > 0 and COL.good or COL.dim)
	end
end

return Bag
