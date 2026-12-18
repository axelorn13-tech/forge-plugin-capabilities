-- Show client: animates the stage (LED wall, lights, lasers, smoke, fire, confetti) for everyone,
-- builds the DJ control panel for whoever holds the decks, and the raver HUD (dance, flashing toggle).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = ReplicatedStorage:WaitForChild("DJRemotes")
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local NAVY = Color3.fromRGB(11, 11, 30)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local DIM = Color3.fromRGB(14, 12, 28)

local show = remotes.GetShowState:InvokeServer()
local flashingAllowed = true

-- Fixtures --------------------------------------------------------------
workspace:WaitForChild("MainStage")
task.wait(1) -- let the stage finish replicating

local function tagged(name)
	local list = CollectionService:GetTagged(name)
	table.sort(list, function(a, b)
		return (a:GetAttribute("Index") or 0) < (b:GetAttribute("Index") or 0)
	end)
	return list
end

local panels = tagged("LEDPanel")
local tiles = tagged("FloorTile")
local archLights = tagged("ArchLight")
local towerBands = tagged("TowerBand")
local edgeLights = tagged("EdgeLight")
local heads = tagged("MovingHead")
local lasers = tagged("Laser")
local smokers = tagged("SmokeMachine")
local fireJets = tagged("FireJet")
local cannons = tagged("Confetti")

local baseCFrames = {}
for _, list in ipairs({ heads, lasers }) do
	for _, p in ipairs(list) do
		baseCFrames[p] = p.CFrame
	end
end

local LED_COLS, LED_ROWS = 16, 8
for _, p in ipairs(panels) do
	LED_COLS = math.max(LED_COLS, p:GetAttribute("Col") or 0)
	LED_ROWS = math.max(LED_ROWS, p:GetAttribute("Row") or 0)
end

-- Show helpers ----------------------------------------------------------
local function beatNow()
	return (workspace:GetServerTimeNow() - show.BeatEpoch) * show.BPM / 60
end

local function baseColor()
	return Config.Show.Colors[show.ColorIndex] or Config.Show.Colors[1]
end

local function altColor()
	local n = #Config.Show.Colors
	return Config.Show.Colors[(show.ColorIndex % n) + 1]
end

local function scale(c, k)
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

local flashUntil = 0 -- "Drop" white-out

local function patternColor(mode, beat, col, row, cols, rows)
	local c = baseColor()
	local phase = beat % 1
	if mode == "Blackout" then
		return DIM
	elseif mode == "Pulse" then
		return scale(c, 0.15 + 0.85 * (1 - phase) ^ 2)
	elseif mode == "Chase" then
		local head = (beat * 4) % cols
		local d = math.min(math.abs(col - head), cols - math.abs(col - head))
		return d < 2 and c or scale(c, 0.12)
	elseif mode == "Rainbow" then
		return Color3.fromHSV(((col / cols) + (row / rows) * 0.3 + beat * 0.125) % 1, 0.9, 1)
	elseif mode == "Wave" then
		local v = 0.5 + 0.5 * math.sin((row / rows) * math.pi * 2 - beat * math.pi)
		return c:Lerp(altColor(), v)
	end
	return c
end

local function strobeOn(beat)
	if not show.Strobe or show.Mode == "Blackout" then
		return false
	end
	if not flashingAllowed then
		return false
	end
	return ((beat * 4) % 1) < 0.25 -- 16th-note strobe
end

