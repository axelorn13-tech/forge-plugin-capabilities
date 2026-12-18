-- DJ Simulator server: player data, mainstage, DJ claiming, stage music, show controls,
-- beat-set hit validation, shop and crowd payouts.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local StageBuilder = require(script.Parent:WaitForChild("StageBuilder"))

local store = DataStoreService:GetDataStore("DJSim_v1")

-- Remotes ---------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "DJRemotes"
local function remote(class, name)
	local r = Instance.new(class)
	r.Name = name
	r.Parent = remotes
	return r
end
local OpenPicker = remote("RemoteEvent", "OpenPicker")
local StartSet = remote("RemoteFunction", "StartSet")
local PadHit = remote("RemoteEvent", "PadHit")
local EndSet = remote("RemoteEvent", "EndSet")
local SetResult = remote("RemoteEvent", "SetResult")
local BuyUpgrade = remote("RemoteFunction", "BuyUpgrade")
local DataChanged = remote("RemoteEvent", "DataChanged")
local GetData = remote("RemoteFunction", "GetData")
local ShowCommand = remote("RemoteEvent", "ShowCommand")
local ShowState = remote("RemoteEvent", "ShowState")
local ShowFX = remote("RemoteEvent", "ShowFX")
local GetShowState = remote("RemoteFunction", "GetShowState")
local Notify = remote("RemoteEvent", "Notify")
remotes.Parent = ReplicatedStorage

-- Stage -----------------------------------------------------------------
local _, desk = StageBuilder.Build()
assert(desk, "MainStage needs a part named DJDesk")

local music = Instance.new("Sound")
music.Name = "StageMusic" -- parented to Workspace (not a part) so everyone hears it at full volume
music.Volume = 0.7
music.Parent = workspace

local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Take the Decks"
prompt.ObjectText = "DJ Booth"
prompt.HoldDuration = 0.4
prompt.MaxActivationDistance = 14
prompt.RequiresLineOfSight = false
prompt.Parent = desk

-- Data ------------------------------------------------------------------
local data = {} -- [player] = saved table
local sessions = {} -- [player] = active beat set

local function defaultData()
	local upgrades = {}
	for _, u in ipairs(Config.Upgrades) do
		upgrades[u.Key] = 0
	end
	return { Cash = 0, TotalHype = 0, Sets = 0, Best = {}, Upgrades = upgrades }
end

local function reconcile(saved)
	local d = defaultData()
	if type(saved) ~= "table" then
		return d
	end
	for k, v in pairs(saved) do
		if k == "Upgrades" and type(v) == "table" then
			for uk, uv in pairs(v) do
				d.Upgrades[uk] = uv
			end
		else
			d[k] = v
		end
	end
	return d
end

local function push(player)
	local d = data[player]
	if not d then
		return
	end
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		ls.Cash.Value = d.Cash
		ls.Hype.Value = d.TotalHype
	end
	DataChanged:FireClient(player, d)
end

local function save(player)
	local d = data[player]
	if not d then
		return
	end
	for attempt = 1, 3 do
		local ok, err = pcall(function()
			store:SetAsync("u_" .. player.UserId, d)
		end)
		if ok then
			return
		end
		warn(("[DJSim] save failed for %s (try %d): %s"):format(player.Name, attempt, tostring(err)))
		task.wait(attempt)
	end
end

-- Show state ------------------------------------------------------------
local show = {
	DJ = 0,
	DJName = "",
	TrackName = "",
	Playing = false,
	BPM = 128,
	BeatEpoch = workspace:GetServerTimeNow(),
	Mode = "Chase",
	ColorIndex = 1,
	Strobe = false,
	Lasers = true,
	Smoke = false,
	Volume = 7,
}
local currentDJ = nil
local lastFX = {}
local commandBudget = {} -- [player] = { Window = number, Count = number }

local function broadcast()
	ShowState:FireAllClients(show)
end

local function trackUnlocked(player, index)
	local d = data[player]
	return d and index - 1 <= (d.Upgrades.Decks or 0)
end

local function playSound(soundId, name, bpm, offset)
	music:Stop()
	music.SoundId = soundId
	music.TimePosition = 0
	if soundId ~= "rbxassetid://0" then
		music:Play()
	end
	show.TrackName = name
	show.BPM = bpm
	show.BeatEpoch = workspace:GetServerTimeNow() + (offset or 0)
	show.Playing = true
	broadcast()
end

local function stopMusic()
	music:Stop()
	show.Playing = false
	show.TrackName = ""
	broadcast()
end

local function setDJ(player)
	currentDJ = player
	show.DJ = player and player.UserId or 0
	show.DJName = player and player.DisplayName or ""
	prompt.Enabled = player == nil
	if not player then
		stopMusic()
	else
		broadcast()
	end
