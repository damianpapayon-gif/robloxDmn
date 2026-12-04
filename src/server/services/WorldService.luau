--!strict
-- Mundo lineal: las zonas se suceden en línea recta y cada muro de cañón tapa
-- la zona siguiente. Todo se genera por código; la economía vive en EconomyService.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local FxService = require(script.Parent.FxService)

local log = Logger.new("WorldService")

local WorldService = {
	name = "WorldService",
}

--- Se rellena en start(); los pads lo usan para abrir el menú de atajos.
local openShortcutsEvent: RemoteEvent? = nil

local ZONE_COUNT = #Config.Zones
local CELL_DEPTH = 140
local ZONE_WIDTH = 140
local ZONE_DEPTH = 132
local FLOOR_TOP = 0.6
local SIDE_WALL_HEIGHT = 34
local SIDE_WALL_THICKNESS = 8
local WALL_HEIGHT = 40
local WALL_THICKNESS = 16
local WALL_WIDTH = 168
local GATE_WIDTH = 14
local GATE_HEIGHT = 16
-- El campamento de tiendas es una celda más, detrás de la Cantera (zona 1).
-- La Cantera sigue centrada en z=0 y el campamento queda en z=+CELL_DEPTH.
local SHOP_CENTER_Z = CELL_DEPTH
local FIRST_WALL_Z = SHOP_CENTER_Z + CELL_DEPTH / 2

type Theme = {
	Accent: Color3,
	Floor: Color3,
	FloorMaterial: Enum.Material,
	Wall: Color3,
	WallMaterial: Enum.Material,
	OreMaterial: Enum.Material,
}

local THEMES: { Theme } = {
	{
		Accent = Color3.fromRGB(150, 170, 140),
		Floor = Color3.fromRGB(86, 122, 82),
		FloorMaterial = Enum.Material.Grass,
		Wall = Color3.fromRGB(112, 116, 102),
		WallMaterial = Enum.Material.Rock,
		OreMaterial = Enum.Material.Slate,
	},
	{
		Accent = Color3.fromRGB(175, 135, 100),
		Floor = Color3.fromRGB(82, 68, 60),
		FloorMaterial = Enum.Material.Rock,
		Wall = Color3.fromRGB(92, 78, 68),
		WallMaterial = Enum.Material.Rock,
		OreMaterial = Enum.Material.Rock,
	},
	{
		Accent = Color3.fromRGB(235, 95, 45),
		Floor = Color3.fromRGB(58, 48, 48),
		FloorMaterial = Enum.Material.Basalt,
		Wall = Color3.fromRGB(76, 52, 48),
		WallMaterial = Enum.Material.Basalt,
		OreMaterial = Enum.Material.Basalt,
	},
	{
		Accent = Color3.fromRGB(95, 210, 235),
		Floor = Color3.fromRGB(150, 210, 230),
		FloorMaterial = Enum.Material.Ice,
		Wall = Color3.fromRGB(120, 180, 200),
		WallMaterial = Enum.Material.Ice,
		OreMaterial = Enum.Material.Ice,
	},
	{
		Accent = Color3.fromRGB(145, 90, 210),
		Floor = Color3.fromRGB(48, 38, 62),
		FloorMaterial = Enum.Material.Slate,
		Wall = Color3.fromRGB(70, 55, 90),
		WallMaterial = Enum.Material.Slate,
		OreMaterial = Enum.Material.Slate,
	},
	{
		Accent = Color3.fromRGB(125, 175, 255),
		Floor = Color3.fromRGB(55, 65, 105),
		FloorMaterial = Enum.Material.Foil,
		Wall = Color3.fromRGB(75, 90, 140),
		WallMaterial = Enum.Material.Metal,
		OreMaterial = Enum.Material.Granite,
	},
}

-- Tema del campamento de tiendas: piedra cálida, distinto de las zonas mineras.
local SHOP_THEME: Theme = {
	Accent = Color3.fromRGB(240, 195, 110),
	Floor = Color3.fromRGB(88, 82, 76),
	FloorMaterial = Enum.Material.Cobblestone,
	Wall = Color3.fromRGB(104, 96, 86),
	WallMaterial = Enum.Material.Rock,
	OreMaterial = Enum.Material.Rock,
}

local function zoneCenterZ(zoneIndex: number): number
	return -(zoneIndex - 1) * CELL_DEPTH
end

--- Entrada de una zona: justo después de la compuerta que la conecta con la anterior.
local function zoneArrival(zoneIndex: number): Vector3
	return Vector3.new(0, 3, zoneCenterZ(zoneIndex) + CELL_DEPTH / 2 - 14)
end

local SPAWN_POSITION = Vector3.new(0, 3, SHOP_CENTER_Z + 45)
local LAST_WALL_Z = zoneCenterZ(ZONE_COUNT) - CELL_DEPTH / 2

