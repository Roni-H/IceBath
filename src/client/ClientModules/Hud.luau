-- Hud: the always-visible screen UI.
--   Left:  logo, Frost / Resistance / Wins / Splash Shield cards, menu buttons, daily bar
--   Top:   zone pill, run timer, cold bar, body temp, unclaimed Frost
-- On phones (UI.layout.mode == "phone") the logo hides, the cards get smaller and the
-- menu buttons + daily reward stack in one column at the right edge of the screen.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Format = require(Shared.Format)

local UI = require(script.Parent.UI)
local Sound = require(script.Parent.Sound)
local Messages = require(script.Parent.Messages)
local COL, ZONES = UI.COLORS, UI.ZONES
local player = Players.LocalPlayer

local Hud = {}

local function attr(name, default)
	local v = player:GetAttribute(name)
	if v == nil then return default end
	return v
end

-- the training bench you sit on (nil when standing)
function Hud.benchTier(plr)
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	return hum and hum.SeatPart and hum.SeatPart:GetAttribute("TrainTier")
end

---------------------------------------------------------------- left column
local left = UI.new("Frame", { Position = UDim2.new(0, 14, 0, 12), Size = UDim2.new(0, 240, 0, 560), BackgroundTransparency = 1 }, UI.gui)
UI.new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, left)

local logo = UI.new("Frame", { LayoutOrder = 0, Size = UDim2.new(0, 232, 0, 66), BackgroundTransparency = 1 }, left)
do -- logo
	local title = UI.text(logo, { Position = UDim2.new(0, 2, 0, 0), Size = UDim2.new(1, 0, 0, 46), Text = "AVANTO", TextSize = 46, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Left })
	UI.new("UIGradient", { Rotation = 90, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(235, 250, 255)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(140, 215, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 140, 255)),
	}) }, title)
	UI.new("UIStroke", { Thickness = 3, Color = Color3.fromRGB(10, 30, 70) }, title)
	local tagline = UI.text(logo, { Position = UDim2.new(0, 4, 0, 46), Size = UDim2.new(1, 0, 0, 16), Text = "STAY. FREEZE. SURVIVE.", TextSize = 13, Font = Enum.Font.GothamBlack, TextColor3 = COL.frost, TextXAlignment = Enum.TextXAlignment.Left })
	UI.outline(tagline, 1.5)
end

local cards = {} -- every stat card's parts, resized by applyLayout
local function statCard(order, icon, label, color)
	local card = UI.new("Frame", { LayoutOrder = order, Size = UDim2.new(0, 232, 0, 60), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.12 }, left)
	UI.corner(card, 14)
	UI.stroke(card, color, 2).Transparency = 0.4
	local iconBox = UI.new("Frame", { Position = UDim2.new(0, 7, 0.5, -23), Size = UDim2.new(0, 46, 0, 46), BackgroundColor3 = color }, card)
	UI.corner(iconBox, 12)
	UI.gradient(iconBox, 90, COL.white, Color3.fromRGB(170, 170, 170))
	local iconText = UI.text(iconBox, { Size = UDim2.fromScale(1, 1), Text = icon, TextSize = 26 })
	local labelText = UI.text(card, { Position = UDim2.new(0, 62, 0, 8), Size = UDim2.new(0, 120, 0, 14), Text = label, TextColor3 = color, TextSize = 12, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left })
	local value = UI.text(card, { Position = UDim2.new(0, 62, 0, 22), Size = UDim2.new(0, 160, 0, 30), Text = "0", TextSize = 26, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Left })
	local extra = UI.text(card, { Position = UDim2.new(1, -90, 0, 8), Size = UDim2.new(0, 80, 0, 14), Text = "", TextColor3 = color, TextSize = 12, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Right })
	table.insert(cards, { card = card, iconBox = iconBox, icon = iconText, label = labelText, value = value, extra = extra })
	return card, value, extra
end

