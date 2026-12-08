-- Ranked: competition mode in the second ice hole.
-- waiting -> (3+ players) countdown -> live -> ended -> waiting
-- Everyone in the water when it goes live is an entrant. Leaving or
-- freezing knocks you out; the last entrant left wins Trophies.
-- The water only bites during a match: before it (or if you join a running one)
-- there is no cold and no Frost, see Ranked.inMatch.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GameMath = require(Shared.GameMath)
local Format = require(Shared.Format)
local PlayerData = require(script.Parent.PlayerData)

local Ranked = {}

local R = Config.RANKED
local board = workspace:WaitForChild("Map"):WaitForChild("Ranked"):WaitForChild("MatchBoard"):WaitForChild("Gui")

local match = {
	phase = "waiting",
	pool = {},      -- [Player] = true while in the ranked water
	entrants = {},  -- [Player] = true while still in the match
	out = {},       -- { name, place } newest first
	alive = 0,
	total = 0,
	startAt = 0,
	countdownEnd = 0,
	winner = "",
}

local function now()
	return workspace:GetServerTimeNow()
end

local function poolCount()
	local n = 0
	for p in pairs(match.pool) do
		if p.Parent then n += 1 end
	end
	return n
end

-- the client HUD reads these workspace attributes
-- (RankedState last, so a client reacting to the phase already has the rest)
local function publish()
	workspace:SetAttribute("RankedCount", poolCount())
	workspace:SetAttribute("RankedAlive", match.alive)
	workspace:SetAttribute("RankedTotal", match.total)
	workspace:SetAttribute("RankedStart", match.startAt)
	workspace:SetAttribute("RankedCountdownEnd", match.countdownEnd)
	workspace:SetAttribute("RankedWinner", match.winner)
	workspace:SetAttribute("RankedWinnerId", match.winnerId or 0) -- display names aren't unique
	workspace:SetAttribute("RankedState", match.phase)
end

local function notifyPool(text)
	for p in pairs(match.pool) do PlayerData.notify(p, text, "info") end
end

local function reward(plr, trophies, frost, won)
	local st = PlayerData.state[plr]
	if not st then return end
	st.data.trophies += trophies
	if won then st.data.rankedWins += 1 end
	st.data.frost += frost
	st.data.totalFrost += frost
	PlayerData.sync(plr, st)
end

---------------------------------------------------------------- match flow
local function finish(winner)
	match.phase = "ended"
	match.winner = winner and winner.DisplayName or ""
	match.winnerId = winner and winner.UserId or 0
	if winner then
		local trophies = R.trophiesPerOpponent * (match.total - 1)
		local frost = R.frostPerEntrant * match.total
		reward(winner, trophies, frost, true)
		winner:SetAttribute("RankedIn", nil)
		table.insert(match.out, 1, { name = winner.DisplayName, place = 1 })
		PlayerData.notifyAll("🏆 " .. winner.DisplayName .. " won the RANKED match! (" .. match.total .. " players)", "win")
		PlayerData.notify(winner, "Ranked win! +" .. trophies .. " Trophies, +" .. Format.number(frost) .. " Frost", "win")
	end
	match.entrants = {}
	match.alive = 0
	PlayerData.boardsDirty = true
	publish()
	task.delay(R.endPause, function()
		if match.phase ~= "ended" then return end
		match.phase, match.winner, match.winnerId, match.out, match.total = "waiting", "", 0, {}, 0
		publish()
	end)
end

local function eliminate(plr)
	if not match.entrants[plr] then return end
	match.entrants[plr] = nil
	plr:SetAttribute("RankedIn", nil)
	local place = match.alive
	match.alive -= 1
	table.insert(match.out, 1, { name = plr.DisplayName, place = place })
	if plr.Parent then
		local trophies = place == 2 and R.secondPlace or R.participation
		reward(plr, trophies, 0, false)
		PlayerData.notify(plr, "Out of the ranked match: #" .. place .. " of " .. match.total
			.. " · +" .. trophies .. (trophies == 1 and " Trophy" or " Trophies"), "info")
	end
	if match.alive <= 1 then
		finish(next(match.entrants))
	else
		publish()
	end
end

local function goLive()
	match.phase = "live"
	match.startAt = now()
	match.entrants, match.out, match.total = {}, {}, 0
	for p in pairs(match.pool) do
		local st = PlayerData.state[p]
		if p.Parent and st and not st.frozen then
			match.entrants[p] = true
			match.total += 1
			st.cold = 0 -- fair start: same cold and the run (Frost rate) starts now for everyone
			if st.runStart then
				st.runStart = now()
				p:SetAttribute("RunStart", st.runStart)
			end
			p:SetAttribute("RankedIn", true)
		end
	end
	match.alive = match.total
	if match.total < math.min(2, R.minPlayers) then -- someone left in the last second
		for p in pairs(match.entrants) do p:SetAttribute("RankedIn", nil) end
		match.entrants, match.alive, match.total = {}, 0, 0
		match.phase = "waiting"
		return
	end
	for p in pairs(match.entrants) do
		PlayerData.notify(p, "RANKED MATCH! Last one in the water wins.", "info")
	end
