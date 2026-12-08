-- Leaderboards: the three world boards (Best Time, Wins, Trophies)
-- and the statue of the #1 player by wins.
-- Refreshes every 90 s, or after 30 s when PlayerData.boardsDirty is set.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Format = require(ReplicatedStorage:WaitForChild("Shared").Format)
local PlayerData = require(script.Parent.PlayerData)

local Leaderboards = {}

local Map = workspace:WaitForChild("Map")
local RANK_COLORS = { Color3.fromRGB(255, 210, 90), Color3.fromRGB(215, 225, 240), Color3.fromRGB(230, 150, 90) }
local TOP_N = 50

---------------------------------------------------------------- data
local nameCache = {}
local function nameOf(userId)
	if not nameCache[userId] then
		local plr = Players:GetPlayerByUserId(userId)
		if plr then
			nameCache[userId] = plr.DisplayName
		else
			local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
			nameCache[userId] = ok and name or ("#" .. userId)
		end
	end
	return nameCache[userId]
end

-- top 50 for one saved field: { {name, value, uid}, ... }
local function topList(field)
	local ods = PlayerData.topStores[field]
	local ok, pages = false, nil
	if ods then ok, pages = pcall(ods.GetSortedAsync, ods, false, TOP_N) end
	local out = {}
	if ok then
		for _, e in ipairs(pages:GetCurrentPage()) do
			local uid = tonumber(e.key)
			if uid and e.value > 0 then
				table.insert(out, { name = nameOf(uid), value = e.value, uid = uid })
			end
		end
		return out
	end
	-- no DataStore access (e.g. Studio): rank this server's players instead
	for plr, st in pairs(PlayerData.state) do
		local v = math.floor(st.data[field])
		if v > 0 then table.insert(out, { name = plr.DisplayName, value = v, uid = plr.UserId }) end
	end
	table.sort(out, function(a, b) return a.value > b.value end)
	while #out > TOP_N do table.remove(out) end
	return out
end

-- tell each player their own rank so the client can draw the "YOU" row
local function setRanks(entries, attr)
	local rank = {}
	for i, e in ipairs(entries) do rank[e.uid] = i end
	for _, plr in ipairs(Players:GetPlayers()) do
		plr:SetAttribute(attr, rank[plr.UserId] or 0)
	end
end

---------------------------------------------------------------- drawing
local function cell(row, text, x, width, align, color)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.new(x, 0, 0.12, 0)
	label.Size = UDim2.new(width, 0, 0.76, 0)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextXAlignment = align
	label.TextColor3 = color
	label.Text = text
	label.Parent = row
end

local lastShown = {} -- [board] = signature of what is on it; skip redraws when unchanged

-- formatValue formats the main column; formatExtra (optional) adds a third column
local function drawBoard(board, entries, formatValue, formatExtra)
	local sigParts = {}
	for _, e in ipairs(entries) do table.insert(sigParts, e.name .. "=" .. e.value .. "/" .. tostring(e.extra)) end
	local sig = table.concat(sigParts, ";")
	if lastShown[board] == sig then return end
	lastShown[board] = sig

	local rows = board.Board.Gui.Frame.Rows
	for _, child in ipairs(rows:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
	local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	for i, e in ipairs(entries) do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -14, 0, 36)
		row.BackgroundColor3 = i % 2 == 0 and Color3.fromRGB(30, 46, 74) or Color3.fromRGB(24, 38, 62)
		Instance.new("UICorner", row).CornerRadius = UDim.new(0.25, 0)
		local color = RANK_COLORS[i] or Color3.new(1, 1, 1)
		cell(row, tostring(i), 0.02, 0.06, LEFT, color)
		if formatExtra then
			cell(row, e.name, 0.1, 0.38, LEFT, color)
			cell(row, formatValue(e.value), 0.5, 0.22, RIGHT, Color3.fromRGB(190, 225, 255))
			cell(row, (e.extra or 0) > 0 and formatExtra(e.extra) or "—", 0.74, 0.23, RIGHT, Color3.fromRGB(150, 200, 240))
		else
			cell(row, e.name, 0.1, 0.55, LEFT, color)
			cell(row, formatValue(e.value), 0.62, 0.36, RIGHT, Color3.fromRGB(190, 225, 255))
		end
		row.Parent = rows
	end
	if #entries == 0 then
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Size = UDim2.new(1, -14, 0, 40)
		cell(row, "Be the first on the board!", 0, 1, Enum.TextXAlignment.Center, Color3.fromRGB(160, 180, 210))
		row.Parent = rows
	end