local _, frostValue = statCard(1, "❄️", "FROST", COL.frost)
local _, sisuValue, sisuRate = statCard(2, "💪", "RESISTANCE", COL.sisu)
local _, winsValue = statCard(3, "🏆", "WINS", COL.win)
local shieldCard, shieldValue, shieldExtra = statCard(4, "🛡️", "SPLASH SHIELD", Color3.fromRGB(255, 120, 160))

-- buy button right on the shield card
local shieldProduct
for _, p in ipairs(Config.PRODUCTS) do
	if p.shield then shieldProduct = p end
end
local shieldBuy = UI.button(shieldCard, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 4), Size = UDim2.new(0, 74, 0, 30), BackgroundColor3 = COL.buy, Text = "R$ " .. shieldProduct.price, TextSize = 15 })
UI.stroke(shieldBuy, COL.white, 1.5).Transparency = 0.4
shieldBuy.MouseButton1Click:Connect(function()
	if shieldProduct.id == 0 then
		Messages.toast("Splash Shield: coming soon!", "info")
	else
		MarketplaceService:PromptProductPurchase(player, shieldProduct.id)
	end
end)

-- menu buttons (what they open is wired up in the Client script)
local buttonRow = UI.new("Frame", { LayoutOrder = 10, Size = UDim2.new(0, 232, 0, 64), BackgroundTransparency = 1 }, left)
UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, buttonRow)
-- phones: the same buttons stacked in one column at the right edge, under Roblox's top bar
local rightGrid = UI.new("Frame", { AnchorPoint = Vector2.new(1, 0), Size = UDim2.new(0, 46, 0, 250), BackgroundTransparency = 1, Visible = false }, UI.gui)
UI.new("UIGridLayout", { CellSize = UDim2.new(0, 46, 0, 46), CellPadding = UDim2.new(0, 5, 0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, rightGrid)
local menuButtons = {} -- { button, icon, label }
local function menuButton(icon, label)
	local b = UI.button(buttonRow, { LayoutOrder = #menuButtons + 1, Size = UDim2.new(0, 52, 0, 64), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.12, Text = "" })
	UI.stroke(b)
	local i = UI.text(b, { Position = UDim2.new(0, 0, 0, 6), Size = UDim2.new(1, 0, 0, 30), Text = icon, TextSize = 24 })
	local l = UI.text(b, { Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 16), Text = label, TextSize = 11, Font = Enum.Font.GothamBlack })
	table.insert(menuButtons, { button = b, icon = i, label = l })
	return b
end

-- daily reward bar under the menu buttons
local dailyBar = UI.button(left, { LayoutOrder = 11, Size = UDim2.new(0, 232, 0, 44), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.12, Text = "" })
local dailyStroke = UI.stroke(dailyBar, COL.good, 2)
UI.text(dailyBar, { Position = UDim2.new(0, 8, 0, 0), Size = UDim2.new(0, 34, 1, 0), Text = "🎁", TextSize = 24 })
local dailyTitle = UI.text(dailyBar, { Position = UDim2.new(0, 46, 0, 5), Size = UDim2.new(1, -54, 0, 18), Text = "DAILY REWARD", TextSize = 14, Font = Enum.Font.GothamBlack, TextColor3 = COL.good, TextXAlignment = Enum.TextXAlignment.Left })
local dailySub = UI.text(dailyBar, { Position = UDim2.new(0, 46, 0, 23), Size = UDim2.new(1, -54, 0, 15), Text = "", TextSize = 12, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left })
local dailyDot = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.new(0, 16, 0, 16), BackgroundColor3 = COL.bad, Visible = false, ZIndex = 3 }, dailyBar)
UI.corner(dailyDot, 8)

-- phones: the daily reward as a small square button (first in the right grid)
local dailyMini = UI.button(rightGrid, { LayoutOrder = 0, BackgroundColor3 = COL.panel, BackgroundTransparency = 0.12, Text = "" })
local dailyMiniStroke = UI.stroke(dailyMini, COL.good, 2)
UI.text(dailyMini, { Position = UDim2.new(0, 0, 0, 2), Size = UDim2.new(1, 0, 0, 26), Text = "🎁", TextSize = 20 })
local dailyMiniText = UI.text(dailyMini, { Position = UDim2.new(0, 0, 1, -16), Size = UDim2.new(1, 0, 0, 13), Text = "DAILY", TextScaled = true, Font = Enum.Font.GothamBlack, TextColor3 = COL.good })
UI.new("UITextSizeConstraint", { MaxTextSize = 11 }, dailyMiniText)
UI.new("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }, dailyMiniText)
local dailyMiniDot = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.new(0, 14, 0, 14), BackgroundColor3 = COL.bad, Visible = false, ZIndex = 3 }, dailyMini)
UI.corner(dailyMiniDot, 7)

