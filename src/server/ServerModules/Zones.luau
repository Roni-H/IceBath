-- Zones: figures out where a player is (water, sauna, manor, bench...).
-- Uses simple math against invisible zone parts instead of Touched events.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)

local Zones = {}

local Map = workspace:WaitForChild("Map")
local holeZones = {} -- [hole index] = AvantoZone cylinder
for i, hole in ipairs(Config.HOLES) do
	holeZones[i] = Map:WaitForChild(hole.map):WaitForChild("AvantoZone")
end
local saunaArea = Map:WaitForChild("Sauna"):WaitForChild("SaunaArea")
local manorArea = Map:WaitForChild("Manor"):WaitForChild("Zones"):WaitForChild("SafeZone")

local function inBox(part, pos)
	local p = part.CFrame:PointToObjectSpace(pos)
	local half = part.Size / 2
	return math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z
end

-- Roblox cylinders run along their local X axis
local function inCylinder(part, pos)
	local p = part.CFrame:PointToObjectSpace(pos)
	local s = part.Size
	return math.abs(p.X) <= s.X / 2 and (p.Y * p.Y + p.Z * p.Z) <= (s.Y / 2) ^ 2
end

-- the training tier of the bench the player really sits on (SeatPart can go stale)
local function benchTier(char, hum)
	local seat = hum.SeatPart
	if not seat then return nil end
	local weld = seat:FindFirstChild("SeatWeld")
	if not (weld and weld.Part1 and weld.Part1:IsDescendantOf(char)) then return nil end
	return seat:GetAttribute("TrainTier")
end

-- returns zone name, hole index (in water) and bench tier (training)
function Zones.find(char, hum, pos)
	local tier = benchTier(char, hum)
	if tier then return "Training", nil, tier end
	for i, zone in ipairs(holeZones) do
		if inCylinder(zone, pos) then return "Avanto", i, nil end
	end
	if inBox(saunaArea, pos) then return "Sauna" end
	if inBox(manorArea, pos) then return "Manor" end
	return "Outside"
end

-- after freezing you wake up on the wooden ring around the main avanto,
-- on its north half (the training benches stand on the south half), beside the gate
local ring = Map:WaitForChild("Hub"):WaitForChild("Ring")
function Zones.thawSpot()
	local angle = math.rad(25 + math.random() * 50 + (math.random() < 0.5 and 80 or 0))
	local inner, outer = ring:GetAttribute("Inner"), ring:GetAttribute("Outer")
	local radius = inner + 2 + math.random() * (outer - inner - 4)
	local c = ring.Position
	return Vector3.new(c.X + math.cos(angle) * radius, c.Y + 3.2, c.Z + math.sin(angle) * radius)
end

return Zones
