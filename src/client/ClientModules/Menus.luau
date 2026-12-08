-- Menus: the pop-up window and everything shown in it
-- (bucket shop, upgrades, daily reward, passes, Frost/Sisu packs, Manor shops,
-- guide, records).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Format = require(Shared.Format)
local Remotes = Shared:WaitForChild("Remotes")

local UI = require(script.Parent.UI)
local Messages = require(script.Parent.Messages)
local COL = UI.COLORS
local player = Players.LocalPlayer

local Menus = {}

local function attr(name, default)
	local v = player:GetAttribute(name)
	if v == nil then return default end
	return v
end

---------------------------------------------------------------- window
local window = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.53, 0), Size = UDim2.new(0, 600, 0, 460), BackgroundColor3 = COL.panel, Visible = false, ZIndex = 20 }, UI.gui)
UI.corner(window, 20)
local windowStroke = UI.stroke(window, COL.ice, 3)
local header = UI.new("Frame", { Size = UDim2.new(1, 0, 0, 62), BackgroundColor3 = COL.ice, ZIndex = 20 }, window)
UI.corner(header, 20)
-- squares off the header's bottom corners
local headerFill = UI.new("Frame", { Position = UDim2.new(0, 0, 1, -20), Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = COL.ice, BorderSizePixel = 0, ZIndex = 20 }, header)
local title = UI.text(header, { Position = UDim2.new(0, 20, 0, 0), Size = UDim2.new(1, -90, 1, 0), Text = "", TextSize = 30, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 21 })
UI.outline(title, 3)
local closeButton = UI.button(header, { Position = UDim2.new(1, -54, 0.5, -20), Size = UDim2.new(0, 40, 0, 40), BackgroundColor3 = COL.bad, Text = "X", TextSize = 22, ZIndex = 21 })
local body = UI.new("ScrollingFrame", { Position = UDim2.new(0, 16, 0, 74), Size = UDim2.new(1, -32, 1, -88), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 21 }, window)
UI.new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, body)
UI.new("UIPadding", { PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 4) }, body)

-- the window fits the screen: full size on PC/tablet, as big as fits under the top bar on phones
local windowSize = UDim2.new(0, 600, 0, 460)
UI.onLayout(function(L)
	local w = math.min(600, L.w - 40)
	local h = math.min(460, L.h - L.top - 16)
	windowSize = UDim2.new(0, w, 0, h)
	window.Size = windowSize
	window.Position = UDim2.new(0.5, 0, 0, math.max(L.h * 0.53, L.top + 8 + h / 2))
end)

local openPage -- the page currently shown (see PAGES below)

local function clearBody()
	for _, c in ipairs(body:GetChildren()) do
		if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then c:Destroy() end
	end
end

function Menus.isOpen()
	return window.Visible
end

function Menus.close()
	window.Visible = false
	openPage = nil
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(window) then GuiService.SelectedObject = nil end
end

-- controller: select the top-most button so the stick/D-pad works right away
local function selectFirstButton()
	local first, firstY
	for _, d in ipairs(body:GetDescendants()) do
		if d:IsA("GuiButton") and d.Visible and d.Active and (not firstY or d.AbsolutePosition.Y < firstY) then
			first, firstY = d, d.AbsolutePosition.Y
		end
	end
	if window.Visible then GuiService.SelectedObject = first or closeButton end
end

---------------------------------------------------------------- redrawing
-- Frost only matters to a page where it decides whether a buy button is lit, so the
-- page notes those prices while it draws and redraws only when one of them flips.
local affordAt, renderedFrost = {}, 0

local function canAfford(price)
	table.insert(affordAt, price)
	return renderedFrost >= price
end

local function affordChanged()
	local frost = attr("Frost", 0)
	for _, price in ipairs(affordAt) do
		if (frost >= price) ~= (renderedFrost >= price) then return true end
	end
	return false
end

local function renderOpenPage()
	affordAt, renderedFrost = {}, attr("Frost", 0)
	openPage.render()
end

-- a redraw destroys the buttons, so it waits while a finger, the mouse or the
-- controller's A button is down on the window (it would swallow that tap)
local held = {} -- [input key] = os.clock() when it went down
local lastRelease = 0