Hud.buttons = {
	best = menuButton("🏆", "BEST"),
	guide = menuButton("❓", "GUIDE"),
	live = menuButton("📊", "LIVE"),
	music = menuButton("🎵", "MUSIC"),
	daily = dailyBar,
	dailyMini = dailyMini,
}
Hud.buttons.music.MouseButton1Click:Connect(function()
	local on = Sound.toggleMusic()
	Hud.buttons.music.BackgroundColor3 = on and COL.panel or Color3.fromRGB(80, 40, 50)
end)

---------------------------------------------------------------- top panel
local top = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.new(0, 470, 0, 104), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.18 }, UI.gui)
UI.corner(top, 18)
local topStroke = UI.stroke(top, ZONES.Outside.color, 2)
local zonePill = UI.new("Frame", { Position = UDim2.new(0, 14, 0, 10), Size = UDim2.new(0, 170, 0, 24), BackgroundColor3 = ZONES.Outside.color }, top)
UI.corner(zonePill, 12)
local zoneText = UI.text(zonePill, { Size = UDim2.fromScale(1, 1), Text = ZONES.Outside.text, TextSize = 12, Font = Enum.Font.GothamBlack })
local timerText = UI.text(top, { Position = UDim2.new(0, 14, 0, 36), Size = UDim2.new(0, 170, 0, 44), Text = "00:00", TextSize = 42, Font = Enum.Font.FredokaOne })
UI.outline(timerText, 2)
local timerSub = UI.text(top, { Position = UDim2.new(0, 14, 0, 80), Size = UDim2.new(0, 170, 0, 14), Text = "CURRENT RUN", TextSize = 11, TextColor3 = COL.dim, Font = Enum.Font.GothamBlack })

UI.text(top, { Position = UDim2.new(0, 198, 0, 10), Size = UDim2.new(0, 150, 0, 16), Text = "🥶 COLD", TextSize = 13, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left })
local coldPct = UI.text(top, { Position = UDim2.new(1, -110, 0, 6), Size = UDim2.new(0, 96, 0, 22), Text = "0%", TextSize = 20, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = COL.ice })
local coldBar = UI.new("Frame", { Position = UDim2.new(0, 198, 0, 32), Size = UDim2.new(0, 258, 0, 26), BackgroundColor3 = Color3.fromRGB(8, 14, 26) }, top)
UI.corner(coldBar, 13)
UI.stroke(coldBar, Color3.fromRGB(200, 230, 255), 2)
local coldFill = UI.new("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = COL.white, BorderSizePixel = 0 }, coldBar)
UI.corner(coldFill, 13)
UI.new("UIGradient", { Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(140, 235, 255)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(70, 140, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 80, 255)),
}) }, coldFill)

local tempText = UI.text(top, { Position = UDim2.new(0, 198, 0, 64), Size = UDim2.new(0, 120, 0, 22), Text = "🌡️ 37.0 °C", TextSize = 17, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Left })
local topScale = UI.new("UIScale", {}, top)
local rightText = UI.text(top, { Position = UDim2.new(1, -170, 0, 62), Size = UDim2.new(0, 156, 0, 24), Text = "❄️ 0", TextSize = 22, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = COL.frost })
UI.outline(rightText, 2)
local rightSub = UI.text(top, { Position = UDim2.new(1, -170, 0, 86), Size = UDim2.new(0, 156, 0, 12), Text = "UNCLAIMED", TextSize = 10, TextColor3 = COL.dim, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Right })

