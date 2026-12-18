-- DJ Simulator shared config. Paste your uploaded asset ids here.
local Config = {}

-- Upload the PNGs in /assets (Creator Hub > Creations > Decals/Images, or Studio Asset Manager)
-- and replace each 0 with the image's asset id.
Config.Images = {
	MixerPanel = "rbxassetid://0", -- assets/mixer_panel.png
	HypeBar = "rbxassetid://0", -- assets/hype_bar.png
	Pads = { "rbxassetid://0", "rbxassetid://0", "rbxassetid://0", "rbxassetid://0" }, -- pad_cyan, pad_magenta, pad_violet, pad_lime (lane order)
	IconHype = "rbxassetid://0", -- icon_hype.png
	IconCash = "rbxassetid://0", -- icon_cash.png
	IconUpgrade = "rbxassetid://0", -- icon_upgrade.png
	IconShop = "rbxassetid://0", -- icon_shop.png
}

-- Sound ids: use audio you own or Roblox-licensed audio from the Creator Store.
Config.Sounds = {
	Hit = "rbxassetid://0",
	Miss = "rbxassetid://0",
	AirHorn = "rbxassetid://0",
	Cheer = "rbxassetid://0",
	Scratch = "rbxassetid://0",
}

Config.LaneColors = {
	Color3.fromRGB(0, 229, 255),
	Color3.fromRGB(255, 43, 214),
	Color3.fromRGB(138, 43, 226),
	Color3.fromRGB(182, 255, 59),
}

-- Tracks: BPM must match the audio so notes land on the beat. Offset = seconds before beat 1.
-- With SoundId 0 the game runs on a clock instead of the song, so you can test without audio.
Config.Tracks = {
	{ Id = "neon", Name = "Neon Nights", Genre = "House", SoundId = "rbxassetid://0", BPM = 124, Offset = 0, Length = 90, Density = 0.5, Seed = 11 },
	{ Id = "drop", Name = "Big Room Drop", Genre = "Big Room", SoundId = "rbxassetid://0", BPM = 128, Offset = 0, Length = 90, Density = 0.7, Seed = 22 },
	{ Id = "rush", Name = "Hyper Rush", Genre = "Trance", SoundId = "rbxassetid://0", BPM = 140, Offset = 0, Length = 90, Density = 0.85, Seed = 33 },
	{ Id = "uprising", Name = "Hardcore Uprising", Genre = "Hardcore", SoundId = "rbxassetid://0", BPM = 165, Offset = 0, Length = 90, Density = 0.65, Seed = 44 },
	{ Id = "gabber", Name = "Gabber Storm", Genre = "Gabber", SoundId = "rbxassetid://0", BPM = 180, Offset = 0, Length = 90, Density = 0.7, Seed = 55 },
}

Config.Upgrades = {
	{ Key = "Speakers", Name = "Speakers", Desc = "+50% cash per set", BaseCost = 100, CostMult = 2.2, Max = 10 },
	{ Key = "Lights", Name = "Light Rig", Desc = "+25% hype per hit", BaseCost = 250, CostMult = 2.4, Max = 10 },
	{ Key = "Decks", Name = "Pro Decks", Desc = "Unlock the next track", BaseCost = 500, CostMult = 3.5, Max = #Config.Tracks - 1 },
}

Config.Judgement = {
	Perfect = { Window = 0.07, Hype = 10 },
	Good = { Window = 0.14, Hype = 5 },
}

-- Show controls for the DJ panel.
Config.Show = {
	Modes = { "Pulse", "Chase", "Rainbow", "Wave", "Blackout" },
	Colors = {
		Color3.fromRGB(0, 229, 255),
		Color3.fromRGB(255, 43, 214),
		Color3.fromRGB(138, 43, 226),
		Color3.fromRGB(182, 255, 59),
		Color3.fromRGB(255, 120, 0),
		Color3.fromRGB(255, 255, 255),
	},
	FX = { Fire = 0.5, Confetti = 2, SmokeBurst = 1, Drop = 6 }, -- seconds of cooldown per effect
	MinBPM = 60,
	MaxBPM = 220,
	CrowdRadius = 220, -- studs from the DJ booth that count as "in the crowd"
	CrowdTick = 5, -- seconds between crowd payouts while music plays
	CrowdCash = 2, -- cash per tick for each raver
	DJCashPerFan = 1, -- cash per tick the DJ earns for each raver
}

Config.Lanes = 4
Config.Keys = { Enum.KeyCode.D, Enum.KeyCode.F, Enum.KeyCode.J, Enum.KeyCode.K }
-- Controller lanes (PS5: L2 L1 R1 R2, Xbox: LT LB RB RT).
Config.GamepadKeys = { Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.ButtonR2 }
Config.LeadTime = 1.6 -- seconds a note is visible before it reaches the pads
Config.ServerSlack = 0.5 -- extra seconds the server tolerates for latency
Config.BoothRange = 25 -- studs a player must be within to start a set
Config.MaxComboMult = 3

function Config.UpgradeCost(upgrade, level)
	return math.floor(upgrade.BaseCost * upgrade.CostMult ^ level)
end

function Config.GetTrack(id)
	for i, t in ipairs(Config.Tracks) do
		if t.Id == id then
			return t, i
		end
	end
	return nil
end

function Config.ComboMult(combo)
	return math.min(1 + math.floor(combo / 10) * 0.25, Config.MaxComboMult)
end

-- Deterministic chart: server and client build the same notes from the seed.
function Config.BuildChart(track)
	local rng = Random.new(track.Seed)
	local beatLen = 60 / track.BPM
	local lastBeat = math.floor((track.Length - track.Offset) / beatLen) - 4
	local notes = {}
	local function add(beat)
		table.insert(notes, { Index = #notes + 1, Time = track.Offset + beat * beatLen, Lane = rng:NextInteger(1, Config.Lanes) })
	end
	for beat = 8, lastBeat do
		if rng:NextNumber() < track.Density then
			add(beat)
		end
		if track.Density > 0.75 and rng:NextNumber() < (track.Density - 0.75) * 2 then
			add(beat + 0.5)
		end
	end
	return notes
end

return Config