local function pressKey(input)
	if input.UserInputType == Enum.UserInputType.Touch then return input end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then return "mouse" end
	if input.KeyCode == Enum.KeyCode.ButtonA then return "padA" end
	return nil
end

local function onWindow(input, key)
	if key == "padA" then
		local selected = GuiService.SelectedObject
		return selected ~= nil and selected:IsDescendantOf(window)
	end
	-- a little margin: touch and GUI coordinates can differ by the top bar
	local p, s, at = window.AbsolutePosition, window.AbsoluteSize, input.Position
	return at.X >= p.X - 8 and at.X <= p.X + s.X + 8 and at.Y >= p.Y - 60 and at.Y <= p.Y + s.Y + 60
end

UserInputService.InputBegan:Connect(function(input)
	if not window.Visible then return end
	local key = pressKey(input)
	if key and onWindow(input, key) then held[key] = os.clock() end
end)
UserInputService.InputEnded:Connect(function(input)
	local key = pressKey(input)
	if key and held[key] then
		held[key] = nil
		lastRelease = os.clock()
	end
end)

local function pressing()
	local now = os.clock()
	for key, since in pairs(held) do
		if now - since > 4 then held[key] = nil else return true end -- a lost release never blocks for good
	end
	return now - lastRelease < 0.3
end

local function show(page)
	title.Text = page.title
	header.BackgroundColor3 = page.color
	headerFill.BackgroundColor3 = page.color
	windowStroke.Color = page.color
	openPage = page
	clearBody()
	renderOpenPage()
	body.CanvasPosition = Vector2.zero
	if not window.Visible then
		window.Visible = true
		window.Size = windowSize - UDim2.new(0, 60, 0, 50)
		TweenService:Create(window, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = windowSize }):Play()
	end
	closeButton.Text = UI.usingGamepad() and "B" or "X"
	if UI.usingGamepad() then task.defer(selectFirstButton) end
end

-- the controller's selected button, as (card LayoutOrder, button Position), so the
-- same button can be selected again after the redraw
local function selectionSpot()
	local selected = GuiService.SelectedObject
	if not (selected and selected:IsDescendantOf(body)) then return nil end
	local holder = selected
	while holder.Parent ~= body do holder = holder.Parent end
	return holder.LayoutOrder, selected.Position
end

local function reselect(order, position)
	for _, c in ipairs(body:GetChildren()) do
		if c:IsA("GuiObject") and c.LayoutOrder == order then
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("GuiButton") and d.Position == position then
					GuiService.SelectedObject = d
					return
				end
			end
		end
	end
	selectFirstButton()
end

-- redraw the open page, keeping the scroll position and the selected button
local function redraw()
	if not (openPage and window.Visible) then return end
	local scroll = body.CanvasPosition
	local order, position = selectionSpot()
	clearBody()
	renderOpenPage()
	body.CanvasPosition = scroll
	if order then reselect(order, position) end
end

-- ask for a redraw after a purchase or a stat change: at most one a second (right
-- away after your own purchase), never while you are pressing a button
local MIN_GAP = 1
local lastRedraw, queued, urgent = 0, false, false

local function refresh()
	if queued then return end
	queued = true
	task.spawn(function()
		while pressing() or (not urgent and os.clock() - lastRedraw < MIN_GAP) do
			task.wait(0.1)
		end
		queued, urgent = false, false
		lastRedraw = os.clock()
		redraw()
	end)
end