-- Main animation loop (about 30 updates a second).
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 1 / 30 then
		return
	end
	acc = 0

	local mode = show.Mode
	local beat = beatNow()
	local now = os.clock()
	local whiteOut = now < flashUntil and flashingAllowed
	local strobe = strobeOn(beat)
	local c = baseColor()

	for _, p in ipairs(panels) do
		local col, row = p:GetAttribute("Col"), p:GetAttribute("Row")
		if whiteOut or strobe then
			p.Color = WHITE
		else
			p.Color = patternColor(mode, beat, col, row, LED_COLS, LED_ROWS)
		end
	end

	for _, t in ipairs(tiles) do
		local on = ((t:GetAttribute("Col") + t:GetAttribute("Row") + math.floor(beat)) % 2) == 0
		if mode == "Blackout" then
			t.Color = DIM
		elseif mode == "Rainbow" then
			t.Color = on and Color3.fromHSV((beat * 0.125 + t:GetAttribute("Col") * 0.05) % 1, 0.8, 0.8) or DIM
		else
			t.Color = on and scale(c, 0.7) or DIM
		end
	end

	local archCount = #archLights
	for i, a in ipairs(archLights) do
		if mode == "Blackout" then
			a.Color = DIM
		else
			local pos = (beat * 2) % archCount
			local d = math.min(math.abs(i - pos), archCount - math.abs(i - pos))
			a.Color = d < 3 and WHITE or (mode == "Rainbow" and Color3.fromHSV(i / archCount, 1, 1) or c)
		end
	end

	for _, band in ipairs(towerBands) do
		local tier = band:GetAttribute("Tier") or 0
		local lit = math.floor(beat) % 6 >= tier
		band.Color = (mode ~= "Blackout" and lit) and altColor() or DIM
	end

	for _, e in ipairs(edgeLights) do
		e.Color = mode == "Blackout" and DIM or (strobe and WHITE or c)
	end

	-- Moving heads: sweep with the beat.
	for i, h in ipairs(heads) do
		local pan = math.sin(beat * math.pi / 2 + i * 0.5) * math.rad(35)
		local tilt = math.rad(20) + math.cos(beat * math.pi / 4 + i) * math.rad(18)
		if mode == "Chase" then
			pan = math.sin(beat * math.pi + i * 0.9) * math.rad(45)
		end
		h.CFrame = baseCFrames[h] * CFrame.Angles(0, pan, 0) * CFrame.Angles(tilt, 0, 0)
		local hc = mode == "Rainbow" and Color3.fromHSV((i / #heads + beat * 0.1) % 1, 1, 1) or (i % 2 == 0 and altColor() or c)
		local on = mode ~= "Blackout"
		local spot = h:FindFirstChildOfClass("SpotLight")
		local b = h:FindFirstChildOfClass("Beam")
		if spot then
			spot.Enabled = on
			spot.Color = hc
		end
		if b then
			b.Enabled = on
			b.Color = ColorSequence.new(strobe and WHITE or hc)
		end
	end

	-- Lasers: fan sweep.
	for i, l in ipairs(lasers) do
		local yaw = math.sin(beat * math.pi / 4 + i * 0.4) * math.rad(40)
		local pitch = math.sin(beat * math.pi / 2 + i) * math.rad(12)
		l.CFrame = baseCFrames[l] * CFrame.Angles(pitch, yaw, 0)
		local b = l:FindFirstChildOfClass("Beam")
		if b then
			b.Enabled = show.Lasers and mode ~= "Blackout"
			b.Color = ColorSequence.new(mode == "Rainbow" and Color3.fromHSV((i / #lasers + beat * 0.2) % 1, 1, 1) or altColor())
		end
	end

	for _, s in ipairs(smokers) do
		local e = s:FindFirstChildOfClass("ParticleEmitter")
		if e then
			e.Enabled = show.Smoke
		end
	end
end)

-- One-shot effects ------------------------------------------------------
local shakeUntil = 0
RunService:BindToRenderStep("DJShake", Enum.RenderPriority.Camera.Value + 1, function()
	if os.clock() < shakeUntil then
		local k = (shakeUntil - os.clock()) * 0.6
		camera.CFrame *= CFrame.Angles(math.rad((math.random() - 0.5) * k), math.rad((math.random() - 0.5) * k), 0)
	end
end)

local function emitAll(list, count)
	for _, p in ipairs(list) do
		local e = p:FindFirstChildOfClass("ParticleEmitter")
		if e then
			e:Emit(count)
		end
	end
end

local function fire()
	emitAll(fireJets, 30)
	for _, j in ipairs(fireJets) do
		local light = j:FindFirstChildOfClass("PointLight")
		if light then
			light.Brightness = 8
			TweenService:Create(light, TweenInfo.new(0.7), { Brightness = 0 }):Play()
		end
	end
end

local function playSfx(id)
	if not id or id == "rbxassetid://0" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = 0.6
	s.Parent = workspace
	s.Ended:Once(function()
		s:Destroy()
	end)
	s:Play()
end

local effects = {
	Fire = fire,
	Confetti = function()
		emitAll(cannons, 140)
	end,
	SmokeBurst = function()
		emitAll(smokers, 30)
	end,
	Drop = function()
		fire()
		emitAll(cannons, 200)
		emitAll(smokers, 30)
		flashUntil = os.clock() + 0.25
		shakeUntil = os.clock() + 0.6
		playSfx(Config.Sounds.AirHorn)
		playSfx(Config.Sounds.Cheer)
	end,
}

remotes.ShowFX.OnClientEvent:Connect(function(name)
	local fn = effects[name]
	if fn then
		fn()
	end
end)

-- UI helpers ------------------------------------------------------------
local function new(class, props, children)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	for _, ch in ipairs(children or {}) do
		ch.Parent = inst
	end
	inst.Parent = props and props.Parent
	return inst
end

local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 10) })
end

local function btn(parent, text, color, order, size)
	return new("TextButton", {
		Size = size or UDim2.new(0, 0, 0, 0),
		BackgroundColor3 = color or Color3.fromRGB(40, 36, 80),
		Text = text,
		Font = Enum.Font.FredokaOne,
		TextColor3 = WHITE,
		TextScaled = true,
		LayoutOrder = order or 0,
		AutoButtonColor = true,
		Parent = parent,
	}, { corner(8), new("UIPadding", { PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.18, 0), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }) })
