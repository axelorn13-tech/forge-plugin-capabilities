-- DJ Simulator client: HUD, track picker, rhythm gameplay, shop.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = ReplicatedStorage:WaitForChild("DJRemotes")

local player = Players.LocalPlayer
local myData = remotes.GetData:InvokeServer() or { Cash = 0, TotalHype = 0, Upgrades = {}, Best = {} }

local NAVY = Color3.fromRGB(11, 11, 30)
local WHITE = Color3.new(1, 1, 1)

-- UI helpers -------------------------------------------------------------
local function new(class, props, children)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = inst
	end
	inst.Parent = props and props.Parent
	return inst
end

local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 12) })
end

local function stroke(color, t)
	return new("UIStroke", { Color = color, Thickness = t or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

local function hasImage(id)
	return id and id ~= "" and id ~= "rbxassetid://0"
end

local function label(props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or Enum.Font.FredokaOne
	props.TextColor3 = props.TextColor3 or WHITE
	props.TextScaled = true
	return new("TextLabel", props)
end

local function button(props, text, color)
	local b = new("TextButton", {
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		BackgroundColor3 = color or Config.LaneColors[2],
		Text = text,
		Font = Enum.Font.FredokaOne,
		TextColor3 = WHITE,
		TextScaled = true,
		AutoButtonColor = true,
		Parent = props.Parent,
	}, { corner(10), new("UIPadding", { PaddingTop = UDim.new(0.15, 0), PaddingBottom = UDim.new(0.15, 0) }) })
	return b
end

local function playSfx(id, volume)
	if not hasImage(id) then
		return
	end
	local s = new("Sound", { SoundId = id, Volume = volume or 0.6, Parent = SoundService })
	s.Ended:Once(function()
		s:Destroy()
	end)
	s:Play()
end

local gui = new("ScreenGui", { Name = "DJGui", ResetOnSpawn = false, IgnoreGuiInset = true, Parent = player:WaitForChild("PlayerGui") })
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- keep UI inside the TV-safe area on consoles
if GuiService:IsTenFootInterface() then
	new("UIScale", { Scale = 1.15, Parent = gui }) -- bigger UI when played on a TV (PS5/Xbox)
end

-- Controller helpers ----------------------------------------------------
local function usingGamepad()
	return UserInputService:GetLastInputType().Name:find("Gamepad") ~= nil
end

-- Show a menu; with a controller, put the selection on its first button so the
-- left stick / D-pad and Cross (A) work it.
local function openMenu(frame, firstButton)
	frame.Visible = true
	if usingGamepad() and firstButton then
		GuiService.SelectedObject = firstButton
	end
end

local function closeMenu(frame)
	frame.Visible = false
	local sel = GuiService.SelectedObject
	if sel and sel:IsDescendantOf(frame) then
		GuiService.SelectedObject = nil
	end
end

-- HUD ------------------------------------------------------------------
local hud = new("Frame", { Size = UDim2.fromOffset(220, 100), Position = UDim2.fromOffset(16, 60), BackgroundTransparency = 1, Parent = gui })
local function statRow(y, icon, color)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, y), BackgroundColor3 = NAVY, BackgroundTransparency = 0.2, Parent = hud }, { corner(22), stroke(color) })
	if hasImage(icon) then
		new("ImageLabel", { Size = UDim2.fromOffset(40, 40), Position = UDim2.fromOffset(2, 2), BackgroundTransparency = 1, Image = icon, Parent = row })
	else
		new("Frame", { Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = color, Parent = row }, { corner(14) })
	end
	return label({ Size = UDim2.new(1, -56, 0.7, 0), Position = UDim2.new(0, 48, 0.15, 0), TextXAlignment = Enum.TextXAlignment.Left, Text = "0", Parent = row })
end
local cashLabel = statRow(0, Config.Images.IconCash, Color3.fromRGB(255, 200, 40))
local hypeLabel = statRow(52, Config.Images.IconHype, Config.LaneColors[2])

local function abbreviate(n)
	local units = { "", "K", "M", "B", "T" }
	local i = 1
	while n >= 1000 and i < #units do
		n /= 1000
		i += 1
	end
	return (i == 1 and tostring(math.floor(n)) or string.format("%.1f%s", n, units[i]))
end

local function refreshHud()
	cashLabel.Text = "$" .. abbreviate(myData.Cash)
	hypeLabel.Text = abbreviate(myData.TotalHype) .. " Hype"