---------------------------------------------------------------- building blocks
local function card(order, height)
	local f = UI.new("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, height or 88), BackgroundColor3 = COL.panel2, ZIndex = 22 }, body)
	UI.corner(f, 14)
	return f
end

-- rightPad: room kept free on the right for buttons (default: one button)
local function cardText(f, heading, desc, extra, color, rightPad)
	local w = -(rightPad or 190)
	UI.text(f, { Position = UDim2.new(0, 16, 0, 10), Size = UDim2.new(1, w, 0, 26), Text = heading, TextSize = 22, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = color or COL.white, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 23 })
	UI.text(f, { Position = UDim2.new(0, 16, 0, 38), Size = UDim2.new(1, w, 0, extra and 18 or 34), TextYAlignment = Enum.TextYAlignment.Top, Text = desc, TextSize = 13, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, ZIndex = 23 })
	if extra then
		UI.text(f, { Position = UDim2.new(0, 16, 0, 60), Size = UDim2.new(1, w, 0, 16), Text = extra, TextSize = 13, TextColor3 = COL.ice, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23 })
	end
end

-- a second, smaller button left of the card's main button
local function sideButton(f, label, color, onClick)
	local b = UI.button(f, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -182, 0.5, 0), Size = UDim2.new(0, 76, 0, 48), BackgroundColor3 = color, Text = label, TextSize = 15, ZIndex = 23 })
	UI.outline(b, 1.5)
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function cardButton(f, label, color, enabled, onClick)
	local b = UI.button(f, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.new(0, 160, 0, 48), BackgroundColor3 = enabled and color or Color3.fromRGB(70, 80, 100), Text = label, TextSize = 17, ZIndex = 23, AutoButtonColor = enabled })
	UI.outline(b, 1.5)
	if enabled and onClick then b.MouseButton1Click:Connect(onClick) end
	return b
end

-- ask the server to do something (buy, equip, claim); it answers ok, message
local waiting = false
local function act(action, arg)
	if waiting then return end
	waiting = true
	local ok, success, message = pcall(Remotes.Action.InvokeServer, Remotes.Action, action, arg)
	waiting = false
	if ok then
		Messages.toast(message or "", success and "best" or "error")
	else
		Messages.toast("Something went wrong", "error")
	end
	urgent = true
	refresh()
end

local function buyPass(gp)
	if gp.id == 0 then return Messages.toast("Coming soon!", "info") end
	MarketplaceService:PromptGamePassPurchase(player, gp.id)
end

local function buyProduct(p)
	if p.id == 0 then return Messages.toast("Coming soon!", "info") end
	MarketplaceService:PromptProductPurchase(player, p.id)
end

local function survivalText()
	local seconds = GameMath.survivalTime(attr("Sisu", 0), attr("Up_ThickSkin", 0))
	return seconds == math.huge and "∞" or ("~" .. Format.time(seconds)), seconds
end

---------------------------------------------------------------- pages
local function renderShop()
	for i, b in ipairs(Config.BUCKETS) do
		local f = card(i)
		local swatch = UI.new("Frame", { Position = UDim2.new(1, -220, 0.5, -20), Size = UDim2.new(0, 40, 0, 40), BackgroundColor3 = b.wood, ZIndex = 23 }, f)
		UI.corner(swatch, 10)
		UI.corner(UI.new("Frame", { Position = UDim2.new(0.12, 0, 0.12, 0), Size = UDim2.new(0.76, 0, 0.3, 0), BackgroundColor3 = b.water, ZIndex = 24 }, swatch), 6)
		cardText(f, "🪣 " .. b.name, b.desc, "+" .. b.cold .. "% cold · " .. b.cooldown .. " s refill · " .. b.range .. " studs")
		if attr("Equipped") == b.id then
			cardButton(f, "EQUIPPED", COL.good, false)
		elseif attr("Own_" .. b.id, false) then
			cardButton(f, "EQUIP", COL.good, true, function() act("Equip", b.id) end)
		else
			cardButton(f, "❄️ " .. Format.number(b.price), Color3.fromRGB(60, 150, 230), canAfford(b.price), function() act("BuyBucket", b.id) end)
		end
	end
end

local function renderUpgrades()
	for i, u in ipairs(Config.UPGRADES) do
		local f = card(i)
		local level = attr("Up_" .. u.id, 0)
		cardText(f, u.name, u.desc, "LEVEL " .. level .. " / " .. u.max)
		if level >= u.max then
			cardButton(f, "MAXED", COL.good, false)
		else
			local cost = GameMath.upgradeCost(u, level)
			cardButton(f, "❄️ " .. Format.number(cost), Color3.fromRGB(60, 150, 230), canAfford(cost), function() act("BuyUpgrade", u.id) end)
		end
	end
	local text, seconds = survivalText()
	local msg = seconds == math.huge and "You can stay in the avanto as long as you want. Keep training for more Frost per second."
		or ("You last " .. text .. " in the avanto. Train more to last longer.")
	cardText(card(99, 70), "💪 Resistance: " .. Format.number(attr("Sisu", 0)), msg, nil, COL.sisu)