end

local gui = new("ScreenGui", { Name = "ShowGui", ResetOnSpawn = false, IgnoreGuiInset = true, Parent = player:WaitForChild("PlayerGui") })
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
if GuiService:IsTenFootInterface() then
	new("UIScale", { Scale = 1.15, Parent = gui })
end

-- Toasts
local toast = new("TextLabel", {
	Size = UDim2.fromOffset(420, 40),
	Position = UDim2.new(0.5, 0, 0, 120),
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = NAVY,
	BackgroundTransparency = 0.15,
	TextColor3 = WHITE,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Visible = false,
	Parent = gui,
}, { corner(12), new("UIPadding", { PaddingTop = UDim.new(0.2, 0), PaddingBottom = UDim.new(0.2, 0) }) })
local toastId = 0
local function notify(text)
	toastId += 1
	local id = toastId
	toast.Text = text
	toast.Visible = true
	task.delay(3, function()
		if toastId == id then
			toast.Visible = false
		end
	end)
end
remotes.Notify.OnClientEvent:Connect(notify)

-- Now playing banner
local banner = new("TextLabel", {
	Size = UDim2.fromOffset(460, 34),
	Position = UDim2.new(0.5, 0, 0, 72),
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = NAVY,
	BackgroundTransparency = 0.25,
	TextColor3 = Config.LaneColors[1],
	Font = Enum.Font.FredokaOne,
	TextScaled = true,
	Visible = false,
	Parent = gui,
}, { corner(17), new("UIPadding", { PaddingTop = UDim.new(0.15, 0), PaddingBottom = UDim.new(0.15, 0) }) })

-- Raver controls: dance + flashing toggle
local danceTrack
local danceBtn = btn(gui, "DANCE", Config.LaneColors[2], 0, UDim2.fromOffset(110, 44))
danceBtn.Position = UDim2.new(0, 16, 1, -116)
local flashBtn = btn(gui, "FLASH: ON", Color3.fromRGB(60, 56, 100), 0, UDim2.fromOffset(130, 44))
flashBtn.Position = UDim2.new(0, 136, 1, -116)