---------------------------------------------------------------- layout per device
local function applyLayout(L)
	local phone = L.mode == "phone"
	-- stay below Roblox's top-bar buttons (menu, chat) in the top-left corner
	local y = math.max(12, L.top + 6)
	left.Position = UDim2.new(0, phone and 10 or 14, 0, y)
	logo.Visible = not phone
	for _, c in ipairs(cards) do
		if phone then
			c.card.Size = UDim2.new(0, 196, 0, 46)
			c.iconBox.Position, c.iconBox.Size = UDim2.new(0, 6, 0.5, -17), UDim2.new(0, 34, 0, 34)
			c.icon.TextSize = 20
			c.label.Position, c.label.TextSize = UDim2.new(0, 48, 0, 5), 11
			c.value.Position, c.value.Size, c.value.TextSize = UDim2.new(0, 48, 0, 17), UDim2.new(0, 140, 0, 24), 22
			c.extra.Position, c.extra.TextSize = UDim2.new(1, -86, 0, 5), 11
		else
			c.card.Size = UDim2.new(0, 232, 0, 60)
			c.iconBox.Position, c.iconBox.Size = UDim2.new(0, 7, 0.5, -23), UDim2.new(0, 46, 0, 46)
			c.icon.TextSize = 26
			c.label.Position, c.label.TextSize = UDim2.new(0, 62, 0, 8), 12
			c.value.Position, c.value.Size, c.value.TextSize = UDim2.new(0, 62, 0, 22), UDim2.new(0, 160, 0, 30), 26
			c.extra.Position, c.extra.TextSize = UDim2.new(1, -90, 0, 8), 12
		end
	end
	shieldBuy.Size = phone and UDim2.new(0, 66, 0, 28) or UDim2.new(0, 74, 0, 30)
	shieldBuy.Position = phone and UDim2.new(1, -6, 0.5, 2) or UDim2.new(1, -8, 0.5, 4)
	shieldBuy.TextSize = phone and 14 or 15

	-- menu buttons: a row under the cards, or the grid at the right edge on phones
	rightGrid.Visible = phone
	rightGrid.Position = UDim2.new(1, -10, 0, y)
	buttonRow.Visible = not phone
	dailyBar.Visible = not phone
	for _, m in ipairs(menuButtons) do
		m.button.Parent = phone and rightGrid or buttonRow
		m.icon.Position, m.icon.Size, m.icon.TextSize = phone and UDim2.new(0, 0, 0, 2) or UDim2.new(0, 0, 0, 6), UDim2.new(1, 0, 0, phone and 26 or 30), phone and 20 or 24
		m.label.Position, m.label.TextSize = phone and UDim2.new(0, 0, 1, -16) or UDim2.new(0, 0, 1, -22), phone and 10 or 11
	end
	-- no Live Runs on phones (it would cover the touch joystick), so no LIVE button either
	Hud.buttons.live.Visible = not phone

	-- on narrow phones the top panel shrinks just enough to clear the left cards (see UI)
	topScale.Scale = L.topScale
end
UI.onLayout(applyLayout)

-- color + text of the zone pill and panel border
function Hud.setZone(zone)
	local z = ZONES[zone] or ZONES.Outside
	local text, color = z.text, z.color
	local hole = Config.HOLES[attr("Hole", 1)]
	if zone == "Avanto" and hole and hole.ranked then
		text, color = "🏆 RANKED AVANTO", COL.ranked
	end
	zonePill.BackgroundColor3 = color
	zoneText.Text = text
	topStroke.Color = color
end

---------------------------------------------------------------- top panel modes
local function sauna(cold)
	local warm = Config.WARM.Sauna * (1 + 0.2 * attr("Up_SaunaLover", 0)) * (attr("Pass_VIP", false) and 1.25 or 1)
	timerText.Text = Format.time(math.ceil(cold / warm))
	timerSub.Text = cold > 0 and "TO WARM UP" or "WARM & READY"