end

prompt.Triggered:Connect(function(player)
	if currentDJ and currentDJ ~= player then
		Notify:FireClient(player, currentDJ.DisplayName .. " is on the decks right now")
		return
	end
	setDJ(player)
	Notify:FireClient(player, "You're the DJ! Use the control panel to run the show.")
end)

-- Release the decks if the DJ walks away or dies.
task.spawn(function()
	while true do
		task.wait(1)
		if currentDJ then
			local root = currentDJ.Character and currentDJ.Character:FindFirstChild("HumanoidRootPart")
			local hum = currentDJ.Character and currentDJ.Character:FindFirstChildOfClass("Humanoid")
			if not root or not hum or hum.Health <= 0 or (root.Position - desk.Position).Magnitude > Config.BoothRange * 1.6 then
				Notify:FireClient(currentDJ, "You left the decks")
				sessions[currentDJ] = nil
				setDJ(nil)
			end
		end
	end
end)

local function allowCommand(player)
	local now = os.clock()
	local b = commandBudget[player]
	if not b or now - b.Window > 1 then
		b = { Window = now, Count = 0 }
		commandBudget[player] = b
	end
	b.Count += 1
	return b.Count <= 20
end

local toggles = { Strobe = true, Lasers = true, Smoke = true }

ShowCommand.OnServerEvent:Connect(function(player, cmd, arg)
	if player ~= currentDJ or type(cmd) ~= "string" or not allowCommand(player) then
		return
	end
	if cmd == "Mode" and table.find(Config.Show.Modes, arg) then
		show.Mode = arg
	elseif cmd == "Color" and type(arg) == "number" and Config.Show.Colors[arg] then
		show.ColorIndex = arg
	elseif toggles[cmd] then
		show[cmd] = not show[cmd]
	elseif cmd == "FX" and type(arg) == "string" and Config.Show.FX[arg] then
		local now = os.clock()
		if now - (lastFX[arg] or 0) < Config.Show.FX[arg] then
			return
		end
		lastFX[arg] = now
		ShowFX:FireAllClients(arg)
		return
	elseif cmd == "Play" and type(arg) == "string" then
		local track, index = Config.GetTrack(arg)
		if not track or sessions[player] then
			return
		end
		if not trackUnlocked(player, index) then
			Notify:FireClient(player, "Buy Pro Decks in the shop to unlock " .. track.Name)
			return
		end
		playSound(track.SoundId, track.Name, track.BPM, track.Offset)
		return
	elseif cmd == "PlayId" and type(arg) == "string" then
		local id = arg:match("^%s*(%d+)%s*$")
		if not id or #id > 20 or sessions[player] then
			Notify:FireClient(player, "Paste a numeric audio ID")
			return
		end
		playSound("rbxassetid://" .. id, "Audio " .. id, show.BPM, 0)
		return
	elseif cmd == "Stop" then
		if not sessions[player] then
			stopMusic()
		end
		return
	elseif cmd == "Volume" and (arg == 1 or arg == -1) then
		show.Volume = math.clamp(show.Volume + arg, 0, 10)
		music.Volume = show.Volume / 10
	elseif cmd == "BPM" and type(arg) == "number" and math.abs(arg) <= 10 then
		show.BPM = math.clamp(math.floor(show.BPM + arg), Config.Show.MinBPM, Config.Show.MaxBPM)
		show.BeatEpoch = workspace:GetServerTimeNow()
	elseif cmd == "Sync" then
		show.BeatEpoch = workspace:GetServerTimeNow() -- "beat 1 is now"
	elseif cmd == "BeatSet" then
		OpenPicker:FireClient(player)
		return
	elseif cmd == "Leave" then
		sessions[player] = nil
		setDJ(nil)
		return
	else
		return
	end
	broadcast()
end)

GetShowState.OnServerInvoke = function()
	return show
end

-- Players ---------------------------------------------------------------
Players.PlayerAdded:Connect(function(player)
	local ok, saved = pcall(function()
		return store:GetAsync("u_" .. player.UserId)
	end)
	if not ok then
		warn("[DJSim] load failed for " .. player.Name .. "; using fresh data this session")
	end
	data[player] = reconcile(ok and saved or nil)

	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local cash = Instance.new("IntValue")
	cash.Name = "Cash"
	cash.Parent = ls
	local hype = Instance.new("IntValue")
	hype.Name = "Hype"
	hype.Parent = ls
	ls.Parent = player
	push(player)
end)

Players.PlayerRemoving:Connect(function(player)
	sessions[player] = nil
	commandBudget[player] = nil
	if player == currentDJ then
		setDJ(nil)
	end
	save(player)
	data[player] = nil
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(save, player)
	end
	task.wait(3)
end)

