-- Sound: one-shot sounds, the ambient loops (wind, sauna fire) and music.
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)

local Sound = {}
Sound.ids = Config.SOUNDS

local function newSound(id, props, parent)
	local s = Instance.new("Sound")
	s.SoundId = id and ("rbxassetid://" .. id) or ""
	for k, v in pairs(props) do s[k] = v end
	s.Parent = parent
	return s
end

-- a sound everyone hears at the same volume (UI clicks, your own splash)
function Sound.play2D(id, volume, speed)
	local s = newSound(id, { Volume = volume or 0.5, PlaybackSpeed = speed or 1 }, SoundService)
	s.Ended:Connect(function() s:Destroy() end)
	s:Play()
	task.delay(12, function() if s.Parent then s:Destroy() end end)
end

-- a sound placed in the world (other players' splashes)
function Sound.play3D(id, position, volume, speed)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	anchor.Parent = workspace
	newSound(id, { Volume = volume or 0.7, PlaybackSpeed = speed or 1, RollOffMinDistance = 8, RollOffMaxDistance = 90 }, anchor):Play()
	task.delay(6, function() anchor:Destroy() end)
end

function Sound.click()
	Sound.play2D(Sound.ids.click, 0.4)
end

---------------------------------------------------------------- loops + music
local wind = newSound(Sound.ids.wind, { Volume = 0, Looped = true }, SoundService)
local fire = newSound(Sound.ids.saunaFire, { Volume = 0, Looped = true }, SoundService)
local music = newSound(nil, { Name = "AvantoMusic", Volume = 0.28 }, SoundService)
local musicOn = true
local track = math.random(1, #Sound.ids.music)

local function nextTrack()
	track = track % #Sound.ids.music + 1
	music.SoundId = "rbxassetid://" .. Sound.ids.music[track]
	if musicOn then music:Play() end
end

function Sound.toggleMusic()
	musicOn = not musicOn
	if musicOn then
		music:Resume()
		if not music.IsPlaying then music:Play() end
	else
		music:Pause()
	end
	return musicOn
end

-- fade the ambience to match where you are
function Sound.setZone(zone)
	local outdoors = zone == "Outside" or zone == "Avanto" or zone == "Training" or zone == "Frozen"
	TweenService:Create(wind, TweenInfo.new(1.5), { Volume = outdoors and 0.35 or 0.04 }):Play()
	TweenService:Create(fire, TweenInfo.new(1), { Volume = zone == "Sauna" and 0.6 or 0 }):Play()
	TweenService:Create(music, TweenInfo.new(1.5), { Volume = zone == "Avanto" and 0.18 or 0.28 }):Play()
end

function Sound.start()
	wind:Play()
	fire:Play()
	music.Ended:Connect(nextTrack)
	nextTrack()
end

return Sound