end

-- every bench is open: your own level (from Sisu) sets the training speed
local function training()
	local level = GameMath.trainLevel(attr("Sisu", 0))
	timerText.Text = Config.TRAINING[level].name
	timerSub.Text = "YOUR TRAINING LEVEL " .. level .. "/" .. #Config.TRAINING
	zoneText.Text = "TRAINING · LEVEL " .. level
	zonePill.BackgroundColor3 = ZONES.Training.color
end

-- ranked pool: match status in the zone pill and under the timer
local function rankedStatus(now)
	local phase = workspace:GetAttribute("RankedState") or "waiting"
	local minPlayers = Config.RANKED.minPlayers
	local pill
	if phase == "live" and attr("RankedIn", false) then
		local matchTime = now - (workspace:GetAttribute("RankedStart") or now)
		pill = "🏆 RANKED · LIVE · " .. (workspace:GetAttribute("RankedAlive") or 0) .. " LEFT"
		local mult = GameMath.rankedColdMult(matchTime)
		if mult > 1 then
			timerSub.Text = "SUDDEN DEATH · " .. GameMath.rankedTemp(matchTime) .. " °C · x" .. string.format("%.1f", mult) .. " COLD"
			timerSub.TextColor3 = COL.bad
		else
			timerSub.Text = "SUDDEN DEATH IN " .. math.ceil(Config.RANKED.grace - matchTime) .. " s"
		end
	elseif phase == "live" then
		pill, timerSub.Text = "🏆 RANKED · MATCH RUNNING", "NO COLD · YOU JOIN THE NEXT MATCH"
	elseif phase == "countdown" then
		local left = math.max(0, math.ceil((workspace:GetAttribute("RankedCountdownEnd") or now) - now))
		pill, timerSub.Text = "🏆 RANKED · STARTS IN " .. left, "GET READY · STAY IN!"
	elseif phase == "ended" then
		pill, timerSub.Text = "🏆 RANKED · MATCH OVER", "NEXT MATCH SOON"
	else
		pill = "🏆 RANKED · WAITING " .. (workspace:GetAttribute("RankedCount") or 0) .. "/" .. minPlayers
		timerSub.Text = "NO COLD UNTIL " .. minPlayers .. " PLAYERS ARE IN"
	end
	if zoneText.Text ~= pill then zoneText.Text = pill end
end

