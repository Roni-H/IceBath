-- Client entry point. Loads the modules, wires the HUD buttons and runs
-- one per-frame loop. The modules in ClientModules:
--   UI, Sound      shared helpers
--   Messages       toasts and big banners
--   Hud            left column + top panel
--   Menus          the pop-up window (shop, upgrades, rewards, ...)
--   Bag            one-use items under the top panel (tap = use)
--   LiveRuns       who is in the water right now
--   Splash         throwing ice water
--   WorldLabels    per-player text in the 3D world
--   Effects        screen frost, snow, breath, steam
--   Controls       controller shortcuts
--   ShopKeepers    Manor shop NPCs look at you
--   Border         red glow on the map's edge wall when you get close
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Modules = script.Parent:WaitForChild("ClientModules")
local Sound = require(Modules.Sound)
local Messages = require(Modules.Messages)
local Hud = require(Modules.Hud)
local Menus = require(Modules.Menus)
local Bag = require(Modules.Bag)
local LiveRuns = require(Modules.LiveRuns)
local Splash = require(Modules.Splash)
local WorldLabels = require(Modules.WorldLabels)
local Effects = require(Modules.Effects)
local Controls = require(Modules.Controls)
local ShopKeepers = require(Modules.ShopKeepers)
local Border = require(Modules.Border)

local player = Players.LocalPlayer

---------------------------------------------------------------- start
Sound.start()
Messages.start()
Menus.start()
LiveRuns.start()
Splash.start()
WorldLabels.start()
Effects.start()
Controls.start()
Border.start()

Hud.buttons.best.MouseButton1Click:Connect(function() Menus.toggle("Best") end)
Hud.buttons.guide.MouseButton1Click:Connect(function() Menus.toggle("Guide") end)
Hud.buttons.daily.MouseButton1Click:Connect(function() Menus.toggle("Rewards") end)
Hud.buttons.dailyMini.MouseButton1Click:Connect(function() Menus.toggle("Rewards") end) -- phone layout
Hud.buttons.live.MouseButton1Click:Connect(LiveRuns.toggle)

---------------------------------------------------------------- per-frame loop
local shownZone
local slowTimer = 0

local function onZoneChanged(zone)
	if zone == "Avanto" then
		LiveRuns.follow(player:GetAttribute("Hole") or 1) -- show the pool you jumped into
	elseif zone == "Frozen" then
		-- sitting is client-owned: stand up so the thaw teleport sticks
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Sit then hum.Sit = false end
	end
	Hud.setZone(zone)
end

RunService.RenderStepped:Connect(function(dt)
	local now = workspace:GetServerTimeNow()
	local zone = player:GetAttribute("Zone") or "Outside"
	local cold = player:GetAttribute("Cold") or 0

	-- the zone key includes the hole, so switching pools counts as a change
	local zoneKey = zone .. (zone == "Avanto" and tostring(player:GetAttribute("Hole") or 1) or "")
	if zoneKey ~= shownZone then
		shownZone = zoneKey
		onZoneChanged(zone)
	end

	-- every frame: things that move
	Hud.update(dt, zone, cold, now)
	Splash.update()
	Effects.update(dt, zone, cold)
	ShopKeepers.update(dt, now)

	-- ~7 times a second: text that doesn't need 60 FPS
	slowTimer += dt
	if slowTimer >= 0.15 then
		slowTimer = 0
		Hud.updateSlow()
		Bag.update()
		LiveRuns.update(now)
		WorldLabels.updateTags(now)
		Controls.update()
	end
end)
