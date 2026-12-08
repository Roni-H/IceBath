-- LiveRuns: the right-side panel listing everyone in the water right now.
-- Tab 1 = main avanto (round), tab 2 = ranked pool (match).
-- Not shown on phones: there the corners belong to the stat cards and the touch controls.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Format = require(Shared.Format)

local UI = require(script.Parent.UI)
local COL = UI.COLORS
local player = Players.LocalPlayer

local LiveRuns = {}

local MAIN, RANKED = 1, 2
local tab = MAIN
local LIVE_RED = Color3.fromRGB(170, 50, 70)

local panel = UI.new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 72), Size = UDim2.new(0, 270, 0, 350), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.15 }, UI.gui)
UI.corner(panel, 16)
UI.stroke(panel)
UI.text(panel, { Position = UDim2.new(0, 14, 0, 10), Size = UDim2.new(1, -60, 0, 22), Text = "📊 LIVE RUNS", TextSize = 18, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Left })
local hideButton = UI.button(panel, { Position = UDim2.new(1, -38, 0, 10), Size = UDim2.new(0, 26, 0, 26), BackgroundColor3 = COL.panel2, Text = "–", TextSize = 18 })

local tabButtons = {}
for i = 1, 2 do
	local b = UI.button(panel, { Position = UDim2.new((i - 1) * 0.5, i == 1 and 12 or 3, 0, 38), Size = UDim2.new(0.5, -15, 0, 26), BackgroundColor3 = COL.panel2, Text = "", TextSize = 12 })
	b.MouseButton1Click:Connect(function() tab = i end)
	tabButtons[i] = b
end

local statusPill = UI.new("Frame", { Position = UDim2.new(0, 12, 0, 70), Size = UDim2.new(1, -24, 0, 26), BackgroundColor3 = COL.panel2 }, panel)
UI.corner(statusPill, 13)
local statusText = UI.text(statusPill, { Size = UDim2.fromScale(1, 1), Text = "", TextSize = 12, Font = Enum.Font.GothamBlack })

local footer = UI.new("Frame", { Position = UDim2.new(0, 12, 1, -38), Size = UDim2.new(1, -24, 0, 28), BackgroundColor3 = COL.panel2 }, panel)
UI.corner(footer, 10)
local footerText = UI.text(footer, { Size = UDim2.new(1, -16, 1, 0), Position = UDim2.new(0, 8, 0, 0), Text = "", TextSize = 12, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left })

local list = UI.new("Frame", { Position = UDim2.new(0, 12, 0, 104), Size = UDim2.new(1, -24, 0, 206), BackgroundTransparency = 1 }, panel)
UI.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)
local rows = {}
for i = 1, 8 do
	local frame = UI.new("Frame", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = COL.panel2, BackgroundTransparency = 0.3, Visible = false }, list)
	UI.corner(frame, 8)
	rows[i] = {
		frame = frame,
		rank = UI.text(frame, { Position = UDim2.new(0, 6, 0, 0), Size = UDim2.new(0, 18, 1, 0), TextSize = 12, TextColor3 = COL.dim }),
		name = UI.text(frame, { Position = UDim2.new(0, 26, 0, 0), Size = UDim2.new(0, 120, 1, 0), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd }),
		temp = UI.text(frame, { Position = UDim2.new(1, -112, 0, 0), Size = UDim2.new(0, 50, 1, 0), TextSize = 12, TextColor3 = COL.ice, TextXAlignment = Enum.TextXAlignment.Right }),
		time = UI.text(frame, { Position = UDim2.new(1, -56, 0, 0), Size = UDim2.new(0, 50, 1, 0), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right }),
	}
end
local emptyText = UI.text(panel, { Position = UDim2.new(0, 14, 0, 160), Size = UDim2.new(1, -28, 0, 40), Text = "", TextSize = 13, TextColor3 = COL.dim, TextWrapped = true })

-- PC / tablet: top-right, below Roblox's top bar. Phones: hidden.
local onPhone = false
UI.onLayout(function(L)
	onPhone = L.mode == "phone"
	if onPhone then panel.Visible = false end
	local y = math.max(72, L.top + 6)
	-- on narrow screens drop below the top panel instead of touching it
	if L.w / 2 + 245 > L.w - 14 - 270 then y = math.max(y, 124) end
	panel.Position = UDim2.new(1, -14, 0, y)
end)

function LiveRuns.setOpen(open)
	panel.Visible = open and not onPhone
end

function LiveRuns.toggle()
	LiveRuns.setOpen(not panel.Visible)
end

-- switch to the tab of the pool you just jumped into
function LiveRuns.follow(holeId)
	local hole = Config.HOLES[holeId]
	tab = (hole and hole.ranked) and RANKED or MAIN
end

