-- WorldLabels: text in the 3D world that is different for each player.
--   overhead tags (temp + time in the water, training bench, sauna)
--   bucket shop prompts + Ice Coach panel,
--   green "YOU" rows on the leaderboards, daily chest and x2 Training sign
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Format = require(Shared.Format)

local UI = require(script.Parent.UI)
local COL = UI.COLORS
local player = Players.LocalPlayer
local Map = workspace:WaitForChild("Map")

local WorldLabels = {}

local function benchTier(plr)
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	return hum and hum.SeatPart and hum.SeatPart:GetAttribute("TrainTier") or 1
end

-- WaitForChild down a path; nil if any part doesn't show up in time
local function waitPath(root, ...)
	local node = root
	for _, name in ipairs({ ... }) do
		node = node and node:WaitForChild(name, 30)
	end
	return node
end

---------------------------------------------------------------- overhead tags
local camera = workspace.CurrentCamera
local tagFolder = UI.new("Folder", { Name = "AvantoTags" }, player:WaitForChild("PlayerGui"))
local tags = {} -- [Player] = BillboardGui

local function tagFor(plr)
	local head = plr.Character and plr.Character:FindFirstChild("Head")
	if not head then return nil end
	local tag = tags[plr]
	if tag and tag.Adornee == head then return tag end
	if tag then tag:Destroy() end
	tag = UI.new("BillboardGui", { Name = plr.Name, Adornee = head, Size = UDim2.new(0, 160, 0, 30), StudsOffset = Vector3.new(0, 2.8, 0), MaxDistance = 90, ResetOnSpawn = false }, tagFolder)
	local frame = UI.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.25 }, tag)
	UI.corner(frame, 10)
	UI.text(frame, { Name = "L", Size = UDim2.fromScale(1, 1), Text = "", TextSize = 16, Font = Enum.Font.FredokaOne, RichText = true })
	tags[plr] = tag
	return tag
end

-- write a property only when the value really changes (text layout is the costly part)
local function set(obj, prop, value)
	if obj[prop] ~= value then obj[prop] = value end
end

local SMALL, TALL = UDim2.new(0, 160, 0, 30), UDim2.new(0, 160, 0, 46)
local TAG_RANGE = 90 -- same as the tags' MaxDistance: past it nothing is drawn anyway

-- ~7 times a second
function WorldLabels.updateTags(now)
	local camPos = camera.CFrame.Position
	for _, p in ipairs(Players:GetPlayers()) do
		local tag = tagFor(p)
		if tag then
			local zone = p:GetAttribute("Zone")
			local near = (tag.Adornee.Position - camPos).Magnitude <= TAG_RANGE
			local label = tag.Frame.L
			local runStart = p:GetAttribute("RunStart")
			local show = near and ((zone == "Avanto" and runStart ~= nil) or zone == "Training" or zone == "Sauna")
			set(tag, "Enabled", show)
			if show then
				local cold = p:GetAttribute("Cold") or 0
				local size, textSize, text, color = SMALL, 16, nil, COL.white
				if zone == "Avanto" and runStart then
					text = string.format("%.1f °C  %s", GameMath.bodyTemp(cold), Format.time(now - runStart))
					color = cold >= 80 and COL.bad or COL.white
				elseif zone == "Training" then
					local level = GameMath.trainLevel(p:GetAttribute("Sisu") or 0)
					local status = '<font color="#8fe3a0" size="11">TRAINING · LEVEL ' .. level .. '</font>'
					size, textSize = TALL, 22
					text = status .. "\n" .. Config.TRAINING[level].name
				elseif zone == "Sauna" then
					text = cold > 0 and string.format("🔥 %.1f °C ↑", GameMath.bodyTemp(cold)) or "🔥 WARM · 37.0 °C"
					color = cold > 0 and COL.warm or COL.good
				end
				set(tag, "Size", size)
				set(label, "TextSize", textSize)
				set(label, "Text", text)
				set(label, "TextColor3", color)
			end
		end
	end
end