end

local function renderRewards()
	local streak = attr("DailyStreak", 0)
	local ready = UI.serverTime() >= attr("DailyNext", 0)
	local claimDay = ready and math.min(streak + 1, Config.DAILY.maxStreak) or streak
	local f = card(1, 120)
	cardText(f, "Daily Reward", "Come back every day. The streak resets if you miss 2 days.", nil, COL.good)
	local row = UI.new("Frame", { Position = UDim2.new(0, 16, 0, 64), Size = UDim2.new(1, -200, 0, 46), BackgroundTransparency = 1, ZIndex = 23 }, f)
	UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) }, row)
	for day = 1, Config.DAILY.maxStreak do
		local done = day < claimDay or (not ready and day <= streak)
		local color = done and COL.good or ((day == claimDay and ready) and COL.win or COL.panel)
		local box = UI.new("Frame", { Size = UDim2.new(0, 50, 0, 46), BackgroundColor3 = color, ZIndex = 23 }, row)
		UI.corner(box, 8)
		UI.text(box, { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0, 3), Text = "DAY " .. day, TextSize = 10, Font = Enum.Font.GothamBlack, ZIndex = 24 })
		UI.text(box, { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0, 22), Text = Format.number(GameMath.dailyReward(day)), TextSize = 13, Font = Enum.Font.FredokaOne, ZIndex = 24 })
	end
	if ready then
		cardButton(f, "CLAIM!", COL.good, true, function() act("ClaimDaily") end)
	else
		cardButton(f, "⏳ " .. Format.time(attr("DailyNext", 0) - UI.serverTime()), COL.good, false)
	end
	cardText(card(2, 70), "🏆 Win rounds", "When 2+ players are in the avanto, the last one in wins " .. Config.ROUND_WIN_BONUS .. " Frost per player and a Win.", nil, COL.win)
	cardText(card(3, 70), "🏅 Ranked matches", Config.RANKED.minPlayers .. "+ players in the Ranked Avanto start a match. Last one in wins " .. Config.RANKED.trophiesPerOpponent .. " Trophies per beaten player. You have " .. Format.number(attr("Trophies", 0)) .. ".", nil, COL.ranked)
end

local function renderPasses()
	local order = 0
	for _, gp in ipairs(Config.GAMEPASSES) do
		order += 1
		local f = card(order)
		cardText(f, "🎟️ " .. gp.name, gp.desc, "GAME PASS · PERMANENT", Color3.fromRGB(240, 140, 230))
		if attr("Pass_" .. gp.key, false) then
			cardButton(f, "OWNED", COL.good, false)
		else
			cardButton(f, "R$ " .. gp.price, COL.buy, true, function() buyPass(gp) end)
		end
	end
	for _, p in ipairs(Config.PRODUCTS) do
		if not p.group then -- boosts; Frost/Sisu packs have their own stalls
			order += 1
			local f = card(order)
			cardText(f, p.name, p.desc, "BOOST", COL.ice)
			cardButton(f, "R$ " .. p.price, COL.buy, true, function() buyProduct(p) end)
		end
	end
end

local GUIDE = {
	{ "💪", "TRAIN", "Sit on any ice bench. More Resistance = higher level = faster training.", COL.sisu },
	{ "🥶", "COLD", "Cold rises in the avanto. At 100% you freeze.", COL.ice },
	{ "❄️", "CASH OUT", "Climb out alive to bank your unclaimed Frost.", COL.frost },
	{ "🔥", "WARM UP", "The sauna melts your Cold away fast.", COL.warm },
	{ "⬆️", "UPGRADE", "Spend Frost on buckets and the Ice Coach.", Color3.fromRGB(90, 180, 255) },
	{ "🏆", "LAST IN", "2+ players in the water: the last one in wins.", COL.win },
	{ "💦", "SPLASH", "Press F to splash ice water on others: +cold!", Color3.fromRGB(80, 200, 255) },
	{ "🛍️", "ITEMS", "Buy towels, cocoa and boosts in the Manor shops. One use each.", COL.warm },
}

