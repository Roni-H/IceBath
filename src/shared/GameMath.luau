-- GameMath: the game's rules as small pure functions (no side effects),
-- so server and client always agree on the numbers.
local Config = require(script.Parent.Config)

local GameMath = {}

-- Cold in the water: dCold/dt = rise - regen * cold/100.
-- With enough Sisu the two balance below 100% and you can stay forever.
function GameMath.coldRise(sisu: number, thickSkin: number): number
	return Config.BASE_COLD_PER_SEC / (1 + sisu / Config.SISU_RESIST) * (0.94 ^ thickSkin)
end

function GameMath.coldRegen(sisu: number): number
	return sisu * Config.SISU_REGEN
end

-- seconds from 0% cold to frozen; math.huge = you never freeze
function GameMath.survivalTime(sisu: number, thickSkin: number): number
	local rise, regen = GameMath.coldRise(sisu, thickSkin), GameMath.coldRegen(sisu)
	if regen >= rise then return math.huge end
	if regen <= 0 then return 100 / rise end
	return -100 / regen * math.log(1 - regen / rise)
end

-- Frost per second grows the longer you stay in
function GameMath.frostPerSec(runTime: number, greedLevel: number, mult: number): number
	local steps = math.min(math.floor(runTime / Config.FROST_STEP_TIME), Config.FROST_MAX_STEPS)
	return (Config.FROST_BASE + steps) * (1 + 0.15 * greedLevel) * mult
end

-- trained bodies earn more Frost: x1 at 0 Sisu, ~x2.3 at 700, x6 at 10k
function GameMath.sisuFrostMult(sisu: number): number
	return 1 + math.sqrt(math.max(0, sisu)) / 20
end

-- training level from Sisu: the highest level whose requirement you meet
function GameMath.trainLevel(sisu: number): number
	local level = 1
	for i, lv in ipairs(Config.TRAINING) do
		if sisu >= lv.sisu then level = i end
	end
	return level
end

-- Sisu per second at a training level (before game passes)
function GameMath.trainRate(level: number, coachLevel: number): number
	local lv = Config.TRAINING[level]
	return lv and (lv.rate + (coachLevel or 0)) or 0
end

-- ranked sudden death: cold rises 2x faster every `doubleTime` seconds after `grace`
function GameMath.rankedColdMult(matchTime: number): number
	local r = Config.RANKED
	if matchTime <= r.grace then return 1 end
	return 2 ^ ((matchTime - r.grace) / r.doubleTime)
end

-- water temperature shown during sudden death (-1 °C per 10 s)
function GameMath.rankedTemp(matchTime: number): number
	local r = Config.RANKED
	if matchTime <= r.grace then return 0 end
	return -math.floor((matchTime - r.grace) / 10)
end

function GameMath.upgradeCost(upgrade, level: number): number
	return math.floor(upgrade.baseCost * upgrade.growth ^ level)
end

function GameMath.dailyReward(streakDay: number): number
	return Config.DAILY.base + Config.DAILY.streakBonus * (streakDay - 1)
end

function GameMath.bodyTemp(cold: number): number
	return 37 - cold * 0.09
end

-- item lookups
function GameMath.getBucket(id: string?)
	for _, b in ipairs(Config.BUCKETS) do
		if b.id == id then return b end
	end
	return Config.BUCKETS[1]
end

function GameMath.findById(list, id)
	for _, item in ipairs(list) do
		if item.id == id then return item end
	end
	return nil
end

return GameMath