end

-- Shop -----------------------------------------------------------------
local shopButton = new(hasImage(Config.Images.IconShop) and "ImageButton" or "TextButton", {
	Size = UDim2.fromOffset(72, 72),
	Position = UDim2.new(1, -88, 1, -160),
	BackgroundColor3 = NAVY,
	Parent = gui,
}, { corner(36), stroke(Config.LaneColors[1], 3) })
if shopButton:IsA("ImageButton") then
	shopButton.Image = Config.Images.IconShop
else
	shopButton.Text = "SHOP"
	shopButton.Font = Enum.Font.FredokaOne
	shopButton.TextColor3 = WHITE
	shopButton.TextScaled = true
end

local shop = new("Frame", {
	Size = UDim2.fromScale(0.5, 0.6),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = NAVY,
	Visible = false,
	Parent = gui,
}, { corner(20), stroke(Config.LaneColors[1], 3), new("UISizeConstraint", { MaxSize = Vector2.new(560, 480) }) })
label({ Size = UDim2.new(1, 0, 0.12, 0), Position = UDim2.fromScale(0, 0.03), Text = "GEAR SHOP", Parent = shop })
local closeShop = button({ Size = UDim2.fromOffset(40, 40), Position = UDim2.new(1, -50, 0, 10), Parent = shop }, "X", Color3.fromRGB(200, 40, 80))
local shopList = new("Frame", { Size = UDim2.new(0.92, 0, 0.78, 0), Position = UDim2.fromScale(0.04, 0.18), BackgroundTransparency = 1, Parent = shop }, {
	new("UIListLayout", { Padding = UDim.new(0, 10) }),
})

local shopRows = {}
local refreshShop -- defined below
for i, u in ipairs(Config.Upgrades) do
	local row = new("Frame", { Size = UDim2.new(1, 0, 0.3, -8), BackgroundColor3 = Color3.fromRGB(25, 22, 55), LayoutOrder = i, Parent = shopList }, { corner(14), stroke(Config.LaneColors[i]) })
	if hasImage(Config.Images.IconUpgrade) then
		new("ImageLabel", { Size = UDim2.fromScale(0.16, 0.9), Position = UDim2.fromScale(0.01, 0.05), BackgroundTransparency = 1, Image = Config.Images.IconUpgrade, ScaleType = Enum.ScaleType.Fit, Parent = row })
	end
	local title = label({ Size = UDim2.fromScale(0.5, 0.45), Position = UDim2.fromScale(0.19, 0.08), TextXAlignment = Enum.TextXAlignment.Left, Text = u.Name, Parent = row })
	label({ Size = UDim2.fromScale(0.5, 0.32), Position = UDim2.fromScale(0.19, 0.58), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(180, 180, 220), Font = Enum.Font.Gotham, Text = u.Desc, Parent = row })
	local buy = button({ Size = UDim2.fromScale(0.27, 0.6), Position = UDim2.fromScale(0.71, 0.2), Parent = row }, "", Config.LaneColors[4])
	buy.TextColor3 = NAVY
	shopRows[u.Key] = { Title = title, Buy = buy, Upgrade = u }
	buy.Activated:Connect(function()
		local ok, msg = remotes.BuyUpgrade:InvokeServer(u.Key)
		if ok then
			playSfx(Config.Sounds.AirHorn, 0.4)
		elseif msg then
			buy.Text = string.upper(msg)
			task.delay(1, function()
				refreshShop()
			end)
		end
	end)
end

refreshShop = function()
	for key, r in pairs(shopRows) do
		local level = myData.Upgrades[key] or 0
		r.Title.Text = ("%s  Lv.%d"):format(r.Upgrade.Name, level)
		if level >= r.Upgrade.Max then
			r.Buy.Text = "MAX"
			r.Buy.BackgroundColor3 = Color3.fromRGB(90, 90, 110)
		else
			r.Buy.Text = "$" .. abbreviate(Config.UpgradeCost(r.Upgrade, level))
			r.Buy.BackgroundColor3 = Config.LaneColors[4]
		end
	end
end

local function toggleShop()
	if shop.Visible then
		closeMenu(shop)
	else
		local first = shopRows[Config.Upgrades[1].Key]
		openMenu(shop, first and first.Buy)
	end