local function renderGuide()
	UI.text(card(0, 44), { Size = UDim2.fromScale(1, 1), Text = "AVANTO → SAUNA → TRAIN → REPEAT", TextSize = 20, Font = Enum.Font.FredokaOne, TextColor3 = COL.ice, ZIndex = 23 })
	local grid = UI.new("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 2 * 148 + 8), BackgroundTransparency = 1, ZIndex = 22 }, body)
	UI.new("UIGridLayout", { CellSize = UDim2.new(0.25, -6, 0, 148), CellPadding = UDim2.new(0, 8, 0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	for i, g in ipairs(GUIDE) do
		local icon, heading, text, color = g[1], g[2], g[3], g[4]
		local f = UI.new("Frame", { LayoutOrder = i, BackgroundColor3 = COL.panel2, ZIndex = 22 }, grid)
		UI.corner(f, 14)
		UI.stroke(f, color, 2).Transparency = 0.35
		local circle = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.new(0, 52, 0, 52), BackgroundColor3 = color, ZIndex = 23 }, f)
		UI.corner(circle, 26)
		UI.gradient(circle, 90, COL.white, Color3.fromRGB(160, 160, 160))
		UI.text(circle, { Size = UDim2.fromScale(1, 1), Text = icon, TextSize = 28, ZIndex = 24 })
		UI.outline(UI.text(f, { Position = UDim2.new(0, 4, 0, 66), Size = UDim2.new(1, -8, 0, 24), Text = heading, TextSize = 20, Font = Enum.Font.FredokaOne, TextColor3 = color, ZIndex = 23 }), 1.5)
		UI.text(f, { Position = UDim2.new(0, 8, 0, 90), Size = UDim2.new(1, -16, 0, 56), Text = text, TextSize = 13, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = COL.dim, ZIndex = 23 })
	end
end

local function recordCard(parent, order, icon, kicker, value, label, rank, color)
	local f = UI.new("Frame", { LayoutOrder = order, BackgroundColor3 = COL.panel2, ZIndex = 22 }, parent)
	UI.corner(f, 16)
	UI.stroke(f, color, 2.5)
	local circle = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.new(0, 56, 0, 56), BackgroundColor3 = color, ZIndex = 23 }, f)
	UI.corner(circle, 28)
	UI.text(circle, { Size = UDim2.fromScale(1, 1), Text = icon, TextSize = 30, ZIndex = 24 })
	UI.text(f, { Position = UDim2.new(0, 8, 0, 74), Size = UDim2.new(1, -16, 0, 16), Text = kicker, TextSize = 13, Font = Enum.Font.GothamBlack, TextColor3 = color, ZIndex = 23 })
	UI.outline(UI.text(f, { Position = UDim2.new(0, 8, 0, 92), Size = UDim2.new(1, -16, 0, 44), Text = value, TextSize = 44, Font = Enum.Font.FredokaOne, ZIndex = 23 }), 2)
	UI.text(f, { Position = UDim2.new(0, 8, 0, 138), Size = UDim2.new(1, -16, 0, 14), Text = label, TextSize = 12, Font = Enum.Font.GothamBlack, TextColor3 = COL.dim, ZIndex = 23 })
	local pill = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 158), Size = UDim2.new(0, 150, 0, 22), BackgroundColor3 = rank > 0 and Color3.fromRGB(40, 150, 80) or COL.panel, ZIndex = 23 }, f)
	UI.corner(pill, 11)
	UI.text(pill, { Size = UDim2.fromScale(1, 1), Text = rank > 0 and ("#" .. rank .. " IN THE WORLD") or "NOT IN TOP 50 YET", TextSize = 11, Font = Enum.Font.GothamBlack, ZIndex = 24 })
end