local function stopDance()
	if danceTrack then
		danceTrack:Stop(0.3)
		danceTrack = nil
	end
	danceBtn.Text = "DANCE"
end

local function toggleDance()
	if danceTrack then
		stopDance()
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	local animate = char and char:FindFirstChild("Animate")
	if not animator or not animate then
		return
	end
	local styles = { "dance", "dance2", "dance3" }
	local folder = animate:FindFirstChild(styles[math.random(#styles)]) or animate:FindFirstChild("dance")
	local anim = folder and folder:FindFirstChildWhichIsA("Animation")
	if anim then
		danceTrack = animator:LoadAnimation(anim)
		danceTrack.Looped = true
		danceTrack.Priority = Enum.AnimationPriority.Action
		danceTrack:Play(0.2)
		danceBtn.Text = "STOP"
		local conn
		conn = hum.Running:Connect(function(speed)
			if speed > 1 or not danceTrack then
				conn:Disconnect()
				stopDance()
			end
		end)
	end
end
danceBtn.Activated:Connect(toggleDance)
player.CharacterAdded:Connect(stopDance)

local function toggleFlash()
	flashingAllowed = not flashingAllowed
	flashBtn.Text = flashingAllowed and "FLASH: ON" or "FLASH: OFF"
end
flashBtn.Activated:Connect(toggleFlash)

-- DJ control panel ------------------------------------------------------
local panel = new("Frame", {
	Size = UDim2.new(0, 300, 1, -340),
	Position = UDim2.fromOffset(16, 176),
	BackgroundColor3 = NAVY,
	BackgroundTransparency = 0.08,
	Visible = false,
	Parent = gui,
}, { corner(16), new("UIStroke", { Color = Config.LaneColors[2], Thickness = 2 }) })
local header = new("TextLabel", {
	Size = UDim2.new(1, -50, 0, 34),
	Position = UDim2.fromOffset(10, 6),
	BackgroundTransparency = 1,
	Text = "DJ CONTROL PANEL",
	Font = Enum.Font.FredokaOne,
	TextColor3 = WHITE,
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = panel,
})
local collapse = btn(panel, "–", Color3.fromRGB(60, 56, 100), 0, UDim2.fromOffset(32, 32))
collapse.Position = UDim2.new(1, -40, 0, 7)

local body = new("ScrollingFrame", {
	Size = UDim2.new(1, -16, 1, -50),
	Position = UDim2.fromOffset(8, 44),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	Parent = panel,
}, { new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })

local order = 0
local function nextOrder()
	order += 1
	return order
end

local function section(title)
	new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1,
		Text = title,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Config.LaneColors[1],
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = nextOrder(),
		Parent = body,
	})
end

local function grid(cols, cellHeight)
	local f = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = nextOrder(), Parent = body })
	new("UIGridLayout", {
		CellSize = UDim2.new(1 / cols, -6, 0, cellHeight or 38),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = f,
	})
	return f
end

local function send(cmd, arg)
	remotes.ShowCommand:FireServer(cmd, arg)
end

-- MUSIC
section("MUSIC")
local nowPlaying = new("TextLabel", {
	Size = UDim2.new(1, 0, 0, 20),
	BackgroundTransparency = 1,
	Text = "Nothing playing",
	Font = Enum.Font.Gotham,
	TextColor3 = Color3.fromRGB(190, 190, 230),
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	LayoutOrder = nextOrder(),
	Parent = body,
})
local trackGrid = grid(2, 46)
for i, track in ipairs(Config.Tracks) do
	local b = btn(trackGrid, ("%s\n%s %d"):format(track.Name, track.Genre or "", track.BPM), Config.LaneColors[(i - 1) % 4 + 1], i)
	b.TextColor3 = NAVY
	b.Activated:Connect(function()
		send("Play", track.Id)
	end)
end

