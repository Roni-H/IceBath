-- Config: every tuning number and item list in one place.
-- Server and client both read this. Formulas live in GameMath.
local Config = {}

---------------------------------------------------------------- core loop
Config.AVANTO_TEMP = 0          -- °C shown for the ice hole
Config.BASE_COLD_PER_SEC = 1.5  -- cold % per second with 0 Sisu (~67 s survival)
Config.SISU_RESIST = 100        -- every 100 Sisu adds +100% survival time
Config.SISU_REGEN = 0.0003      -- body heat fights back: %/s per Sisu at 100% cold
Config.FROST_BASE = 1           -- Frost per second at the start of a run
Config.FROST_STEP_TIME = 10     -- +1 Frost/s for every N seconds survived
Config.FROST_MAX_STEPS = 60     -- growth stops after 10 min
Config.FREEZE_TIME = 2.5        -- seconds stuck in the ice block

-- inside the Manor you slowly earn Frost
Config.MANOR_BONUS = { frost = 5, every = 2 } -- +5 Frost every 2 s

-- cold lost per second outside the water
Config.WARM = {
	Sauna = 15, -- the sauna melts cold fast
	Manor = 1.5,
	Outside = 0.8,
	Training = 0.8,
}

---------------------------------------------------------------- ice holes
-- 1 = main avanto (rounds + best time), 2 = ranked pool.
-- Map.<map>.AvantoZone is the cylinder that counts as "in the water".
Config.HOLES = {
	{ id = 1, name = "Avanto", map = "Avanto", waterY = 1.5, center = Vector2.new(12, -8), radius = 24 },
	{ id = 2, name = "Ranked Avanto", map = "Ranked", waterY = 1.5, center = Vector2.new(-46, -8), radius = 13, ranked = true },
}

-- main avanto: 2+ players in the water = a round, the last one in wins
Config.MIN_ROUND_PLAYERS = 2
Config.ROUND_WIN_BONUS = 25 -- Frost per player in the round

-- ranked pool: 3+ players start a match, the last one in wins Trophies.
-- After `grace` seconds the water gets colder (2x every `doubleTime` s).
Config.RANKED = {
	minPlayers = 3,
	countdown = 10,
	grace = 60,
	doubleTime = 30,
	trophiesPerOpponent = 10,
	secondPlace = 5,
	participation = 1,
	frostPerEntrant = 100,
	endPause = 6,
}

---------------------------------------------------------------- training benches
-- Training levels. Every bench is open to everyone; your own Resistance decides
-- your level, and your level decides the Resistance per second on any bench.
-- (In code and saves the stat is still called `sisu`, its old name.)
Config.TRAINING = {
	{ name = "-5 °C", sisu = 0, rate = 1 },
	{ name = "-10 °C", sisu = 500, rate = 2 },
	{ name = "-15 °C", sisu = 1000, rate = 4 },
	{ name = "-20 °C", sisu = 1700, rate = 8 },
	{ name = "-30 °C", sisu = 3000, rate = 16 },
	{ name = "-40 °C", sisu = 5000, rate = 32 },
}

---------------------------------------------------------------- items
-- Ice-water buckets: splash a player in the water to add cold to them.
Config.BUCKETS = {
	{ id = "WoodenBucket", name = "Wooden Bucket", price = 0, cold = 3, cooldown = 1.0, range = 10,
		wood = Color3.fromRGB(150, 100, 60), water = Color3.fromRGB(150, 210, 240), desc = "A sauna bucket filled with ice water. Free." },
	{ id = "IceBucket", name = "Ice Bucket", price = 500, cold = 6, cooldown = 0.9, range = 11,
		wood = Color3.fromRGB(120, 80, 50), water = Color3.fromRGB(120, 195, 255), desc = "Packed with ice cubes. Twice the cold." },
	{ id = "SlushTub", name = "Slush Tub", price = 10000, cold = 12, cooldown = 0.8, range = 12,
		wood = Color3.fromRGB(90, 100, 120), water = Color3.fromRGB(90, 160, 255), desc = "A tub of freezing slush. Brutal." },
	{ id = "Glacier", name = "Glacier Bucket", price = 75000, cold = 15, cooldown = 0.8, range = 12, reflect = true,
		wood = Color3.fromRGB(170, 220, 250), water = Color3.fromRGB(160, 255, 240), desc = "Blocks a splash every 10 s and splashes it back." },
}
Config.REFLECT_COOLDOWN = 10

-- permanent upgrades bought with Frost
Config.UPGRADES = {
	{ id = "Coach", name = "Ice Coach", desc = "+1 Resistance/s on every bench per level", max = 50, baseCost = 60, growth = 1.35 },
	{ id = "ThickSkin", name = "Thick Skin", desc = "-6% cold gain per level", max = 10, baseCost = 150, growth = 2.2 },
	{ id = "FrostGreed", name = "Frost Greed", desc = "+15% Frost per level", max = 10, baseCost = 200, growth = 2.3 },
	{ id = "SaunaLover", name = "Sauna Lover", desc = "+20% warm-up speed per level", max = 5, baseCost = 100, growth = 2.0 },
}

Config.DAILY = { base = 100, streakBonus = 60, maxStreak = 7, cooldown = 20 * 3600, window = 48 * 3600 }

