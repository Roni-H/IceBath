-- Rounds: "last one in the avanto" for the main ice hole.
-- With 2+ players in the water a round is on; when everyone else has
-- left, the last player in wins a Win and bonus Frost.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local PlayerData = require(script.Parent.PlayerData)

local Rounds = {}

local inWater = {} -- [Player] = true
local peak = 0      -- most players in the water during this round
local startedAt = 0

local function count()
	local n = 0
	for _ in pairs(inWater) do n += 1 end
	return n
end

-- the client reads these to show the round state
local function publish()
	workspace:SetAttribute("AvantoCount", count())
	workspace:SetAttribute("RoundPeak", peak)
	workspace:SetAttribute("RoundStart", startedAt)
end

function Rounds.enter(plr)
	inWater[plr] = true
	local n = count()
	if n >= Config.MIN_ROUND_PLAYERS and peak < Config.MIN_ROUND_PLAYERS then
		startedAt = workspace:GetServerTimeNow()
	end
	peak = math.max(peak, n)
	publish()
end

local function award(winner)
	local st = PlayerData.state[winner]
	if not st or workspace:GetServerTimeNow() - startedAt < 15 then return end -- no instant wins
	local bonus = Config.ROUND_WIN_BONUS * peak
	st.data.wins += 1
	st.data.frost += bonus
	st.data.totalFrost += bonus
	PlayerData.sync(winner, st)
	PlayerData.notifyAll(winner.DisplayName .. " is the LAST IN THE AVANTO!", "win")
	PlayerData.notify(winner, "You won the round! +1 Win, +" .. Format.number(bonus) .. " Frost", "win")
	PlayerData.boardsDirty = true
end

function Rounds.leave(plr)
	if not inWater[plr] then return end
	inWater[plr] = nil
	local n = count()
	if n == 0 then
		peak = 0
	elseif n == 1 and peak >= Config.MIN_ROUND_PLAYERS then
		award(next(inWater))
		peak = 1
	end
	publish()
end

publish()

return Rounds