local idRow = new("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, LayoutOrder = nextOrder(), Parent = body })
local idBox = new("TextBox", {
	Size = UDim2.new(0.68, -4, 1, 0),
	BackgroundColor3 = Color3.fromRGB(25, 22, 55),
	PlaceholderText = "Paste audio ID…",
	Text = "",
	ClearTextOnFocus = false,
	Font = Enum.Font.Gotham,
	TextColor3 = WHITE,
	PlaceholderColor3 = Color3.fromRGB(140, 140, 180),
	TextScaled = true,
	Parent = idRow,
}, { corner(8), new("UIPadding", { PaddingTop = UDim.new(0.22, 0), PaddingBottom = UDim.new(0.22, 0), PaddingLeft = UDim.new(0, 8) }) })
local loadBtn = btn(idRow, "LOAD", Config.LaneColors[4], 0, UDim2.new(0.32, 0, 1, 0))
loadBtn.Position = UDim2.fromScale(0.68, 0)
loadBtn.TextColor3 = NAVY
loadBtn.Activated:Connect(function()
	send("PlayId", idBox.Text)
end)

local musicGrid = grid(3, 36)
btn(musicGrid, "STOP", Color3.fromRGB(200, 40, 80), 1).Activated:Connect(function()
	send("Stop")
end)
btn(musicGrid, "VOL –", nil, 2).Activated:Connect(function()
	send("Volume", -1)
end)
btn(musicGrid, "VOL +", nil, 3).Activated:Connect(function()
	send("Volume", 1)
end)
btn(musicGrid, "BPM –", nil, 4).Activated:Connect(function()
	send("BPM", -1)
end)
local bpmLabel = btn(musicGrid, "128", Color3.fromRGB(25, 22, 55), 5)
bpmLabel.AutoButtonColor = false
btn(musicGrid, "BPM +", nil, 6).Activated:Connect(function()
	send("BPM", 1)
end)
local syncBtn = btn(body, "SYNC BEAT (tap on beat 1)", Color3.fromRGB(60, 56, 100), nextOrder(), UDim2.new(1, 0, 0, 34))
syncBtn.Activated:Connect(function()
	send("Sync")
end)
local beatSetBtn = btn(body, "▶ PLAY BEAT SET (earn cash)", Config.LaneColors[2], nextOrder(), UDim2.new(1, 0, 0, 40))
beatSetBtn.Activated:Connect(function()
	send("BeatSet")
end)

-- LIGHTS
section("LIGHTS")
local modeGrid = grid(3, 36)
local modeButtons = {}
for i, mode in ipairs(Config.Show.Modes) do
	local b = btn(modeGrid, string.upper(mode), nil, i)
	modeButtons[mode] = b
	b.Activated:Connect(function()
		send("Mode", mode)
	end)
end
local colorGrid = grid(#Config.Show.Colors, 30)
local colorButtons = {}
for i, color in ipairs(Config.Show.Colors) do
	local b = btn(colorGrid, "", color, i)
	colorButtons[i] = b
	new("UIStroke", { Color = WHITE, Thickness = 0, Parent = b })
	b.Activated:Connect(function()
		send("Color", i)
	end)
end
local toggleGrid = grid(2, 36)
local strobeBtn = btn(toggleGrid, "STROBE", nil, 1)
strobeBtn.Activated:Connect(function()
	send("Strobe")
end)
local laserBtn = btn(toggleGrid, "LASERS", nil, 2)
laserBtn.Activated:Connect(function()
	send("Lasers")
end)

-- FX
section("FX  (keys: Z fire · X confetti · C smoke · V drop)")
local fxGrid = grid(2, 40)
local smokeBtn = btn(fxGrid, "SMOKE", nil, 1)
smokeBtn.Activated:Connect(function()
	send("Smoke")
end)
btn(fxGrid, "SMOKE BURST", Color3.fromRGB(120, 120, 150), 2).Activated:Connect(function()
	send("FX", "SmokeBurst")
end)
btn(fxGrid, "🔥 FIRE", Color3.fromRGB(255, 100, 0), 3).Activated:Connect(function()
	send("FX", "Fire")
end)
btn(fxGrid, "CONFETTI", Config.LaneColors[2], 4).Activated:Connect(function()
	send("FX", "Confetti")
end)
local dropBtn = btn(body, "💥 DROP!", Color3.fromRGB(255, 40, 60), nextOrder(), UDim2.new(1, 0, 0, 56))
dropBtn.Activated:Connect(function()
	send("FX", "Drop")
end)

btn(body, "LEAVE DECKS", Color3.fromRGB(70, 70, 90), nextOrder(), UDim2.new(1, 0, 0, 34)).Activated:Connect(function()
	send("Leave")
end)

local collapsed = false
collapse.Activated:Connect(function()
	collapsed = not collapsed
	body.Visible = not collapsed
	panel.Size = collapsed and UDim2.fromOffset(300, 48) or UDim2.new(0, 300, 1, -340)
	collapse.Text = collapsed and "+" or "–"
end)

local fxKeys = { [Enum.KeyCode.Z] = "Fire", [Enum.KeyCode.X] = "Confetti", [Enum.KeyCode.C] = "SmokeBurst", [Enum.KeyCode.V] = "Drop" }
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or show.DJ ~= player.UserId then
		return
	end
	local fx = fxKeys[input.KeyCode]
	if fx then
		send("FX", fx)
	end
end)

-- Controller (PS5 / Xbox) -----------------------------------------------
-- DJ:     D-pad left Fire, up Confetti, down DROP, right = jump into the panel (Circle to leave it)
-- Ravers: D-pad down Dance, up Flash on/off. Cross/Square near the booth uses the "Take the Decks" prompt.
local function isDJ()
	return show.DJ == player.UserId
end

local function firstPanelButton()
	local best
	for _, d in ipairs(body:GetDescendants()) do
		if d:IsA("GuiButton") or d:IsA("TextBox") then
			if not best or d.AbsolutePosition.Y < best.AbsolutePosition.Y then
				best = d
			end
		end
	end
	return best
end

local function panelFocused()
	local sel = GuiService.SelectedObject
	return sel ~= nil and sel:IsDescendantOf(panel)
end

local dpad = {
	[Enum.KeyCode.DPadLeft] = { DJ = function() send("FX", "Fire") end },
	[Enum.KeyCode.DPadUp] = { DJ = function() send("FX", "Confetti") end, Raver = toggleFlash },
	[Enum.KeyCode.DPadDown] = { DJ = function() send("FX", "Drop") end, Raver = toggleDance },
	[Enum.KeyCode.DPadRight] = {
		DJ = function()
			if collapsed then -- expand the panel first
				collapsed = false
				body.Visible = true
				panel.Size = UDim2.new(0, 300, 1, -340)
				collapse.Text = "–"
			end
			GuiService.SelectedObject = firstPanelButton()
		end,
	},
}

ContextActionService:BindActionAtPriority("ShowDPad", function(_, state, input)
	-- Leave the D-pad to GUI navigation while a menu or the panel has the selection.
	if state ~= Enum.UserInputState.Begin or GuiService.SelectedObject ~= nil then
		return Enum.ContextActionResult.Pass
	end
	local entry = dpad[input.KeyCode]
	local fn = entry and (isDJ() and entry.DJ or entry.Raver)
	if not fn then
		return Enum.ContextActionResult.Pass
	end
	fn()
	return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.Medium.Value, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.DPadRight)

ContextActionService:BindActionAtPriority("ShowPanelBack", function(_, state)
	if state == Enum.UserInputState.Begin and panelFocused() then
		GuiService.SelectedObject = nil
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.ContextActionPriority.Medium.Value, Enum.KeyCode.ButtonB)

-- Hint bar with the real button icons for the player's controller.
local hintBar = new("Frame", {
	Size = UDim2.fromOffset(0, 40),
	AutomaticSize = Enum.AutomaticSize.X,
	Position = UDim2.new(0.5, 0, 1, -12),
	AnchorPoint = Vector2.new(0.5, 1),
	BackgroundColor3 = NAVY,
	BackgroundTransparency = 0.25,
	Visible = false,
	Parent = gui,
}, {
	corner(20),
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
})

local function refreshHints()
	for _, c in ipairs(hintBar:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local hints = isDJ()
			and { { Enum.KeyCode.DPadLeft, "Fire" }, { Enum.KeyCode.DPadUp, "Confetti" }, { Enum.KeyCode.DPadDown, "Drop" }, { Enum.KeyCode.DPadRight, "Panel" }, { Enum.KeyCode.ButtonB, "Back" } }
		or { { Enum.KeyCode.DPadDown, "Dance" }, { Enum.KeyCode.DPadUp, "Flash" }, { Enum.KeyCode.ButtonY, "Shop" }, { Enum.KeyCode.ButtonB, "Back" } }
	for i, h in ipairs(hints) do
		local ok, image = pcall(function()
			return UserInputService:GetImageForKeyCode(h[1])
		end)
		local item = new("Frame", { Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, LayoutOrder = i, Parent = hintBar }, {
			new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4) }),
		})
		if ok and image and image ~= "" then
			new("ImageLabel", { Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, Image = image, Parent = item })
		else
			new("TextLabel", { Size = UDim2.fromOffset(36, 28), BackgroundTransparency = 1, Text = h[1].Name:gsub("Button", ""):gsub("DPad", ""), Font = Enum.Font.GothamBold, TextColor3 = Config.LaneColors[1], TextScaled = true, Parent = item })
		end
		new("TextLabel", { Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Text = h[2], Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextSize = 18, LayoutOrder = 2, Parent = item })
	end
	hintBar.Visible = UserInputService:GetLastInputType().Name:find("Gamepad") ~= nil