---------------------------------------------------------------- Manor shops
-- One-use items. Buying puts them in your bag; tap them on the HUD to use.
--   price = Frost, robux = Robux (productId 0 = "coming soon").
--   warmNow = Cold % removed at once; coldMult / frostMult / sisuMult last `time` seconds.
-- Warm-up items don't work in the Ranked pool, so matches stay fair.
Config.ITEMS = {
	-- Warm-Up Shop
	{ id = "Towel", shop = "WarmUp", icon = "🧺", name = "Warm Towel", desc = "Rub off 35% of your Cold right now.", price = 120, warmNow = 35 },
	{ id = "Cocoa", shop = "WarmUp", icon = "☕", name = "Hot Cocoa", desc = "Cold rises 30% slower for 90 s.", price = 350, coldMult = 0.7, time = 90 },
	{ id = "WoolSocks", shop = "WarmUp", icon = "🧦", name = "Wool Socks", desc = "Cold rises 50% slower for 2 min.", price = 1200, coldMult = 0.5, time = 120 },
	{ id = "HeatPack", shop = "WarmUp", icon = "🔥", name = "Heat Pack", desc = "Melts ALL your Cold at once.", robux = 9, productId = 0, warmNow = 100 },
	{ id = "Bathrobe", shop = "WarmUp", icon = "🥋", name = "Sauna Bathrobe", desc = "Cold rises 70% slower for 5 min.", robux = 25, productId = 0, coldMult = 0.3, time = 300 },
	-- Boost Bar
	{ id = "BerryJuice", shop = "Boosts", icon = "🍹", name = "Lingonberry Juice", desc = "+50% Frost for 5 min.", price = 2500, frostMult = 1.5, time = 300 },
	{ id = "Salmiakki", shop = "Boosts", icon = "🍬", name = "Salmiakki", desc = "+50% Resistance training for 5 min.", price = 2000, sisuMult = 1.5, time = 300 },
	{ id = "FrostRush", shop = "Boosts", icon = "⚡", name = "Frost Rush", desc = "x2 Frost for 15 min.", robux = 29, productId = 0, frostMult = 2, time = 900 },
	{ id = "SisuRush", shop = "Boosts", icon = "💪", name = "Resistance Rush", desc = "x2 Resistance training for 15 min.", robux = 29, productId = 0, sisuMult = 2, time = 900 },
}

-- Style Shop: trails that follow you. Bought once, keep forever.
Config.TRAILS = {
	{ id = "Snowflake", name = "Snowflake Trail", desc = "A soft trail of fresh snow.", price = 3000,
		colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 220, 255) } },
	{ id = "Ember", name = "Sauna Ember Trail", desc = "Glowing embers from the kiuas.", price = 12000,
		colors = { Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 40) } },
	{ id = "Aurora", name = "Aurora Trail", desc = "Northern lights behind you.", robux = 49, productId = 0,
		colors = { Color3.fromRGB(90, 255, 170), Color3.fromRGB(170, 90, 255) } },
	{ id = "Champion", name = "Champion Gold Trail", desc = "Pure gold. Everyone will notice.", robux = 99, productId = 0,
		colors = { Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 170, 40) } },
}

---------------------------------------------------------------- monetization
-- Put the real ids here after creating them on the Creator Dashboard.
-- id = 0 means "not set up yet" and the UI shows "coming soon".
Config.GAMEPASSES = {
	{ key = "DoubleFrost", id = 0, name = "x2 Frost", desc = "Double Frost from every run.", price = 149 },
	{ key = "DoubleSisu", id = 0, name = "x2 Resistance Training", desc = "Train twice as fast on the ice.", price = 149 },
	{ key = "VIP", id = 0, name = "VIP", desc = "+25% Frost, VIP tag, faster sauna.", price = 299 },
}
Config.PRODUCTS = {
	{ key = "WarmHat", id = 0, name = "Splash Shield · 15 min", desc = "Ice-water splashes can't hit you.", price = 25, shield = 15 * 60 },
	{ key = "Frost500", id = 0, group = "frost", name = "500 Frost", icon = "❄️", price = 19, frost = 500 },
	{ key = "Frost1k", id = 0, group = "frost", name = "1,000 Frost", icon = "❄️❄️", price = 29, frost = 1000 },
	{ key = "Frost5k", id = 0, group = "frost", name = "5,000 Frost", icon = "🧊", price = 99, frost = 5000 },
	{ key = "Frost25k", id = 0, group = "frost", name = "25,000 Frost", icon = "🪣", price = 299, frost = 25000 },
	{ key = "Frost100k", id = 0, group = "frost", name = "100,000 Frost", icon = "🏔️", price = 999, frost = 100000 },
	-- Sisu packs = hours of your own training on the -5 °C bench
	{ key = "Sisu30m", id = 0, group = "sisu", name = "30 MIN", price = 29, sisuSeconds = 1800 },
	{ key = "Sisu2h", id = 0, group = "sisu", name = "2 HOURS", price = 79, sisuSeconds = 7200 },
	{ key = "Sisu8h", id = 0, group = "sisu", name = "8 HOURS", price = 249, sisuSeconds = 28800 },
	{ key = "Sisu24h", id = 0, group = "sisu", name = "24 HOURS", price = 599, sisuSeconds = 86400 },
}

---------------------------------------------------------------- audio
-- Roblox-licensed music (DistroKid catalogue) + Pro Sound Effects
Config.SOUNDS = {
	-- calm winter lo-fi with a steady beat: Snowy Window, Winter Lofi, Frosty Windowpane & Chill, Winter Wonderland Café
	music = { 71354242922193, 108428347870539, 131092346244838, 118791882166983 },
	wind = 9113286969,
	saunaFire = 236387093,
	splash = 9119481909,
	freeze = 9114858583,
	swing = 9126229255,
	hit = 9119678270,
	claim = 85343009717356,
	click = 110948579458469,
}

return Config