-- small text rising from your head ("💪 +2/s" while training, "❄️ +5" in the Manor)
local function floatText(text, color)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not head then return end
	local bb = UI.new("BillboardGui", { Adornee = head, Size = UDim2.new(0, 120, 0, 34), StudsOffset = Vector3.new(math.random(-10, 10) / 10, 1.2, 0), AlwaysOnTop = true, MaxDistance = 60 }, player.PlayerGui)
	local label = UI.text(bb, { Size = UDim2.fromScale(1, 1), Text = text, TextSize = 22, Font = Enum.Font.FredokaOne, TextColor3 = color, TextStrokeTransparency = 0.2, TextStrokeColor3 = Color3.fromRGB(10, 25, 50) })
	TweenService:Create(bb, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = bb.StudsOffset + Vector3.new(0, 3.2, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.5, function() bb:Destroy() end)
end

local function floatGain(rate)
	floatText("💪 +" .. rate .. "/s", COL.sisu)
end

-- the Manor pays a little Frost every few seconds
local lastFrost = attr("Frost", 0)
player:GetAttributeChangedSignal("Frost"):Connect(function()
	local frost = attr("Frost", 0)
	if attr("Zone", "") == "Manor" and frost - lastFrost == Config.MANOR_BONUS.frost then
		floatText("❄️ +" .. Config.MANOR_BONUS.frost, COL.frost)
	end
	lastFrost = frost
end)

local floatTimer = 0

-- every frame: timer, cold bar, right-hand number
function Hud.update(dt, zone, cold, now)
	local runStart = attr("RunStart", nil)
	timerSub.TextColor3 = COL.dim
	if zone == "Avanto" and runStart then
		timerText.Text = Format.time(now - runStart)
		timerSub.Text = "CURRENT RUN"
		local hole = Config.HOLES[attr("Hole", 1)]
		if hole and hole.ranked then rankedStatus(now) end
	elseif zone == "Sauna" then
		sauna(cold)
	elseif zone == "Training" then
		training()
	elseif zone == "Frozen" then
		timerText.Text = "🧊"
		timerSub.Text = "FROZEN SOLID"
	else
		timerText.Text = Format.time(attr("BestTime", 0))
		timerSub.Text = "YOUR BEST RUN"
	end

	coldFill.Size = UDim2.new(math.clamp(cold / 100, 0, 1), 0, 1, 0)
	coldPct.Text = math.floor(cold) .. "%"
	coldPct.TextColor3 = cold >= 80 and COL.bad or COL.ice
	tempText.Text = string.format("🌡️ %.1f °C", GameMath.bodyTemp(cold))

	if zone == "Training" then
		-- training: Sisu per second + Sisu needed for the next level
		local rate = attr("SisuRate", 0)
		rightText.Text = "💪 +" .. rate .. "/s"
		rightText.TextColor3 = COL.sisu
		local nextLevel = Config.TRAINING[GameMath.trainLevel(attr("Sisu", 0)) + 1]
		rightSub.Text = nextLevel and ("RESISTANCE/S · NEXT LVL AT " .. Format.number(nextLevel.sisu)) or "RESISTANCE/S · MAX LEVEL"
		floatTimer += dt
		if floatTimer >= 1 and rate > 0 then
			floatTimer = 0
			floatGain(rate)
		end
	else
		rightText.Text = "❄️ " .. Format.number(attr("Unclaimed", 0))
		rightText.TextColor3 = COL.frost
		rightSub.Text = zone == "Avanto" and "UNCLAIMED · CLIMB OUT TO CLAIM" or "UNCLAIMED"
	end
end

-- ~7 times a second: the left column
function Hud.updateSlow()
	frostValue.Text = Format.number(attr("Frost", 0))
	sisuValue.Text = Format.number(attr("Sisu", 0))
	winsValue.Text = Format.number(attr("Wins", 0))
	local rate = attr("SisuRate", 0)
	sisuRate.Text = rate > 0 and ("+" .. rate .. "/s") or ""

	local shieldLeft = attr("ShieldUntil", 0) - UI.serverTime()
	shieldBuy.Visible = shieldLeft <= 0
	shieldValue.Text = shieldLeft > 0 and Format.time(shieldLeft) or "OFF"
	shieldValue.TextColor3 = shieldLeft > 0 and COL.white or COL.dim
	shieldExtra.Text = shieldLeft > 0 and "ACTIVE" or ""

	local streak = attr("DailyStreak", 0)
	local dailyLeft = attr("DailyNext", 0) - UI.serverTime()
	local ready = dailyLeft <= 0
	dailyTitle.Text = ready and "DAILY REWARD · READY!" or "DAILY REWARD"
	dailySub.Text = ready and ("Day " .. math.min(streak + 1, Config.DAILY.maxStreak) .. " · tap to claim")
		or ("Next in " .. Format.time(dailyLeft) .. " · streak " .. streak)
	dailyDot.Visible = ready
	dailyBar.BackgroundColor3 = ready and Color3.fromRGB(30, 90, 55) or COL.panel
	dailyStroke.Thickness = ready and 2 + math.abs(math.sin(os.clock() * 4)) * 2 or 2
	dailyMiniText.Text = ready and "READY!" or Format.time(math.max(dailyLeft, 0))
	dailyMiniDot.Visible = ready
	dailyMini.BackgroundColor3 = dailyBar.BackgroundColor3
	dailyMiniStroke.Thickness = dailyStroke.Thickness
end

return Hud
