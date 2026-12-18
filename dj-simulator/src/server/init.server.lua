-- DJ Simulator server: player data, booth, set sessions, hit validation, upgrades.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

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
remotes.Parent = ReplicatedStorage

-- Booth -----------------------------------------------------------------
local function buildDefaultBooth()
	local model = Instance.new("Model")
	model.Name = "DJBooth"
	local desk = Instance.new("Part")
	desk.Name = "Desk"
	desk.Size = Vector3.new(12, 4, 4)
	desk.Position = Vector3.new(0, 2, -20)
	desk.Anchored = true
	desk.Color = Color3.fromRGB(11, 11, 30)
	desk.Material = Enum.Material.SmoothPlastic
	desk.Parent = model
	local strip = Instance.new("Part")
	strip.Name = "NeonStrip"
	strip.Size = Vector3.new(12, 0.4, 0.2)
	strip.CFrame = desk.CFrame * CFrame.new(0, 1, 2.1)
	strip.Anchored = true
	strip.Material = Enum.Material.Neon
	strip.Color = Config.LaneColors[1]
	strip.Parent = model
	model.PrimaryPart = desk
	model.Parent = workspace
	return model
end

-- Drop your own booth model (e.g. a Toolbox one) into Workspace named "DJBooth" to replace this.
local booth = workspace:FindFirstChild("DJBooth") or buildDefaultBooth()
local boothPart = booth:IsA("BasePart") and booth or booth.PrimaryPart or booth:FindFirstChildWhichIsA("BasePart", true)

local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Start DJ Set"
prompt.ObjectText = "DJ Booth"
prompt.HoldDuration = 0.3
prompt.MaxActivationDistance = 12
prompt.Parent = boothPart
prompt.Triggered:Connect(function(player)
	OpenPicker:FireClient(player)
end)

-- Data ------------------------------------------------------------------
local data = {} -- [player] = saved table
local sessions = {} -- [player] = active set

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

-- Sets ------------------------------------------------------------------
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
	local track, index = Config.GetTrack(trackId)
	if not track then
		return false, "unknown track"
	end
	if index - 1 > (d.Upgrades.Decks or 0) then
		return false, "locked"
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position - boothPart.Position).Magnitude > Config.BoothRange then
		return false, "too far from booth"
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