-- everyone in the water, split by pool
local function collectRuns(now)
	local byTab = { {}, {} }
	for _, p in ipairs(Players:GetPlayers()) do
		local runStart = p:GetAttribute("RunStart")
		if p:GetAttribute("Zone") == "Avanto" and runStart then
			local hole = Config.HOLES[p:GetAttribute("Hole") or 1]
			table.insert(byTab[(hole and hole.ranked) and RANKED or MAIN], {
				player = p,
				time = now - runStart,
				temp = GameMath.bodyTemp(p:GetAttribute("Cold") or 0),
			})
		end
	end
	return byTab
end

local function drawStatus(count, now)
	local text, color = nil, COL.panel2
	if tab == RANKED then
		local phase = workspace:GetAttribute("RankedState") or "waiting"
		if phase == "live" then
			local matchTime = now - (workspace:GetAttribute("RankedStart") or now)
			text = "🔴 MATCH LIVE · " .. (workspace:GetAttribute("RankedAlive") or 0) .. " LEFT · " .. Format.time(matchTime)
			color = LIVE_RED
		elseif phase == "countdown" then
			text = "STARTING IN " .. math.max(0, math.ceil((workspace:GetAttribute("RankedCountdownEnd") or now) - now)) .. " s"
			color = Color3.fromRGB(200, 140, 30)
		elseif phase == "ended" then
			local winner = workspace:GetAttribute("RankedWinner") or ""
			text = winner ~= "" and ("🏆 " .. string.upper(winner) .. " WON!") or "MATCH OVER"
			color = Color3.fromRGB(200, 150, 40)
		else
			text = "WAITING · " .. (workspace:GetAttribute("RankedCount") or 0) .. "/" .. Config.RANKED.minPlayers .. " PLAYERS"
		end
	elseif count >= Config.MIN_ROUND_PLAYERS then
		text, color = "🔴 ROUND LIVE · " .. count .. " IN · LAST ONE WINS", LIVE_RED
	elseif count == 1 then
		text = "WAITING FOR A CHALLENGER..."
	else
		text = "AVANTO IS EMPTY"
	end
	statusText.Text = text
	statusPill.BackgroundColor3 = color
end

local function drawFooter(runs, myPos)
	if myPos then
		footerText.Text = "YOU · #" .. myPos .. " of " .. #runs .. " · " .. Format.time(runs[myPos].time)
		footer.BackgroundColor3 = Color3.fromRGB(40, 140, 85)
		return
	end
	footer.BackgroundColor3 = COL.panel2
	if tab == MAIN then
		local rank = player:GetAttribute("RankBest") or 0
		footerText.Text = "YOU · not in the water · best " .. Format.time(player:GetAttribute("BestTime") or 0) .. (rank > 0 and (" (#" .. rank .. ")") or "")
	else
		local rank = player:GetAttribute("RankTrophies") or 0
		footerText.Text = "YOU · 🏅 " .. Format.number(player:GetAttribute("Trophies") or 0) .. " trophies" .. (rank > 0 and (" · world #" .. rank) or "")
	end
end

-- ~7 times a second
function LiveRuns.update(now)
	if not panel.Visible then return end
	local byTab = collectRuns(now)
	for i, b in ipairs(tabButtons) do
		local label = (i == MAIN and "LAST IN · " or "🏆 RANKED · ") .. #byTab[i]
		if b.Text ~= label then b.Text = label end
		b.BackgroundColor3 = tab == i and (i == MAIN and COL.ice or COL.ranked) or COL.panel2
		b.TextColor3 = tab == i and COL.white or COL.dim
	end

	local runs = byTab[tab]
	table.sort(runs, function(a, b) return a.time > b.time end)
	local myPos
	for i, r in ipairs(runs) do
		if r.player == player then myPos = i end
	end
	for i, row in ipairs(rows) do
		local r = runs[i]
		row.frame.Visible = r ~= nil
		if r then
			row.name.Text = r.player.DisplayName
			row.time.Text = Format.time(r.time)
			row.temp.Text = string.format("%.1f°", r.temp)
			row.frame.BackgroundColor3 = r.player == player and Color3.fromRGB(40, 110, 80) or COL.panel2
			if tab == RANKED then -- ● = in the current match
				local inMatch = r.player:GetAttribute("RankedIn")
				row.rank.Text = inMatch and "●" or "·"
				row.rank.TextColor3 = inMatch and COL.good or COL.dim
			else
				row.rank.Text = tostring(i)
				row.rank.TextColor3 = i == 1 and COL.win or COL.dim
			end
		end
	end
	emptyText.Text = tab == MAIN and "Nobody in the avanto.\nBe the first to brave the ice!"
		or ("Ranked pool is empty.\n" .. Config.RANKED.minPlayers .. " players start a match.")
	emptyText.Visible = #runs == 0
	drawFooter(runs, myPos)
	drawStatus(#runs, now)
end

function LiveRuns.start()
	hideButton.MouseButton1Click:Connect(function() LiveRuns.setOpen(false) end)
	-- less clutter in VR (on phones the panel is never shown)
	if UI.IS_VR then LiveRuns.setOpen(false) end
end

return LiveRuns