local function createPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	if shape then
		part.Shape = shape
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function createPartAt(
	parent: Instance,
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	return createPart(parent, name, size, CFrame.new(position), color, material, shape)
end

local function teleportPlayer(player: Player, position: Vector3)
	local character = player.Character
	if not character then
		return
	end
	character:PivotTo(CFrame.new(position))
end

--- Zona desbloqueada para ese jugador (la Cantera es gratis y siempre lo está).
local function isZoneUnlockedFor(player: Player, zoneIndex: number): boolean
	local data = DataService.getData(player)
	return data ~= nil and table.find(data.unlockedZones, zoneIndex) ~= nil
end

local function createLabel(parent: Instance, text: string, offsetY: number): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = UDim2.fromOffset(260, 56)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 160
	billboard.Parent = parent

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = billboard

	return billboard
end

local function createPrompt(
	parent: Instance,
	actionText: string,
	objectText: string,
	holdDuration: number,
	maxDistance: number?
): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = holdDuration
	prompt.MaxActivationDistance = maxDistance or 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

local function addLight(parent: BasePart, color: Color3, brightness: number, range: number)
	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Parent = parent
end

local function addSparkles(parent: BasePart, color: Color3, rate: number)
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "Sparkles"
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Rate = rate
	sparkles.Lifetime = NumberRange.new(0.5, 1.1)
	sparkles.Speed = NumberRange.new(1, 3)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Color = ColorSequence.new(color)
	sparkles.Size = NumberSequence.new(0.55)
	sparkles.Transparency = NumberSequence.new(0.2)
	sparkles.LightEmission = 0.7
	sparkles.Parent = parent
end

local function addSmoke(parent: BasePart, color: Color3)
	local smoke = Instance.new("Smoke")
	smoke.Color = color
	smoke.Opacity = 0.22
	smoke.RiseVelocity = 3
	smoke.Size = 5
	smoke.Parent = parent
end

local function createTree(parent: Instance, position: Vector3, scale: number, leafColor: Color3)
	createPartAt(
		parent,
		"TreeTrunk",
		Vector3.new(1.6 * scale, 9 * scale, 1.6 * scale),
		position + Vector3.new(0, 4.5 * scale, 0),
		Color3.fromRGB(92, 64, 42),
		Enum.Material.Wood
	)

	for index = 1, 3 do
		local angle = index * 2.1
		local offset =
			Vector3.new(math.cos(angle) * 2.6 * scale, (7 + index * 1.4) * scale, math.sin(angle) * 2.6 * scale)
		local leaf = createPart(
			parent,
			"Leaves",
			Vector3.new(5.8 * scale, 5.8 * scale, 5.8 * scale),
			CFrame.new(position + offset),
			leafColor,
			Enum.Material.LeafyGrass,
			Enum.PartType.Ball
		)
		leaf.CanCollide = false
	end
end

local function createRock(
	parent: Instance,
	position: Vector3,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	return createPart(
		parent,
		"Rock",
		size,
		CFrame.new(position) * CFrame.Angles(math.rad(18), math.rad(35), math.rad(12)),
		color,
		material or Enum.Material.Rock
	)
end

local function createCrystal(
	parent: Instance,
	position: Vector3,
	height: number,
	color: Color3,
	yaw: number,
	tilt: number
): Part
	local crystal = createPart(
		parent,
		"Crystal",
		Vector3.new(2.2, height, 2.2),
		CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(math.rad(tilt), math.rad(yaw), 0),
		color,
		Enum.Material.Neon
	)
	crystal.Transparency = 0.1
	crystal.CanCollide = false
	addSparkles(crystal, color, 1.2)
	return crystal
end

local function createLamp(parent: Instance, position: Vector3)
	local pole = createPartAt(
		parent,
		"LampPole",
		Vector3.new(0.45, 10, 0.45),
		position + Vector3.new(0, 5, 0),
		Color3.fromRGB(55, 58, 68),
		Enum.Material.Metal
	)
	pole.CanCollide = false

	local lamp = createPartAt(
		parent,
		"Lamp",
		Vector3.new(1.8, 1.8, 1.8),
		position + Vector3.new(0, 10.4, 0),
		Color3.fromRGB(255, 210, 130),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	lamp.CanCollide = false
	addLight(lamp, Color3.fromRGB(255, 205, 120), 1.4, 20)
end

local function createLavaPool(parent: Instance, position: Vector3, radius: number)
	local pool = createPart(
		parent,
		"LavaPool",
		Vector3.new(0.25, radius * 2, radius * 2),
		CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(255, 95, 25),
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	pool.CanCollide = false
	pool.Transparency = 0.05
	addLight(pool, Color3.fromRGB(255, 110, 40), 1.8, radius * 2.6)
	addSmoke(pool, Color3.fromRGB(80, 80, 85))
end

local function createOrb(parent: Instance, position: Vector3, size: number, color: Color3, withLight: boolean)
	local orb = createPart(
		parent,
		"Orb",
		Vector3.new(size, size, size),
		CFrame.new(position),
		color,
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	orb.CanCollide = false
	orb.Transparency = 0.05
	addSparkles(orb, color, 2)
	if withLight then
		addLight(orb, color, 1.2, 16)
	end
end

type KioskDef = {
	Label: string,
	Color: Color3,
	ActionText: string,
	OnTriggered: (Player) -> (),
}

local function createKiosk(
	parent: Instance,
	position: Vector3,
	target: Vector3,
	color: Color3,
	label: string,
	actionText: string,
	onTriggered: (Player) -> ()
): Part
	local base =
		CFrame.lookAt(Vector3.new(position.X, FLOOR_TOP, position.Z), Vector3.new(target.X, FLOOR_TOP, target.Z))
	local pad = createPart(
		parent,
		`Kiosk_{label}`,
		Vector3.new(8, 0.35, 8),
		base * CFrame.new(0, 0.175, 0),
		color,
		Enum.Material.SmoothPlastic
	)
	local prompt = createPrompt(pad, actionText, label, 0)
	prompt.Triggered:Connect(onTriggered)

	local dark = color:Lerp(Color3.new(0, 0, 0), 0.55)
	createPart(
		parent,
		"KioskCounter",
		Vector3.new(8.5, 2.8, 1.2),
		base * CFrame.new(0, 1.4, 3.5),
		dark,
		Enum.Material.WoodPlanks
	)

	for index = -1, 1, 2 do
		createPart(
			parent,
			"KioskPost",
			Vector3.new(0.7, 6, 0.7),
			base * CFrame.new(index * 3.9, 3, 3.5),
			dark,
			Enum.Material.Metal
		)
	end

	local roof = createPart(
		parent,
		"KioskRoof",
		Vector3.new(9.5, 0.5, 5.2),
		base * CFrame.new(0, 6.1, 3.5),
		color,
		Enum.Material.SmoothPlastic
	)
	addLight(roof, color, 0.7, 12)

	local sign = createPart(
		parent,
		"KioskSign",
		Vector3.new(6.8, 1.4, 0.25),
		base * CFrame.new(0, 4.8, 4.05),
		Color3.fromRGB(24, 26, 34),
		Enum.Material.SmoothPlastic
	)
	sign.CanCollide = false
	createLabel(sign, label, 0)

	local gem = createPart(
		parent,
		"KioskGem",
		Vector3.new(1.5, 1.5, 1.5),
		base * CFrame.new(0, 3.2, 3.5),
		color,
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	gem.CanCollide = false
	addSparkles(gem, color, 1.5)

	local strip = createPart(
		parent,
		"KioskStrip",
		Vector3.new(7.4, 0.08, 0.3),
		base * CFrame.new(0, 0.37, -3.85),
		color,
		Enum.Material.Neon
	)
	strip.CanCollide = false

	return pad
end

local function createServicePad(
	parent: Instance,
	position: Vector3,
	color: Color3,
	label: string,
	actionText: string,
	holdDuration: number,
	onTriggered: (Player) -> ()
)
	local pad = createPartAt(
		parent,
		`Pad_{label}`,
		Vector3.new(9, 0.35, 9),
		Vector3.new(position.X, FLOOR_TOP + 0.175, position.Z),
		color,
		Enum.Material.SmoothPlastic
	)
	createLabel(pad, label, 3.2)
	local prompt = createPrompt(pad, actionText, label, holdDuration, 10)
	prompt.Triggered:Connect(onTriggered)
end

type OreState = {
	model: Model,
	core: Part,
	color: Color3,
	zoneIndex: number,
	health: number,
	maxHealth: number,
	active: boolean,
	detectors: { ClickDetector },
	fill: Frame,
	label: TextLabel,
	billboard: BillboardGui,
}

local ores: { [number]: OreState } = {}
local lastSwing: { [Player]: number } = {}
local lastGateBlocked: { [Player]: number } = {}
local lastTravel: { [Player]: number } = {}

local function createOreBar(core: Part, health: number): (BillboardGui, Frame, TextLabel)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	billboard.Size = UDim2.fromOffset(96, 40)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 2.9, 0)
	-- Sin AlwaysOnTop: las barras no deben verse a través de los muros.
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 60
	billboard.Parent = core

	local label = Instance.new("TextLabel")
	label.Name = "Amount"
	label.Size = UDim2.new(1, 0, 0, 16)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = `{health}/{health}`
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.25
	label.TextScaled = true
	label.Parent = billboard

	local back = Instance.new("Frame")
	back.Name = "Back"
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.fromScale(0.5, 1)
	back.Size = UDim2.new(0.86, 0, 0, 9)
	back.BackgroundColor3 = Color3.fromRGB(24, 26, 34)
	back.BackgroundTransparency = 0.15
	back.BorderSizePixel = 0
	back.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(120, 220, 130)
	fill.BorderSizePixel = 0
	fill.Parent = back

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	return billboard, fill, label
end

local function updateOreBar(state: OreState)
	local ratio = if state.maxHealth > 0 then state.health / state.maxHealth else 0
	state.fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
	state.fill.BackgroundColor3 = Color3.fromRGB(230, 120, 90):Lerp(Color3.fromRGB(120, 220, 130), ratio)
	state.label.Text = `{state.health}/{state.maxHealth}`
end

local function setOreHidden(state: OreState, hidden: boolean)
	for _, child in state.model:GetChildren() do
		if child:IsA("BasePart") then
			child.Transparency = if hidden then 1 else if child.Name == "Core" then 0 else 0.15
		end
	end
	state.billboard.Enabled = not hidden
	for _, detector in state.detectors do
		detector.MaxActivationDistance = if hidden then 0 else Config.Mining.MaxDistance
	end
end

local function breakOre(state: OreState, player: Player)
	local pickaxe = EconomyService.pickaxeFor(player)
	if not pickaxe then
		return
	end

	local previous = lastSwing[player]
	local now = os.clock()
	if previous and now - previous < pickaxe.Cooldown * 0.85 then
		return
	end
	lastSwing[player] = now

	local canMine, reason = EconomyService.canMine(player, state.zoneIndex)
	if not canMine then
		if reason then
			EconomyService.notify(player, reason)
		end
		return
	end

	state.health = math.max(state.health - pickaxe.Damage, 0)
	updateOreBar(state)

	FxService.burst(state.core.Position, state.color, 8)
	FxService.playSound(state.core.Position, Config.Fx.Sounds.Mine, 0.25)

	if state.health > 0 or not state.active then
		return
	end

	if not EconomyService.addOre(player, state.zoneIndex, 1) then
		state.health = 1
		updateOreBar(state)
		return
	end

	state.active = false
	setOreHidden(state, true)
	FxService.burst(state.core.Position, state.color, 20)
	FxService.playSound(state.core.Position, Config.Fx.Sounds.Sell, 0.25)

	task.delay(Config.Economy.OreRespawnSeconds, function()
		if not state.model.Parent then
			return
		end
		state.health = state.maxHealth
		state.active = true
		updateOreBar(state)
		setOreHidden(state, false)
	end)
end

local function createOre(parent: Instance, zoneIndex: number, oreIndex: number, position: Vector3)
	local zone = Config.Zones[zoneIndex]
	if not zone then
		return
	end

	local theme = THEMES[zoneIndex] or THEMES[1]
	local color = theme.Accent

	local model = Instance.new("Model")
	model.Name = `Ore{zoneIndex}_{oreIndex}`
	model.Parent = parent

	local corePosition = Vector3.new(position.X, 2.2, position.Z)
	local core = createPart(model, "Core", Vector3.new(3, 3, 3), CFrame.new(corePosition), color, theme.OreMaterial)
	core.CanCollide = false
	model.PrimaryPart = core

	for index = 1, 3 do
		local offset = Vector3.new(math.cos(index * 2.1) * 1.7, 0.55 + index * 0.35, math.sin(index * 2.1) * 1.7)
		local shard = createPart(
			model,
			`Shard{index}`,
			Vector3.new(1, 2.6, 1),
			CFrame.new(corePosition + offset) * CFrame.Angles(math.rad(20 * index), math.rad(35 * index), math.rad(15)),
			color,
			Enum.Material.Neon
		)
		shard.CanCollide = false
		shard.Transparency = 0.15
	end

	local billboard, fill, label = createOreBar(core, zone.Health)
	local state: OreState = {
		model = model,
		core = core,
		color = color,
		zoneIndex = zoneIndex,
		health = zone.Health,
		maxHealth = zone.Health,
		active = true,
		detectors = {},
		fill = fill,
		label = label,
		billboard = billboard,
	}
	ores[zoneIndex * 1000 + oreIndex] = state
	updateOreBar(state)

	-- Un ClickDetector por pieza: se puede golpear el núcleo o cualquier cristal.
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			local detector = Instance.new("ClickDetector")
			detector.Name = "MineClick"
			detector.MaxActivationDistance = Config.Mining.MaxDistance
			detector.Parent = child
			detector.MouseClick:Connect(function(player: Player)
				breakOre(state, player)
			end)
			table.insert(state.detectors, detector)
		end
	end
end

local function createGate(parent: Instance, zoneIndex: number)
	local nextZone = Config.Zones[zoneIndex]
	if not nextZone then
		return
	end

	local previousTheme = if zoneIndex == 1 then SHOP_THEME else THEMES[zoneIndex - 1] or THEMES[1]
	local nextTheme = THEMES[zoneIndex] or THEMES[1]
	local boundary = zoneCenterZ(zoneIndex) + CELL_DEPTH / 2
	local sideWidth = (WALL_WIDTH - GATE_WIDTH) / 2
	local gateTop = FLOOR_TOP + GATE_HEIGHT

	for side = -1, 1, 2 do
		createPartAt(
			parent,
			`GateWall{zoneIndex}`,
			Vector3.new(sideWidth, WALL_HEIGHT, WALL_THICKNESS),
			Vector3.new(side * (GATE_WIDTH / 2 + sideWidth / 2), WALL_HEIGHT / 2, boundary),
			previousTheme.Wall,
			previousTheme.WallMaterial
		)
	end

	createPartAt(
		parent,
		`GateLintel{zoneIndex}`,
		Vector3.new(GATE_WIDTH, WALL_HEIGHT - gateTop, WALL_THICKNESS),
		Vector3.new(0, (gateTop + WALL_HEIGHT) / 2, boundary),
		previousTheme.Wall,
		previousTheme.WallMaterial
	)

	createPartAt(
		parent,
		"GatePath",
		Vector3.new(12, 0.12, WALL_THICKNESS + 8),
		Vector3.new(0, 0.66, boundary),
		Color3.fromRGB(126, 120, 110),
		Enum.Material.Cobblestone
	)

	local barrier = createPart(
		parent,
		`GateBarrier{zoneIndex}`,
		Vector3.new(GATE_WIDTH, GATE_HEIGHT, 0.5),
		CFrame.new(0, FLOOR_TOP + GATE_HEIGHT / 2, boundary + WALL_THICKNESS / 2 - 0.25),
		nextTheme.Accent,
		Enum.Material.Neon
	)
	barrier.Transparency = 0
	-- La compuerta se cruza caminando: la cortina es solo visual y la zona se
	-- valida justo al otro lado con un pasillo de comprobación invisible.
	barrier.CanCollide = false
	addLight(barrier, nextTheme.Accent, 1.6, 22)
	addSparkles(barrier, nextTheme.Accent, 6)

	local check = createPartAt(
		parent,
		`GateCheck{zoneIndex}`,
		Vector3.new(GATE_WIDTH, GATE_HEIGHT, 2),
		Vector3.new(0, FLOOR_TOP + GATE_HEIGHT / 2, boundary - WALL_THICKNESS / 2 - 1),
		nextTheme.Accent,
		Enum.Material.SmoothPlastic
	)
	check.Transparency = 1
	check.CanCollide = false
	check.CanTouch = true
	check.Touched:Connect(function(hit: BasePart)
		local character = hit:FindFirstAncestorOfClass("Model")
		if not character or not character:IsA("Model") then
			return
		end

		local player = Players:GetPlayerFromCharacter(character)
		if not player or isZoneUnlockedFor(player, zoneIndex) then
			return
		end

		local now = os.clock()
		local previous = lastGateBlocked[player]
		if previous and now - previous < 1.5 then
			return
		end
		lastGateBlocked[player] = now

		local cost = if nextZone.UnlockCost <= 0 then "gratis" else `por {nextZone.UnlockCost} $`
		EconomyService.notify(player, `{nextZone.Name} está bloqueada · desbloquéala en la compuerta ({cost})`)
		teleportPlayer(player, Vector3.new(0, 3, boundary + 22))
	end)

	local frameZ = boundary + WALL_THICKNESS / 2 + 0.35
	for side = -1, 1, 2 do
		createPartAt(
			parent,
			"GateFrame",
			Vector3.new(1.2, GATE_HEIGHT, 0.6),
			Vector3.new(side * (GATE_WIDTH / 2 + 0.6), FLOOR_TOP + GATE_HEIGHT / 2, frameZ),
			nextTheme.Accent,
			Enum.Material.Neon
		)
	end
	createPartAt(
		parent,
		"GateFrame",
		Vector3.new(GATE_WIDTH + 2.4, 1.2, 0.6),
		Vector3.new(0, gateTop + 0.6, frameZ),
		nextTheme.Accent,
		Enum.Material.Neon
	)

	local costText = if nextZone.UnlockCost <= 0 then "Gratis" else `Desbloquear: ${nextZone.UnlockCost}`
	local sign = createPartAt(
		parent,
		`GateSign{zoneIndex}`,
		Vector3.new(18, 2.6, 0.4),
		Vector3.new(0, 22, frameZ + 0.3),
		Color3.fromRGB(22, 24, 32),
		Enum.Material.SmoothPlastic
	)
	sign.CanCollide = false
	createLabel(sign, `{nextZone.Name} · {costText}`, 0)

	local pad = createPartAt(
		parent,
		`GatePad{zoneIndex}`,
		Vector3.new(10, 0.35, 10),
		Vector3.new(0, FLOOR_TOP + 0.175, boundary + 22),
		nextTheme.Accent,
		Enum.Material.SmoothPlastic
	)
	local padLabel = if nextZone.UnlockCost <= 0 then "ENTRAR" else "DESBLOQUEAR"
	createLabel(pad, padLabel, 3.2)
	local prompt = createPrompt(pad, padLabel, `{nextZone.Name} · {costText}`, 0.4, 10)
	prompt.Triggered:Connect(function(player: Player)
		local wasUnlocked = isZoneUnlockedFor(player, zoneIndex)
		if EconomyService.enterZone(player, zoneIndex) and wasUnlocked then
			EconomyService.notify(player, `{nextZone.Name} ya está abierta · cruza caminando`)
		end
	end)

	for index = 1, 3 do
		local x = -52 + (index - 1) * 52
		createRock(
			parent,
			Vector3.new(x, WALL_HEIGHT + 1, boundary),
			Vector3.new(14, 9, 14),
			previousTheme.Wall,
			previousTheme.WallMaterial
		)
	end
end

local function createSolidWall(parent: Instance, z: number, namePrefix: string, color: Color3, material: Enum.Material)
	createPartAt(
		parent,
		`{namePrefix}Wall`,
		Vector3.new(WALL_WIDTH, WALL_HEIGHT, WALL_THICKNESS),
		Vector3.new(0, WALL_HEIGHT / 2, z),
		color,
		material
	)
	for index = 1, 3 do
		local x = -56 + (index - 1) * 56
		createRock(parent, Vector3.new(x, WALL_HEIGHT + 1, z), Vector3.new(16, 11, 14), color, material)
	end
end

local function createSideWalls(parent: Instance, zoneIndex: number, centerZ: number)
	local theme = THEMES[zoneIndex] or THEMES[1]

	for side = -1, 1, 2 do
		createPartAt(
			parent,
			`SideWall{zoneIndex}`,
			Vector3.new(SIDE_WALL_THICKNESS, SIDE_WALL_HEIGHT, CELL_DEPTH),
			Vector3.new(side * ZONE_WIDTH / 2, SIDE_WALL_HEIGHT / 2, centerZ),
			theme.Wall,
			theme.WallMaterial
		)

		for index = 1, 3 do
			local zOffset = -46 + (index - 1) * 46
			createRock(
				parent,
				Vector3.new(side * (ZONE_WIDTH / 2 + 2), SIDE_WALL_HEIGHT, centerZ + zOffset),
				Vector3.new(12, 10, 12),
				theme.Wall,
				theme.WallMaterial
			)
		end
	end
end

local function decorateZone(parent: Instance, zoneIndex: number, centerZ: number)
	local theme = THEMES[zoneIndex] or THEMES[1]
	local function at(x: number, y: number, z: number): Vector3
		return Vector3.new(x, y, centerZ + z)
	end

	if zoneIndex == 1 then
		createTree(parent, at(-58, 0, 22), 1.1, Color3.fromRGB(68, 140, 70))
		createTree(parent, at(-58, 0, -32), 0.9, Color3.fromRGB(78, 150, 78))
		createTree(parent, at(56, 0, -58), 1.0, Color3.fromRGB(72, 145, 74))
		createRock(parent, at(-54, 1.2, 56), Vector3.new(8, 2.6, 6), Color3.fromRGB(108, 104, 92), Enum.Material.Rock)
		createRock(parent, at(50, 1.2, -58), Vector3.new(7, 2.4, 5), Color3.fromRGB(118, 112, 98), Enum.Material.Rock)
	elseif zoneIndex == 2 then
		local rockColor = Color3.fromRGB(88, 76, 68)
		createRock(parent, at(-58, 7, 32), Vector3.new(5, 14, 5), rockColor, Enum.Material.Rock)
		createRock(parent, at(58, 6, -34), Vector3.new(4, 12, 4), rockColor, Enum.Material.Rock)
		createRock(parent, at(-56, 4, -36), Vector3.new(6, 8, 6), rockColor, Enum.Material.Rock)
		createRock(parent, at(56, 3, 36), Vector3.new(7, 6, 5), rockColor, Enum.Material.Rock)
		createRock(parent, at(-52, 1.2, 54), Vector3.new(9, 2.4, 6), rockColor, Enum.Material.Rock)
	elseif zoneIndex == 3 then
		createLavaPool(parent, at(-58, 0.72, 28), 7)
		createLavaPool(parent, at(58, 0.72, -28), 6)
		createRock(parent, at(-58, 3, -38), Vector3.new(6, 6, 6), Color3.fromRGB(45, 40, 40), Enum.Material.Basalt)
		createRock(parent, at(58, 4, 38), Vector3.new(5, 8, 5), Color3.fromRGB(45, 40, 40), Enum.Material.Basalt)
		createRock(parent, at(-46, 1.4, 54), Vector3.new(9, 2.8, 6), Color3.fromRGB(54, 46, 44), Enum.Material.Basalt)
	elseif zoneIndex == 4 then
		createCrystal(parent, at(-58, 0, 32), 14, Color3.fromRGB(130, 230, 255), 10, 6)
		createCrystal(parent, at(-56, 0, -30), 9, Color3.fromRGB(180, 245, 255), 45, -8)
		createCrystal(parent, at(58, 0, 30), 16, Color3.fromRGB(110, 215, 255), 80, 5)
		createCrystal(parent, at(56, 0, -34), 10, Color3.fromRGB(160, 240, 255), 130, -6)
		createRock(parent, at(-42, 1, 54), Vector3.new(8, 2, 5), Color3.fromRGB(140, 205, 225), Enum.Material.Ice)
	elseif zoneIndex == 5 then
		createCrystal(parent, at(-58, 0, 30), 13, Color3.fromRGB(190, 120, 255), 15, 8)
		createCrystal(parent, at(58, 0, -30), 15, Color3.fromRGB(160, 100, 255), 85, -7)
		createCrystal(parent, at(-56, 0, -32), 9, Color3.fromRGB(210, 140, 255), 140, 5)
		for _, offset in
			{
				Vector3.new(-54, 9, 30),
				Vector3.new(54, 12, -30),
				Vector3.new(-54, 7, -30),
				Vector3.new(54, 10, 30),
			}
		do
			local rock = createPart(
				parent,
				"FloatingRock",
				Vector3.new(8, 5, 8),
				CFrame.new(at(offset.X, offset.Y, offset.Z)) * CFrame.Angles(math.rad(20), math.rad(45), math.rad(10)),
				Color3.fromRGB(62, 48, 82),
				Enum.Material.Slate
			)
			rock.CanCollide = false
			addSparkles(rock, Color3.fromRGB(180, 120, 255), 1.5)
		end
	elseif zoneIndex == 6 then
		createOrb(parent, at(-56, 9, 30), 5, Color3.fromRGB(120, 190, 255), true)
		createOrb(parent, at(56, 12, -28), 4, Color3.fromRGB(190, 160, 255), false)
		createOrb(parent, at(-56, 7, -30), 3.5, Color3.fromRGB(140, 220, 255), false)
		createOrb(parent, at(56, 9, 30), 5.5, Color3.fromRGB(110, 170, 255), true)
		createCrystal(parent, at(-42, 0, -54), 10, Color3.fromRGB(150, 210, 255), 30, 4)
		createCrystal(parent, at(42, 0, 54), 8, Color3.fromRGB(180, 230, 255), 100, -5)
	end

	createLamp(parent, at(-11, FLOOR_TOP, 22))
	createLamp(parent, at(11, FLOOR_TOP, -22))

	local wallX = ZONE_WIDTH / 2 + 2
	for index = 1, 2 do
		local zOffset = -42 + (index - 1) * 84
		createRock(
			parent,
			at(-wallX, SIDE_WALL_HEIGHT, zOffset),
			Vector3.new(12, 10, 12),
			theme.Wall,
			theme.WallMaterial
		)
		createRock(
			parent,
			at(wallX, SIDE_WALL_HEIGHT, zOffset),
			Vector3.new(12, 10, 12),
			theme.Wall,
			theme.WallMaterial
		)
	end
end

local function createZoneSign(parent: Instance, zoneIndex: number, centerZ: number)
	local zone = Config.Zones[zoneIndex]
	if not zone then
		return
	end

	local signPosition = Vector3.new(24, 4, centerZ + 38)
	createPartAt(
		parent,
		`Zone{zoneIndex}SignPost`,
		Vector3.new(0.5, 4, 0.5),
		Vector3.new(signPosition.X, 2, signPosition.Z),
		Color3.fromRGB(48, 50, 60),
		Enum.Material.Metal
	)
	local sign = createPartAt(
		parent,
		`Zone{zoneIndex}Sign`,
		Vector3.new(12, 2.5, 0.4),
		signPosition,
		Color3.fromRGB(24, 26, 34),
		Enum.Material.SmoothPlastic
	)
	sign.CanCollide = false
	createLabel(sign, `ZONA {zoneIndex} · {zone.Name} · ${zone.OreValue}/mineral`, 0)
end

local function createRebirthMonument(parent: Instance, centerZ: number)
	local platform = createPartAt(
		parent,
		"RebirthPlatform",
		Vector3.new(12, 1, 12),
		Vector3.new(-48, FLOOR_TOP + 0.5, centerZ + 42),
		Color3.fromRGB(82, 60, 105),
		Enum.Material.Slate
	)
	createPartAt(
		parent,
		"RebirthPedestal",
		Vector3.new(5, 4, 5),
		Vector3.new(-48, FLOOR_TOP + 3, centerZ + 42),
		Color3.fromRGB(120, 100, 150),
		Enum.Material.Marble
	)
	local core = createPart(
		parent,
		"RebirthCore",
		Vector3.new(4, 4, 4),
		CFrame.new(-48, FLOOR_TOP + 8, centerZ + 42),
		Color3.fromRGB(200, 130, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	core.CanCollide = false
	addLight(core, Color3.fromRGB(200, 130, 255), 2.2, 26)
	addSparkles(core, Color3.fromRGB(220, 160, 255), 8)
	createLabel(core, "RENACER", 0)

	local prompt = createPrompt(platform, "Renacer", "Monumento", 0.8, 10)
	prompt.Triggered:Connect(function(player: Player)
		if EconomyService.rebirth(player) then
			FxService.burst(core.Position, Color3.fromRGB(200, 130, 255), 30)
			FxService.playSound(core.Position, Config.Fx.Sounds.Upgrade, 0.4)
		end
	end)
end

local function buildShopPlatform(parent: Instance, centerZ: number)
	createPartAt(
		parent,
		"ShopBase",
		Vector3.new(ZONE_WIDTH + 12, 0.5, ZONE_DEPTH + 8),
		Vector3.new(0, 0.1, centerZ),
		Color3.fromRGB(54, 56, 64),
		Enum.Material.Ground
	)
	createPartAt(
		parent,
		"ShopFloor",
		Vector3.new(ZONE_WIDTH, FLOOR_TOP, ZONE_DEPTH),
		Vector3.new(0, FLOOR_TOP / 2, centerZ),
		SHOP_THEME.Floor,
		SHOP_THEME.FloorMaterial
	)
	createPartAt(
		parent,
		"ShopPath",
		Vector3.new(12, 0.12, ZONE_DEPTH),
		Vector3.new(0, 0.66, centerZ),
		Color3.fromRGB(126, 120, 110),
		Enum.Material.Cobblestone
	)
	for side = -1, 1, 2 do
		local edge = createPartAt(
			parent,
			"ShopPathEdge",
			Vector3.new(0.4, 0.14, ZONE_DEPTH - 6),
			Vector3.new(side * 6.6, 0.66, centerZ),
			SHOP_THEME.Accent,
			Enum.Material.Neon
		)
		edge.CanCollide = false

		createPartAt(
			parent,
			"ShopSideWall",
			Vector3.new(SIDE_WALL_THICKNESS, SIDE_WALL_HEIGHT, CELL_DEPTH),
			Vector3.new(side * ZONE_WIDTH / 2, SIDE_WALL_HEIGHT / 2, centerZ),
			SHOP_THEME.Wall,
			SHOP_THEME.WallMaterial
		)
	end

	local signPosition = Vector3.new(-24, 4, centerZ + 58)
	createPartAt(
		parent,
		"ShopSignPost",
		Vector3.new(0.5, 4, 0.5),
		Vector3.new(signPosition.X, 2, signPosition.Z),
		Color3.fromRGB(48, 50, 60),
		Enum.Material.Metal
	)
	local shopSign = createPartAt(
		parent,
		"ShopSign",
		Vector3.new(20, 2.5, 0.4),
		signPosition,
		Color3.fromRGB(24, 26, 34),
		Enum.Material.SmoothPlastic
	)
	shopSign.CanCollide = false
	createLabel(shopSign, "CAMPAMENTO · TIENDAS Y SERVICIOS", 0)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.Position = Vector3.new(0, FLOOR_TOP + 0.5, centerZ + 45)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Color = Color3.fromRGB(230, 230, 230)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = parent

	createServicePad(
		parent,
		Vector3.new(48, 0, centerZ + 52),
		Color3.fromRGB(46, 160, 86),
		"VENDER",
		"Vender",
		0,
		function(player)
			EconomyService.sell(player)
		end
	)

	createServicePad(
		parent,
		Vector3.new(-30, 0, centerZ + 52),
		Color3.fromRGB(140, 110, 240),
		"ATAJOS",
		"Abrir atajos",
		0,
		function(player)
			if openShortcutsEvent then
				openShortcutsEvent:FireClient(player)
			end
		end
	)

	local kiosks: { KioskDef } = {
		{
			Label = "TIENDA",
			Color = Color3.fromRGB(64, 128, 220),
			ActionText = "Abrir tienda",
			OnTriggered = function(player)
				EconomyService.openShop(player)
			end,
		},
		{
			Label = "PICOS",
			Color = Color3.fromRGB(60, 200, 190),
			ActionText = "Abrir tienda de picos",
			OnTriggered = function(player)
				EconomyService.openPickaxes(player)
			end,
		},
		{
			Label = "MASCOTAS",
			Color = Color3.fromRGB(225, 110, 190),
			ActionText = "Abrir mascotas",
			OnTriggered = function(player)
				EconomyService.openPets(player)
			end,
		},
		{
			Label = "HUEVOS",
			Color = Color3.fromRGB(255, 210, 70),
			ActionText = "Abrir huevos",
			OnTriggered = function(player)
				EconomyService.openEggs(player)
			end,
		},
		{
			Label = "LOGROS",
			Color = Color3.fromRGB(250, 200, 60),
			ActionText = "Abrir logros",
			OnTriggered = function(player)
				EconomyService.openAchievements(player)
			end,
		},
		{
			Label = "DIARIAS",
			Color = Color3.fromRGB(100, 200, 255),
			ActionText = "Abrir misiones diarias",
			OnTriggered = function(player)
				EconomyService.openDaily(player)
			end,
		},
		{
			Label = "SEMANAL",
			Color = Color3.fromRGB(160, 120, 255),
			ActionText = "Abrir misiones semanales",
			OnTriggered = function(player)
				EconomyService.openWeekly(player)
			end,
		},
		{
			Label = "RACHA",
			Color = Color3.fromRGB(255, 170, 60),
			ActionText = "Abrir racha diaria",
			OnTriggered = function(player)
				EconomyService.openStreak(player)
			end,
		},
		{
			Label = "EVENTO",
			Color = Color3.fromRGB(235, 90, 90),
			ActionText = "Abrir evento del día",
			OnTriggered = function(player)
				EconomyService.openEvent(player)
			end,
		},
	}

	for index, def in kiosks do
		local spacing = if #kiosks > 1 then math.min(12, 84 / (#kiosks - 1)) else 0
		local z = centerZ + 34 - (index - 1) * spacing
		createKiosk(
			parent,
			Vector3.new(60, FLOOR_TOP, z),
			Vector3.new(0, FLOOR_TOP, z),
			def.Color,
			def.Label,
			def.ActionText,
			def.OnTriggered
		)
	end

	createRebirthMonument(parent, centerZ)

	createLamp(parent, Vector3.new(-11, FLOOR_TOP, centerZ + 22))
	createLamp(parent, Vector3.new(11, FLOOR_TOP, centerZ - 22))
	createTree(parent, Vector3.new(-58, 0, centerZ + 18), 1.0, Color3.fromRGB(78, 148, 80))
	createTree(parent, Vector3.new(-58, 0, centerZ - 46), 0.9, Color3.fromRGB(70, 138, 74))
	createRock(
		parent,
		Vector3.new(-62, 1.4, centerZ + 56),
		Vector3.new(7, 2.8, 5),
		Color3.fromRGB(116, 110, 98),
		Enum.Material.Rock
	)
end

local function buildZone(parent: Instance, zoneIndex: number)
	local zone = Config.Zones[zoneIndex]
	if not zone then
		return
	end

	local theme = THEMES[zoneIndex] or THEMES[1]
	local centerZ = zoneCenterZ(zoneIndex)

	createPartAt(
		parent,
		`Zone{zoneIndex}Base`,
		Vector3.new(ZONE_WIDTH + 12, 0.5, ZONE_DEPTH + 8),
		Vector3.new(0, 0.1, centerZ),
		Color3.fromRGB(54, 56, 64),
		Enum.Material.Ground
	)
	createPartAt(
		parent,
		`Zone{zoneIndex}Floor`,
		Vector3.new(ZONE_WIDTH, FLOOR_TOP, ZONE_DEPTH),
		Vector3.new(0, FLOOR_TOP / 2, centerZ),
		theme.Floor,
		theme.FloorMaterial
	)
	createPartAt(
		parent,
		`Zone{zoneIndex}Path`,
		Vector3.new(12, 0.12, ZONE_DEPTH),
		Vector3.new(0, 0.66, centerZ),
		Color3.fromRGB(126, 120, 110),
		Enum.Material.Cobblestone
	)
	for side = -1, 1, 2 do
		local edge = createPartAt(
			parent,
			"PathEdge",
			Vector3.new(0.4, 0.14, ZONE_DEPTH - 6),
			Vector3.new(side * 6.6, 0.66, centerZ),
			theme.Accent,
			Enum.Material.Neon
		)
		edge.CanCollide = false
	end

	createSideWalls(parent, zoneIndex, centerZ)
	createZoneSign(parent, zoneIndex, centerZ)

	createServicePad(
		parent,
		Vector3.new(48, 0, centerZ + 42),
		Color3.fromRGB(46, 160, 86),
		"VENDER",
		"Vender",
		0,
		function(player)
			EconomyService.sell(player)
		end
	)

	createServicePad(
		parent,
		Vector3.new(-48, 0, centerZ + 42),
		Color3.fromRGB(120, 95, 210),
		"BASE",
		"Volver",
		0,
		function(player)
			teleportPlayer(player, SPAWN_POSITION)
			FxService.burst(SPAWN_POSITION, Color3.fromRGB(150, 120, 255), 20)
			FxService.playSound(SPAWN_POSITION, Config.Fx.Sounds.Upgrade, 0.35)
		end
	)

	local oreIndex = 0
	for side = -1, 1, 2 do
		for row = 1, 2 do
			for column = 1, 5 do
				oreIndex += 1
				local x = side * (12 + (column - 1) * 8)
				local z = centerZ + 6 - (row - 1) * 9
				createOre(parent, zoneIndex, oreIndex, Vector3.new(x, 0, z))
			end
		end
	end

	decorateZone(parent, zoneIndex, centerZ)
end

local function buildAmbient(parent: Instance)
	local rockColor = Color3.fromRGB(54, 60, 58)

	for index = 1, 14 do
		local side = if index % 2 == 0 then 1 else -1
		local z = FIRST_WALL_Z - 30 - (index - 1) * 62
		local x = side * (132 + (index % 3) * 22)
		local height = 52 + (index % 4) * 14
		createRock(
			parent,
			Vector3.new(x, height / 2 - 4, z),
			Vector3.new(44, height, 44),
			rockColor,
			Enum.Material.Rock
		)
	end

	createRock(
		parent,
		Vector3.new(0, 34, LAST_WALL_Z - 45),
		Vector3.new(90, 78, 60),
		Color3.fromRGB(48, 54, 62),
		Enum.Material.Rock
	)
end

local function setupLighting()
	Lighting.Ambient = Color3.fromRGB(96, 98, 112)
	Lighting.OutdoorAmbient = Color3.fromRGB(155, 160, 175)
	Lighting.Brightness = 2.2
	Lighting.ClockTime = 14.4
	Lighting.GeographicLatitude = 18
	Lighting.FogColor = Color3.fromRGB(130, 145, 170)
	Lighting.FogStart = 180
	Lighting.FogEnd = 650

	for _, name in { "WorldAtmosphere", "WorldBloom", "WorldColor" } do
		local existing = Lighting:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "WorldAtmosphere"
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.08
	atmosphere.Color = Color3.fromRGB(190, 200, 220)
	atmosphere.Decay = Color3.fromRGB(105, 112, 128)
	atmosphere.Glare = 0.12
	atmosphere.Haze = 0.9
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "WorldBloom"
	bloom.Intensity = 0.4
	bloom.Size = 18
	bloom.Threshold = 1.4
	bloom.Parent = Lighting

	local color = Instance.new("ColorCorrectionEffect")
	color.Name = "WorldColor"
	color.Brightness = 0.015
	color.Contrast = 0.05
	color.Saturation = 0.08
	color.TintColor = Color3.fromRGB(255, 245, 235)
	color.Parent = Lighting
end

local function buildWorld(): Folder
	table.clear(ores)
	local existing = Workspace:FindFirstChild("GameWorld")
	if existing then
		existing:Destroy()
	end

	local world = Instance.new("Folder")
	world.Name = "GameWorld"
	world.Parent = Workspace

	setupLighting()

	local groundStart = FIRST_WALL_Z + 60
	local groundEnd = LAST_WALL_Z - 100
	local groundDepth = groundStart - groundEnd
	local groundCenter = (groundStart + groundEnd) / 2
	createPartAt(
		world,
		"Ground",
		Vector3.new(420, 2, groundDepth),
		Vector3.new(0, -1, groundCenter),
		Color3.fromRGB(62, 78, 64),
		Enum.Material.Ground
	)

	local firstTheme = THEMES[1]
	createSolidWall(world, FIRST_WALL_Z, "Entrance", firstTheme.Wall, firstTheme.WallMaterial)
	local entranceSign = createPartAt(
		world,
		"EntranceSign",
		Vector3.new(24, 4, 0.4),
		Vector3.new(0, 22, FIRST_WALL_Z - WALL_THICKNESS / 2 - 0.3),
		Color3.fromRGB(22, 24, 32),
		Enum.Material.SmoothPlastic
	)
	entranceSign.CanCollide = false
	createLabel(entranceSign, `{Config.Game.Name} · v{Config.Game.Version}`, 0)

	buildShopPlatform(world, SHOP_CENTER_Z)
	createGate(world, 1)

	for zoneIndex = 1, ZONE_COUNT do
		buildZone(world, zoneIndex)
		if zoneIndex < ZONE_COUNT then
			createGate(world, zoneIndex + 1)
		end
	end

	local lastTheme = THEMES[ZONE_COUNT] or THEMES[1]
	createSolidWall(world, LAST_WALL_Z, "End", lastTheme.Wall, lastTheme.WallMaterial)
	local endSign = createPartAt(
		world,
		"EndSign",
		Vector3.new(24, 4, 0.4),
		Vector3.new(0, 22, LAST_WALL_Z + WALL_THICKNESS / 2 + 0.3),
		Color3.fromRGB(22, 24, 32),
		Enum.Material.SmoothPlastic
	)
	endSign.CanCollide = false
	createLabel(endSign, "FIN DEL MAPA · ZONA ESTELAR", 0)

	buildAmbient(world)

	return world
end

function WorldService.start()
	openShortcutsEvent = Remotes.getOrCreateEvent("OpenShortcuts")
	local travelToZoneFunction = Remotes.getOrCreateFunction("TravelToZone")
	travelToZoneFunction.OnServerInvoke = function(player: Player, zoneIndex: any): (boolean, string)
		if type(zoneIndex) ~= "number" or zoneIndex % 1 ~= 0 then
			return false, "Zona inválida"
		end

		local now = os.clock()
		local previous = lastTravel[player]
		if previous and now - previous < 1 then
			return false, "Espera un momento"
		end
		lastTravel[player] = now

		-- 0 es el campamento de tiendas; 1-6 son las zonas mineras.
		if zoneIndex == 0 then
			teleportPlayer(player, SPAWN_POSITION)
			FxService.burst(SPAWN_POSITION, Color3.fromRGB(150, 120, 255), 24)
			FxService.playSound(SPAWN_POSITION, Config.Fx.Sounds.Upgrade, 0.4)
			EconomyService.notify(player, "Atajo: campamento")
			return true, "Campamento"
		end

		local zone = Config.Zones[zoneIndex]
		if not zone then
			return false, "Zona inválida"
		end
		if not isZoneUnlockedFor(player, zoneIndex) then
			return false, `{zone.Name} está bloqueada`
		end

		local arrival = zoneArrival(zoneIndex)
		local theme = THEMES[zoneIndex] or THEMES[1]
		teleportPlayer(player, arrival)
		FxService.burst(arrival, theme.Accent, 24)
		FxService.playSound(arrival, Config.Fx.Sounds.Upgrade, 0.4)
		EconomyService.notify(player, `Atajo: {zone.Name}`)
		return true, zone.Name
	end

	buildWorld()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastSwing[player] = nil
		lastGateBlocked[player] = nil
		lastTravel[player] = nil
	end)
	local oreCount = 20 * ZONE_COUNT
	log:info(`Mundo lineal listo: {ZONE_COUNT} zonas ocultas en fila y {oreCount} minerales`)
end

return WorldService