GetData.OnServerInvoke = function(player)
	return data[player]
end

-- Crowd payouts: ravers near the stage earn cash while music plays; the DJ earns per raver.
task.spawn(function()
	while true do
		task.wait(Config.Show.CrowdTick)
		if show.Playing and currentDJ then
			local fans = 0
			for _, player in ipairs(Players:GetPlayers()) do
				local d = data[player]
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if player ~= currentDJ and d and root and (root.Position - desk.Position).Magnitude <= Config.Show.CrowdRadius then
					fans += 1
					d.Cash += Config.Show.CrowdCash
					push(player)
				end
			end
			local dj = data[currentDJ]
			if dj and fans > 0 then
				dj.Cash += fans * Config.Show.DJCashPerFan
				push(currentDJ)
			end
		end
	end
end)

-- Beat sets ---------------------------------------------------------------
local function finishSet(player, session)
	if sessions[player] ~= session then
		return
	end
	sessions[player] = nil
	local d = data[player]
	if not d then
		return
	end
	local speakers = d.Upgrades.Speakers or 0
	local cashEarned = math.floor(session.Hype * (1 + 0.5 * speakers))
	d.Cash += cashEarned
	d.TotalHype += session.Hype
	d.Sets += 1
	local best = d.Best[session.Track.Id] or 0
	local newBest = session.Hype > best
	if newBest then
		d.Best[session.Track.Id] = session.Hype
	end
	push(player)
	ShowFX:FireAllClients("Drop")
	SetResult:FireClient(player, {
		Track = session.Track.Name,
		Hype = session.Hype,
		Cash = cashEarned,
		Perfect = session.Perfect,
		Good = session.Good,
		Total = #session.Chart,
		MaxCombo = session.MaxCombo,
		NewBest = newBest,
	})
end

StartSet.OnServerInvoke = function(player, trackId)
	local d = data[player]
	if not d or sessions[player] or type(trackId) ~= "string" then
		return false, "busy"
	end
	if player ~= currentDJ then
		return false, "take the decks first"
	end
	local track, index = Config.GetTrack(trackId)
	if not track then
		return false, "unknown track"
	end
	if not trackUnlocked(player, index) then
		return false, "locked"
	end

	local session = {
		Track = track,
		Chart = Config.BuildChart(track),
		Start = os.clock(),
		LastIndex = 0,
		Hype = 0,
		Combo = 0,
		MaxCombo = 0,
		Perfect = 0,
		Good = 0,
	}
	sessions[player] = session
	playSound(track.SoundId, track.Name, track.BPM, track.Offset)
	task.delay(track.Length + 5, finishSet, player, session) -- safety net if the client never ends it
	return true
end

PadHit.OnServerEvent:Connect(function(player, noteIndex, judgement)
	local session = sessions[player]
	local d = data[player]
	if not session or not d or type(noteIndex) ~= "number" then
		return
	end
	local rule = Config.Judgement[judgement]
	local note = session.Chart[noteIndex]
	if not rule or not note or noteIndex <= session.LastIndex then
		return -- unknown, duplicate or out-of-order hit
	end
	local elapsed = os.clock() - session.Start
	local tolerance = Config.Judgement.Good.Window + Config.ServerSlack + player:GetNetworkPing() * 2
	if math.abs(elapsed - note.Time) > tolerance then
		return
	end

	-- Any notes skipped since the last hit were misses.
	if noteIndex ~= session.LastIndex + 1 then
		session.Combo = 0
	end
	session.LastIndex = noteIndex
	session.Combo += 1
	session.MaxCombo = math.max(session.MaxCombo, session.Combo)
	session[judgement] += 1

	local lights = d.Upgrades.Lights or 0
	session.Hype += math.floor(rule.Hype * (1 + 0.25 * lights) * Config.ComboMult(session.Combo))
end)

EndSet.OnServerEvent:Connect(function(player)
	local session = sessions[player]
	if session and os.clock() - session.Start >= session.Track.Length - 2 then
		finishSet(player, session)
	elseif session then
		sessions[player] = nil -- quit early: no payout
	end
end)

-- Shop ------------------------------------------------------------------
BuyUpgrade.OnServerInvoke = function(player, key)
	local d = data[player]
	if not d then
		return false
	end
	for _, u in ipairs(Config.Upgrades) do
		if u.Key == key then
			local level = d.Upgrades[key] or 0
			if level >= u.Max then
				return false, "maxed"
			end
			local cost = Config.UpgradeCost(u, level)
			if d.Cash < cost then
				return false, "not enough cash"
			end
			d.Cash -= cost
			d.Upgrades[key] = level + 1
			push(player)
			return true
		end
	end
	return false, "unknown upgrade"
end