end
shopButton.Activated:Connect(toggleShop)
closeShop.Activated:Connect(function()
	closeMenu(shop)
end)

-- Track picker ----------------------------------------------------------
local picker = new("Frame", {
	Size = UDim2.fromScale(0.45, 0.55),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = NAVY,
	Visible = false,
	Parent = gui,
}, { corner(20), stroke(Config.LaneColors[2], 3), new("UISizeConstraint", { MaxSize = Vector2.new(520, 440) }) })
label({ Size = UDim2.new(1, 0, 0.13, 0), Position = UDim2.fromScale(0, 0.03), Text = "PICK A TRACK", Parent = picker })
local closePicker = button({ Size = UDim2.fromOffset(40, 40), Position = UDim2.new(1, -50, 0, 10), Parent = picker }, "X", Color3.fromRGB(200, 40, 80))
local pickerList = new("ScrollingFrame", {
	Size = UDim2.new(0.9, 0, 0.78, 0),
	Position = UDim2.fromScale(0.05, 0.19),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	Parent = picker,
}, {
	new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
})
closePicker.Activated:Connect(function()
	closeMenu(picker)
end)

local startSet -- forward declaration

local function refreshPicker()
	for _, c in ipairs(pickerList:GetChildren()) do
		if c:IsA("GuiButton") then
			c:Destroy()
		end
	end
	local decks = myData.Upgrades.Decks or 0
	for i, track in ipairs(Config.Tracks) do
		local unlocked = i - 1 <= decks
		local best = myData.Best[track.Id]
		local text = unlocked and ("%s  ·  %s %d BPM%s"):format(track.Name, track.Genre or "", track.BPM, best and ("  ·  Best " .. abbreviate(best)) or "")
			or ("LOCKED: %s (buy Pro Decks)"):format(track.Name)
		local b = button({ Size = UDim2.new(1, 0, 0, 52), Parent = pickerList }, text, unlocked and Config.LaneColors[(i - 1) % 4 + 1] or Color3.fromRGB(70, 70, 90))
		b.LayoutOrder = i
		if unlocked then
			b.Activated:Connect(function()
				closeMenu(picker)
				startSet(track)
			end)
		end
	end
end

remotes.OpenPicker.OnClientEvent:Connect(function()
	refreshPicker()
	closeMenu(shop)
	local first
	for _, c in ipairs(pickerList:GetChildren()) do
		if c:IsA("GuiButton") and (not first or c.LayoutOrder < first.LayoutOrder) then
			first = c
		end
	end
	openMenu(picker, first)
end)

-- Gameplay UI -----------------------------------------------------------
local stage = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = gui })

local deck = new(hasImage(Config.Images.MixerPanel) and "ImageLabel" or "Frame", {
	Size = UDim2.fromScale(0.7, 0.22),
	Position = UDim2.fromScale(0.5, 1),
	AnchorPoint = Vector2.new(0.5, 1),
	BackgroundColor3 = NAVY,
	BackgroundTransparency = hasImage(Config.Images.MixerPanel) and 1 or 0.15,
	Parent = stage,
}, { new("UISizeConstraint", { MaxSize = Vector2.new(900, 260) }) })
if deck:IsA("ImageLabel") then
	deck.Image = Config.Images.MixerPanel
	deck.ScaleType = Enum.ScaleType.Fit
else
	corner(20).Parent = deck
end