end

---------------------------------------------------------------- statue
local statue = Map:WaitForChild("BestStatue")
local shownUid, shownWins

-- the champion's avatar: from their character if they're here, else from their user id
local function buildAvatar(uid)
	local plr = Players:GetPlayerByUserId(uid)
	local hum = plr and plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		local ok, desc = pcall(hum.GetAppliedDescription, hum)
		if ok then
			local ok2, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
			if ok2 then return model end
		end
	end
	if uid > 0 then
		local ok, model = pcall(Players.CreateHumanoidModelFromUserId, Players, uid)
		if ok then return model end
	end
	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	return ok and model or nil
end

-- turn a live rig into a still statue
local function freezeModel(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = d.Name == "HumanoidRootPart"
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	return hum
end

local function updateStatue(top)
	local plaque = statue.Pedestal.Plaque
	if not top then
		plaque.PlayerName.Text = "#1 @nobody yet"
		plaque.Wins.Text = "WIN A ROUND TO BE HERE"
		return
	end
	plaque.PlayerName.Text = "#1 @" .. top.name
	plaque.Wins.Text = "WORLD TOP · " .. Format.number(top.value) .. (top.value == 1 and " WIN" or " WINS")
	if shownUid == top.uid and shownWins == top.value and #statue.Avatar:GetChildren() > 0 then return end
	shownUid, shownWins = top.uid, top.value

	local model = buildAvatar(top.uid)
	if not model then return end
	statue.Avatar:ClearAllChildren()
	model.Name = "Champion"
	local hum = freezeModel(model)
	pcall(model.ScaleTo, model, 1.5)
	local base = statue.Pedestal.CFrame
	local hipHeight = hum and (hum.HipHeight + model.HumanoidRootPart.Size.Y / 2) or 4.5
	local standY = statue:GetAttribute("StandY") + hipHeight
	model:PivotTo(CFrame.new(base.Position.X, standY, base.Position.Z) * base.Rotation)
	model.Parent = statue.Avatar
end

---------------------------------------------------------------- refresh
local function refresh()
	local boards = Map.Leaderboards

	local best = topList("best")
	drawBoard(boards.BestTime, best, Format.time)
	setRanks(best, "RankBest")

	-- the Wins board also shows each player's best time
	local bestBy = {}
	for _, e in ipairs(best) do bestBy[e.uid] = e.value end
	for plr, st in pairs(PlayerData.state) do
		bestBy[plr.UserId] = math.max(bestBy[plr.UserId] or 0, math.floor(st.data.best))
	end
	local wins = topList("wins")
	for _, e in ipairs(wins) do e.extra = bestBy[e.uid] end
	drawBoard(boards.Wins, wins, Format.number, Format.time)
	setRanks(wins, "RankWins")
	updateStatue(wins[1])

	-- the Trophies board also shows ranked wins (known for players on this server)
	local rankedWinsBy = {}
	for plr, st in pairs(PlayerData.state) do rankedWinsBy[plr.UserId] = st.data.rankedWins end
	local trophies = topList("trophies")
	for _, e in ipairs(trophies) do e.extra = rankedWinsBy[e.uid] end
	drawBoard(boards.Trophies, trophies, Format.number, Format.number)
	setRanks(trophies, "RankTrophies")
end

function Leaderboards.start()
	task.spawn(function()
		task.wait(3)
		while true do
			local ok, err = pcall(refresh)
			if not ok then warn("[Leaderboards] " .. tostring(err)) end
			PlayerData.boardsDirty = false
			-- at least 30 s between refreshes: with 20 players rounds end often, and each
			-- refresh reads 3 sorted lists (DataStore limits are per minute)
			task.wait(30)
			for _ = 1, 30 do -- then up to 60 s more, or sooner if something changed
				if PlayerData.boardsDirty then break end
				task.wait(2)
			end
		end
	end)
end

return Leaderboards