---------------------------------------------------------------- bucket shop + Ice Coach
local function bucketShopLabels()
	local shop = waitPath(Map, "BucketShop")
	if not shop then return end
	local coachUpgrade = GameMath.findById(Config.UPGRADES, "Coach")
	local coach = shop:WaitForChild("IceCoach", 30)
	local panel, coachPrompt
	if coach and coach:WaitForChild("Head", 30) then
		local bb = UI.new("BillboardGui", { Size = UDim2.new(0, 240, 0, 54), StudsOffset = Vector3.new(0, 5.4, 0), Adornee = coach.Head, MaxDistance = 60, ResetOnSpawn = false }, player.PlayerGui)
		local frame = UI.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(30, 26, 34), BackgroundTransparency = 0.08 }, bb)
		UI.corner(frame, 14)
		panel = UI.text(frame, { Size = UDim2.fromScale(1, 1), Text = "", TextSize = 24, Font = Enum.Font.FredokaOne, RichText = true })
		coachPrompt = coach:FindFirstChild("CoachPrompt", true)
	end

	local function refresh()
		-- E prompt on each bucket pedestal: Buy / Equip / Equipped
		for _, prompt in ipairs(shop:GetDescendants()) do
			if prompt:IsA("ProximityPrompt") and prompt:GetAttribute("BucketId") then
				local b = GameMath.getBucket(prompt:GetAttribute("BucketId"))
				if player:GetAttribute("Own_" .. b.id) or b.price == 0 then
					prompt.ActionText = player:GetAttribute("Equipped") == b.id and "Equipped" or "Equip"
				else
					prompt.ActionText = "Buy · " .. Format.number(b.price) .. " Frost"
				end
			end
		end
		-- "+2/s → +3/s" above the coach
		if panel then
			local level = player:GetAttribute("Up_Coach") or 0
			if level >= coachUpgrade.max then
				panel.Text = "💪 +" .. GameMath.trainRate(1, level) .. '/s  <font color="#8fe3a0">MAXED</font>'
				if coachPrompt then coachPrompt.ActionText = "Maxed" end
			else
				panel.Text = string.format('💪  +%d/s  <font color="#ffb347">→</font>  <font color="#8fe3a0">+%d/s</font>', GameMath.trainRate(1, level), GameMath.trainRate(1, level + 1))
				if coachPrompt then coachPrompt.ActionText = "Upgrade · " .. Format.number(GameMath.upgradeCost(coachUpgrade, level)) .. " Frost" end
			end
		end
	end
	player.AttributeChanged:Connect(refresh)
	shop.DescendantAdded:Connect(function(d) -- parts can stream in later
		if d:IsA("ProximityPrompt") then task.defer(refresh) end
	end)
	refresh()
end

---------------------------------------------------------------- YOU rows on the leaderboards
local function youRow(boardName, rankAttr, valueAttr, format, extraAttr, extraFormat)
	local frame = waitPath(Map, "Leaderboards", boardName, "Board", "Gui", "Frame")
	if not frame then return end
	local row = UI.new("Frame", { Name = "YouRow", Position = UDim2.new(0.04, 0, 0.875, 0), Size = UDim2.new(0.92, 0, 0.095, 0), BackgroundColor3 = Color3.fromRGB(40, 170, 90) }, nil)
	UI.new("UICorner", { CornerRadius = UDim.new(0.25, 0) }, row)
	UI.new("UIStroke", { Color = Color3.fromRGB(150, 255, 180), Thickness = 2 }, row)
	local function cell(x, width, align)
		return UI.text(row, { Position = UDim2.new(x, 0, 0.12, 0), Size = UDim2.new(width, 0, 0.76, 0), Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = align })
	end
	local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local rank = cell(0.02, 0.1, LEFT)
	local name, value, extra
	if extraAttr then
		name, value, extra = cell(0.13, 0.35, LEFT), cell(0.5, 0.22, RIGHT), cell(0.74, 0.23, RIGHT)
	else
		name, value = cell(0.13, 0.5, LEFT), cell(0.62, 0.36, RIGHT)
	end
	name.Text = "YOU · " .. player.DisplayName
	row.Parent = frame

	local function refresh()
		local r = player:GetAttribute(rankAttr) or 0
		rank.Text = r > 0 and tostring(r) or "50+"
		local v = player:GetAttribute(valueAttr) or 0
		value.Text = v > 0 and format(v) or "-"
		if extra then
			local x = player:GetAttribute(extraAttr) or 0
			extra.Text = x > 0 and extraFormat(x) or "—"
		end
	end
	player.AttributeChanged:Connect(function(a)
		if a == rankAttr or a == valueAttr or a == extraAttr then refresh() end
	end)
	refresh()
end

---------------------------------------------------------------- daily chest + x2 Training sign
local function stallLabels()
	local chestText = waitPath(Map, "Stalls", "DailyChest", "PromptPart", "Label", "Sub")
	local anchor = waitPath(Map, "Stalls", "DoubleSisuSign", "Anchor")
	local display = anchor and anchor:WaitForChild("Display", 30)
	local passPrompt = waitPath(Map, "Stalls", "DoubleSisuSign", "PassPart", "PassPrompt")
	local base = anchor and anchor.CFrame
	while true do
		if chestText and chestText.Parent then
			local left = (player:GetAttribute("DailyNext") or 0) - UI.serverTime()
			chestText.Text = left <= 0 and "READY! Press E" or ("Next in " .. Format.time(left))
			chestText.TextColor3 = left <= 0 and Color3.fromRGB(255, 230, 120) or COL.white
		end
		if display and display.Parent then
			local owned = player:GetAttribute("Pass_DoubleSisu")
			display.Price.Text = owned and "OWNED ✔" or "149 R$"
			if passPrompt then passPrompt.Enabled = not owned end
			anchor.CFrame = base + Vector3.new(0, math.sin(os.clock() * 2) * 0.4, 0) -- gentle bob
		end
		task.wait(0.1)
	end
end

function WorldLabels.start()
	Players.PlayerRemoving:Connect(function(p)
		if tags[p] then
			tags[p]:Destroy()
			tags[p] = nil
		end
	end)
	task.spawn(bucketShopLabels)
	task.spawn(stallLabels)
	task.spawn(youRow, "BestTime", "RankBest", "BestTime", Format.time)
	task.spawn(youRow, "Wins", "RankWins", "Wins", Format.number, "BestTime", Format.time)
	task.spawn(youRow, "Trophies", "RankTrophies", "Trophies", Format.number, "RankedWins", Format.number)
end

return WorldLabels