end

local function step()
	local n = poolCount()
	if match.phase == "waiting" and n >= R.minPlayers then
		match.phase = "countdown"
		match.countdownEnd = now() + R.countdown
		notifyPool("Ranked match starts in " .. R.countdown .. " s. Stay in the water!")
	elseif match.phase == "countdown" then
		if n < R.minPlayers then
			match.phase = "waiting"
			notifyPool("Not enough players. Waiting for " .. R.minPlayers .. ".")
		elseif now() >= match.countdownEnd then
			goLive()
		end
	elseif match.phase == "live" then
		for p in pairs(match.entrants) do
			if not match.pool[p] or not p.Parent then eliminate(p) end
		end
	end
	publish()
end

---------------------------------------------------------------- match board
local function setText(label, text)
	if label.Text ~= text then label.Text = text end
end

local function line(color, text)
	return '<font color="' .. color .. '">' .. text .. "</font>"
end

local PLACE_COLORS = { "#FFD25A", "#D7E1F0", "#E6965A" }

local function drawBoard()
	local lines = {}
	if match.phase == "waiting" or match.phase == "countdown" then
		local left = math.max(0, math.ceil(match.countdownEnd - now()))
		setText(board.Status, match.phase == "waiting" and "WAITING FOR PLAYERS" or ("STARTING IN " .. left .. "…"))
		setText(board.Count, poolCount() .. " / " .. R.minPlayers .. " IN THE WATER")
		for p in pairs(match.pool) do
			if p.Parent then table.insert(lines, line("#BFE6FF", "❄ " .. p.DisplayName)) end
		end
		if #lines == 0 then lines[1] = line("#7F93B0", "Jump in to join!") end
	elseif match.phase == "live" then
		local t = now() - match.startAt
		local mult = GameMath.rankedColdMult(t)
		local status = "LIVE · " .. Format.time(t)
		if mult > 1 then
			status ..= "  ·  " .. GameMath.rankedTemp(t) .. " °C · x" .. string.format("%.1f", mult) .. " COLD"
		end
		setText(board.Status, status)
		setText(board.Count, match.alive .. " / " .. match.total .. " STILL IN")
		for p in pairs(match.entrants) do
			local st = PlayerData.state[p]
			local cold = st and math.floor(st.cold) or 0
			table.insert(lines, line("#7CFFA0", "● " .. p.DisplayName) .. "  " .. line("#8FB7DD", cold .. "% cold"))
		end
		for _, o in ipairs(match.out) do
			table.insert(lines, line("#7F93B0", "#" .. o.place .. " " .. o.name .. " · out"))
		end
	else
		setText(board.Status, match.winner ~= "" and ("🏆 " .. match.winner .. " WINS!") or "MATCH OVER")
		setText(board.Count, "NEXT MATCH SOON")
		for _, o in ipairs(match.out) do
			table.insert(lines, line(PLACE_COLORS[o.place] or "#7F93B0", "#" .. o.place .. " " .. o.name))
		end
	end
	while #lines > 8 do table.remove(lines) end
	setText(board.List, table.concat(lines, "\n"))
end

---------------------------------------------------------------- public
function Ranked.enter(plr)
	match.pool[plr] = true
	if match.phase == "live" then
		PlayerData.notify(plr, "A ranked match is running. You join the next one!", "info")
	else
		PlayerData.notify(plr, "🏆 Ranked avanto: " .. poolCount() .. "/" .. R.minPlayers .. " players. The cold starts with the match!", "info")
	end
	publish()
end

function Ranked.leave(plr)
	if not match.pool[plr] then return end
	match.pool[plr] = nil
	if match.phase == "live" then eliminate(plr) end
	publish()
end

-- true while this player is in a running match (the only time the ranked water is cold)
function Ranked.inMatch(plr)
	return match.phase == "live" and match.entrants[plr] == true
end

-- sudden death: how much faster cold rises for this player right now
function Ranked.coldMult(plr)
	if match.phase == "live" and match.entrants[plr] then
		return GameMath.rankedColdMult(now() - match.startAt)
	end
	return 1
end

function Ranked.start()
	task.spawn(function()
		while true do
			local ok, err = pcall(function()
				step()
				drawBoard()
			end)
			if not ok then warn("[Ranked] " .. tostring(err)) end
			task.wait(0.25)
		end
	end)
end

return Ranked