local highway = new("Frame", {
	Size = UDim2.fromScale(0.36, 0.62),
	Position = UDim2.fromScale(0.5, 0.78),
	AnchorPoint = Vector2.new(0.5, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.45,
	ClipsDescendants = true,
	Parent = stage,
}, { corner(16), stroke(Config.LaneColors[3], 2), new("UISizeConstraint", { MaxSize = Vector2.new(460, 9999) }) })

local HIT_Y = 0.88 -- where notes meet the pads, as a fraction of highway height
new("Frame", { Size = UDim2.new(1, 0, 0, 3), Position = UDim2.fromScale(0, HIT_Y), BackgroundColor3 = WHITE, BackgroundTransparency = 0.3, BorderSizePixel = 0, ZIndex = 2, Parent = highway })

local lanes, pads = {}, {}
for lane = 1, Config.Lanes do
	local x = (lane - 1) / Config.Lanes
	lanes[lane] = new("Frame", { Size = UDim2.fromScale(1 / Config.Lanes, 1), Position = UDim2.fromScale(x, 0), BackgroundColor3 = Config.LaneColors[lane], BackgroundTransparency = 0.92, BorderSizePixel = 0, Parent = highway })
	local padImage = Config.Images.Pads[lane]
	local pad = new(hasImage(padImage) and "ImageButton" or "TextButton", {
		Size = UDim2.fromScale(0.85, 0.85),
		Position = UDim2.fromScale(0.5, HIT_Y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		BackgroundTransparency = hasImage(padImage) and 1 or 0.2,
		BackgroundColor3 = Config.LaneColors[lane],
		ZIndex = 3,
		Parent = lanes[lane],
	})
	if pad:IsA("ImageButton") then
		pad.Image = padImage
	else
		corner(12).Parent = pad
		pad.Text = ""
	end
	pad.Selectable = false -- pads are hit with keys/buttons, not GUI navigation
	label({ Name = "KeyHint", Size = UDim2.fromScale(0.6, 0.45), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Text = Config.Keys[lane].Name, TextColor3 = NAVY, ZIndex = 4, Parent = pad })
	pads[lane] = pad
end

-- Hype meter
local meter = new("Frame", { Size = UDim2.fromScale(0.4, 0.06), Position = UDim2.fromScale(0.5, 0.05), AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, Parent = stage }, {
	new("UISizeConstraint", { MaxSize = Vector2.new(520, 56) }),
})
local meterFill = new("Frame", { Size = UDim2.fromScale(0, 0.5), Position = UDim2.fromScale(0.1, 0.25), BackgroundColor3 = Config.LaneColors[2], BorderSizePixel = 0, Parent = meter }, {
	corner(8),
	new("UIGradient", { Color = ColorSequence.new(Config.LaneColors[1], Config.LaneColors[2]) }),
})
if hasImage(Config.Images.HypeBar) then
	new("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = Config.Images.HypeBar, ScaleType = Enum.ScaleType.Stretch, ZIndex = 2, Parent = meter })
else
	new("Frame", { Size = UDim2.fromScale(0.82, 0.7), Position = UDim2.fromScale(0.09, 0.15), BackgroundTransparency = 1, Parent = meter }, { corner(10), stroke(Config.LaneColors[1], 3) })
end
local scoreLabel = label({ Size = UDim2.fromScale(0.3, 0.05), Position = UDim2.fromScale(0.5, 0.115), AnchorPoint = Vector2.new(0.5, 0), Text = "0 HYPE", Parent = stage })
local comboLabel = label({ Size = UDim2.fromScale(0.2, 0.06), Position = UDim2.fromScale(0.82, 0.35), AnchorPoint = Vector2.new(0.5, 0.5), Text = "", TextColor3 = Config.LaneColors[4], Parent = stage })
local judgeLabel = label({ Size = UDim2.fromScale(0.25, 0.07), Position = UDim2.fromScale(0.5, 0.4), AnchorPoint = Vector2.new(0.5, 0.5), Text = "", Parent = stage })
local quitButton = button({ Size = UDim2.fromOffset(90, 40), Position = UDim2.new(0, 16, 1, -56), Parent = stage }, "QUIT", Color3.fromRGB(200, 40, 80))

-- Results popup
local results = new("Frame", {
	Size = UDim2.fromScale(0.4, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = NAVY,
	Visible = false,
	Parent = gui,
}, { corner(20), stroke(Config.LaneColors[4], 3), new("UISizeConstraint", { MaxSize = Vector2.new(480, 400) }) })
local resultsTitle = label({ Size = UDim2.new(1, 0, 0.16, 0), Position = UDim2.fromScale(0, 0.04), Text = "SET COMPLETE", Parent = results })
local resultsBody = label({ Size = UDim2.new(0.85, 0, 0.55, 0), Position = UDim2.fromScale(0.075, 0.22), Font = Enum.Font.GothamBold, Text = "", Parent = results })
local resultsOk = button({ Size = UDim2.fromScale(0.4, 0.14), Position = UDim2.fromScale(0.5, 0.82), AnchorPoint = Vector2.new(0.5, 0), Parent = results }, "NICE!", Config.LaneColors[4])
resultsOk.TextColor3 = NAVY
resultsOk.Activated:Connect(function()
	closeMenu(results)
end)

-- Gameplay --------------------------------------------------------------
local current -- active set state

local stageMusic = workspace:WaitForChild("StageMusic")

-- The server plays the set on the shared stage music; follow it when it is really playing.
local function songTime()
	if stageMusic.IsPlaying and stageMusic.SoundId == current.Track.SoundId then
		return stageMusic.TimePosition
	end
	return os.clock() - current.StartClock
end

local function flash(text, color)
	judgeLabel.Text = text
	judgeLabel.TextColor3 = color
	judgeLabel.TextTransparency = 0
	judgeLabel.Size = UDim2.fromScale(0.3, 0.085)
	TweenService:Create(judgeLabel, TweenInfo.new(0.35), { Size = UDim2.fromScale(0.25, 0.07), TextTransparency = 0.2 }):Play()
end

local function setCombo(n)
	current.Combo = n
	comboLabel.Text = n >= 5 and ("%d COMBO\nx%.2f"):format(n, Config.ComboMult(n)) or ""
end

local function miss(note)
	note.Done = true
	if note.Gui then
		note.Gui:Destroy()
	end
	setCombo(0)
	flash("MISS", Color3.fromRGB(255, 70, 90))
	playSfx(Config.Sounds.Miss, 0.3)
end

local function pressLane(lane)
	if not current then
		return
	end
	local pad = pads[lane]
	pad.Size = UDim2.fromScale(0.75, 0.75)
	TweenService:Create(pad, TweenInfo.new(0.12), { Size = UDim2.fromScale(0.85, 0.85) }):Play()

	local t = songTime()
	local best, bestDelta
	for i = current.NextIndex, #current.Chart do
		local note = current.Chart[i]
		if note.Time - t > Config.Judgement.Good.Window then
			break
		end
		if not note.Done and note.Lane == lane then
			local delta = math.abs(note.Time - t)
			if delta <= Config.Judgement.Good.Window and (not bestDelta or delta < bestDelta) then
				best, bestDelta = note, delta
			end
		end
	end
	if not best then
		return
	end

	local judgement = bestDelta <= Config.Judgement.Perfect.Window and "Perfect" or "Good"
	best.Done = true
	if best.Gui then
		best.Gui:Destroy()
	end
	-- Earlier unhit notes are now misses (the server treats skipped notes the same way).
	for i = current.NextIndex, best.Index - 1 do
		local n = current.Chart[i]
		if not n.Done then
			miss(n)
		end
	end
	setCombo(current.Combo + 1)
	local lights = myData.Upgrades.Lights or 0
	current.Hype += math.floor(Config.Judgement[judgement].Hype * (1 + 0.25 * lights) * Config.ComboMult(current.Combo))
	scoreLabel.Text = abbreviate(current.Hype) .. " HYPE"
	flash(string.upper(judgement) .. "!", judgement == "Perfect" and Config.LaneColors[4] or Config.LaneColors[1])
	playSfx(Config.Sounds.Hit, 0.5)
	lanes[lane].BackgroundTransparency = 0.6
	TweenService:Create(lanes[lane], TweenInfo.new(0.2), { BackgroundTransparency = 0.92 }):Play()
	remotes.PadHit:FireServer(best.Index, judgement)
	if current.Combo > 0 and current.Combo % 25 == 0 then
		playSfx(Config.Sounds.AirHorn, 0.5)
	end
end

local function stopSet(completed)
	if not current then
		return
	end
	local state = current
	current = nil
	if state.Conn then
		state.Conn:Disconnect()
	end
	for _, n in ipairs(state.Chart) do
		if n.Gui then
			n.Gui:Destroy()
		end
	end
	stage.Visible = false
	hud.Visible = true
	shopButton.Visible = true
	remotes.EndSet:FireServer()
	if completed then
		playSfx(Config.Sounds.Cheer, 0.7)
	end
end

function startSet(track)
	if current then
		return
	end
	local ok, msg = remotes.StartSet:InvokeServer(track.Id)
	if not ok then
		pcall(function()
			game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Can't start set", Text = msg or "try again", Duration = 3 })
		end)
		return
	end

	current = {
		Track = track,
		Chart = Config.BuildChart(track),
		NextIndex = 1,
		Hype = 0,
		Combo = 0,
		StartClock = os.clock(),
	}
	playSfx(Config.Sounds.Scratch, 0.6)

	stage.Visible = true
	hud.Visible = false
	shopButton.Visible = false
	scoreLabel.Text = "0 HYPE"
	judgeLabel.Text = ""
	setCombo(0)

	local maxHype = 0 -- rough full-combo ceiling so the meter fills sensibly
	local lights = myData.Upgrades.Lights or 0
	for i = 1, #current.Chart do
		maxHype += Config.Judgement.Perfect.Hype * (1 + 0.25 * lights) * Config.ComboMult(i)
	end

	local state = current
	state.Conn = RunService.RenderStepped:Connect(function()
		if current ~= state then
			return
		end
		local t = songTime()
		local chart = state.Chart

		-- Spawn, move and expire notes.
		for i = state.NextIndex, #chart do
			local note = chart[i]
			local ahead = note.Time - t
			if ahead > Config.LeadTime then
				break
			end
			if not note.Done then
				if ahead < -Config.Judgement.Good.Window then
					miss(note)
				else
					if not note.Gui then
						note.Gui = new("Frame", {
							Size = UDim2.new(0.8, 0, 0.035, 0),
							AnchorPoint = Vector2.new(0.5, 0.5),
							BackgroundColor3 = Config.LaneColors[note.Lane],
							BorderSizePixel = 0,
							ZIndex = 4,
							Parent = lanes[note.Lane],
						}, { corner(8), stroke(WHITE, 1) })
					end
					note.Gui.Position = UDim2.fromScale(0.5, HIT_Y * (1 - ahead / Config.LeadTime))
				end
			end
		end
		while state.NextIndex <= #chart and chart[state.NextIndex].Done do
			state.NextIndex += 1
		end

		meterFill.Size = UDim2.fromScale(0.8 * math.clamp(state.Hype / math.max(maxHype * 0.6, 1), 0, 1), 0.5)

		-- Pulse the highway border on every beat.
		local beat = (t - state.Track.Offset) * state.Track.BPM / 60
		highway.UIStroke.Transparency = math.clamp((beat % 1) * 1.5, 0, 0.8)

		if t >= state.Track.Length then
			stopSet(true)
		end
	end)
end

quitButton.Activated:Connect(function()
	stopSet(false)
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not current then
		return
	end
	for lane, key in ipairs(Config.Keys) do
		if input.KeyCode == key or input.KeyCode == Config.GamepadKeys[lane] then
			pressLane(lane)
		end
	end
end)

-- Show D F J K or L2 L1 R1 R2 on the pads, whichever the player is using.
local gamepadLabels = { "L2", "L1", "R1", "R2" }
local function refreshKeyHints()
	local pad = usingGamepad()
	for lane, p in ipairs(pads) do
		p.KeyHint.Text = pad and gamepadLabels[lane] or Config.Keys[lane].Name
	end
end
UserInputService.LastInputTypeChanged:Connect(refreshKeyHints)
refreshKeyHints()

-- Triangle (Y) opens the shop; Circle (B) closes whichever menu is open.
ContextActionService:BindActionAtPriority("DJShop", function(_, state)
	if state ~= Enum.UserInputState.Begin or current then
		return Enum.ContextActionResult.Pass
	end
	closeMenu(picker)
	toggleShop()
	return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonY)

ContextActionService:BindActionAtPriority("DJBack", function(_, state)
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	for _, frame in ipairs({ results, picker, shop }) do
		if frame.Visible then
			closeMenu(frame)
			return Enum.ContextActionResult.Sink
		end
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
for lane, pad in ipairs(pads) do
	pad.Activated:Connect(function()
		pressLane(lane)
	end)
end

-- Server pushes ---------------------------------------------------------
remotes.ShowState.OnClientEvent:Connect(function(show)
	if current and show.DJ ~= player.UserId then
		stopSet(false) -- lost the decks mid-set
	end
end)

remotes.DataChanged.OnClientEvent:Connect(function(d)
	myData = d
	refreshHud()
	refreshShop()
end)

remotes.SetResult.OnClientEvent:Connect(function(r)
	resultsTitle.Text = r.NewBest and "NEW BEST!" or "SET COMPLETE"
	resultsBody.Text = ("%s\n\n%s Hype  →  +$%s\nPerfect %d · Good %d · Miss %d\nMax combo %d"):format(
		r.Track,
		abbreviate(r.Hype),
		abbreviate(r.Cash),
		r.Perfect,
		r.Good,
		r.Total - r.Perfect - r.Good,
		r.MaxCombo
	)
	openMenu(results, resultsOk)
end)

refreshHud()
refreshShop()