local function renderBest()
	local pair = UI.new("Frame", { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 192), BackgroundTransparency = 1, ZIndex = 22 }, body)
	UI.new("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 0, 192), CellPadding = UDim2.new(0, 12, 0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, pair)
	local wins = attr("Wins", 0)
	recordCard(pair, 1, "🏆", "LAST IN THE AVANTO", Format.number(wins), wins == 1 and "WIN" or "WINS", attr("RankWins", 0), COL.win)
	recordCard(pair, 2, "⏱️", "PERSONAL BEST", Format.time(attr("BestTime", 0)), Config.AVANTO_TEMP .. " °C · LONGEST RUN", attr("RankBest", 0), COL.ice)
	local sisu = attr("Sisu", 0)
	local rows = {
		{ "💪 Resistance", Format.number(sisu), COL.sisu },
		{ "🥶 Survival at " .. Config.AVANTO_TEMP .. " °C", (survivalText()), COL.frost },
		{ "❄️ Resistance Frost bonus", string.format("x%.2f", GameMath.sisuFrostMult(sisu)), COL.frost },
	}
	for i, r in ipairs(rows) do
		local f = card(i, 60)
		UI.text(f, { Position = UDim2.new(0, 16, 0, 0), Size = UDim2.new(0.6, 0, 1, 0), Text = r[1], TextSize = 20, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23 })
		UI.text(f, { Position = UDim2.new(0.6, 0, 0, 0), Size = UDim2.new(0.4, -16, 1, 0), Text = r[2], TextSize = 24, Font = Enum.Font.FredokaOne, TextColor3 = r[3], TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 23 })
	end
	cardText(card(20, 50), "", "World leaderboards stand by the road, in front of the Manor.")
end

-- Frost / Sisu packs, with "+X% MORE" compared with the smallest pack per Robux
local function packList(group)
	local list = {}
	for _, p in ipairs(Config.PRODUCTS) do
		if p.group == group then table.insert(list, p) end
	end
	return list
end

local function packCard(order, p, icon, heading, sub, more, best)
	local f = card(order, best and 84 or 70)
	if best then
		UI.stroke(f, COL.win, 2)
		local tag = UI.new("Frame", { Position = UDim2.new(0, 16, 0, -2), Size = UDim2.new(0, 110, 0, 20), BackgroundColor3 = COL.win, ZIndex = 24 }, f)
		UI.corner(tag, 8)
		UI.text(tag, { Size = UDim2.fromScale(1, 1), Text = "BEST VALUE", TextSize = 12, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(60, 40, 10), ZIndex = 25 })
	end
	local y = best and 22 or 10
	UI.text(f, { Position = UDim2.new(0, 10, 0, y + 4), Size = UDim2.new(0, 66, 0, 38), Text = icon, TextScaled = true, ZIndex = 23 })
	UI.text(f, { Position = UDim2.new(0, 84, 0, y), Size = UDim2.new(1, -262, 0, 26), Text = heading, TextSize = 22, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = best and COL.win or COL.white, ZIndex = 23 })
	if more then
		local m = UI.new("Frame", { Position = UDim2.new(0, 84, 0, y + 28), Size = UDim2.new(0, 110, 0, 18), BackgroundColor3 = Color3.fromRGB(40, 110, 70), ZIndex = 23 }, f)
		UI.corner(m, 6)
		UI.text(m, { Size = UDim2.fromScale(1, 1), Text = more, TextSize = 11, Font = Enum.Font.GothamBlack, TextColor3 = COL.good, ZIndex = 24 })
	elseif sub then
		UI.text(f, { Position = UDim2.new(0, 84, 0, y + 28), Size = UDim2.new(1, -262, 0, 16), Text = sub, TextSize = 12, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23 })
	end
	cardButton(f, "R$ " .. p.price, COL.buy, true, function() buyProduct(p) end)
end

local function bonusText(amount, price, baseRate)
	local pct = math.floor((amount / price / baseRate - 1) * 100 + 0.5)
	return pct > 0 and ("+" .. pct .. "% MORE") or nil
end

local function renderFrostPacks()
	local list = packList("frost")
	local baseRate = list[1].frost / list[1].price
	UI.text(card(0, 40), { Position = UDim2.new(0, 16, 0, 0), Size = UDim2.new(1, -32, 1, 0), Text = "Bigger packs give more Frost per Robux.", TextSize = 14, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23 })
	for i = #list, 1, -1 do -- biggest first
		local p = list[i]
		packCard(#list - i + 1, p, p.icon or "❄️", p.name, nil, bonusText(p.frost, p.price, baseRate), i == #list)
	end
end

local function renderSisuPacks()
	local rate = GameMath.trainRate(1, attr("Up_Coach", 0)) * (attr("Pass_DoubleSisu", false) and 2 or 1)
	UI.text(card(0, 56), { Position = UDim2.new(0, 16, 0, 4), Size = UDim2.new(1, -32, 1, -8), Text = "Packs = hours of YOUR training (" .. rate .. " Resistance/s). Upgrade at the Ice Coach and the packs grow.", TextSize = 14, TextWrapped = true, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23 })
	for _, gp in ipairs(Config.GAMEPASSES) do
		if gp.key == "DoubleSisu" then
			local f = card(1, 70)
			UI.stroke(f, COL.good, 2)
			cardText(f, "💪 x2 TRAINING FOREVER", "Every pack below doubles too.", nil, COL.good)
			if attr("Pass_DoubleSisu", false) then
				cardButton(f, "OWNED", COL.good, false)
			else
				cardButton(f, "R$ " .. gp.price, COL.buy, true, function() buyPass(gp) end)
			end
		end
	end
	local list = packList("sisu")
	local baseRate = list[1].sisuSeconds / list[1].price
	for i, p in ipairs(list) do
		local heading = p.name .. " · +" .. Format.number(p.sisuSeconds * rate) .. " RESISTANCE"
		packCard(i + 1, p, string.rep("💪", math.min(i, 3)), heading, "of training", bonusText(p.sisuSeconds, p.price, baseRate), i == #list)
	end
end

-- Manor shops: one-use items (Warm-Up Shop, Boost Bar)
local SHOP_INTRO = {
	WarmUp = "One use each. Tap an item in your bag (top of the screen) to use it. Warm-up items don't work in Ranked.",
	Boosts = "One use each. A boost starts when you use it and stacks with game passes.",
}

local function renderItems(shop)
	UI.text(card(0, 50), { Position = UDim2.new(0, 16, 0, 4), Size = UDim2.new(1, -32, 1, -8), Text = SHOP_INTRO[shop], TextSize = 14, TextWrapped = true, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23 })
	local order = 0
	for _, item in ipairs(Config.ITEMS) do
		if item.shop == shop then
			order += 1
			local f = card(order)
			local count = attr("Item_" .. item.id, 0)
			local left = attr("Effect_" .. item.id, 0) - UI.serverTime()
			local extra = "IN BAG: " .. count .. (left > 0 and (" · ACTIVE " .. Format.time(left)) or "")
			cardText(f, item.icon .. " " .. item.name, item.desc, extra, item.robux and COL.win or COL.white, count > 0 and 270 or nil)
			if item.robux then
				cardButton(f, "R$ " .. item.robux, COL.buy, true, function() buyProduct({ id = item.productId }) end)
			else
				cardButton(f, "❄️ " .. Format.number(item.price), Color3.fromRGB(60, 150, 230), canAfford(item.price), function() act("BuyItem", item.id) end)
			end
			if count > 0 then
				sideButton(f, "USE", COL.good, function() act("UseItem", item.id) end)
			end
		end
	end
end

-- Style Shop: trails, bought once
local function renderStyle()
	UI.text(card(0, 40), { Position = UDim2.new(0, 16, 0, 0), Size = UDim2.new(1, -32, 1, 0), Text = "Trails follow you everywhere. Buy once, keep forever.", TextSize = 14, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 23 })
	for i, t in ipairs(Config.TRAILS) do
		local f = card(i)
		local swatch = UI.new("Frame", { Position = UDim2.new(1, -290, 0.5, -8), Size = UDim2.new(0, 90, 0, 16), BackgroundColor3 = COL.white, ZIndex = 23 }, f)
		UI.corner(swatch, 8)
		UI.gradient(swatch, 0, t.colors[1], t.colors[2])
		local owned = attr("OwnTrail_" .. t.id, false)
		cardText(f, "✨ " .. t.name, t.desc, owned and "OWNED" or (t.robux and "ROBUX · PERMANENT" or "PERMANENT"), t.robux and COL.win or COL.white, 300)
		if attr("Trail", "") == t.id then
			cardButton(f, "TAKE OFF", Color3.fromRGB(90, 100, 130), true, function() act("EquipTrail", "") end)
		elseif owned then
			cardButton(f, "EQUIP", COL.good, true, function() act("EquipTrail", t.id) end)
		elseif t.robux then
			cardButton(f, "R$ " .. t.robux, COL.buy, true, function() buyProduct({ id = t.productId }) end)
		else
			cardButton(f, "❄️ " .. Format.number(t.price), Color3.fromRGB(60, 150, 230), canAfford(t.price), function() act("BuyTrail", t.id) end)
		end
	end
end

-- every page: title, header color, how to draw it
local PAGES = {
	WarmUp = { title = "🔥 WARM-UP SHOP", color = Color3.fromRGB(255, 140, 70), render = function() renderItems("WarmUp") end },
	Boosts = { title = "⚡ BOOST BAR", color = Color3.fromRGB(120, 230, 160), render = function() renderItems("Boosts") end },
	Style = { title = "✨ STYLE SHOP", color = Color3.fromRGB(190, 130, 255), render = renderStyle },
	Shop = { title = "🪣 BUCKET SHOP", color = Color3.fromRGB(255, 190, 70), render = renderShop },
	Upgrades = { title = "⬆️ UPGRADES", color = Color3.fromRGB(90, 180, 255), render = renderUpgrades, showsSisu = true },
	Rewards = { title = "🎁 DAILY REWARD", color = Color3.fromRGB(110, 210, 120), render = renderRewards },
	Gamepasses = { title = "🎟️ PASSES & BOOSTS", color = Color3.fromRGB(220, 110, 210), render = renderPasses },
	FrostPacks = { title = "❄️ FROST", color = Color3.fromRGB(110, 200, 255), render = renderFrostPacks },
	SisuPacks = { title = "💪 RESISTANCE", color = Color3.fromRGB(255, 200, 70), render = renderSisuPacks },
	Guide = { title = "❓ HOW TO PLAY", color = COL.ice, render = renderGuide },
	Best = { title = "🏆 YOUR RECORDS", color = COL.win, render = renderBest, showsSisu = true },
}

function Menus.open(name)
	show(PAGES[name])
end

-- open, or close if that page is already open
function Menus.toggle(name)
	if window.Visible and openPage == PAGES[name] then
		Menus.close()
	else
		Menus.open(name)
	end
end

---------------------------------------------------------------- start
-- show the daily reward window when it's ready (on join and when the timer runs out)
local function dailyPopup()
	while not player:GetAttribute("Loaded") do task.wait(0.5) end
	task.wait(6)
	local shownFor = -1
	while true do
		local nextAt = attr("DailyNext", 0)
		if UI.serverTime() >= nextAt and shownFor ~= nextAt and not window.Visible then
			shownFor = nextAt
			Menus.open("Rewards")
		end
		task.wait(5)
	end
end

-- brand-new players get the guide first
local function firstTimeGuide()
	while not player:GetAttribute("Loaded") do task.wait(0.2) end
	if attr("Frost", 0) == 0 and attr("BestTime", 0) == 0 and attr("Sisu", 0) == 0 then
		task.wait(1.5)
		Menus.open("Guide")
	end
end

-- Frost and Sisu are handled on their own (see start): they change every few seconds
local REFRESH_ON = { Equipped = true, DailyNext = true, Wins = true, BestTime = true, RankWins = true, RankBest = true, Trail = true }
local REFRESH_PREFIX = { "Own_", "Up_", "Pass_", "Item_", "Effect_", "OwnTrail_" }

local function startsWithAny(name, prefixes)
	for _, p in ipairs(prefixes) do
		if name:sub(1, #p) == p then return true end
	end
	return false
end

function Menus.start()
	closeButton.MouseButton1Click:Connect(Menus.close)
	-- stations in the world (stalls, Manor counters) open a page by name
	Remotes.OpenStation.OnClientEvent:Connect(function(name)
		if PAGES[name] then Menus.open(name) end
	end)
	player.AttributeChanged:Connect(function(name)
		if not (openPage and window.Visible) then return end
		if name == "Frost" then -- +5 every 2 s in the Manor: redraw only if a buy button flips
			if affordChanged() then refresh() end
		elseif name == "Sisu" then -- ticks every second while training
			if openPage.showsSisu then refresh() end
		elseif REFRESH_ON[name] or startsWithAny(name, REFRESH_PREFIX) then
			refresh()
		end
	end)
	task.spawn(dailyPopup)
	task.spawn(firstTimeGuide)
end

return Menus
