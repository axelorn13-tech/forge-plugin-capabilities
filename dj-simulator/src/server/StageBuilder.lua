-- Builds the festival mainstage: arch, LED wall, towers, truss lights, lasers, smoke, fire, confetti.
-- Every effect fixture is tagged with CollectionService so ShowClient can animate it.
-- If Workspace already has a model named "MainStage" it is used as-is (it must contain a part named "DJDesk").
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local Stage = {}

local DARK = Color3.fromRGB(14, 12, 28)
local METAL = Color3.fromRGB(45, 45, 60)
local CYAN = Color3.fromRGB(0, 229, 255)
local MAGENTA = Color3.fromRGB(255, 43, 214)

local Z = -70 -- stage centre (the crowd stands at +Z looking toward -Z)
local TOP = 8 -- height of the stage deck

local function part(parent, name, size, cframe, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function tag(inst, name, attrs)
	CollectionService:AddTag(inst, name)
	for k, v in pairs(attrs or {}) do
		inst:SetAttribute(k, v)
	end
	return inst
end

local function attachment(parent, pos)
	local a = Instance.new("Attachment")
	a.Position = pos
	a.Parent = parent
	return a
end

local function beam(parent, a0, a1, color, w0, w1, transparency)
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Color = ColorSequence.new(color)
	b.Width0 = w0
	b.Width1 = w1
	b.LightEmission = 1
	b.Brightness = 3
	b.FaceCamera = true
	b.Segments = 1
	b.Transparency = transparency
	b.Parent = parent
	return b
end

local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	return e
end

local function setupLighting()
	Lighting.ClockTime = 0
	Lighting.Brightness = 1
	Lighting.Ambient = Color3.fromRGB(20, 16, 40)
	Lighting.OutdoorAmbient = Color3.fromRGB(40, 30, 70)
	if not Lighting:FindFirstChildOfClass("BloomEffect") then
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.7
		bloom.Size = 28
		bloom.Threshold = 0.85
		bloom.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atmo = Instance.new("Atmosphere")
		atmo.Density = 0.3
		atmo.Haze = 2
		atmo.Color = Color3.fromRGB(80, 60, 140)
		atmo.Decay = Color3.fromRGB(30, 20, 60)
		atmo.Parent = Lighting
	end
end

function Stage.Build()
	setupLighting()
	local existing = workspace:FindFirstChild("MainStage")
	if existing then
		return existing, existing:FindFirstChild("DJDesk", true)
	end

	local m = Instance.new("Model")
	m.Name = "MainStage"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- always sent to every client

	-- Crowd floor: tiles that pulse to the beat.
	local tiles = Instance.new("Model")
	tiles.Name = "Dancefloor"
	tiles.Parent = m
	local TW, TD, COLS, ROWS = 20, 16, 11, 9
	for c = 1, COLS do
		for r = 1, ROWS do
			local x = (c - (COLS + 1) / 2) * TW
			local z = -36 + (r - 0.5) * TD
			tag(part(tiles, "Tile", Vector3.new(TW - 0.4, 0.2, TD - 0.4), CFrame.new(x, 0.1, z), DARK, Enum.Material.Glass), "FloorTile", { Col = c, Row = r })
		end
	end

	-- Stage deck, front lip and crowd barrier.
	part(m, "Deck", Vector3.new(150, TOP, 52), CFrame.new(0, TOP / 2, Z), DARK)
	tag(part(m, "DeckEdge", Vector3.new(150, 0.6, 0.6), CFrame.new(0, TOP - 0.3, Z + 26.3), CYAN, Enum.Material.Neon), "EdgeLight")
	part(m, "Barrier", Vector3.new(116, 4, 1), CFrame.new(0, 2, Z + 34), METAL, Enum.Material.DiamondPlate)

	-- Stairs on both sides of the stage front.
	for _, sx in ipairs({ -67, 67 }) do
		for i = 1, TOP do
			part(m, "Step", Vector3.new(12, i, 2), CFrame.new(sx, i / 2, Z + 26 + (TOP + 1 - i) * 2 - 1), METAL, Enum.Material.DiamondPlate)
		end
	end

	-- DJ booth.
	local booth = Instance.new("Model")
	booth.Name = "DJBooth"
	booth.Parent = m
	local desk = part(booth, "DJDesk", Vector3.new(18, 4, 5), CFrame.new(0, TOP + 2, Z + 12), DARK)
	tag(part(booth, "DeskStrip", Vector3.new(18, 0.5, 0.3), desk.CFrame * CFrame.new(0, 1.2, 2.65), MAGENTA, Enum.Material.Neon), "EdgeLight")
	for _, dx in ipairs({ -5.5, 5.5 }) do
		part(booth, "Platter", Vector3.new(0.4, 4, 4), desk.CFrame * CFrame.new(dx, 2.2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	end
	part(booth, "Mixer", Vector3.new(4, 0.6, 3), desk.CFrame * CFrame.new(0, 2.3, 0), METAL, Enum.Material.Metal)
	booth.PrimaryPart = desk

	-- Giant LED wall behind the booth.
	local wall = Instance.new("Model")
	wall.Name = "LEDWall"
	wall.Parent = m
	local LC, LR, PW, PH = 16, 8, 6, 5.5
	for c = 1, LC do
		for r = 1, LR do
			local x = (c - (LC + 1) / 2) * PW
			local y = TOP + 2 + (r - 0.5) * PH
			tag(part(wall, "Panel", Vector3.new(PW - 0.3, PH - 0.3, 1), CFrame.new(x, y, Z - 20), DARK, Enum.Material.Neon), "LEDPanel", { Col = c, Row = r })
		end
	end
	part(wall, "WallBack", Vector3.new(LC * PW + 4, LR * PH + 4, 2), CFrame.new(0, TOP + 2 + LR * PH / 2, Z - 21.5), DARK)

	-- Arch gateway around the wall, with a chasing neon rim.
	local R, CY, SEG = 64, TOP + 26, 28
	local arch = Instance.new("Model")
	arch.Name = "Arch"
	arch.Parent = m
	local segLen = 2 * R * math.sin(math.pi / SEG / 2) + 0.6
	for i = 1, SEG do
		local theta = (i - 0.5) / SEG * math.pi
		local pos = Vector3.new(R * math.cos(theta), CY + R * math.sin(theta), Z - 24)
		local cf = CFrame.new(pos) * CFrame.Angles(0, 0, theta + math.pi / 2)
		part(arch, "ArchBody", Vector3.new(segLen, 7, 6), cf, METAL, Enum.Material.Metal)
		tag(part(arch, "ArchLight", Vector3.new(segLen, 1.2, 1), cf * CFrame.new(0, -3.8, 3.2), CYAN, Enum.Material.Neon), "ArchLight", { Index = i, Count = SEG })
	end
	for _, sx in ipairs({ -R, R }) do
		part(arch, "ArchLeg", Vector3.new(7, CY, 6), CFrame.new(sx, CY / 2, Z - 24), METAL, Enum.Material.Metal)
	end

	-- Stepped side towers with neon bands and fire on top.
	local fireIndex = 0
	local function fireJet(parent, cf)
		fireIndex += 1
		local nozzle = part(parent, "FireJet", Vector3.new(2, 1, 2), cf, METAL, Enum.Material.Metal)
		tag(nozzle, "FireJet", { Index = fireIndex })
		emitter(nozzle, {
			Texture = "rbxasset://textures/particles/fire_main.dds",
			EmissionDirection = Enum.NormalId.Top,
			Speed = NumberRange.new(45, 60),
			SpreadAngle = Vector2.new(6, 6),
			Lifetime = NumberRange.new(0.6, 0.9),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(0.4, 8), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(Color3.fromRGB(255, 220, 80), Color3.fromRGB(255, 60, 0)),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
			LightEmission = 1,
			Acceleration = Vector3.new(0, -12, 0),
			Rate = 60,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 140, 40)
		light.Range = 45
		light.Brightness = 0
		light.Parent = nozzle
	end

	for side = -1, 1, 2 do
		local tower = Instance.new("Model")
		tower.Name = side < 0 and "TowerLeft" or "TowerRight"
		tower.Parent = m
		local tx = side * 92
		local y = 0
		for k = 0, 5 do
			local w = 26 - 3 * k
			part(tower, "Tier", Vector3.new(w, 12, w), CFrame.new(tx, y + 6, Z - 6), DARK)
			tag(part(tower, "Band", Vector3.new(w + 0.4, 0.8, w + 0.4), CFrame.new(tx, y + 12, Z - 6), MAGENTA, Enum.Material.Neon), "TowerBand", { Tier = k })
			y += 12
		end
		fireJet(tower, CFrame.new(tx, y + 0.5, Z - 6))

		-- Speaker stacks on the deck.
		for k = 0, 2 do
			part(m, "Speaker", Vector3.new(10, 6, 7), CFrame.new(side * 62, TOP + 3 + k * 6, Z + 18), Color3.fromRGB(10, 10, 10))
		end
	end

	-- Fire jets, smoke machines, confetti cannons and lasers along the front edge.
	for i, x in ipairs({ -50, -34, -18, 18, 34, 50 }) do
		fireJet(m, CFrame.new(x, TOP + 0.5, Z + 24))
		local smoke = part(m, "SmokeMachine", Vector3.new(3, 2, 3), CFrame.lookAt(Vector3.new(x + 8, TOP + 1, Z + 23), Vector3.new(x + 8, TOP + 1, Z + 60)), METAL)
		tag(smoke, "SmokeMachine", { Index = i })
		emitter(smoke, {
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			EmissionDirection = Enum.NormalId.Front,
			Speed = NumberRange.new(6, 12),
			SpreadAngle = Vector2.new(40, 15),
			Lifetime = NumberRange.new(6, 9),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 16) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }),
			Color = ColorSequence.new(Color3.fromRGB(220, 220, 240)),
			LightInfluence = 1,
			Drag = 1,
			Acceleration = Vector3.new(0, 0.6, 0),
			Rate = 18,
		})
	end

	for i, x in ipairs({ -70, 70, -40, 40 }) do
		local cannon = part(m, "ConfettiCannon", Vector3.new(2, 3, 2), CFrame.new(x, TOP + 1.5, Z + 22) * CFrame.Angles(math.rad(-25), 0, 0), METAL, Enum.Material.Metal)
		tag(cannon, "Confetti", { Index = i })
		emitter(cannon, {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			EmissionDirection = Enum.NormalId.Top,
			Speed = NumberRange.new(60, 85),
			SpreadAngle = Vector2.new(25, 25),
			Lifetime = NumberRange.new(5, 7),
			Size = NumberSequence.new(0.8),
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, CYAN),
				ColorSequenceKeypoint.new(0.33, MAGENTA),
				ColorSequenceKeypoint.new(0.66, Color3.fromRGB(182, 255, 59)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 210, 0)),
			}),
			LightEmission = 0.6,
			Acceleration = Vector3.new(0, -10, 0),
			Drag = 1.2,
			RotSpeed = NumberRange.new(-300, 300),
			Rotation = NumberRange.new(0, 360),
		})
	end

	for i = 1, 8 do
		local x = -56 + (i - 1) * 16
		local pos = Vector3.new(x, TOP + 0.6, Z + 25)
		local emitterPart = part(m, "Laser", Vector3.new(1.4, 1, 1.4), CFrame.lookAt(pos, pos + Vector3.new(0, 0.35, 1)), METAL, Enum.Material.Metal)
		tag(emitterPart, "Laser", { Index = i })
		beam(emitterPart, attachment(emitterPart, Vector3.zero), attachment(emitterPart, Vector3.new(0, 0, -260)), Color3.fromRGB(182, 255, 59), 0.25, 0.6, NumberSequence.new(0.1, 0.7))
	end

	-- Overhead truss with moving-head lights.
	part(m, "Truss", Vector3.new(130, 2, 2), CFrame.new(0, TOP + 52, Z + 6), METAL, Enum.Material.DiamondPlate)
	for i = 1, 12 do
		local x = -60 + (i - 1) * (120 / 11)
		local head = part(m, "MovingHead", Vector3.new(2, 3, 2), CFrame.new(x, TOP + 49.5, Z + 6), Color3.fromRGB(20, 20, 20), Enum.Material.Metal)
		tag(head, "MovingHead", { Index = i })
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Angle = 25
		spot.Range = 60
		spot.Brightness = 4
		spot.Color = CYAN
		spot.Parent = head
		beam(head, attachment(head, Vector3.new(0, -1.5, 0)), attachment(head, Vector3.new(0, -150, 0)), CYAN, 1.2, 14, NumberSequence.new(0.55, 1))
	end

	m.Parent = workspace
	return m, desk
end

return Stage