end
UserInputService.LastInputTypeChanged:Connect(refreshHints)

-- State sync ------------------------------------------------------------
local ON = Config.LaneColors[4]
local OFF = Color3.fromRGB(40, 36, 80)

local function applyState(s)
	show = s
	local isDJ = s.DJ == player.UserId
	panel.Visible = isDJ
	if not isDJ and panelFocused() then
		GuiService.SelectedObject = nil
	end
	refreshHints()

	if s.Playing and s.TrackName ~= "" then
		banner.Text = ("NOW PLAYING: %s  ·  DJ %s"):format(s.TrackName, s.DJName ~= "" and s.DJName or "?")
		banner.Visible = true
	elseif s.DJ ~= 0 then
		banner.Text = ("DJ %s is on the decks"):format(s.DJName)
		banner.Visible = true
	else
		banner.Visible = false
	end

	nowPlaying.Text = s.Playing and ("▶ %s  ·  vol %d"):format(s.TrackName, s.Volume) or ("Nothing playing  ·  vol %d"):format(s.Volume)
	bpmLabel.Text = tostring(s.BPM)
	for mode, b in pairs(modeButtons) do
		b.BackgroundColor3 = mode == s.Mode and Config.LaneColors[1] or OFF
		b.TextColor3 = mode == s.Mode and NAVY or WHITE
	end
	for i, b in ipairs(colorButtons) do
		b.UIStroke.Thickness = i == s.ColorIndex and 3 or 0
	end
	strobeBtn.BackgroundColor3 = s.Strobe and ON or OFF
	strobeBtn.TextColor3 = s.Strobe and NAVY or WHITE
	laserBtn.BackgroundColor3 = s.Lasers and ON or OFF
	laserBtn.TextColor3 = s.Lasers and NAVY or WHITE
	smokeBtn.BackgroundColor3 = s.Smoke and ON or OFF
	smokeBtn.TextColor3 = s.Smoke and NAVY or WHITE
end

remotes.ShowState.OnClientEvent:Connect(applyState)
applyState(show)
