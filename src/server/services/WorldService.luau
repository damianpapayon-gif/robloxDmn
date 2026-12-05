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
local SIDE_WALL_HEIGHT = 40
local SIDE_WALL_THICKNESS = 8
local WALL_HEIGHT = 40
local WALL_THICKNESS = 16
local WALL_WIDTH = 168
local GATE_WIDTH = 14
local GATE_HEIGHT = 16

-- Reparto aleatorio de minerales (sin tocar paredes, camino ni placas).
local ORE_PATH_HALF_WIDTH = 11
local ORE_X_LIMIT = ZONE_WIDTH / 2 - SIDE_WALL_THICKNESS / 2 - 6
local ORE_Z_LIMIT = CELL_DEPTH / 2 - WALL_THICKNESS / 2 - 6
local ORE_PAD_CLEARANCE = 15
local ORE_MIN_SPACING = 9
local ORE_RESPAWN_MIN = 12
local ORE_RESPAWN_MAX = 32
local ORE_PLACEMENT_TRIES = 60
-- El campamento es una caverna circular e irregular, no una nave alargada.
-- La Cantera sigue centrada en z=0; el campamento queda justo al norte de su compuerta.
local SHOP_RADIUS = 58
local SHOP_CENTER_Z = CELL_DEPTH / 2 + SHOP_RADIUS + 8
local FIRST_WALL_Z = SHOP_CENTER_Z + SHOP_RADIUS + 10
local SHOP_SPAWN_Z = SHOP_CENTER_Z
local SHOP_RING_RADIUS = 41

-- Paleta de materiales del mercado (madera, lona, hierro y latón).
local WOOD_DARK = Color3.fromRGB(76, 50, 30)
local WOOD = Color3.fromRGB(118, 80, 46)
local WOOD_LIGHT = Color3.fromRGB(160, 116, 70)
local CANVAS = Color3.fromRGB(234, 224, 198)
local IRON = Color3.fromRGB(58, 62, 72)
local BRASS = Color3.fromRGB(200, 154, 68)
local STONE = Color3.fromRGB(112, 106, 94)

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

type OrePalette = {
	RockColors: { Color3 },
	CrystalColors: { Color3 },
	RockMaterial: Enum.Material,
	CrackColor: Color3?,
}

-- Cada zona tiene su propia roca y sus cristales; nada de cubos de neón.
local ORE_PALETTES: { OrePalette } = {
	{
		RockColors = { Color3.fromRGB(112, 110, 100), Color3.fromRGB(92, 92, 86), Color3.fromRGB(78, 84, 76) },
		CrystalColors = { Color3.fromRGB(150, 205, 155), Color3.fromRGB(190, 220, 170), Color3.fromRGB(110, 165, 125) },
		RockMaterial = Enum.Material.Slate,
	},
	{
		RockColors = { Color3.fromRGB(92, 78, 68), Color3.fromRGB(76, 64, 56), Color3.fromRGB(110, 94, 80) },
		CrystalColors = { Color3.fromRGB(200, 140, 80), Color3.fromRGB(235, 178, 110), Color3.fromRGB(150, 98, 58) },
		RockMaterial = Enum.Material.Rock,
	},
	{
		RockColors = { Color3.fromRGB(32, 30, 32), Color3.fromRGB(48, 44, 44), Color3.fromRGB(62, 54, 50) },
		CrystalColors = { Color3.fromRGB(255, 92, 40), Color3.fromRGB(255, 150, 60), Color3.fromRGB(200, 50, 28) },
		RockMaterial = Enum.Material.Basalt,
		CrackColor = Color3.fromRGB(255, 118, 38),
	},
	{
		RockColors = { Color3.fromRGB(150, 200, 220), Color3.fromRGB(120, 170, 200), Color3.fromRGB(190, 230, 240) },
		CrystalColors = { Color3.fromRGB(130, 230, 255), Color3.fromRGB(190, 245, 255), Color3.fromRGB(90, 190, 240) },
		RockMaterial = Enum.Material.Ice,
	},
	{
		RockColors = { Color3.fromRGB(52, 40, 68), Color3.fromRGB(40, 32, 54), Color3.fromRGB(68, 52, 84) },
		CrystalColors = { Color3.fromRGB(180, 110, 250), Color3.fromRGB(145, 85, 225), Color3.fromRGB(215, 150, 255) },
		RockMaterial = Enum.Material.Slate,
		CrackColor = Color3.fromRGB(160, 100, 240),
	},
	{
		RockColors = { Color3.fromRGB(62, 72, 100), Color3.fromRGB(80, 92, 125), Color3.fromRGB(48, 55, 85) },
		CrystalColors = { Color3.fromRGB(130, 180, 255), Color3.fromRGB(180, 220, 255), Color3.fromRGB(100, 150, 235) },
		RockMaterial = Enum.Material.Granite,
		CrackColor = Color3.fromRGB(120, 170, 255),
	},
}

local function zoneCenterZ(zoneIndex: number): number
	return -(zoneIndex - 1) * CELL_DEPTH
end

--- Entrada de una zona: justo después de la compuerta que la conecta con la anterior.
local function zoneArrival(zoneIndex: number): Vector3
	return Vector3.new(0, 3, zoneCenterZ(zoneIndex) + CELL_DEPTH / 2 - 14)
end

local SPAWN_POSITION = Vector3.new(0, 3, SHOP_SPAWN_Z + 11)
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

--- Texto pintado sobre la cara de un cartel físico (sin flotar sobre el puesto).
local function createSurfaceSign(
	parent: BasePart,
	text: string,
	face: Enum.NormalId?,
	textColor: Color3?,
	background: Color3?,
	font: Enum.Font?
): SurfaceGui
	local surface = Instance.new("SurfaceGui")
	surface.Name = "SignText"
	surface.Face = face or Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 60
	surface.LightInfluence = 0
	surface.AlwaysOnTop = false
	surface.Parent = parent

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.94, 0.82)
	label.Position = UDim2.fromScale(0.03, 0.09)
	label.BackgroundColor3 = background or Color3.new(0, 0, 0)
	label.BackgroundTransparency = if background then 0 else 1
	label.Text = text
	label.TextColor3 = textColor or Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = font or Enum.Font.GothamBold
	label.Parent = surface

	return surface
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

-- Cinco siluetas de piedra para que ningún peñasco sea el mismo cubo repetido.
local rockVariantCounter = 0

local function createRock(
	parent: Instance,
	position: Vector3,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	variantOverride: number?
): Part
	rockVariantCounter += 1
	local sx, sy, sz = size.X, size.Y, size.Z
	local maxSize = math.max(sx, sy, sz)
	local seed = math.abs(position.X) * 0.37 + math.abs(position.Y) * 0.73 + math.abs(position.Z) * 1.11
	local variant = math.clamp(variantOverride or ((rockVariantCounter + math.floor(seed)) % 5) + 1, 1, 5)
	local stoneMaterial = material or Enum.Material.Rock
	local yaw = math.rad((seed * 17 + variant * 29) % 360)
	local bottomY = position.Y - sy / 2

	local function shade(tone: Color3, amount: number): Color3
		local target = if amount >= 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
		return tone:Lerp(target, math.min(0.18, math.abs(amount)))
	end

	-- Todas las piezas nacen del mismo suelo: nada de trozos colgando en el aire.
	local function boulder(
		name: string,
		x: number,
		z: number,
		width: number,
		height: number,
		depth: number,
		lift: number,
		tone: Color3,
		shape: Enum.PartType?,
		rot: Vector3,
		collide: boolean
	): Part
		-- Un poco hundidas en el suelo: así ninguna arista queda colgando.
		local sink = math.min(height * 0.16, 0.42)
		local center = Vector3.new(position.X + x, bottomY + lift + height / 2 - sink, position.Z + z)
		local part = createPart(
			parent,
			name,
			Vector3.new(width, height, depth),
			CFrame.new(center) * CFrame.Angles(math.rad(rot.X), yaw + math.rad(rot.Y), math.rad(rot.Z)),
			tone,
			stoneMaterial,
			shape
		)
		part.CanCollide = collide
		return part
	end

	if maxSize < 2.2 then
		local main = boulder(
			"Rock",
			0,
			0,
			sx,
			sy,
			sz,
			0,
			shade(color, 0.025 * variant),
			if variant % 2 == 0 then Enum.PartType.Ball else nil,
			Vector3.new(5 * variant, 0, 3 * variant),
			true
		)
		if variant % 3 == 0 then
			boulder(
				"RockChip",
				sx * 0.3,
				-sz * 0.22,
				sx * 0.42,
				sy * 0.34,
				sz * 0.4,
				0,
				shade(color, 0.07),
				Enum.PartType.Ball,
				Vector3.new(0, 24, 0),
				false
			)
		end
		return main
	end

	local main: Part
	if variant == 1 then
		-- Domo: una piedra redondeada con un hombro y una laja apoyados.
		main = boulder(
			"Rock",
			0,
			0,
			sx,
			sy * 0.92,
			sz,
			0,
			shade(color, 0.02),
			Enum.PartType.Ball,
			Vector3.new(6, 0, 4),
			true
		)
		boulder(
			"RockShoulder",
			sx * 0.26,
			sz * 0.12,
			sx * 0.58,
			sy * 0.55,
			sz * 0.56,
			sy * 0.1,
			shade(color, -0.06),
			Enum.PartType.Ball,
			Vector3.new(3, 18, 5),
			false
		)
		boulder(
			"RockChip",
			-sx * 0.32,
			sz * 0.24,
			sx * 0.42,
			sy * 0.3,
			sz * 0.4,
			0,
			shade(color, 0.09),
			nil,
			Vector3.new(2, -14, 8),
			false
		)
	elseif variant == 2 then
		-- Laja: base baja y una losa grande inclinada encima.
		main = boulder("Rock", 0, 0, sx, sy * 0.55, sz * 0.92, 0, shade(color, 0.04), nil, Vector3.new(3, 5, 2), true)
		boulder(
			"RockSlab",
			sx * 0.1,
			-sz * 0.06,
			sx * 0.72,
			sy * 0.45,
			sz * 0.66,
			sy * 0.35,
			shade(color, -0.06),
			nil,
			Vector3.new(-5, 22, 4),
			false
		)
		boulder(
			"RockChip",
			sx * 0.38,
			sz * 0.28,
			sx * 0.36,
			sy * 0.3,
			sz * 0.38,
			0,
			shade(color, 0.1),
			Enum.PartType.Ball,
			Vector3.zero,
			false
		)
	elseif variant == 3 then
		-- Partida: dos bloques encajados con una grieta visible entre ellos.
		main = boulder(
			"Rock",
			-sx * 0.22,
			-sz * 0.05,
			sx * 0.58,
			sy * 0.88,
			sz * 0.7,
			0,
			shade(color, 0.03),
			nil,
			Vector3.new(3, -8, 5),
			true
		)
		boulder(
			"RockChunk",
			sx * 0.26,
			sz * 0.08,
			sx * 0.52,
			sy * 0.78,
			sz * 0.66,
			0,
			shade(color, -0.07),
			nil,
			Vector3.new(-5, 16, -3),
			true
		)
		boulder(
			"RockChip",
			sx * 0.02,
			sz * 0.3,
			sx * 0.44,
			sy * 0.3,
			sz * 0.4,
			0,
			shade(color, 0.1),
			Enum.PartType.Ball,
			Vector3.zero,
			false
		)
	elseif variant == 4 then
		-- Cresta: base ancha con una aguja de piedra apoyada encima.
		main = boulder(
			"Rock",
			0,
			0,
			sx * 0.92,
			sy * 0.68,
			sz * 0.86,
			0,
			shade(color, 0.02),
			Enum.PartType.Ball,
			Vector3.new(4, 0, 6),
			true
		)
		boulder(
			"RockSpire",
			sx * 0.16,
			-sz * 0.16,
			sx * 0.4,
			sy * 0.92,
			sz * 0.42,
			sy * 0.12,
			shade(color, -0.05),
			nil,
			Vector3.new(9, -7, 11),
			false
		)
		boulder(
			"RockChip",
			-sx * 0.36,
			sz * 0.2,
			sx * 0.36,
			sy * 0.26,
			sz * 0.4,
			0,
			shade(color, 0.08),
			nil,
			Vector3.new(0, 28, 0),
			false
		)
	else
		-- Derrumbe: tres piedras apoyadas, como un montón estable.
		main = boulder(
			"Rock",
			-sx * 0.05,
			0,
			sx * 0.8,
			sy * 0.7,
			sz * 0.8,
			0,
			shade(color, -0.02),
			nil,
			Vector3.new(2, 9, 2),
			true
		)
		boulder(
			"RockChunk",
			sx * 0.32,
			sz * 0.1,
			sx * 0.55,
			sy * 0.48,
			sz * 0.55,
			0,
			shade(color, 0.09),
			Enum.PartType.Ball,
			Vector3.zero,
			false
		)
		boulder(
			"RockCap",
			-sx * 0.1,
			sz * 0.05,
			sx * 0.46,
			sy * 0.34,
			sz * 0.46,
			sy * 0.38,
			shade(color, -0.06),
			nil,
			Vector3.new(-4, 20, 3),
			false
		)
	end
	return main
end
local function createCrystal(
	parent: Instance,
	position: Vector3,
	height: number,
	color: Color3,
	yaw: number,
	tilt: number
): Part
	local width = math.max(1.4, height * 0.24)
	local crystal = createPart(
		parent,
		"Crystal",
		Vector3.new(width, height, width),
		CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(math.rad(tilt), math.rad(yaw), 0),
		color,
		Enum.Material.Glass,
		Enum.PartType.Ball
	)
	crystal.Transparency = 0.18
	crystal.CanCollide = false
	addSparkles(crystal, color:Lerp(Color3.new(1, 1, 1), 0.45), 0.7)

	for index = 1, 3 do
		local angle = math.rad(yaw) + index * 2.05
		local shardHeight = height * (0.3 + index * 0.06)
		local shardWidth = width * (0.36 + (index % 2) * 0.12)
		local shard = createPart(
			parent,
			"CrystalShard",
			Vector3.new(shardWidth, shardHeight, shardWidth),
			CFrame.new(
				position + Vector3.new(math.cos(angle) * width * 0.9, shardHeight * 0.48, math.sin(angle) * width * 0.9)
			) * CFrame.Angles(math.rad(tilt * 0.5), angle, math.rad((index % 2 * 2 - 1) * 10)),
			color:Lerp(Color3.new(1, 1, 1), index * 0.08),
			Enum.Material.Glass,
			Enum.PartType.Ball
		)
		shard.Transparency = 0.22
		shard.CanCollide = false
	end

	-- Base rocosa proporcional al tamaño del cristal, para que no flote.
	local baseScale = math.clamp(height / 7, 0.8, 2.2)
	createRock(
		parent,
		position + Vector3.new(-width * 0.9, 0.25 * baseScale, width * 0.45),
		Vector3.new(2.4, 1.0, 2.0) * baseScale,
		Color3.fromRGB(90, 84, 78),
		Enum.Material.Rock
	)
	createRock(
		parent,
		position + Vector3.new(width * 0.8, 0.2 * baseScale, -width * 0.5),
		Vector3.new(1.8, 0.75, 1.5) * baseScale,
		Color3.fromRGB(84, 78, 72),
		Enum.Material.Rock
	)
	createRock(
		parent,
		position + Vector3.new(width * 0.15, 0.15 * baseScale, width * 0.9),
		Vector3.new(1.3, 0.6, 1.2) * baseScale,
		Color3.fromRGB(76, 70, 66),
		Enum.Material.Rock
	)
	return crystal
end

--- Farola de hierro con farol de cristal y bombilla cálida.
local function createLamp(parent: Instance, position: Vector3)
	local pole = createPartAt(
		parent,
		"LampPole",
		Vector3.new(0.4, 9.4, 0.4),
		position + Vector3.new(0, 4.7, 0),
		IRON,
		Enum.Material.Metal
	)
	pole.CanCollide = false

	local base = createPartAt(
		parent,
		"LampBase",
		Vector3.new(1.15, 0.25, 1.15),
		position + Vector3.new(0, 9.35, 0),
		IRON,
		Enum.Material.Metal
	)
	base.CanCollide = false

	for side = -1, 1, 2 do
		for front = -1, 1, 2 do
			createPartAt(
				parent,
				"LanternBar",
				Vector3.new(0.09, 1.5, 0.09),
				position + Vector3.new(side * 0.46, 10.2, front * 0.46),
				IRON,
				Enum.Material.Metal
			)
		end
	end

	local glass = createPartAt(
		parent,
		"LanternGlass",
		Vector3.new(0.85, 1.35, 0.85),
		position + Vector3.new(0, 10.2, 0),
		Color3.fromRGB(255, 224, 160),
		Enum.Material.Glass
	)
	glass.Transparency = 0.35
	glass.CanCollide = false

	local bulb = createPartAt(
		parent,
		"LanternBulb",
		Vector3.new(0.42, 0.62, 0.42),
		position + Vector3.new(0, 10.1, 0),
		Color3.fromRGB(255, 214, 138),
		Enum.Material.Neon
	)
	bulb.CanCollide = false
	addLight(bulb, Color3.fromRGB(255, 198, 118), 1.5, 22)

	createPartAt(
		parent,
		"LanternRoof",
		Vector3.new(1.25, 0.22, 1.25),
		position + Vector3.new(0, 11, 0),
		IRON,
		Enum.Material.Metal
	)
end

--- Lámpara colgante de mercado: placa, cadena, pantalla metálica, jaula y bombilla.
local function createHangingLamp(parent: Instance, top: Vector3, drop: number, shadeColor: Color3?, withLight: boolean?)
	createPartAt(
		parent,
		"HangingLampMount",
		Vector3.new(1.15, 0.18, 1.15),
		top + Vector3.new(0, 0.05, 0),
		IRON,
		Enum.Material.Metal
	)

	local chainTop = top - Vector3.new(0, 0.15, 0)
	local chain = createPartAt(
		parent,
		"HangingLampChain",
		Vector3.new(0.09, drop, 0.09),
		chainTop - Vector3.new(0, drop / 2, 0),
		IRON,
		Enum.Material.Metal
	)
	chain.CanCollide = false
	for index = 1, 4 do
		local link = createPart(
			parent,
			"HangingLampLink",
			Vector3.new(0.24, 0.1, 0.24),
			CFrame.new(top.X, top.Y - drop * (index / 5), top.Z) * CFrame.Angles(0, math.rad(index * 45), 0),
			IRON,
			Enum.Material.Metal
		)
		link.CanCollide = false
	end

	local shadeY = top.Y - drop
	-- Anillos de chapa decrecientes: pantalla cónica abierta hacia abajo.
	for index = 1, 3 do
		local width = 2.6 - index * 0.55
		local shade = createPart(
			parent,
			"HangingLampShade",
			Vector3.new(0.22, width, width),
			CFrame.new(top.X, shadeY + 0.04 + index * 0.2, top.Z),
			shadeColor or IRON,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		shade.CFrame = shade.CFrame * CFrame.Angles(0, 0, math.rad(90))
		shade.CanCollide = false
	end

	for index = 1, 4 do
		local angle = index * math.pi / 2
		local bar = createPartAt(
			parent,
			"HangingLampCage",
			Vector3.new(0.06, 0.95, 0.06),
			Vector3.new(top.X + math.cos(angle) * 0.36, shadeY - 0.42, top.Z + math.sin(angle) * 0.36),
			IRON,
			Enum.Material.Metal
		)
		bar.CanCollide = false
	end
	local cageRing = createPart(
		parent,
		"HangingLampCageRing",
		Vector3.new(0.08, 0.78, 0.78),
		CFrame.new(top.X, shadeY - 0.9, top.Z) * CFrame.Angles(0, 0, math.rad(90)),
		IRON,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	cageRing.CanCollide = false

	local bulb = createPartAt(
		parent,
		"HangingLampBulb",
		Vector3.new(0.5, 0.68, 0.5),
		Vector3.new(top.X, shadeY - 0.45, top.Z),
		Color3.fromRGB(255, 210, 132),
		Enum.Material.Neon
	)
	bulb.CanCollide = false
	if withLight ~= false then
		addLight(bulb, Color3.fromRGB(255, 190, 108), 1.7, 26)
	end
end

--- Chispas/ascuas que suben (volcán, fraguas y velas).
local function addEmbers(parent: BasePart, color: Color3, rate: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Embers"
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(0.8, 1.8)
	emitter.Speed = NumberRange.new(3, 7)
	emitter.SpreadAngle = Vector2.new(28, 28)
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(88, 24, 10)),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.38),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.LightEmission = 1
	emitter.Acceleration = Vector3.new(0, 11, 0)
	emitter.Parent = parent
end

local function addMist(parent: BasePart, color: Color3, rate: number)
	local mist = Instance.new("ParticleEmitter")
	mist.Name = "Mist"
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Rate = rate
	mist.Lifetime = NumberRange.new(3, 6)
	mist.Speed = NumberRange.new(0.6, 1.8)
	mist.SpreadAngle = Vector2.new(180, 180)
	mist.Color = ColorSequence.new(color)
	mist.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2),
		NumberSequenceKeypoint.new(1, 6),
	})
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.LightEmission = 0.25
	mist.Parent = parent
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

--- Charca de lava elevada sobre un montículo de basalto, con borde rocoso y goteos.
local function createLavaBasin(parent: Instance, position: Vector3, radius: number, height: number)
	local mound = createPart(
		parent,
		"LavaMound",
		Vector3.new(height, radius * 2.15, radius * 2.15),
		CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(48, 38, 36),
		Enum.Material.Basalt,
		Enum.PartType.Cylinder
	)
	mound.CanCollide = true

	for index = 1, 9 do
		local angle = index * 1.7
		createRock(
			parent,
			position
				+ Vector3.new(
					math.cos(angle) * radius * 0.98,
					height + 0.1 + (index % 2) * 0.3,
					math.sin(angle) * radius * 0.98
				),
			Vector3.new(radius * 0.34, 1.1 + (index % 3) * 0.5, radius * 0.3),
			Color3.fromRGB(42, 34, 33),
			Enum.Material.Basalt
		)
	end

	local lava = createPart(
		parent,
		"RaisedLava",
		Vector3.new(0.24, radius * 1.7, radius * 1.7),
		CFrame.new(position + Vector3.new(0, height + 0.16, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(255, 92, 22),
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	lava.CanCollide = false
	lava.Transparency = 0.03
	addLight(lava, Color3.fromRGB(255, 104, 36), 2.1, radius * 3)
	addSmoke(lava, Color3.fromRGB(88, 80, 78))
	addMist(lava, Color3.fromRGB(104, 82, 72), 2)
	addEmbers(lava, Color3.fromRGB(255, 144, 50), 12)

	for index = 1, 4 do
		local angle = index * 1.9 + 0.4
		local drip = createPart(
			parent,
			"LavaDrip",
			Vector3.new(0.2, 0.85 + (index % 2) * 0.35, 0.2),
			CFrame.new(
				position
					+ Vector3.new(
						math.cos(angle) * radius * 0.9,
						height - 0.35 - (index % 2) * 0.2,
						math.sin(angle) * radius * 0.9
					)
			),
			Color3.fromRGB(255, 104, 26),
			Enum.Material.Neon
		)
		drip.CanCollide = false
		local drop = createPart(
			parent,
			"LavaDrop",
			Vector3.new(0.3, 0.3, 0.3),
			CFrame.new(
				position
					+ Vector3.new(
						math.cos(angle) * radius * 0.9,
						height - 1.1 - (index % 2) * 0.3,
						math.sin(angle) * radius * 0.9
					)
			),
			Color3.fromRGB(255, 118, 36),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		drop.CanCollide = false
	end
end

--- Restos óseos: detalle inquietante para cuevas, volcanes y abismos.
local function createBonePile(parent: Instance, position: Vector3, scale: number, tint: Color3)
	for index = 1, 4 do
		local angle = index * 1.4
		local bone = createPart(
			parent,
			"Bone",
			Vector3.new(0.16 * scale, 1.2 * scale, 0.16 * scale),
			CFrame.new(
				position
					+ Vector3.new(
						math.cos(angle) * 0.8 * scale,
						0.18 * scale + (index % 2) * 0.22,
						math.sin(angle) * 0.8 * scale
					)
			) * CFrame.Angles(math.rad(74 + (index % 3) * 6), angle, math.rad(index * 12)),
			tint,
			Enum.Material.Marble
		)
		bone.CanCollide = false
		for side = -1, 1, 2 do
			local knob = createPart(
				parent,
				"BoneKnob",
				Vector3.new(0.26 * scale, 0.26 * scale, 0.26 * scale),
				CFrame.new(
					position
						+ Vector3.new(
							math.cos(angle) * 0.8 * scale,
							0.18 * scale + (index % 2) * 0.22,
							math.sin(angle) * 0.8 * scale
						)
						+ Vector3.new(0, 0.5 * scale * side, 0)
				),
				tint,
				Enum.Material.Marble,
				Enum.PartType.Ball
			)
			knob.CanCollide = false
		end
	end

	local skull = createPart(
		parent,
		"Skull",
		Vector3.new(0.7 * scale, 0.62 * scale, 0.78 * scale),
		CFrame.new(position + Vector3.new(0.5 * scale, 0.4 * scale, 0.1)),
		tint,
		Enum.Material.Marble,
		Enum.PartType.Ball
	)
	skull.CanCollide = false
	for side = -1, 1, 2 do
		local socket = createPartAt(
			parent,
			"SkullSocket",
			Vector3.new(0.17 * scale, 0.17 * scale, 0.08 * scale),
			position + Vector3.new(0.5 * scale + side * 0.16 * scale, 0.47 * scale, -0.28 * scale),
			Color3.fromRGB(24, 20, 20),
			Enum.Material.Slate
		)
		socket.CanCollide = false
	end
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

local function addSnow(parent: BasePart, rate: number)
	local snow = Instance.new("ParticleEmitter")
	snow.Name = "Snow"
	snow.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	snow.Rate = rate
	snow.Lifetime = NumberRange.new(4, 8)
	snow.Speed = NumberRange.new(0.8, 2.2)
	snow.SpreadAngle = Vector2.new(180, 180)
	snow.Color = ColorSequence.new(Color3.fromRGB(235, 250, 255))
	snow.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 0.2),
	})
	snow.Transparency = NumberSequence.new(0.3)
	snow.Acceleration = Vector3.new(0, -2.6, 0)
	snow.Parent = parent
end

local function addFire(parent: BasePart, color: Color3, secondary: Color3, size: number)
	local fire = Instance.new("Fire")
	fire.Name = "Flame"
	fire.Color = color
	fire.SecondaryColor = secondary
	fire.Size = size
	fire.Heat = 8
	fire.Parent = parent
end

--- Caja de madera con tablones, esquinas y flejes metálicos.
local function createCrate(parent: Instance, position: Vector3, size: number, tone: Color3)
	local yaw = math.rad((math.floor(position.X * 7 + position.Z * 11) % 13) - 6)
	local base = CFrame.new(position + Vector3.new(0, size / 2, 0)) * CFrame.Angles(0, yaw, 0)
	local function cratePart(
		name: string,
		psize: Vector3,
		localCF: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	): Part
		local part = createPart(parent, name, psize, base * localCF, color, material, shape)
		part.CanCollide = false
		return part
	end

	local body = cratePart(
		"Crate",
		Vector3.new(size * 0.94, size * 0.94, size * 0.94),
		CFrame.new(),
		tone:Lerp(Color3.new(0, 0, 0), 0.18),
		Enum.Material.WoodPlanks
	)
	body.CanCollide = true

	-- Tablones horizontales en las cuatro caras, con la veta cambiada.
	for side = -1, 1, 2 do
		for row = -1, 1, 2 do
			local plankTone = tone:Lerp(if row < 0 then WOOD_DARK else WOOD_LIGHT, 0.16 + (row + 1) * 0.05)
			cratePart(
				"CratePlank",
				Vector3.new(size * 0.88, size * 0.27, 0.08),
				CFrame.new(0, row * size * 0.235, side * (size / 2 + 0.02)),
				plankTone,
				Enum.Material.WoodPlanks
			)
			cratePart(
				"CratePlank",
				Vector3.new(0.08, size * 0.27, size * 0.88),
				CFrame.new(side * (size / 2 + 0.02), row * size * 0.235, 0),
				plankTone:Lerp(WOOD, 0.08),
				Enum.Material.WoodPlanks
			)
		end
	end

	-- Esquinas y remates metálicos.
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			cratePart(
				"CratePost",
				Vector3.new(0.13, size * 1.02, 0.13),
				CFrame.new(sx * (size / 2 - 0.02), 0, sz * (size / 2 - 0.02)),
				WOOD_DARK,
				Enum.Material.Wood
			)
		end
	end
	for side = -1, 1, 2 do
		for band = -1, 1, 2 do
			cratePart(
				"CrateBand",
				Vector3.new(size * 1.02, 0.09, 0.09),
				CFrame.new(0, band * size * 0.28, side * (size / 2 + 0.06)),
				IRON,
				Enum.Material.Metal
			)
		end
	end

	local lid = cratePart(
		"CrateLid",
		Vector3.new(size * 1.04, 0.1, size * 1.04),
		CFrame.new(0, size / 2 + 0.02, 0),
		WOOD_LIGHT,
		Enum.Material.WoodPlanks
	)
	lid.CanCollide = false
	for index = -1, 1, 2 do
		cratePart(
			"CrateLidPlank",
			Vector3.new(size * 0.32, 0.07, size * 0.96),
			CFrame.new(index * size * 0.31, size / 2 + 0.09, 0),
			tone:Lerp(WOOD_LIGHT, 0.24 + index * 0.04),
			Enum.Material.WoodPlanks
		)
	end

	-- Marca de carga pintada a mano y algún clavo suelto.
	local stencil = cratePart(
		"CrateStencil",
		Vector3.new(size * 0.5, size * 0.11, 0.05),
		CFrame.new(0.05 * size, 0.08 * size, -size / 2 - 0.08) * CFrame.Angles(0, 0, math.rad(24)),
		CANVAS:Lerp(tone, 0.35),
		Enum.Material.Fabric
	)
	stencil.CanCollide = false
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			cratePart(
				"CrateNail",
				Vector3.new(0.09, 0.09, 0.09),
				CFrame.new(sx * size * 0.36, size * 0.36, sz * (size / 2 + 0.07)),
				BRASS,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
	end
	return body
end

--- Caja metálica remachada: munición, herramientas o mineral.
local function createMetalCrate(parent: Instance, position: Vector3, size: number, tone: Color3)
	local yaw = math.rad((math.floor(position.X * 5 + position.Z * 9) % 11) - 5)
	local base = CFrame.new(position + Vector3.new(0, size / 2, 0)) * CFrame.Angles(0, yaw, 0)
	local function metalPart(
		name: string,
		psize: Vector3,
		localCF: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	): Part
		local part = createPart(parent, name, psize, base * localCF, color, material, shape)
		part.CanCollide = false
		return part
	end

	local body = metalPart(
		"CrateMetal",
		Vector3.new(size * 0.94, size * 0.94, size * 0.94),
		CFrame.new(),
		tone:Lerp(IRON, 0.28),
		Enum.Material.CorrodedMetal
	)
	body.CanCollide = true

	local lid = metalPart(
		"CrateMetalLid",
		Vector3.new(size * 1.02, 0.13, size * 1.02),
		CFrame.new(0, size / 2 + 0.01, 0),
		tone:Lerp(Color3.new(1, 1, 1), 0.08),
		Enum.Material.Metal
	)
	lid.CanCollide = false
	metalPart(
		"CrateMetalLidRim",
		Vector3.new(size * 1.08, 0.06, size * 0.16),
		CFrame.new(0, size / 2 + 0.09, -size / 2 + 0.12),
		IRON,
		Enum.Material.Metal
	)
	metalPart(
		"CrateMetalHinge",
		Vector3.new(size * 0.24, 0.16, 0.09),
		CFrame.new(0, size / 2 + 0.04, size / 2 + 0.08),
		WOOD_DARK,
		Enum.Material.Metal
	)

	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			metalPart(
				"CrateMetalBracket",
				Vector3.new(0.12, size * 1.01, 0.12),
				CFrame.new(sx * (size / 2 - 0.01), 0, sz * (size / 2 - 0.01)),
				tone:Lerp(Color3.new(0, 0, 0), 0.22),
				Enum.Material.Metal
			)
		end
	end

	-- Remaches y asas laterales.
	for index = 1, 4 do
		local x = -size * 0.33 + (index - 1) * size * 0.22
		for side = -1, 1, 2 do
			metalPart(
				"CrateMetalRivet",
				Vector3.new(0.11, 0.11, 0.07),
				CFrame.new(x, size * 0.2, side * (size / 2 + 0.05)),
				BRASS,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
	end
	for side = -1, 1, 2 do
		metalPart(
			"CrateMetalHandle",
			Vector3.new(0.08, 0.5, 0.14),
			CFrame.new(side * (size / 2 + 0.06), size * 0.06, 0),
			IRON,
			Enum.Material.Metal
		)
		for front = -1, 1, 2 do
			metalPart(
				"CrateMetalHandleMount",
				Vector3.new(0.1, 0.1, 0.22),
				CFrame.new(side * (size / 2 + 0.04), size * 0.2, front * size * 0.18),
				IRON,
				Enum.Material.Metal
			)
		end
	end

	-- Cierre frontal y franja de peligro pintada.
	metalPart(
		"CrateMetalLatch",
		Vector3.new(0.28, 0.5, 0.08),
		CFrame.new(0, 0.05, -size / 2 - 0.07),
		BRASS,
		Enum.Material.Metal
	)
	metalPart(
		"CrateMetalLatchBar",
		Vector3.new(0.52, 0.1, 0.1),
		CFrame.new(0, 0.2, -size / 2 - 0.11),
		IRON,
		Enum.Material.Metal
	)
	local stripe = metalPart(
		"CrateMetalStripe",
		Vector3.new(size * 0.62, size * 0.13, 0.06),
		CFrame.new(0, -size * 0.3, -size / 2 - 0.08) * CFrame.Angles(0, 0, math.rad(28)),
		Color3.fromRGB(212, 172, 58),
		Enum.Material.Metal
	)
	stripe.CanCollide = false
	metalPart(
		"CrateMetalStripeDark",
		Vector3.new(size * 0.18, size * 0.14, 0.07),
		CFrame.new(-size * 0.06, -size * 0.3, -size / 2 - 0.085) * CFrame.Angles(0, 0, math.rad(28)),
		Color3.fromRGB(42, 40, 38),
		Enum.Material.Metal
	)
	return body
end

--- Barril de madera con duelas, aros y tapa de tablones.
local function createBarrel(parent: Instance, position: Vector3, scale: number, tone: Color3)
	local yaw = math.rad((math.floor(position.X * 6 + position.Z * 13) % 19) - 9)
	local base = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	local height = 3.35 * scale
	local diameter = 2.1 * scale
	local radius = diameter / 2

	local body = createPart(
		parent,
		"BarrelCore",
		Vector3.new(height * 0.98, diameter * 0.9, diameter * 0.9),
		base * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		tone:Lerp(Color3.new(0, 0, 0), 0.24),
		Enum.Material.WoodPlanks,
		Enum.PartType.Cylinder
	)
	body.CanCollide = false

	for index = 1, 10 do
		local angle = index / 10 * math.pi * 2
		local staveTone = tone:Lerp(if index % 2 == 0 then WOOD_LIGHT else WOOD_DARK, 0.12 + (index % 3) * 0.04)
		local stave = createPart(
			parent,
			"BarrelStave",
			Vector3.new(0.2 * scale, height, 0.62 * scale),
			base
				* CFrame.new(math.cos(angle) * radius, height / 2, math.sin(angle) * radius)
				* CFrame.Angles(0, -angle, 0),
			staveTone,
			Enum.Material.WoodPlanks
		)
		stave.CanCollide = false
	end

	for _, band in { 0.16, 0.5, 0.84 } do
		local hoop = createPart(
			parent,
			"BarrelHoop",
			Vector3.new(0.15 * scale, diameter + 0.12 * scale, diameter + 0.12 * scale),
			base * CFrame.new(0, height * band, 0) * CFrame.Angles(0, 0, math.rad(90)),
			IRON:Lerp(BRASS, 0.12),
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		hoop.CanCollide = false
	end

	local lid = createPart(
		parent,
		"BarrelLid",
		Vector3.new(0.18 * scale, diameter * 0.9, diameter * 0.9),
		base * CFrame.new(0, height + 0.04 * scale, 0) * CFrame.Angles(0, 0, math.rad(90)),
		tone:Lerp(WOOD_LIGHT, 0.3),
		Enum.Material.WoodPlanks,
		Enum.PartType.Cylinder
	)
	lid.CanCollide = false
	for index = -1, 1, 2 do
		local topPlank = createPart(
			parent,
			"BarrelTopPlank",
			Vector3.new(diameter * 0.8, 0.07 * scale, 0.34 * scale),
			base * CFrame.new(0, height + 0.1 * scale, index * diameter * 0.27),
			tone:Lerp(WOOD_LIGHT, 0.22),
			Enum.Material.Wood
		)
		topPlank.CanCollide = false
	end
	local bung = createPart(
		parent,
		"BarrelBung",
		Vector3.new(0.26 * scale, 0.26 * scale, 0.26 * scale),
		base * CFrame.new(0, height + 0.16 * scale, 0),
		WOOD_DARK,
		Enum.Material.Wood,
		Enum.PartType.Ball
	)
	bung.CanCollide = false
	local patch = createPart(
		parent,
		"BarrelPatch",
		Vector3.new(0.5 * scale, 0.85 * scale, 0.08 * scale),
		base * CFrame.new(-0.2 * scale, height * 0.62, -radius - 0.04 * scale),
		Color3.fromRGB(92, 66, 42),
		Enum.Material.WoodPlanks
	)
	patch.CanCollide = false
end

--- Barril de residuos: metal oxidado, aros, válvula y símbolo de radiación.
local function createRadiationBarrel(parent: Instance, position: Vector3, scale: number, yaw: number)
	local s = scale
	local base = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	local height = 3.45 * s
	local diameter = 2.1 * s
	local radius = diameter / 2
	local function radiationPart(
		name: string,
		psize: Vector3,
		localCF: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	): Part
		local part = createPart(parent, name, psize, base * localCF, color, material, shape)
		part.CanCollide = false
		return part
	end

	radiationPart(
		"RadiationBarrel",
		Vector3.new(height, diameter, diameter),
		CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(118, 108, 46),
		Enum.Material.CorrodedMetal,
		Enum.PartType.Cylinder
	)
	for _, band in { 0.12, 0.88 } do
		radiationPart(
			"RadiationBarrelRim",
			Vector3.new(0.16 * s, diameter + 0.12 * s, diameter + 0.12 * s),
			CFrame.new(0, height * band, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(84, 72, 40),
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	radiationPart(
		"RadiationBarrelLid",
		Vector3.new(0.16 * s, diameter * 0.92, diameter * 0.92),
		CFrame.new(0, height + 0.02 * s, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(96, 86, 44),
		Enum.Material.CorrodedMetal,
		Enum.PartType.Cylinder
	)
	for index = 1, 3 do
		local angle = index / 3 * math.pi * 2
		radiationPart(
			"RadiationBarrelRidge",
			Vector3.new(diameter * 0.72, 0.06 * s, 0.12 * s),
			CFrame.new(0, height + 0.11 * s, 0) * CFrame.Angles(0, angle, 0),
			Color3.fromRGB(70, 64, 38),
			Enum.Material.Metal
		)
	end
	radiationPart(
		"RadiationBarrelCap",
		Vector3.new(0.34 * s, 0.34 * s, 0.2 * s),
		CFrame.new(0, height + 0.14 * s, 0),
		IRON,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	-- Válvula lateral: tubo horizontal y volante mirando afuera.
	radiationPart(
		"RadiationBarrelValve",
		Vector3.new(0.5 * s, 0.16 * s, 0.16 * s),
		CFrame.new(radius + 0.08 * s, height * 0.72, 0),
		Color3.fromRGB(86, 62, 38),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	radiationPart(
		"RadiationBarrelValveWheel",
		Vector3.new(0.09 * s, 0.5 * s, 0.5 * s),
		CFrame.new(radius + 0.4 * s, height * 0.72, 0),
		BRASS,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	-- Placa amarilla con trébol de radiación.
	local plateZ = -radius - 0.04 * s
	local plate = radiationPart(
		"RadiationPlate",
		Vector3.new(1.45 * s, 1.45 * s, 0.08 * s),
		CFrame.new(0, height * 0.55, plateZ),
		Color3.fromRGB(218, 184, 46),
		Enum.Material.Metal
	)
	plate.CanCollide = false
	radiationPart(
		"RadiationPlateRim",
		Vector3.new(1.58 * s, 1.58 * s, 0.05 * s),
		CFrame.new(0, height * 0.55, plateZ + 0.04 * s),
		Color3.fromRGB(52, 46, 30),
		Enum.Material.Metal
	)
	local trefoilZ = plateZ - 0.06 * s
	radiationPart(
		"RadiationCenter",
		Vector3.new(0.34 * s, 0.34 * s, 0.05 * s),
		CFrame.new(0, height * 0.55, trefoilZ),
		Color3.fromRGB(28, 26, 22),
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	for index = 1, 3 do
		local angle = (index - 1) / 3 * math.pi * 2
		radiationPart(
			"RadiationBlade",
			Vector3.new(0.28 * s, 0.44 * s, 0.05 * s),
			CFrame.new(0, height * 0.55, trefoilZ) * CFrame.Angles(0, 0, angle) * CFrame.new(0, 0.29 * s, 0),
			Color3.fromRGB(28, 26, 22),
			Enum.Material.Metal
		)
	end

	-- Regueros de óxido y una abolladura.
	for index = 1, 3 do
		local angle = index * 2.1 + 0.4
		radiationPart(
			"RadiationRust",
			Vector3.new(0.05 * s, height * (0.28 + index * 0.08), 0.32 * s),
			CFrame.new(math.cos(angle) * (radius + 0.02 * s), height * 0.45, math.sin(angle) * (radius + 0.02 * s))
				* CFrame.Angles(0, -angle, 0),
			Color3.fromRGB(92, 52, 28),
			Enum.Material.CorrodedMetal
		)
	end
	radiationPart(
		"RadiationDent",
		Vector3.new(0.7 * s, 0.5 * s, 0.18 * s),
		CFrame.new(0.25 * s, height * 0.28, -radius + 0.02 * s) * CFrame.Angles(0, 0, math.rad(18)),
		Color3.fromRGB(72, 58, 32),
		Enum.Material.CorrodedMetal
	)
end

--- Pico viejo tirado en el suelo, con el mango de madera y la cabeza oxidada.
local function createLoosePickaxe(parent: Instance, position: Vector3, yaw: number, scale: number)
	local s = scale
	local base = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	local layout = CFrame.Angles(math.rad(3), 0, math.rad(9))
	local handle = createPart(
		parent,
		"LoosePickaxeHandle",
		Vector3.new(0.26 * s, 0.26 * s, 4.0 * s),
		base * CFrame.new(0, 0.15 * s, 0) * layout,
		WOOD,
		Enum.Material.Wood
	)
	handle.CanCollide = false
	createPart(
		parent,
		"LoosePickaxeGrip",
		Vector3.new(0.36 * s, 0.36 * s, 0.8 * s),
		base * CFrame.new(0, 0.19 * s, 1.5 * s) * layout,
		Color3.fromRGB(82, 56, 36),
		Enum.Material.Fabric
	).CanCollide =
		false
	createPart(
		parent,
		"LoosePickaxeCollar",
		Vector3.new(0.44 * s, 0.44 * s, 0.38 * s),
		base * CFrame.new(0, 0.23 * s, -1.36 * s) * layout,
		IRON,
		Enum.Material.Metal
	).CanCollide =
		false
	local headColor = if s > 1 then Color3.fromRGB(136, 114, 94) else Color3.fromRGB(158, 158, 164)
	createPart(
		parent,
		"LoosePickaxeHead",
		Vector3.new(2.2 * s, 0.34 * s, 0.4 * s),
		base * CFrame.new(0, 0.2 * s, -1.82 * s) * layout,
		headColor,
		Enum.Material.CorrodedMetal
	).CanCollide =
		false
	for side = -1, 1, 2 do
		createPart(
			parent,
			"LoosePickaxeTip",
			Vector3.new(0.5 * s, 0.34 * s, 0.4 * s),
			base * CFrame.new(side * 1.16 * s, 0.2 * s, -1.82 * s) * layout * CFrame.Angles(0, 0, math.rad(-side * 26)),
			headColor:Lerp(Color3.fromRGB(90, 62, 44), 0.35),
			Enum.Material.CorrodedMetal
		).CanCollide =
			false
	end
end

--- Pila de tablones y dos soportes, para los rincones del campamento.
local function createPlankPile(parent: Instance, position: Vector3, scale: number, yaw: number)
	local s = scale
	local base = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	for index = 1, 5 do
		local plank = createPart(
			parent,
			"PlankPile",
			Vector3.new(4.4 * s, 0.18 * s, 0.8 * s),
			base
				* CFrame.new((index % 2) * 0.12 * s, (index - 0.5) * 0.2 * s, (index - 3) * 0.05 * s)
				* CFrame.Angles(0, math.rad((index % 3) * 3 - 3), 0),
			if index % 2 == 0 then WOOD else WOOD_LIGHT,
			Enum.Material.WoodPlanks
		)
		plank.CanCollide = false
	end
	for side = -1, 1, 2 do
		createPart(
			parent,
			"PlankPileSupport",
			Vector3.new(0.3 * s, 0.24 * s, 2.4 * s),
			base * CFrame.new(side * 1.5 * s, 0.12 * s, 0),
			WOOD_DARK,
			Enum.Material.Wood
		).CanCollide =
			false
	end
end

--- Cubo de hierro con asa, junto a los barriles.
local function createBucket(parent: Instance, position: Vector3, scale: number)
	local s = scale
	local body = createPart(
		parent,
		"Bucket",
		Vector3.new(1.2 * s, 1.1 * s, 1.2 * s),
		CFrame.new(position + Vector3.new(0, 0.55 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		IRON:Lerp(Color3.fromRGB(90, 52, 32), 0.25),
		Enum.Material.CorrodedMetal,
		Enum.PartType.Cylinder
	)
	body.CanCollide = false
	local water = createPart(
		parent,
		"BucketWater",
		Vector3.new(0.05 * s, 1.0 * s, 1.0 * s),
		CFrame.new(position + Vector3.new(0, 0.96 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(48, 58, 62),
		Enum.Material.Glass,
		Enum.PartType.Cylinder
	)
	water.CanCollide = false
	for side = -1, 1, 2 do
		createPart(
			parent,
			"BucketHandle",
			Vector3.new(0.08 * s, 0.85 * s, 0.08 * s),
			CFrame.new(position + Vector3.new(side * 0.42 * s, 1.22 * s, 0)),
			IRON,
			Enum.Material.Metal
		).CanCollide =
			false
	end
	createPart(
		parent,
		"BucketHandleBar",
		Vector3.new(0.92 * s, 0.08 * s, 0.08 * s),
		CFrame.new(position + Vector3.new(0, 1.64 * s, 0)),
		IRON,
		Enum.Material.Metal
	).CanCollide =
		false
end

local function createSack(parent: Instance, position: Vector3, scale: number, tone: Color3)
	local body = createPart(
		parent,
		"Sack",
		Vector3.new(2.0 * scale, 2.3 * scale, 2.0 * scale),
		CFrame.new(position + Vector3.new(0, 1.15 * scale, 0)),
		tone,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	body.CanCollide = false
	createPartAt(
		parent,
		"SackNeck",
		Vector3.new(0.55 * scale, 0.62 * scale, 0.55 * scale),
		position + Vector3.new(0, 2.3 * scale, 0),
		tone:Lerp(Color3.new(0, 0, 0), 0.15),
		Enum.Material.Fabric
	)
end

local function createBell(parent: Instance, position: Vector3)
	local body = createPart(
		parent,
		"Bell",
		Vector3.new(0.52, 0.62, 0.52),
		CFrame.new(position + Vector3.new(0, 0.31, 0)),
		BRASS,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	body.CanCollide = false
	local clapper = createPart(
		parent,
		"BellClapper",
		Vector3.new(0.16, 0.16, 0.16),
		CFrame.new(position + Vector3.new(0, 0.08, 0)),
		Color3.fromRGB(90, 66, 30),
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	clapper.CanCollide = false
	createPartAt(
		parent,
		"BellHandle",
		Vector3.new(0.12, 0.28, 0.12),
		position + Vector3.new(0, 0.72, 0),
		BRASS,
		Enum.Material.Metal
	)
end

--- Matas de hierba con briznas inclinadas, para que el suelo no sea una losa plana.
local function createGrassTuft(parent: Instance, position: Vector3, scale: number, tint: Color3)
	for index = 1, 5 do
		local angle = index * 1.7
		local height = (0.55 + (index % 3) * 0.22) * scale
		local blade = createPartAt(
			parent,
			"GrassBlade",
			Vector3.new(0.1 * scale, height, 0.1 * scale),
			position + Vector3.new(math.cos(angle) * 0.32 * scale, height / 2, math.sin(angle) * 0.32 * scale),
			tint:Lerp(Color3.fromRGB(96, 150, 74), (index % 4) * 0.12),
			Enum.Material.LeafyGrass
		)
		blade.CFrame = blade.CFrame
			* CFrame.Angles(math.rad((index % 2) * 10 - 5), angle, math.rad((index % 3) * 7 - 7))
		blade.CanCollide = false
	end
end

local function createFlower(parent: Instance, position: Vector3, petalColor: Color3)
	local stem = createPartAt(
		parent,
		"FlowerStem",
		Vector3.new(0.08, 0.9, 0.08),
		position + Vector3.new(0, 0.45, 0),
		Color3.fromRGB(76, 132, 62),
		Enum.Material.LeafyGrass
	)
	stem.CanCollide = false
	for index = 1, 4 do
		local angle = index * math.pi / 2
		local petal = createPart(
			parent,
			"FlowerPetal",
			Vector3.new(0.26, 0.12, 0.26),
			CFrame.new(position + Vector3.new(math.cos(angle) * 0.15, 0.92, math.sin(angle) * 0.15)),
			petalColor,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		petal.CanCollide = false
	end
	local center = createPartAt(
		parent,
		"FlowerCenter",
		Vector3.new(0.18, 0.14, 0.18),
		position + Vector3.new(0, 0.94, 0),
		Color3.fromRGB(246, 206, 82),
		Enum.Material.Fabric
	)
	center.CanCollide = false
end

local function createBush(parent: Instance, position: Vector3, scale: number, tint: Color3)
	for index = 1, 3 do
		local angle = index * 2.1
		local leaf = createPart(
			parent,
			"BushLeaves",
			Vector3.new(2.6 * scale, 2.2 * scale, 2.6 * scale),
			CFrame.new(
				position
					+ Vector3.new(
						math.cos(angle) * 1.2 * scale,
						1.1 * scale + (index % 2) * 0.5,
						math.sin(angle) * 1.2 * scale
					)
			),
			tint:Lerp(Color3.fromRGB(72, 132, 66), index * 0.12),
			Enum.Material.LeafyGrass,
			Enum.PartType.Ball
		)
		leaf.CanCollide = false
	end
end

local function createMushroom(parent: Instance, position: Vector3, scale: number, capColor: Color3, glow: boolean)
	local stem = createPartAt(
		parent,
		"MushroomStem",
		Vector3.new(0.3 * scale, 1.2 * scale, 0.3 * scale),
		position + Vector3.new(0, 0.6 * scale, 0),
		Color3.fromRGB(214, 202, 178),
		Enum.Material.Rock
	)
	stem.CanCollide = false
	local cap = createPart(
		parent,
		"MushroomCap",
		Vector3.new(1.3 * scale, 0.55 * scale, 1.3 * scale),
		CFrame.new(position + Vector3.new(0, 1.16 * scale, 0)),
		capColor,
		if glow then Enum.Material.Neon else Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	cap.CanCollide = false
	if glow then
		addLight(cap, capColor, 0.8, 9)
	end
end

--- Estalactita de cueva: varios bloques redondeados que bajan del techo.
local function createStalactite(
	parent: Instance,
	position: Vector3,
	height: number,
	color: Color3,
	material: Enum.Material
)
	local segments = 7
	local baseRadius = math.max(0.9, height * 0.22)
	local segmentHeight = (height / segments) * 1.6
	local y = position.Y
	local driftX = 0
	local driftZ = 0
	for index = 1, segments do
		local t = (index - 1) / (segments - 1)
		local radius = baseRadius * (1 - t * 0.88) + 0.08
		driftX += math.sin(index * 2.3) * baseRadius * 0.1
		driftZ += math.cos(index * 1.9) * baseRadius * 0.1
		local centerY = y - segmentHeight / 2
		-- Cilindros apilados y decrecientes: una estalactita cónica, no una bola.
		local part = createPart(
			parent,
			"Stalactite",
			Vector3.new(segmentHeight, radius * 2, radius * 2),
			CFrame.new(position.X + driftX, centerY, position.Z + driftZ) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			material,
			Enum.PartType.Cylinder
		)
		part.CanCollide = false
		y = centerY - segmentHeight / 2 + segmentHeight * 0.35
	end

	local tipX = position.X + driftX
	local tipZ = position.Z + driftZ
	local tipY = y + segmentHeight * 0.1
	local tip = createPart(
		parent,
		"StalactiteTip",
		Vector3.new(baseRadius * 0.55, baseRadius * 0.55, baseRadius * 0.55),
		CFrame.new(tipX, tipY, tipZ),
		color,
		material,
		Enum.PartType.Ball
	)
	tip.CanCollide = false

	-- Goterones que cuelgan de la punta: la roca está húmeda y gotea.
	for index = 1, 3 do
		local dripLength = 0.45 + index * 0.5 + height * 0.04
		local dripX = tipX + math.sin(index * 2.7) * baseRadius * 0.3
		local dripZ = tipZ + math.cos(index * 2.7) * baseRadius * 0.3
		local dripRadius = 0.2 - index * 0.035
		local drip = createPart(
			parent,
			"StalactiteDrip",
			Vector3.new(dripLength, dripRadius * 2, dripRadius * 2),
			CFrame.new(dripX, tipY - dripLength / 2, dripZ) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			material,
			Enum.PartType.Cylinder
		)
		drip.CanCollide = false
		local bead = createPart(
			parent,
			"StalactiteBead",
			Vector3.new(dripRadius * 2.1, dripRadius * 2.1, dripRadius * 2.1),
			CFrame.new(dripX, tipY - dripLength, dripZ),
			color,
			material,
			Enum.PartType.Ball
		)
		bead.CanCollide = false
	end
end

--- Pico de magma: bloque basáltico con vetas y punta incandescente.
local function createMagmaSpike(parent: Instance, position: Vector3, height: number, drip: boolean)
	local segments = 3
	for index = 1, segments do
		local t = (index - 1) / segments
		local width = 2.1 * (1 - t * 0.55)
		local segmentHeight = height / segments
		createPart(
			parent,
			"MagmaSpike",
			Vector3.new(width, segmentHeight * 1.15, width),
			CFrame.new(position + Vector3.new(0, segmentHeight * (index - 0.5), 0))
				* CFrame.Angles(math.rad(index * 7 - 7), math.rad(index * 31), math.rad(index * 5 - 5)),
			Color3.fromRGB(48, 36, 34),
			Enum.Material.Basalt
		)
	end

	local tip = createPart(
		parent,
		"MagmaTip",
		Vector3.new(0.7, 0.9, 0.7),
		CFrame.new(position + Vector3.new(0, height + 0.1, 0)),
		Color3.fromRGB(255, 108, 28),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	tip.CanCollide = false
	addLight(tip, Color3.fromRGB(255, 110, 40), 1.5, 16)
	addSparkles(tip, Color3.fromRGB(255, 150, 60), 2.5)

	for index = 1, 3 do
		local crack = createPart(
			parent,
			"MagmaCrack",
			Vector3.new(0.12, height * 0.22, 0.12),
			CFrame.new(
				position
					+ Vector3.new(
						math.sin(index * 2.4) * 0.6,
						height * (0.2 + index * 0.18),
						math.cos(index * 2.4) * 0.6
					)
			),
			Color3.fromRGB(255, 120, 36),
			Enum.Material.Neon
		)
		crack.CanCollide = false
	end

	if drip then
		for index = 1, 3 do
			local drop = createPart(
				parent,
				"MagmaDrip",
				Vector3.new(0.24 - index * 0.04, 0.34 - index * 0.05, 0.24 - index * 0.04),
				CFrame.new(position + Vector3.new(0, height + 0.2 - index * 0.55, 0)),
				Color3.fromRGB(255, 96, 24),
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
			drop.CanCollide = false
		end
	end
end

--- Cascada de lava que cae desde una repisa alta hasta un charco.
local function createLavaFall(parent: Instance, top: Vector3, bottom: Vector3, width: number)
	local height = math.max(1, top.Y - bottom.Y)
	local fall = createPartAt(
		parent,
		"LavaFall",
		Vector3.new(0.45, height, width),
		Vector3.new(top.X, (top.Y + bottom.Y) / 2, (top.Z + bottom.Z) / 2),
		Color3.fromRGB(255, 110, 30),
		Enum.Material.Neon
	)
	fall.Transparency = 0.08
	fall.CanCollide = false
	addLight(fall, Color3.fromRGB(255, 110, 40), 1.4, 18)
	addSmoke(fall, Color3.fromRGB(90, 84, 82))

	for index = 1, 5 do
		local t = index / 6
		local drop = createPart(
			parent,
			"LavaDrop",
			Vector3.new(0.3, 0.4, 0.3),
			CFrame.new(
				top.X + (index % 2 == 0 and 0.35 or -0.35),
				top.Y - height * t,
				top.Z + math.sin(index * 2) * width * 0.3
			),
			Color3.fromRGB(255, 120, 36),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		drop.CanCollide = false
	end
end

local function createChain(parent: Instance, top: Vector3, bottom: Vector3)
	local length = math.max(0.4, top.Y - bottom.Y)
	local chain = createPartAt(
		parent,
		"Chain",
		Vector3.new(0.12, length, 0.12),
		Vector3.new(top.X, top.Y - length / 2, top.Z),
		IRON,
		Enum.Material.Metal
	)
	chain.CanCollide = false
	for index = 1, 3 do
		local link = createPart(
			parent,
			"ChainLink",
			Vector3.new(0.26, 0.12, 0.26),
			CFrame.new(top.X, top.Y - length * (index / 4), top.Z) * CFrame.Angles(0, math.rad(index * 40), 0),
			IRON,
			Enum.Material.Metal
		)
		link.CanCollide = false
	end
end

local function createHangingRock(
	parent: Instance,
	position: Vector3,
	size: number,
	color: Color3,
	material: Enum.Material
)
	createChain(parent, Vector3.new(position.X, WALL_HEIGHT, position.Z), position + Vector3.new(0, size / 2, 0))
	local rock = createPart(
		parent,
		"HangingRock",
		Vector3.new(size, size * 0.8, size),
		CFrame.new(position) * CFrame.Angles(math.rad(18), math.rad(45), math.rad(10)),
		color,
		material,
		Enum.PartType.Ball
	)
	rock.CanCollide = false
	addSparkles(rock, color:Lerp(Color3.new(1, 1, 1), 0.35), 1.2)
end

local function createHangingOrb(parent: Instance, position: Vector3, size: number, color: Color3)
	createChain(parent, Vector3.new(position.X, WALL_HEIGHT, position.Z), position + Vector3.new(0, size / 2, 0))
	local orb = createPart(
		parent,
		"HangingOrb",
		Vector3.new(size, size, size),
		CFrame.new(position),
		color,
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	orb.CanCollide = false
	orb.Transparency = 0.05
	addSparkles(orb, color, 1.5)
	addLight(orb, color, 0.9, 14)
end

local function createMineCart(parent: Instance, position: Vector3, scale: number, oreColor: Color3)
	local body = createPartAt(
		parent,
		"MineCart",
		Vector3.new(2.6 * scale, 1.1 * scale, 1.7 * scale),
		position + Vector3.new(0, 1.05 * scale, 0),
		Color3.fromRGB(92, 62, 40),
		Enum.Material.WoodPlanks
	)
	body.CanCollide = false
	-- Refuerzos metálicos y tablones verticales: una vagoneta de verdad.
	for side = -1, 1, 2 do
		createPart(
			parent,
			"MineCartRim",
			Vector3.new(2.7 * scale, 0.1 * scale, 0.12 * scale),
			CFrame.new(position + Vector3.new(0, 1.58 * scale, side * 0.86 * scale)),
			IRON,
			Enum.Material.Metal
		).CanCollide =
			false
		createPart(
			parent,
			"MineCartSideRim",
			Vector3.new(0.12 * scale, 0.1 * scale, 1.82 * scale),
			CFrame.new(position + Vector3.new(side * 1.32 * scale, 1.58 * scale, 0)),
			IRON,
			Enum.Material.Metal
		).CanCollide =
			false
		for index = 1, 3 do
			createPart(
				parent,
				"MineCartPlank",
				Vector3.new(0.12 * scale, 0.92 * scale, 0.46 * scale),
				CFrame.new(position + Vector3.new(side * 1.32 * scale, 1.05 * scale, (index - 2) * 0.52 * scale)),
				Color3.fromRGB(104 + index * 4, 70 + index * 3, 44),
				Enum.Material.WoodPlanks
			).CanCollide =
				false
		end
		createPart(
			parent,
			"MineCartCornerBrace",
			Vector3.new(0.14 * scale, 1.1 * scale, 0.14 * scale),
			CFrame.new(position + Vector3.new(side * 1.28 * scale, 1.05 * scale, 0.82 * scale))
				* CFrame.Angles(0, 0, math.rad(side * 8)),
			IRON:Lerp(Color3.fromRGB(88, 50, 30), 0.28),
			Enum.Material.CorrodedMetal
		).CanCollide =
			false
	end
	for front = -1, 1, 2 do
		createPart(
			parent,
			"MineCartEndPlank",
			Vector3.new(2.5 * scale, 1.0 * scale, 0.12 * scale),
			CFrame.new(position + Vector3.new(0, 1.05 * scale, front * 0.86 * scale)),
			Color3.fromRGB(86, 58, 38),
			Enum.Material.WoodPlanks
		).CanCollide =
			false
	end
	for side = -1, 1, 2 do
		createPart(
			parent,
			"MineCartAxle",
			Vector3.new(2.3 * scale, 0.12 * scale, 0.12 * scale),
			CFrame.new(position + Vector3.new(0, 0.34 * scale, side * 0.6 * scale)),
			IRON,
			Enum.Material.Metal
		).CanCollide =
			false
	end
	for side = -1, 1, 2 do
		for front = -1, 1, 2 do
			local wheel = createPart(
				parent,
				"MineCartWheel",
				Vector3.new(0.28 * scale, 0.62 * scale, 0.62 * scale),
				CFrame.new(position + Vector3.new(side * 0.9 * scale, 0.34 * scale, front * 0.6 * scale)),
				IRON,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
			wheel.CanCollide = false
			createPart(
				parent,
				"MineCartWheelHub",
				Vector3.new(0.08 * scale, 0.24 * scale, 0.24 * scale),
				CFrame.new(position + Vector3.new(side * (0.9 + 0.16) * scale, 0.34 * scale, front * 0.6 * scale)),
				BRASS:Lerp(IRON, 0.4),
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			).CanCollide =
				false
		end
	end
	for index = 1, 4 do
		local chunk = createPart(
			parent,
			"CartOre",
			Vector3.new(0.62 * scale, 0.55 * scale, 0.58 * scale),
			CFrame.new(
				position
					+ Vector3.new((index - 2.5) * 0.45 * scale, 1.72 * scale, (index % 2) * 0.5 * scale - 0.25 * scale)
			) * CFrame.Angles(math.rad(index * 17), math.rad(index * 41), math.rad(index * 13)),
			if index % 2 == 0 then oreColor else oreColor:Lerp(Color3.fromRGB(72, 66, 60), 0.4),
			if index % 2 == 0 then Enum.Material.Glass else Enum.Material.Rock,
			Enum.PartType.Ball
		)
		chunk.CanCollide = false
		chunk.Transparency = if index % 2 == 0 then 0.2 else 0
	end
end

local function createRailSegment(parent: Instance, position: Vector3, length: number, alongX: boolean)
	for side = -1, 1, 2 do
		local rail = createPartAt(
			parent,
			"MineRail",
			if alongX then Vector3.new(length, 0.12, 0.18) else Vector3.new(0.18, 0.12, length),
			position + Vector3.new(if alongX then 0 else side * 0.7, 0.68, if alongX then side * 0.7 else 0),
			IRON,
			Enum.Material.Metal
		)
		rail.CanCollide = false
	end
	local ties = math.max(2, math.floor(length / 3))
	local step = length / ties
	for index = 1, ties do
		local offset = -length / 2 + (index - 0.5) * step
		local tie = createPartAt(
			parent,
			"MineTie",
			if alongX then Vector3.new(0.5, 0.12, 2) else Vector3.new(2, 0.12, 0.5),
			position + Vector3.new(if alongX then offset else 0, 0.64, if alongX then 0 else offset),
			Color3.fromRGB(86, 60, 38),
			Enum.Material.Wood
		)
		tie.CanCollide = false
	end
end

local function createMineEntrance(parent: Instance, position: Vector3, facing: number)
	local opening = createPartAt(
		parent,
		"MineOpening",
		Vector3.new(0.5, 5.6, 5),
		position + Vector3.new(facing * 0.4, 2.8, 0),
		Color3.fromRGB(18, 17, 18),
		Enum.Material.Slate
	)
	opening.CanCollide = false
	for side = -1, 1, 2 do
		createPartAt(
			parent,
			"MineFramePost",
			Vector3.new(0.7, 6.4, 0.7),
			position + Vector3.new(facing * 0.9, 3.2, side * 2.8),
			WOOD_DARK,
			Enum.Material.Wood
		)
	end
	createPartAt(
		parent,
		"MineFrameBeam",
		Vector3.new(0.9, 0.8, 6.4),
		position + Vector3.new(facing * 0.9, 6.4, 0),
		WOOD_DARK,
		Enum.Material.Wood
	)
	for side = -1, 1, 2 do
		local brace = createPart(
			parent,
			"MineBrace",
			Vector3.new(0.25, 3.6, 0.25),
			CFrame.new(position + Vector3.new(facing * 0.9, 4.6, side * 1.8)) * CFrame.Angles(math.rad(36), 0, 0),
			WOOD,
			Enum.Material.Wood
		)
		brace.CanCollide = false
	end
end

local function createTelescope(parent: Instance, position: Vector3, yaw: number)
	for index = 1, 3 do
		local angle = index * 2.1
		local leg = createPart(
			parent,
			"TelescopeLeg",
			Vector3.new(0.18, 3.4, 0.18),
			CFrame.new(position + Vector3.new(math.cos(angle) * 0.9, 1.5, math.sin(angle) * 0.9))
				* CFrame.Angles(math.rad(18), angle, math.rad(12)),
			WOOD,
			Enum.Material.Wood
		)
		leg.CanCollide = false
	end
	createPartAt(
		parent,
		"TelescopeMount",
		Vector3.new(0.6, 0.4, 0.6),
		position + Vector3.new(0, 3.2, 0),
		IRON,
		Enum.Material.Metal
	)
	local tube = createPart(
		parent,
		"TelescopeTube",
		Vector3.new(0.8, 0.8, 4.2),
		CFrame.new(position + Vector3.new(0, 4.1, 0)) * CFrame.Angles(math.rad(-28), math.rad(yaw), 0),
		BRASS,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	tube.CanCollide = false
	local lens = createPart(
		parent,
		"TelescopeLens",
		Vector3.new(0.3, 0.9, 0.9),
		CFrame.new(position + Vector3.new(0, 4.1, 0)) * CFrame.Angles(math.rad(-28), math.rad(yaw), math.rad(90)),
		Color3.fromRGB(140, 210, 255),
		Enum.Material.Glass,
		Enum.PartType.Cylinder
	)
	lens.CanCollide = false
	lens.Transparency = 0.2
end

local function createHangingPlant(parent: Instance, top: Vector3, drop: number)
	createChain(parent, top, top - Vector3.new(0, drop, 0))
	local basket = createPartAt(
		parent,
		"HangingBasket",
		Vector3.new(0.9, 0.6, 0.9),
		top - Vector3.new(0, drop, 0),
		WOOD,
		Enum.Material.WoodPlanks
	)
	basket.CanCollide = false
	for index = 1, 3 do
		local leaf = createPart(
			parent,
			"PlantLeaves",
			Vector3.new(1.4, 1.2, 1.4),
			CFrame.new(
				top
					- Vector3.new(0, drop - 0.4 + index * 0.25, 0)
					+ Vector3.new(math.cos(index * 2) * 0.5, 0, math.sin(index * 2) * 0.5)
			),
			Color3.fromRGB(78, 142, 72),
			Enum.Material.LeafyGrass,
			Enum.PartType.Ball
		)
		leaf.CanCollide = false
	end
end

--- Hoguera central: anillo de piedras, troncos, trípode y caldero colgado.
local function createCampfire(parent: Instance, position: Vector3, scale: number)
	local s = scale
	createPart(
		parent,
		"CampfireAsh",
		Vector3.new(0.18, 9 * s, 9 * s),
		CFrame.new(position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(44, 38, 34),
		Enum.Material.Ground,
		Enum.PartType.Cylinder
	)
	for index = 1, 10 do
		local angle = index * math.pi * 2 / 10
		createRock(
			parent,
			position + Vector3.new(math.cos(angle) * 4.4 * s, 0.4, math.sin(angle) * 4.4 * s),
			Vector3.new(1.4 * s, 0.9 * s, 1.2 * s),
			if index % 2 == 0 then Color3.fromRGB(96, 90, 82) else Color3.fromRGB(78, 72, 66),
			Enum.Material.Rock
		)
	end
	for index = 1, 4 do
		local angle = index * math.pi / 2 + 0.3
		local fireLog = createPart(
			parent,
			"CampfireLog",
			Vector3.new(0.6 * s, 0.6 * s, 6.4 * s),
			CFrame.new(position + Vector3.new(math.cos(angle) * 0.8 * s, 0.55, math.sin(angle) * 0.8 * s))
				* CFrame.Angles(0, angle, math.rad(12)),
			if index % 2 == 0 then WOOD_DARK else Color3.fromRGB(62, 42, 28),
			Enum.Material.Wood
		)
		fireLog.CanCollide = false
	end
	local flame = createPart(
		parent,
		"CampfireFlame",
		Vector3.new(1.8 * s, 2.4 * s, 1.8 * s),
		CFrame.new(position + Vector3.new(0, 1.55 * s, 0)),
		Color3.fromRGB(255, 120, 40),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	flame.Transparency = 0.25
	flame.CanCollide = false
	addFire(flame, Color3.fromRGB(255, 110, 35), Color3.fromRGB(255, 220, 130), 8 * s)
	addEmbers(flame, Color3.fromRGB(255, 158, 60), 16)
	addSmoke(flame, Color3.fromRGB(72, 64, 58))
	addLight(flame, Color3.fromRGB(255, 150, 70), 2.6, 40 * s)

	-- Trípode de madera y caldero de hierro.
	local apex = position + Vector3.new(0, 7.2 * s, 0)
	for index = 1, 3 do
		local angle = index * math.pi * 2 / 3
		local foot = position + Vector3.new(math.cos(angle) * 4.1 * s, 0.15, math.sin(angle) * 4.1 * s)
		local delta = apex - foot
		createPart(
			parent,
			"CampfireTripod",
			Vector3.new(0.24 * s, 0.24 * s, delta.Magnitude),
			CFrame.lookAt(foot + delta / 2, apex),
			WOOD_DARK,
			Enum.Material.Wood
		).CanCollide =
			false
	end
	createChain(parent, apex, position + Vector3.new(0, 4.9 * s, 0))
	local cauldron = createPart(
		parent,
		"CampfireCauldron",
		Vector3.new(2.2 * s, 2.0 * s, 2.2 * s),
		CFrame.new(position + Vector3.new(0, 4.4 * s, 0)),
		IRON,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	cauldron.CanCollide = false
	createPart(
		parent,
		"CampfireCauldronRim",
		Vector3.new(0.25 * s, 2.1 * s, 2.1 * s),
		CFrame.new(position + Vector3.new(0, 5.2 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		IRON,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	).CanCollide =
		false
end

type KioskDef = {
	Label: string,
	Color: Color3,
	ActionText: string,
	Kind: string,
	X: number,
	Z: number,
	OnTriggered: (Player) -> (),
}

local function createKiosk(parent: Instance, position: Vector3, target: Vector3, def: KioskDef): Part
	local color = def.Color
	local label = def.Label
	local base =
		CFrame.lookAt(Vector3.new(position.X, FLOOR_TOP, position.Z), Vector3.new(target.X, FLOOR_TOP, target.Z))

	-- Puestos de artesano grandes: el jugador y el tendero caben de sobra.
	local SCALE_X = 1.55
	local SCALE_Y = 1.28
	local SCALE_Z = 1.5

	local function part(
		name: string,
		size: Vector3,
		cframe: CFrame,
		partColor: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	): Part
		return createPart(
			parent,
			name,
			Vector3.new(size.X * SCALE_X, size.Y * SCALE_Y, size.Z * SCALE_Z),
			cframe,
			partColor,
			material,
			shape
		)
	end

	local function at(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x * SCALE_X, y * SCALE_Y, z * SCALE_Z)
	end

	local function world(x: number, y: number, z: number): Vector3
		return (base * CFrame.new(x * SCALE_X, y * SCALE_Y, z * SCALE_Z)).Position
	end

	-- Tarima de piedra y alfombra de tela: nada de plástico pintado.
	local pad = part(`Kiosk_{label}`, Vector3.new(9, 0.12, 9.4), at(0, 0.06, 0), STONE, Enum.Material.Cobblestone)
	local prompt = createPrompt(pad, def.ActionText, label, 0)
	prompt.Triggered:Connect(def.OnTriggered)

	for side = -1, 1, 2 do
		part("KioskDeckEdge", Vector3.new(0.3, 0.18, 9.4), at(side * 4.35, 0.09, 0), WOOD_DARK, Enum.Material.Wood)
	end

	part("KioskRug", Vector3.new(5.2, 0.04, 3.8), at(0, 0.16, -1.7), color:Lerp(WOOD_DARK, 0.35), Enum.Material.Fabric)
	for side = -1, 1, 2 do
		part("KioskRugTrim", Vector3.new(0.18, 0.05, 3.8), at(side * 2.4, 0.19, -1.7), CANVAS, Enum.Material.Fabric)
	end

	-- Estructura de madera: postes gruesos, paneles laterales y mostrador de tablón.
	for side = -1, 1, 2 do
		part("KioskPostFront", Vector3.new(0.62, 6.2, 0.62), at(side * 4.5, 3.1, -3.7), WOOD, Enum.Material.Wood)
		part("KioskPostBack", Vector3.new(0.62, 7.2, 0.62), at(side * 4.5, 3.6, 4.6), WOOD_DARK, Enum.Material.Wood)
		part("KioskSidePanel", Vector3.new(0.22, 3.1, 7.1), at(side * 4.45, 1.55, 0.55), WOOD, Enum.Material.WoodPlanks)
		part(
			"KioskSideBrace",
			Vector3.new(0.18, 0.18, 4.6),
			at(side * 4.42, 3.9, 1.1) * CFrame.Angles(math.rad(38), 0, 0),
			WOOD_DARK,
			Enum.Material.Wood
		)
	end

	for index = 1, 5 do
		local x = -3.6 + (index - 1) * 1.8
		part(
			"KioskBackPlank",
			Vector3.new(1.72, 4.7, 0.22),
			at(x, 2.35, 4.55),
			if index % 2 == 0 then WOOD else WOOD:Lerp(WOOD_LIGHT, 0.28),
			Enum.Material.WoodPlanks
		)
	end

	part("KioskCounter", Vector3.new(9.0, 1.1, 1.5), at(0, 0.55, 1.55), WOOD, Enum.Material.WoodPlanks)
	part("KioskCounterTop", Vector3.new(9.6, 0.18, 1.9), at(0, 1.18, 1.55), WOOD_LIGHT, Enum.Material.Wood)
	part(
		"KioskCounterPanel",
		Vector3.new(8.6, 0.62, 0.08),
		at(0, 0.6, 0.79),
		color:Lerp(WOOD, 0.3),
		Enum.Material.Fabric
	)
	part("KioskCounterRunner", Vector3.new(8.9, 0.04, 1.4), at(0, 1.27, 1.55), color, Enum.Material.Fabric)
	part("KioskCounterTrim", Vector3.new(8.9, 0.08, 0.16), at(0, 1.285, 0.9), CANVAS, Enum.Material.Fabric)
	for index = 1, 9 do
		part(
			"CounterNail",
			Vector3.new(0.12, 0.12, 0.12),
			at(-4.1 + (index - 1) * 1.02, 0.72, 0.74),
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
	end

	-- Tejado a dos aguas con vigas vistas: lona tensada, no una bandeja plana.
	for side = -1, 1, 2 do
		local roof = at(0, 6.35, side * 2.45) * CFrame.Angles(math.rad(side * 17), 0, 0)
		part("KioskRoof", Vector3.new(11.2, 0.16, 5.5), roof, CANVAS, Enum.Material.Fabric)
		part(
			"KioskRoofRidge",
			Vector3.new(11.35, 0.28, 0.3),
			roof * CFrame.new(0, 0.14, -2.55),
			WOOD_DARK,
			Enum.Material.WoodPlanks
		)
		part(
			"KioskRoofFascia",
			Vector3.new(11.35, 0.34, 0.2),
			roof * CFrame.new(0, 0.1, 2.62),
			WOOD_DARK,
			Enum.Material.WoodPlanks
		)
		for index = 1, 5 do
			local x = -4.4 + (index - 1) * 2.2
			part("KioskRoofRib", Vector3.new(0.16, 0.2, 5.35), roof * CFrame.new(x, -0.14, 0), WOOD, Enum.Material.Wood)
		end
	end
	part("KioskRidgeBeam", Vector3.new(11.7, 0.36, 0.36), at(0, 6.42, 0), WOOD_DARK, Enum.Material.WoodPlanks)
	for index = 1, 8 do
		local x = -5.2 + (index - 0.5) * 1.3
		part(
			"KioskValance",
			Vector3.new(1.2, 0.6, 0.12),
			at(x, 5.55, -4.62),
			if index % 2 == 0 then color else CANVAS,
			Enum.Material.Fabric
		)
	end

	local sign = part("KioskSign", Vector3.new(7.2, 1.25, 0.22), at(0, 4.85, -4.25), WOOD_DARK, Enum.Material.Wood)
	createSurfaceSign(sign, label, Enum.NormalId.Front, CANVAS, nil, Enum.Font.Garamond)
	for side = -1, 1, 2 do
		part(
			"SignRope",
			Vector3.new(0.07, 0.5, 0.07),
			at(side * 2.85, 5.65, -4.25),
			Color3.fromRGB(70, 54, 34),
			Enum.Material.Fabric
		)
	end

	createHangingLamp(parent, world(4.25, 5.75, -2.8), 0.9, color:Lerp(IRON, 0.4), false)
	createBell(parent, world(3.45, 1.28, 1.55))

	-- Vela del mostrador: luz local mínima, la cueva sigue siendo oscura.
	local candle = part(
		"Candle",
		Vector3.new(0.26, 0.55, 0.26),
		at(2.9, 1.55, 1.55),
		Color3.fromRGB(238, 228, 198),
		Enum.Material.Fabric
	)
	local counterCandleFlame = part(
		"CandleFlame",
		Vector3.new(0.16, 0.28, 0.16),
		at(2.9, 1.95, 1.55),
		Color3.fromRGB(255, 186, 92),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	counterCandleFlame.CanCollide = false
	addLight(counterCandleFlame, Color3.fromRGB(255, 168, 88), 0.5, 7)
	candle.CanCollide = false

	local crateSide = if def.X < 0 then 1 else -1
	createCrate(parent, world(crateSide * 3.3, 0, -0.6), 2.2, WOOD_LIGHT)

	if def.Kind == "pickaxes" then
		part("PickaxeBoard", Vector3.new(7.6, 3.2, 0.16), at(0, 2.55, 4.42), WOOD_DARK, Enum.Material.WoodPlanks)
		local heads: { Color3 } = {
			Color3.fromRGB(168, 176, 190),
			Color3.fromRGB(214, 132, 74),
			Color3.fromRGB(176, 122, 226),
		}
		for index = 1, 3 do
			local x = -2.4 + (index - 1) * 2.4
			local tilt = if index == 1 then -9 elseif index == 3 then 8 else 0
			local pickaxe = at(x, 1.75, 4.22) * CFrame.Angles(0, 0, math.rad(tilt))
			part("PickaxeHandle", Vector3.new(0.26, 2.7, 0.26), pickaxe, WOOD_LIGHT, Enum.Material.Wood)
			part(
				"PickaxeGrip",
				Vector3.new(0.32, 0.34, 0.32),
				pickaxe * CFrame.new(0, -0.95, 0),
				Color3.fromRGB(86, 58, 38),
				Enum.Material.Fabric
			)
			part(
				"PickaxeHead",
				Vector3.new(1.9, 0.32, 0.34),
				pickaxe * CFrame.new(0, 1.28, 0),
				heads[index],
				Enum.Material.Metal
			)
			part(
				"PickaxeTip",
				Vector3.new(0.4, 0.32, 0.34),
				pickaxe * CFrame.new(-0.95, 1.28, 0) * CFrame.Angles(0, 0, math.rad(28)),
				heads[index],
				Enum.Material.Metal
			)
			part(
				"PickaxeTip",
				Vector3.new(0.4, 0.32, 0.34),
				pickaxe * CFrame.new(0.95, 1.28, 0) * CFrame.Angles(0, 0, math.rad(-28)),
				heads[index],
				Enum.Material.Metal
			)
		end
		createRock(
			parent,
			world(-3.0, 1.75, 1.55),
			Vector3.new(1.5, 0.9, 1.2),
			Color3.fromRGB(96, 88, 78),
			Enum.Material.Rock
		)
		for index = 1, 3 do
			local chunk = part(
				"RockOre",
				Vector3.new(0.32, 0.32, 0.32),
				at(-3.35 + index * 0.28, 2.1, 1.35 + (index % 2) * 0.3),
				heads[index],
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
			chunk.CanCollide = false
		end
		part("AnvilBase", Vector3.new(1.5, 0.5, 0.8), at(2.8, 0.25, -2.5), IRON, Enum.Material.Metal)
		part("AnvilTop", Vector3.new(1.9, 0.4, 1.0), at(2.8, 0.65, -2.5), IRON, Enum.Material.Metal)
		part("AnvilHorn", Vector3.new(0.7, 0.28, 0.28), at(1.8, 0.65, -2.5), IRON, Enum.Material.Metal)
	elseif def.Kind == "shop" then
		for shelf = 1, 2 do
			local y = if shelf == 1 then 2.3 else 3.3
			part("ShopShelf", Vector3.new(8.4, 0.18, 1.0), at(0, y, 4.05), WOOD_LIGHT, Enum.Material.WoodPlanks)
			for side = -1, 1, 2 do
				part(
					"ShopShelfBracket",
					Vector3.new(0.16, 0.5, 0.7),
					at(side * 3.9, y - 0.3, 4.05),
					IRON,
					Enum.Material.Metal
				)
			end
		end
		local jars: { Color3 } = {
			Color3.fromRGB(220, 80, 70),
			Color3.fromRGB(80, 130, 210),
			Color3.fromRGB(90, 170, 90),
			Color3.fromRGB(230, 190, 80),
			Color3.fromRGB(160, 100, 200),
			Color3.fromRGB(220, 140, 70),
		}
		for index = 1, 6 do
			local x = -3.5 + (index - 1) * 1.4
			local shelfY = if index % 2 == 0 then 2.3 else 3.3
			local jar = part(
				"ShopJar",
				Vector3.new(0.55, 0.8, 0.55),
				at(x, shelfY + 0.5, 4.02),
				Color3.fromRGB(220, 232, 235),
				Enum.Material.Glass
			)
			jar.Transparency = 0.35
			part(
				"ShopJarGoods",
				Vector3.new(0.42, 0.45, 0.42),
				at(x, shelfY + 0.35, 4.02),
				jars[index],
				Enum.Material.Fabric
			)
			part("ShopJarLid", Vector3.new(0.6, 0.12, 0.6), at(x, shelfY + 0.95, 4.02), BRASS, Enum.Material.Metal)
		end
		local fabrics: { Color3 } = {
			Color3.fromRGB(190, 70, 80),
			Color3.fromRGB(70, 130, 160),
			Color3.fromRGB(210, 170, 80),
		}
		for index = 1, 3 do
			part(
				"FabricBolt",
				Vector3.new(1.0, 0.32, 0.7),
				at(-2.4 + (index - 1) * 1.1, 1.43, 1.55),
				fabrics[index],
				Enum.Material.Fabric
			)
		end
		part("ScaleBase", Vector3.new(1.1, 0.18, 0.9), at(2.0, 1.35, 1.55), IRON, Enum.Material.Metal)
		part("ScalePost", Vector3.new(0.12, 0.9, 0.12), at(2.0, 1.8, 1.55), BRASS, Enum.Material.Metal)
		part("ScaleBeam", Vector3.new(1.6, 0.08, 0.08), at(2.0, 2.2, 1.55), BRASS, Enum.Material.Metal)
		for side = -1, 1, 2 do
			part("ScalePan", Vector3.new(0.5, 0.08, 0.5), at(2.0 + side * 0.7, 2.0, 1.55), BRASS, Enum.Material.Metal)
			part(
				"ScaleWire",
				Vector3.new(0.04, 0.25, 0.04),
				at(2.0 + side * 0.7, 2.1, 1.55),
				BRASS,
				Enum.Material.Metal
			)
		end
		createSack(parent, world(-3.6, 0, 2.8), 0.9, Color3.fromRGB(190, 164, 116))
		createSack(parent, world(3.5, 0, 3.1), 0.8, Color3.fromRGB(170, 146, 104))
	elseif def.Kind == "pets" then
		local kennelX = -2.3
		local kennelZ = 3.5
		part(
			"KennelBack",
			Vector3.new(2.6, 2.2, 0.16),
			at(kennelX, 1.1, kennelZ + 1.15),
			WOOD,
			Enum.Material.WoodPlanks
		)
		for side = -1, 1, 2 do
			part(
				"KennelSide",
				Vector3.new(0.16, 2.2, 2.4),
				at(kennelX + side * 1.25, 1.1, kennelZ),
				WOOD_DARK,
				Enum.Material.WoodPlanks
			)
		end
		part("KennelRoof", Vector3.new(2.9, 0.2, 2.7), at(kennelX, 2.25, kennelZ), color, Enum.Material.WoodPlanks)
		part(
			"KennelDoor",
			Vector3.new(1.0, 1.5, 0.1),
			at(kennelX, 0.9, kennelZ - 1.22),
			Color3.fromRGB(30, 24, 22),
			Enum.Material.Wood
		)
		local bed = part(
			"PetBed",
			Vector3.new(2.2, 0.35, 1.6),
			at(2.4, 0.3, 0.1),
			Color3.fromRGB(186, 72, 78),
			Enum.Material.Fabric
		)
		bed.CanCollide = false
		for side = -1, 1, 2 do
			part(
				"PetBedRim",
				Vector3.new(0.3, 0.45, 1.6),
				at(2.4 + side * 1.0, 0.42, 0.1),
				Color3.fromRGB(220, 200, 168),
				Enum.Material.Fabric
			)
		end
		local ball = part(
			"PetBall",
			Vector3.new(0.5, 0.5, 0.5),
			at(-1.3, 1.53, 1.55),
			Color3.fromRGB(78, 156, 232),
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		ball.CanCollide = false
		part(
			"PetBone",
			Vector3.new(0.8, 0.18, 0.18),
			at(0.2, 1.53, 1.55),
			Color3.fromRGB(236, 224, 190),
			Enum.Material.Fabric
		)
		for side = -1, 1, 2 do
			part(
				"PetBoneEnd",
				Vector3.new(0.28, 0.28, 0.28),
				at(0.2 + side * 0.42, 1.53, 1.55),
				Color3.fromRGB(236, 224, 190),
				Enum.Material.Fabric,
				Enum.PartType.Ball
			)
		end
		local mouse = part(
			"PetMouse",
			Vector3.new(0.55, 0.4, 0.7),
			at(1.8, 1.55, 1.55),
			Color3.fromRGB(140, 140, 150),
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		mouse.CanCollide = false
		for side = -1, 1, 2 do
			part(
				"PetMouseEar",
				Vector3.new(0.28, 0.28, 0.12),
				at(1.8 + side * 0.22, 1.8, 1.5),
				Color3.fromRGB(230, 140, 180),
				Enum.Material.Fabric,
				Enum.PartType.Ball
			)
		end
		part(
			"PetBowl",
			Vector3.new(0.7, 0.28, 0.7),
			at(-2.5, 1.4, 1.55),
			Color3.fromRGB(80, 170, 180),
			Enum.Material.Fabric
		)
		part(
			"PetFood",
			Vector3.new(0.5, 0.12, 0.5),
			at(-2.5, 1.52, 1.55),
			Color3.fromRGB(120, 82, 48),
			Enum.Material.Fabric
		)
		part(
			"PetBowl",
			Vector3.new(0.7, 0.28, 0.7),
			at(-3.4, 1.4, 1.55),
			Color3.fromRGB(200, 110, 90),
			Enum.Material.Fabric
		)
		part(
			"PetFood",
			Vector3.new(0.5, 0.12, 0.5),
			at(-3.4, 1.52, 1.55),
			Color3.fromRGB(120, 170, 90),
			Enum.Material.Fabric
		)
		part(
			"LeashHook",
			Vector3.new(0.18, 0.18, 0.18),
			at(3.85, 3.3, 4.35),
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		local leash = part(
			"Leash",
			Vector3.new(0.12, 2.4, 0.06),
			at(3.85, 2.0, 4.32),
			Color3.fromRGB(120, 76, 52),
			Enum.Material.Fabric
		)
		leash.CanCollide = false
	elseif def.Kind == "fusion" then
		part("FusionBase", Vector3.new(3.2, 2.4, 2.6), at(2.2, 1.2, 3.5), IRON, Enum.Material.Metal)
		part("FusionTrim", Vector3.new(3.3, 0.18, 2.7), at(2.2, 2.4, 3.5), BRASS, Enum.Material.Metal)
		local chamber = part(
			"FusionChamber",
			Vector3.new(1.8, 2.6, 1.8),
			at(2.2, 3.5, 3.5),
			Color3.fromRGB(190, 240, 255),
			Enum.Material.Glass
		)
		chamber.Transparency = 0.45
		local core = part(
			"FusionCore",
			Vector3.new(1.1, 1.1, 1.1),
			at(2.2, 3.4, 3.5),
			Color3.fromRGB(255, 220, 90),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		core.CanCollide = false
		addLight(core, Color3.fromRGB(255, 210, 80), 1.6, 18)
		addSparkles(core, Color3.fromRGB(255, 240, 160), 3)
		part("FusionHopper", Vector3.new(2.2, 0.5, 2.2), at(2.2, 5.0, 3.5), IRON, Enum.Material.Metal)
		part("FusionPipe", Vector3.new(0.5, 2.2, 0.5), at(3.5, 4.2, 3.5), IRON, Enum.Material.Metal)
		part("FusionGauge", Vector3.new(0.7, 0.7, 0.16), at(2.2, 4.2, 2.2), CANVAS, Enum.Material.Metal)
		part(
			"FusionNeedle",
			Vector3.new(0.08, 0.3, 0.06),
			at(2.2, 4.28, 2.28) * CFrame.Angles(0, 0, math.rad(35)),
			Color3.fromRGB(200, 60, 50),
			Enum.Material.Neon
		)
		part(
			"FusionLever",
			Vector3.new(0.16, 0.8, 0.16),
			at(0.85, 2.9, 3.2) * CFrame.Angles(0, 0, math.rad(-22)),
			IRON,
			Enum.Material.Metal
		)
		part(
			"FusionLeverKnob",
			Vector3.new(0.34, 0.34, 0.34),
			at(0.7, 3.25, 3.2),
			color,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		addSmoke(
			part("FusionSmoke", Vector3.new(0.8, 0.7, 0.8), at(3.5, 5.4, 3.5), IRON, Enum.Material.Metal),
			Color3.fromRGB(180, 190, 200)
		)

		-- Caldera auxiliar, tubería y engranajes: la máquina se lee como taller real.
		part(
			"FusionBoiler",
			Vector3.new(2.3, 1.8, 1.8),
			at(-3.1, 1.3, 3.8) * CFrame.Angles(0, 0, math.rad(90)),
			IRON,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		part(
			"FusionBoilerBand",
			Vector3.new(0.18, 1.95, 1.95),
			at(-3.1, 1.15, 3.8) * CFrame.Angles(0, 0, math.rad(90)),
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		part(
			"FusionBoilerTop",
			Vector3.new(0.7, 1.1, 1.1),
			at(-3.1, 2.65, 3.8) * CFrame.Angles(0, 0, math.rad(90)),
			IRON,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		part("FusionChimney", Vector3.new(0.38, 2.4, 0.38), at(-3.1, 3.85, 3.8), IRON, Enum.Material.Metal)
		part("FusionPipeRun", Vector3.new(4.2, 0.3, 0.3), at(-1.0, 2.9, 3.8), BRASS, Enum.Material.Metal)
		for index = 1, 8 do
			local angle = index / 8 * math.pi * 2
			part(
				"BoilerRivet",
				Vector3.new(0.16, 0.16, 0.16),
				at(-3.1 + math.cos(angle) * 0.82, 1.35 + math.sin(angle) * 0.82, 3.05),
				BRASS,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
		for index = 1, 2 do
			local gearX = -0.2 + index * 1.15
			local gear = part(
				"FusionGear",
				Vector3.new(0.2, 1.0 - index * 0.16, 1.0 - index * 0.16),
				at(gearX, 2.15, 4.18) * CFrame.Angles(0, math.rad(90), 0),
				BRASS,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
			gear.CanCollide = false
			for tooth = 1, 8 do
				local angle = tooth / 8 * math.pi * 2
				part(
					"FusionGearTooth",
					Vector3.new(0.26, 0.24, 0.24),
					at(
						gearX + math.cos(angle) * (0.52 - index * 0.08),
						2.15 + math.sin(angle) * (0.52 - index * 0.08),
						4.18
					),
					IRON,
					Enum.Material.Metal
				)
			end
		end
		createRock(
			parent,
			world(3.45, 0.3, 4.3),
			Vector3.new(1.7, 0.9, 1.3),
			Color3.fromRGB(42, 40, 42),
			Enum.Material.Basalt
		)
		part("EggBelt", Vector3.new(4.4, 0.12, 1.0), at(-1.8, 1.36, 1.55), IRON, Enum.Material.Metal)
		for index = 1, 2 do
			part(
				"EggRoller",
				Vector3.new(0.22, 1.0, 1.0),
				at(-1.8 + (index - 1.5) * 2.0, 1.26, 1.55) * CFrame.Angles(0, 0, math.rad(90)),
				BRASS,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
		end
		local eggs: { Color3 } = {
			Color3.fromRGB(245, 238, 218),
			Color3.fromRGB(242, 196, 70),
			Color3.fromRGB(176, 120, 230),
		}
		for index = 1, 3 do
			local egg = part(
				"Egg",
				Vector3.new(0.55, 0.78, 0.55),
				at(-3.2 + index * 1.0, 1.92, 1.55),
				eggs[index],
				Enum.Material.Marble,
				Enum.PartType.Ball
			)
			egg.CanCollide = false
		end
		createCrate(parent, world(-3.4, 0, 3.2), 1.8, WOOD_LIGHT)
		for index = 1, 3 do
			local egg = part(
				"BasketEgg",
				Vector3.new(0.4, 0.56, 0.4),
				at(-3.7 + index * 0.38, 1.65, 3.2),
				eggs[index],
				Enum.Material.Marble,
				Enum.PartType.Ball
			)
			egg.CanCollide = false
		end
	elseif def.Kind == "achievements" then
		part(
			"TrophyCabinet",
			Vector3.new(5.6, 3.6, 1.0),
			at(0, 1.8, 3.9),
			Color3.fromRGB(62, 42, 26),
			Enum.Material.Wood
		)
		part(
			"CabinetBack",
			Vector3.new(5.2, 3.3, 0.16),
			at(0, 1.8, 3.45),
			Color3.fromRGB(40, 30, 24),
			Enum.Material.WoodPlanks
		)
		for shelf = 1, 2 do
			part(
				"CabinetShelf",
				Vector3.new(5.1, 0.12, 0.8),
				at(0, 1.2 + shelf * 0.85, 3.85),
				WOOD_LIGHT,
				Enum.Material.Wood
			)
		end
		local medalColors: { Color3 } = {
			Color3.fromRGB(226, 186, 80),
			Color3.fromRGB(198, 204, 214),
			Color3.fromRGB(186, 112, 62),
		}
		for index = 1, 3 do
			local x = -1.7 + (index - 1) * 1.7
			local y = if index == 2 then 2.05 else 1.32
			part("TrophyBase", Vector3.new(0.8, 0.22, 0.8), at(x, y, 3.9), WOOD_DARK, Enum.Material.Marble)
			part(
				"TrophyStem",
				Vector3.new(0.16, 0.55, 0.16),
				at(x, y + 0.38, 3.9),
				medalColors[index],
				Enum.Material.Metal
			)
			local cup = part(
				"TrophyCup",
				Vector3.new(0.62, 0.62, 0.62),
				at(x, y + 0.85, 3.9),
				medalColors[index],
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
			cup.CanCollide = false
		end
		local glass = part(
			"CabinetGlass",
			Vector3.new(5.0, 2.9, 0.06),
			at(0, 1.9, 3.4),
			Color3.fromRGB(190, 230, 240),
			Enum.Material.Glass
		)
		glass.Transparency = 0.5
		glass.CanCollide = false
		part("MedalStand", Vector3.new(0.8, 0.18, 0.5), at(2.9, 1.36, 1.55), WOOD_DARK, Enum.Material.Wood)
		local medal = part(
			"Medal",
			Vector3.new(0.55, 0.55, 0.1),
			at(2.9, 1.8, 1.55),
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		medal.CFrame = medal.CFrame * CFrame.Angles(0, 0, math.rad(90))
		medal.CanCollide = false
		for index = 1, 3 do
			local certificate = part(
				"Certificate",
				Vector3.new(0.75, 0.52, 0.08),
				at(-1.6 + (index - 1) * 1.6, 4.05, 4.42),
				Color3.fromRGB(238, 228, 198),
				Enum.Material.Fabric
			)
			createSurfaceSign(
				certificate,
				`{index}º`,
				Enum.NormalId.Front,
				if index == 1 then Color3.fromRGB(196, 150, 40) else Color3.fromRGB(70, 70, 80),
				nil,
				Enum.Font.Garamond
			)
		end
	elseif def.Kind == "daily" or def.Kind == "weekly" then
		local weekly = def.Kind == "weekly"
		local boardWidth = if weekly then 6.8 else 5.6
		local paperCount = if weekly then 6 else 4
		part("QuestBoard", Vector3.new(boardWidth, 3.0, 0.18), at(0, 3.1, 4.52), WOOD_DARK, Enum.Material.Wood)
		part(
			"QuestCork",
			Vector3.new(boardWidth - 0.4, 2.6, 0.06),
			at(0, 3.1, 4.4),
			Color3.fromRGB(176, 138, 90),
			Enum.Material.Sand
		)
		local paperColors: { Color3 } = {
			Color3.fromRGB(246, 242, 226),
			Color3.fromRGB(196, 222, 246),
			Color3.fromRGB(246, 222, 166),
			Color3.fromRGB(232, 176, 196),
			Color3.fromRGB(190, 228, 190),
			Color3.fromRGB(216, 196, 246),
		}
		for index = 1, paperCount do
			local x = -boardWidth / 2 + index * (boardWidth / (paperCount + 1))
			local y = if index % 2 == 0 then 3.55 else 2.65
			local paper = part(
				"QuestPaper",
				Vector3.new(0.75, 1.0, 0.06),
				at(x, y, 4.34) * CFrame.Angles(0, 0, math.rad((index % 3) * 4 - 4)),
				paperColors[index],
				Enum.Material.Fabric
			)
			paper.CanCollide = false
			part(
				"QuestPin",
				Vector3.new(0.12, 0.12, 0.12),
				at(x, y + 0.38, 4.28),
				BRASS,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
		if weekly then
			part("WeeklyBanner", Vector3.new(7.0, 0.6, 0.12), at(0, 4.85, 4.4), color, Enum.Material.Fabric)
			local chest =
				part("WeeklyChest", Vector3.new(2.2, 1.3, 1.4), at(3.3, 0.65, 3.3), WOOD, Enum.Material.WoodPlanks)
			chest.CanCollide = false
			for band = 1, 2 do
				part("ChestBand", Vector3.new(2.3, 0.12, 1.5), at(3.3, band * 0.45, 3.3), BRASS, Enum.Material.Metal)
			end
			local lid = part(
				"ChestLid",
				Vector3.new(2.3, 0.22, 1.5),
				at(3.3, 1.45, 3.55) * CFrame.Angles(math.rad(-24), 0, 0),
				WOOD_LIGHT,
				Enum.Material.WoodPlanks
			)
			lid.CanCollide = false
			for index = 1, 3 do
				local coin = part(
					"Coin",
					Vector3.new(0.28, 0.08, 0.28),
					at(2.9 + index * 0.3, 1.35, 3.2),
					BRASS,
					Enum.Material.Metal,
					Enum.PartType.Cylinder
				)
				coin.CFrame = coin.CFrame * CFrame.Angles(0, 0, math.rad(90))
				coin.CanCollide = false
			end
		end
		part(
			"DeskSlope",
			Vector3.new(2.4, 0.18, 1.2),
			at(-2.4, 1.45, 1.55) * CFrame.Angles(math.rad(-12), 0, 0),
			WOOD,
			Enum.Material.Wood
		)
		part(
			"Inkpot",
			Vector3.new(0.32, 0.38, 0.32),
			at(-3.1, 1.6, 1.55),
			Color3.fromRGB(30, 30, 36),
			Enum.Material.Glass
		)
		local quill = part(
			"Quill",
			Vector3.new(0.07, 1.1, 0.07),
			at(-2.8, 1.95, 1.55) * CFrame.Angles(math.rad(12), 0, math.rad(-28)),
			Color3.fromRGB(244, 238, 218),
			Enum.Material.Fabric
		)
		quill.CanCollide = false
		part(
			"HourglassTop",
			Vector3.new(0.36, 0.36, 0.36),
			at(0.2, 1.72, 1.55),
			Color3.fromRGB(210, 230, 235),
			Enum.Material.Glass,
			Enum.PartType.Ball
		)
		part(
			"HourglassBottom",
			Vector3.new(0.36, 0.36, 0.36),
			at(0.2, 1.38, 1.55),
			Color3.fromRGB(210, 230, 235),
			Enum.Material.Glass,
			Enum.PartType.Ball
		)
		part(
			"HourglassSand",
			Vector3.new(0.2, 0.2, 0.2),
			at(0.2, 1.4, 1.55),
			Color3.fromRGB(232, 196, 110),
			Enum.Material.Sand,
			Enum.PartType.Ball
		)
		part("HourglassBase", Vector3.new(0.55, 0.1, 0.55), at(0.2, 1.24, 1.55), WOOD_DARK, Enum.Material.Wood)
	elseif def.Kind == "streak" then
		local hearthX = 2.4
		local hearthZ = 3.0
		for index = 1, 7 do
			local angle = index * math.pi * 2 / 7
			createRock(
				parent,
				world(hearthX + math.cos(angle) * 1.35, 0.35, hearthZ + math.sin(angle) * 1.35),
				Vector3.new(0.9, 0.7, 0.9),
				Color3.fromRGB(96, 88, 82),
				Enum.Material.Rock
			)
		end
		for index = 1, 2 do
			local fireLog = part(
				"FireLog",
				Vector3.new(0.35, 2.0, 0.35),
				at(hearthX, 0.6, hearthZ) * CFrame.Angles(math.rad(58), math.rad(index * 90), 0),
				Color3.fromRGB(74, 48, 30),
				Enum.Material.Wood
			)
			fireLog.CanCollide = false
		end
		local flame = part(
			"HearthFlame",
			Vector3.new(1.0, 1.8, 1.0),
			at(hearthX, 1.5, hearthZ),
			Color3.fromRGB(255, 120, 40),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		flame.Transparency = 0.2
		flame.CanCollide = false
		addFire(flame, Color3.fromRGB(255, 120, 30), Color3.fromRGB(255, 220, 120), 5)
		addLight(flame, Color3.fromRGB(255, 140, 60), 1.8, 18)
		addEmbers(flame, Color3.fromRGB(255, 150, 60), 16)
		part("StreakBoard", Vector3.new(4.8, 2.6, 0.2), at(0, 3.0, 4.5), WOOD_DARK, Enum.Material.Wood)
		for index = 1, 7 do
			local x = -2.1 + (index - 1) * 0.7
			part(
				"StreakDay",
				Vector3.new(0.5, 0.5, 0.08),
				at(x, 3.0, 4.35),
				if index <= 5 then Color3.fromRGB(255, 180, 60) else Color3.fromRGB(70, 62, 56),
				if index <= 5 then Enum.Material.Neon else Enum.Material.WoodPlanks
			)
		end
		part(
			"Candle",
			Vector3.new(0.3, 0.6, 0.3),
			at(-2.7, 1.57, 1.55),
			Color3.fromRGB(236, 228, 206),
			Enum.Material.Fabric
		)
		local candleFlame = part(
			"CandleFlame",
			Vector3.new(0.18, 0.3, 0.18),
			at(-2.7, 1.98, 1.55),
			Color3.fromRGB(255, 190, 80),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		candleFlame.CanCollide = false
		addLight(candleFlame, Color3.fromRGB(255, 180, 90), 0.7, 8)
		local mug = part(
			"Mug",
			Vector3.new(0.45, 0.5, 0.45),
			at(-1.5, 1.52, 1.55),
			Color3.fromRGB(120, 82, 52),
			Enum.Material.Fabric
		)
		mug.CanCollide = false
	elseif def.Kind == "event" then
		part(
			"BuntingCable",
			Vector3.new(9.4, 0.05, 0.05),
			at(0, 5.15, -3.35),
			Color3.fromRGB(70, 54, 34),
			Enum.Material.Fabric
		)
		local flags: { Color3 } = {
			Color3.fromRGB(232, 88, 88),
			Color3.fromRGB(242, 196, 80),
			Color3.fromRGB(92, 170, 220),
			Color3.fromRGB(120, 190, 110),
			Color3.fromRGB(200, 120, 220),
			Color3.fromRGB(240, 140, 70),
			Color3.fromRGB(240, 220, 140),
		}
		for index = 1, 7 do
			local x = -4.2 + (index - 1) * 1.4
			local flag = part(
				"BuntingFlag",
				Vector3.new(0.55, 0.7, 0.06),
				at(x, 4.78, -3.32),
				flags[index],
				Enum.Material.Fabric
			)
			flag.CanCollide = false
		end
		createChain(parent, world(1.9, 5.55, 2.8), world(1.9, 3.45, 2.8))
		local pinata = part(
			"Pinata",
			Vector3.new(1.15, 1.15, 1.15),
			at(1.9, 2.85, 2.8),
			Color3.fromRGB(240, 90, 150),
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		pinata.CanCollide = false
		for index = 1, 6 do
			local angle = index * math.pi / 3
			part(
				"PinataBump",
				Vector3.new(0.35, 0.35, 0.35),
				at(1.9 + math.cos(angle) * 0.65, 2.85 + math.sin(index) * 0.2, 2.8 + math.sin(angle) * 0.65),
				flags[(index % #flags) + 1],
				Enum.Material.Fabric,
				Enum.PartType.Ball
			)
		end
		addSparkles(pinata, Color3.fromRGB(255, 230, 120), 3)
		createCrate(parent, world(3.4, 0, 3.2), 1.9, WOOD_LIGHT)
		local fireworks: { Color3 } = {
			Color3.fromRGB(230, 80, 70),
			Color3.fromRGB(240, 196, 80),
			Color3.fromRGB(80, 150, 230),
			Color3.fromRGB(120, 200, 120),
		}
		for index = 1, 4 do
			local x = 2.9 + (index - 1) * 0.35
			part("Firework", Vector3.new(0.22, 1.4, 0.22), at(x, 2.2, 3.2), fireworks[index], Enum.Material.Fabric)
			part(
				"FireworkTip",
				Vector3.new(0.28, 0.28, 0.28),
				at(x, 3.0, 3.2),
				Color3.fromRGB(255, 220, 120),
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
		end
		part("EventBoard", Vector3.new(5.4, 2.4, 0.18), at(0, 3.0, 4.5), WOOD_DARK, Enum.Material.Wood)
		local boardSign = part(
			"EventBoardPaper",
			Vector3.new(5.0, 2.0, 0.05),
			at(0, 3.0, 4.4),
			Color3.fromRGB(250, 230, 160),
			Enum.Material.Fabric
		)
		createSurfaceSign(
			boardSign,
			"¡HOY HAY EVENTO!",
			Enum.NormalId.Front,
			Color3.fromRGB(180, 40, 40),
			nil,
			Enum.Font.Fantasy
		)
	elseif def.Kind == "shortcuts" then
		for side = -1, 1, 2 do
			part("ShortcutPillar", Vector3.new(0.9, 4.4, 0.9), at(side * 2.7, 2.2, 3.6), STONE, Enum.Material.Rock)
			for rune = 1, 2 do
				part(
					"ShortcutRune",
					Vector3.new(0.18, 0.5, 0.18),
					at(side * 2.7, 1.6 + rune * 0.8, 3.13),
					color,
					Enum.Material.Neon
				)
			end
		end
		part("ShortcutBeam", Vector3.new(6.6, 0.8, 0.9), at(0, 4.5, 3.6), WOOD_DARK, Enum.Material.Wood)
		local curtain = part("ShortcutCurtain", Vector3.new(4.4, 3.6, 0.12), at(0, 2.5, 3.7), color, Enum.Material.Neon)
		curtain.Transparency = 0.45
		curtain.CanCollide = false
		addLight(curtain, color, 1.4, 20)
		addSparkles(curtain, color, 4)
		part("MapTable", Vector3.new(3.2, 0.25, 1.4), at(-2.0, 1.35, 1.55), WOOD_LIGHT, Enum.Material.Wood)
		part(
			"MapPaper",
			Vector3.new(2.8, 0.05, 1.1),
			at(-2.0, 1.5, 1.55),
			Color3.fromRGB(222, 206, 168),
			Enum.Material.Fabric
		)
		local markers: { Color3 } = {
			Color3.fromRGB(120, 200, 220),
			Color3.fromRGB(230, 170, 80),
			Color3.fromRGB(150, 210, 140),
			Color3.fromRGB(190, 140, 240),
		}
		for index = 1, 4 do
			part(
				"MapMarker",
				Vector3.new(0.22, 0.35, 0.22),
				at(-3.1 + (index - 1) * 0.6, 1.7, 1.55 + (index % 2) * 0.25),
				markers[index],
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
		end
		local compass = part("Compass", Vector3.new(0.5, 0.12, 0.5), at(0.2, 1.55, 1.55), BRASS, Enum.Material.Metal)
		compass.CFrame = compass.CFrame * CFrame.Angles(0, 0, math.rad(90))
	elseif def.Kind == "sell" then
		part("SellBoard", Vector3.new(5.6, 2.2, 0.18), at(0, 3.1, 4.5), WOOD_DARK, Enum.Material.Wood)
		local sellPaper = part(
			"SellPaper",
			Vector3.new(5.1, 1.7, 0.05),
			at(0, 3.1, 4.4),
			Color3.fromRGB(220, 240, 210),
			Enum.Material.Fabric
		)
		createSurfaceSign(
			sellPaper,
			"COMPRO MINERAL",
			Enum.NormalId.Front,
			Color3.fromRGB(36, 120, 60),
			nil,
			Enum.Font.Fantasy
		)
		part("SellScaleBase", Vector3.new(1.4, 0.2, 1.0), at(1.9, 1.36, 1.55), IRON, Enum.Material.Metal)
		part("SellScalePost", Vector3.new(0.14, 1.0, 0.14), at(1.9, 1.85, 1.55), BRASS, Enum.Material.Metal)
		part("SellScaleBeam", Vector3.new(1.9, 0.1, 0.1), at(1.9, 2.3, 1.55), BRASS, Enum.Material.Metal)
		for side = -1, 1, 2 do
			part(
				"SellScalePan",
				Vector3.new(0.65, 0.1, 0.65),
				at(1.9 + side * 0.8, 2.05, 1.55),
				BRASS,
				Enum.Material.Metal
			)
			part(
				"SellScaleWire",
				Vector3.new(0.04, 0.3, 0.04),
				at(1.9 + side * 0.8, 2.16, 1.55),
				BRASS,
				Enum.Material.Metal
			)
		end
		part(
			"RegisterBody",
			Vector3.new(1.0, 0.8, 0.9),
			at(-2.4, 1.66, 1.55),
			Color3.fromRGB(42, 58, 46),
			Enum.Material.Metal
		)
		for index = 1, 3 do
			part(
				"RegisterKey",
				Vector3.new(0.18, 0.08, 0.18),
				at(-2.7 + index * 0.24, 2.08, 1.55),
				if index == 2 then Color3.fromRGB(255, 210, 80) else CANVAS,
				Enum.Material.Metal
			)
		end
		part("RegisterRoll", Vector3.new(0.5, 0.12, 0.4), at(-2.4, 2.12, 1.2), CANVAS, Enum.Material.Fabric)
		createSack(parent, world(-3.5, 0, 2.8), 0.9, Color3.fromRGB(186, 164, 116))
		createSack(parent, world(3.4, 0, 3.0), 0.8, Color3.fromRGB(170, 146, 104))
		for index = 1, 5 do
			local chunk = part(
				"LooseOre",
				Vector3.new(0.38, 0.38, 0.38),
				at(-3.4 + (index % 3) * 0.5, 0.35, 2.2 + math.floor(index / 3) * 0.45),
				if index % 3 == 0
					then Color3.fromRGB(255, 205, 80)
					elseif index % 3 == 1 then Color3.fromRGB(120, 190, 240)
					else Color3.fromRGB(190, 140, 240),
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
			chunk.CanCollide = false
		end
		createMineCart(parent, world(2.7, 0, 3.3), 0.85, Color3.fromRGB(255, 205, 80))
		for index = 1, 2 do
			part(
				"CartGem",
				Vector3.new(0.45, 0.45, 0.45),
				at(2.4 + index * 0.5, 1.75, 3.3),
				if index == 1 then Color3.fromRGB(120, 200, 245) else Color3.fromRGB(195, 145, 245),
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
		end
	else
		-- Reserva por si se añade un puesto nuevo sin decoración propia.
		part("SpareShelf", Vector3.new(7.2, 0.2, 1.2), at(0, 2.4, 4.1), WOOD_LIGHT, Enum.Material.WoodPlanks)
	end

	-- Tendero detrás del mostrador: cada puesto tiene a su artesano.
	local keeperX = 0
	if def.Kind == "fusion" then
		keeperX = -2.15
	elseif def.Kind == "pets" or def.Kind == "event" then
		keeperX = 1.95
	elseif def.Kind == "streak" then
		keeperX = -2.1
	end
	local keeperZ = 2.9
	-- Cinco tonos de piel y ropa con variaciones para que no parezcan clones.
	local skin = Color3.fromRGB(198, 152, 112):Lerp(Color3.fromRGB(148, 98, 70), ((#def.Label * 7) % 5) * 0.06)
	local shirt = if def.Kind == "shortcuts" then Color3.fromRGB(84, 72, 110) else color:Lerp(WOOD, 0.52)
	local trousers = Color3.fromRGB(72, 62, 54)
	local apronColor = if def.Kind == "shortcuts" then Color3.fromRGB(64, 52, 86) else def.Color:Lerp(CANVAS, 0.55)
	local hatColor = WOOD_DARK:Lerp(def.Color, 0.16)

	part("KeeperTorso", Vector3.new(1.22, 1.5, 0.72), at(keeperX, 2.4, keeperZ), shirt, Enum.Material.Fabric)
	part(
		"KeeperVest",
		Vector3.new(1.3, 1.18, 0.8),
		at(keeperX, 2.42, keeperZ + 0.02),
		shirt:Lerp(WOOD_DARK, 0.4),
		Enum.Material.Fabric
	)
	part("KeeperShoulders", Vector3.new(1.5, 0.3, 0.78), at(keeperX, 3.02, keeperZ), shirt, Enum.Material.Fabric)
	part(
		"KeeperCollar",
		Vector3.new(0.5, 0.16, 0.2),
		at(keeperX, 3.13, keeperZ - 0.4),
		CANVAS:Lerp(shirt, 0.6),
		Enum.Material.Fabric
	)
	part(
		"KeeperApron",
		Vector3.new(1.0, 1.35, 0.12),
		at(keeperX, 2.15, keeperZ - 0.42),
		apronColor,
		Enum.Material.Fabric
	)
	for side = -1, 1, 2 do
		part(
			"KeeperApronStrap",
			Vector3.new(0.12, 0.58, 0.08),
			at(keeperX + side * 0.26, 2.94, keeperZ - 0.43),
			apronColor:Lerp(WOOD_DARK, 0.2),
			Enum.Material.Fabric
		)
	end
	part("KeeperBelt", Vector3.new(1.28, 0.17, 0.8), at(keeperX, 1.72, keeperZ), WOOD_DARK, Enum.Material.Wood)
	part("KeeperBuckle", Vector3.new(0.22, 0.22, 0.1), at(keeperX, 1.72, keeperZ - 0.45), BRASS, Enum.Material.Metal)
	part(
		"KeeperBadge",
		Vector3.new(0.19, 0.19, 0.06),
		at(keeperX + 0.22, 2.55, keeperZ - 0.5),
		BRASS,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	local pouchSide = if keeperX < 0 then 1 else -1
	part(
		"KeeperPouch",
		Vector3.new(0.4, 0.48, 0.3),
		at(keeperX + pouchSide * 0.58, 1.62, keeperZ + 0.02),
		Color3.fromRGB(98, 66, 42),
		Enum.Material.Fabric
	)
	part(
		"KeeperPouchFlap",
		Vector3.new(0.43, 0.18, 0.32),
		at(keeperX + pouchSide * 0.58, 1.84, keeperZ + 0.02),
		Color3.fromRGB(76, 50, 32),
		Enum.Material.Fabric
	)
	part(
		"KeeperPouchBuckle",
		Vector3.new(0.1, 0.1, 0.06),
		at(keeperX + pouchSide * 0.58, 1.8, keeperZ - 0.14),
		BRASS,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	for side = -1, 1, 2 do
		part(
			"KeeperLeg",
			Vector3.new(0.44, 1.3, 0.5),
			at(keeperX + side * 0.33, 1.0, keeperZ),
			trousers,
			Enum.Material.Fabric
		)
		part(
			"KeeperBoot",
			Vector3.new(0.52, 0.42, 0.78),
			at(keeperX + side * 0.33, 0.27, keeperZ - 0.08),
			Color3.fromRGB(56, 42, 30),
			Enum.Material.Wood
		)
		part(
			"KeeperArm",
			Vector3.new(0.36, 1.25, 0.44),
			at(keeperX + side * 0.82, 2.25, keeperZ - 0.18) * CFrame.Angles(math.rad(-28), 0, math.rad(side * 9)),
			shirt,
			Enum.Material.Fabric
		)
		part(
			"KeeperSleeve",
			Vector3.new(0.44, 0.36, 0.52),
			at(keeperX + side * 0.82, 2.58, keeperZ - 0.28) * CFrame.Angles(math.rad(-28), 0, math.rad(side * 9)),
			shirt:Lerp(CANVAS, 0.1),
			Enum.Material.Fabric
		)
		part(
			"KeeperCuff",
			Vector3.new(0.42, 0.2, 0.5),
			at(keeperX + side * 0.9, 1.96, keeperZ - 0.36) * CFrame.Angles(math.rad(-28), 0, math.rad(side * 9)),
			shirt:Lerp(CANVAS, 0.24),
			Enum.Material.Fabric
		)
		local hand = part(
			"KeeperHand",
			Vector3.new(0.34, 0.38, 0.36),
			at(keeperX + side * 0.9, 1.72, keeperZ - 0.5),
			skin,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
		hand.CanCollide = false
	end
	part("KeeperNeck", Vector3.new(0.34, 0.28, 0.34), at(keeperX, 3.15, keeperZ), skin, Enum.Material.SmoothPlastic)
	part("KeeperHead", Vector3.new(0.92, 0.95, 0.88), at(keeperX, 3.66, keeperZ), skin, Enum.Material.SmoothPlastic)
	for side = -1, 1, 2 do
		part(
			"KeeperEye",
			Vector3.new(0.11, 0.12, 0.08),
			at(keeperX + side * 0.22, 3.74, keeperZ - 0.46),
			Color3.fromRGB(38, 32, 28),
			Enum.Material.SmoothPlastic
		)
		part(
			"KeeperEar",
			Vector3.new(0.14, 0.24, 0.16),
			at(keeperX + side * 0.48, 3.64, keeperZ),
			skin,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
	part(
		"KeeperNose",
		Vector3.new(0.18, 0.24, 0.24),
		at(keeperX, 3.62, keeperZ - 0.52),
		skin,
		Enum.Material.SmoothPlastic
	)
	if def.Kind ~= "shortcuts" then
		part(
			"KeeperBeard",
			Vector3.new(0.76, 0.72, 0.2),
			at(keeperX, 3.3, keeperZ - 0.36),
			Color3.fromRGB(208, 202, 190),
			Enum.Material.Fabric
		)
		part(
			"KeeperMoustache",
			Vector3.new(0.52, 0.12, 0.14),
			at(keeperX, 3.54, keeperZ - 0.5),
			Color3.fromRGB(208, 202, 190),
			Enum.Material.Fabric
		)
	end
	part(
		"KeeperHatBrim",
		Vector3.new(0.16, 1.15, 1.15),
		at(keeperX, 4.14, keeperZ) * CFrame.Angles(0, 0, math.rad(90)),
		hatColor:Lerp(WOOD_DARK, 0.45),
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	part(
		"KeeperHatCrown",
		Vector3.new(0.62, 0.78, 0.78),
		at(keeperX, 4.42, keeperZ) * CFrame.Angles(0, 0, math.rad(90)),
		hatColor,
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	part(
		"KeeperHatBand",
		Vector3.new(0.14, 0.82, 0.82),
		at(keeperX, 4.2, keeperZ) * CFrame.Angles(0, 0, math.rad(90)),
		CANVAS:Lerp(def.Color, 0.4),
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	if def.Kind == "shortcuts" then
		part(
			"KeeperHood",
			Vector3.new(1.15, 1.25, 0.55),
			at(keeperX, 3.62, keeperZ + 0.3),
			Color3.fromRGB(64, 52, 86),
			Enum.Material.Fabric
		)
	end

	return pad
end

--- Camino empedrado radial: del círculo de la hoguera al frente de un puesto.
local function createBranchPath(parent: Instance, from: Vector2, to: Vector2, width: number)
	local delta = to - from
	local length = delta.Magnitude
	if length <= 0.1 then
		return
	end
	local mid = (from + to) / 2
	createPart(
		parent,
		"ShopBranchPath",
		Vector3.new(width, 0.12, length),
		CFrame.lookAt(Vector3.new(mid.X, 0.67, mid.Y), Vector3.new(to.X, 0.67, to.Y)),
		Color3.fromRGB(126, 120, 110),
		Enum.Material.Cobblestone
	)
end

--- Losas sueltas a los lados del camino: el empedrado no es una cinta perfecta.
local function createPathRubble(parent: Instance, from: Vector2, to: Vector2, width: number, seed: number)
	local delta = to - from
	local length = delta.Magnitude
	if length <= 0.1 then
		return
	end
	local dir = delta.Unit
	local normal = Vector2.new(-dir.Y, dir.X)
	for index = 1, math.max(2, math.floor(length / 5)) do
		local t = index / (math.floor(length / 5) + 1)
		local basePoint = from + delta * t
		for side = -1, 1, 2 do
			local wobble = math.sin(seed + index * 2.3 + side) * 0.7
			local point = basePoint + normal * (side * (width / 2 + 0.9 + wobble))
			createPartAt(
				parent,
				"PathStone",
				Vector3.new(2.2, 0.16, 1.8),
				Vector3.new(point.X, 0.72, point.Y),
				if (index + side) % 2 == 0 then Color3.fromRGB(96, 90, 82) else Color3.fromRGB(108, 100, 90),
				Enum.Material.Cobblestone
			)
		end
	end
end

--- Techo de la celda: cierra el cielo y añade tiras de luz.
local function createCeiling(
	parent: Instance,
	centerZ: number,
	namePrefix: string,
	color: Color3,
	accent: Color3,
	material: Enum.Material,
	depth: number?
)
	local span = depth or CELL_DEPTH
	createPartAt(
		parent,
		`{namePrefix}Ceiling`,
		Vector3.new(ZONE_WIDTH + 20, 2, span + 4),
		Vector3.new(0, WALL_HEIGHT + 1, centerZ),
		color,
		material
	)

	-- Tiras de luz repartidas para que la celda no quede a oscuras.
	local rows = if span > CELL_DEPTH + 1 then 5 else 2
	local step = span / rows
	for row = 1, rows do
		local zOffset = -span / 2 + (row - 0.5) * step
		for side = -1, 1, 2 do
			local light = createPartAt(
				parent,
				`{namePrefix}CeilingLight`,
				Vector3.new(10, 0.2, 30),
				Vector3.new(side * 30, WALL_HEIGHT - 0.4, centerZ + zOffset),
				accent,
				Enum.Material.Neon
			)
			light.CanCollide = false
			addLight(light, accent, 1.1, 46)
		end
	end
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
		Enum.Material.Cobblestone
	)
	local prompt = createPrompt(pad, actionText, label, holdDuration, 10)
	prompt.Triggered:Connect(onTriggered)
end

--- Pieza visual del mineral: no colisiona ni bloquea el clic al núcleo.
local function oreVisualPart(
	model: Model,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	transparency: number?
): Part
	local part = createPart(model, name, size, cframe, color, material, shape)
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = transparency or 0
	part:SetAttribute("BaseTransparency", part.Transparency)
	return part
end

local function addOreMound(
	model: Model,
	groundY: number,
	x: number,
	z: number,
	width: number,
	height: number,
	depth: number,
	color: Color3,
	material: Enum.Material,
	seed: number,
	shape: Enum.PartType?
): (CFrame, Vector3)
	local cf = CFrame.new(x, groundY + height / 2, z)
		* CFrame.Angles(math.rad((seed * 11) % 9 - 4), math.rad((seed * 29) % 360), math.rad((seed * 17) % 9 - 4))
	oreVisualPart(
		model,
		"OreRock",
		Vector3.new(width, height, depth),
		cf,
		color,
		material,
		shape or Enum.PartType.Ball,
		0
	)
	return cf, Vector3.new(width, height, depth)
end

local function addOreShard(
	model: Model,
	base: Vector3,
	height: number,
	width: number,
	color: Color3,
	yaw: number,
	tilt: number,
	seed: number
): Part
	return oreVisualPart(
		model,
		"OreCrystal",
		Vector3.new(width, height, width),
		CFrame.new(base + Vector3.new(0, height / 2, 0))
			* CFrame.Angles(math.rad(tilt), math.rad(yaw), math.rad((seed * 11) % 19 - 9)),
		color,
		Enum.Material.Glass,
		nil,
		0.12
	)
end

--- Grieta pegada a la superficie real del peñasco, sin tiras flotando.
local function addOreSurfaceCrack(
	model: Model,
	rockCF: CFrame,
	rockSize: Vector3,
	localX: number,
	localZ: number,
	length: number,
	color: Color3,
	seed: number
)
	local rx, ry, rz = rockSize.X / 2, rockSize.Y / 2, rockSize.Z / 2
	local d2 = (localX / rx) ^ 2 + (localZ / rz) ^ 2
	if d2 >= 0.82 then
		return
	end
	local localY = ry * math.sqrt(1 - d2)
	local localPoint = Vector3.new(localX, localY, localZ)
	local localNormal = Vector3.new(localX / (rx * rx), localY / (ry * ry), localZ / (rz * rz)).Unit
	local point = rockCF * localPoint
	local normal = rockCF:VectorToWorldSpace(localNormal)
	local tangent = rockCF:VectorToWorldSpace(Vector3.xAxis)
	tangent = (tangent - normal * tangent:Dot(normal)).Unit
	local cf = CFrame.fromMatrix(point - normal * 0.03, tangent, normal)
		* CFrame.Angles(0, math.rad((seed * 13) % 31 - 15), 0)
	oreVisualPart(model, "OreCrack", Vector3.new(length, 0.1, 0.16), cf, color, Enum.Material.Neon, nil, 0.03)
end

--- Construye una de las cinco variantes de mineral de la zona.
local function buildOreVariant(model: Model, zoneIndex: number, variant: number, center: Vector3, seed: number)
	local palette = ORE_PALETTES[zoneIndex] or ORE_PALETTES[1]
	local rockMaterial = palette.RockMaterial
	local rockA = palette.RockColors[(seed + variant) % #palette.RockColors + 1]
	local rockB = palette.RockColors[(seed + variant + 1) % #palette.RockColors + 1]
	local rockC = palette.RockColors[(seed + variant + 2) % #palette.RockColors + 1]
	local crystalA = palette.CrystalColors[(seed + variant) % #palette.CrystalColors + 1]
	local crystalB = palette.CrystalColors[(seed + variant + 1) % #palette.CrystalColors + 1]
	local groundY = FLOOR_TOP + 0.03
	local cx, cz = center.X, center.Z
	local s = seed + variant * 7

	if variant == 1 then
		-- Veta: domo ancho con cristales saliendo de la misma roca.
		local mainCF, mainSize =
			addOreMound(model, groundY, cx, cz, 4.3, 2.0, 3.9, rockA, rockMaterial, s, Enum.PartType.Ball)
		addOreMound(model, groundY, cx + 1.05, cz + 0.55, 2.3, 1.3, 2.1, rockB, rockMaterial, s + 2, Enum.PartType.Ball)
		addOreMound(model, groundY, cx - 1.15, cz - 0.55, 1.7, 1.0, 1.8, rockC, rockMaterial, s + 4, nil)
		addOreShard(model, Vector3.new(cx - 0.85, groundY + 1.45, cz + 0.55), 2.5, 0.72, crystalA, 18, 14, s)
		addOreShard(model, Vector3.new(cx + 0.2, groundY + 1.35, cz - 0.55), 3.0, 0.82, crystalB, 130, -8, s + 1)
		addOreShard(model, Vector3.new(cx + 1.05, groundY + 1.35, cz + 0.25), 1.8, 0.58, crystalA, 250, 10, s + 2)
		if palette.CrackColor then
			addOreSurfaceCrack(model, mainCF, mainSize, 0.7, 0.8, 1.35, palette.CrackColor, s)
			addOreSurfaceCrack(model, mainCF, mainSize, -0.85, -0.55, 1.1, palette.CrackColor, s + 3)
		end
	elseif variant == 2 then
		-- Geoda: dos mitades solapadas y un racimo en la boca.
		local cfA, sizeA =
			addOreMound(model, groundY, cx - 0.75, cz - 0.1, 2.9, 2.1, 2.8, rockA, rockMaterial, s, Enum.PartType.Ball)
		local cfB, sizeB = addOreMound(
			model,
			groundY,
			cx + 0.8,
			cz + 0.2,
			2.6,
			1.9,
			2.5,
			rockB,
			rockMaterial,
			s + 3,
			Enum.PartType.Ball
		)
		addOreMound(model, groundY, cx + 0.1, cz - 0.75, 1.8, 1.1, 1.7, rockC, rockMaterial, s + 5, nil)
		for index = 1, 4 do
			local angle = index / 4 * math.pi * 2 + 0.4
			addOreShard(
				model,
				Vector3.new(cx + math.cos(angle) * 0.45, groundY + 1.2, cz + math.sin(angle) * 0.45),
				1.7 + index * 0.35,
				0.52 + (index % 2) * 0.16,
				if index % 2 == 0 then crystalA else crystalB,
				index * 47,
				(index % 2 * 2 - 1) * 13,
				s + index
			)
		end
		if palette.CrackColor then
			addOreSurfaceCrack(model, cfA, sizeA, 0.55, 0.45, 1.1, palette.CrackColor, s + 1)
			addOreSurfaceCrack(model, cfB, sizeB, -0.4, 0.5, 0.95, palette.CrackColor, s + 4)
		end
	elseif variant == 3 then
		-- Torre: peñasco alto con dos patas y vetas cruzadas.
		local mainCF, mainSize =
			addOreMound(model, groundY, cx, cz, 2.8, 2.9, 2.7, rockA, rockMaterial, s, Enum.PartType.Ball)
		addOreMound(model, groundY, cx - 1.15, cz + 0.3, 1.7, 1.1, 1.6, rockB, rockMaterial, s + 3, Enum.PartType.Ball)
		addOreMound(model, groundY, cx + 1.1, cz - 0.35, 1.5, 0.95, 1.5, rockC, rockMaterial, s + 5, nil)
		addOreShard(model, Vector3.new(cx - 0.72, groundY + 1.55, cz + 0.38), 2.4, 0.66, crystalA, 30, 22, s)
		addOreShard(model, Vector3.new(cx + 0.62, groundY + 1.35, cz - 0.32), 1.7, 0.52, crystalB, 150, -18, s + 2)
		addOreShard(model, Vector3.new(cx + 0.15, groundY + 1.6, cz + 0.42), 1.45, 0.48, crystalA, 260, 12, s + 4)
		if palette.CrackColor then
			addOreSurfaceCrack(model, mainCF, mainSize, 0.55, 0.5, 1.15, palette.CrackColor, s)
			addOreSurfaceCrack(model, mainCF, mainSize, -0.5, -0.45, 0.9, palette.CrackColor, s + 2)
		end
	elseif variant == 4 then
		-- Derrumbe: tres piedras apoyadas y dos cristales asomando.
		local cfA, sizeA =
			addOreMound(model, groundY, cx - 0.75, cz - 0.25, 3.0, 1.8, 2.7, rockA, rockMaterial, s, Enum.PartType.Ball)
		local cfB, sizeB = addOreMound(
			model,
			groundY,
			cx + 0.9,
			cz + 0.3,
			2.5,
			1.6,
			2.3,
			rockB,
			rockMaterial,
			s + 3,
			Enum.PartType.Ball
		)
		addOreMound(model, groundY, cx + 0.1, cz - 0.7, 1.8, 1.2, 1.7, rockC, rockMaterial, s + 5, Enum.PartType.Ball)
		addOreShard(model, Vector3.new(cx + 0.75, groundY + 1.3, cz + 0.1), 2.2, 0.66, crystalA, 95, 24, s)
		addOreShard(model, Vector3.new(cx - 0.3, groundY + 1.2, cz + 0.45), 1.55, 0.5, crystalB, 210, -16, s + 2)
		if palette.CrackColor then
			addOreSurfaceCrack(model, cfA, sizeA, 0.45, 0.55, 1.0, palette.CrackColor, s + 1)
			addOreSurfaceCrack(model, cfB, sizeB, -0.35, -0.45, 0.85, palette.CrackColor, s + 4)
		end
	else
		-- Cristalada: base ancha y un cristal central grande, bien enraizado.
		local mainCF, mainSize =
			addOreMound(model, groundY, cx, cz, 4.3, 1.9, 3.9, rockA, rockMaterial, s, Enum.PartType.Ball)
		addOreMound(model, groundY, cx - 1.25, cz + 0.55, 1.9, 1.0, 1.7, rockB, rockMaterial, s + 3, Enum.PartType.Ball)
		addOreShard(model, Vector3.new(cx, groundY + 1.25, cz), 3.2, 0.95, crystalA, 20, 3, s)
		for index = 1, 4 do
			local angle = index / 4 * math.pi * 2 + 0.6
			addOreShard(
				model,
				Vector3.new(cx + math.cos(angle) * 0.8, groundY + 1.15, cz + math.sin(angle) * 0.8),
				1.35 + (index % 2) * 0.45,
				0.48 + (index % 2) * 0.12,
				if index % 2 == 0 then crystalB else crystalA,
				index * 61,
				(index % 2 * 2 - 1) * 17,
				s + index
			)
		end
		if palette.CrackColor then
			addOreSurfaceCrack(model, mainCF, mainSize, 0.7, 0.65, 1.15, palette.CrackColor, s)
			addOreSurfaceCrack(model, mainCF, mainSize, -0.65, -0.6, 0.95, palette.CrackColor, s + 2)
		end
	end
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
	seed: number,
	variant: number,
}

local ores: { [number]: OreState } = {}
local lastSwing: { [Player]: number } = {}
local lastGateBlocked: { [Player]: number } = {}
local lastTravel: { [Player]: number } = {}

local function createOreBar(core: Part, health: number): (BillboardGui, Frame, TextLabel)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	billboard.Size = UDim2.fromOffset(96, 40)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 4.1, 0)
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
			local baseTransparency = child:GetAttribute("BaseTransparency")
			child.Transparency = if hidden
				then 1
				else if type(baseTransparency) == "number" then baseTransparency else 0
		end
	end
	state.billboard.Enabled = not hidden
	for _, detector in state.detectors do
		detector.MaxActivationDistance = if hidden then 0 else Config.Mining.MaxDistance
	end
end

local oreRandom = Random.new()

--- Puntos que un mineral debe evitar: placas de vender/base, compuertas y lava.
local function zoneAvoidPoints(zoneIndex: number, centerZ: number): { Vector2 }
	local points: { Vector2 } = {
		Vector2.new(0, centerZ - 48),
		Vector2.new(48, centerZ + 42),
		Vector2.new(-48, centerZ + 42),
	}
	if zoneIndex == 3 then
		-- Charcas elevadas, cascada y cubetas de lava del Volcán.
		table.insert(points, Vector2.new(-53, centerZ + 34))
		table.insert(points, Vector2.new(55, centerZ - 43))
		table.insert(points, Vector2.new(-58, centerZ + 8))
		table.insert(points, Vector2.new(38, centerZ + 52))
	elseif zoneIndex == 4 then
		table.insert(points, Vector2.new(-36, centerZ - 26))
	elseif zoneIndex == 5 then
		table.insert(points, Vector2.new(38, centerZ - 10))
	elseif zoneIndex == 6 then
		table.insert(points, Vector2.new(46, centerZ - 50))
		table.insert(points, Vector2.new(-44, centerZ - 48))
		table.insert(points, Vector2.new(-52, centerZ + 30))
		table.insert(points, Vector2.new(52, centerZ + 30))
	end
	return points
end

local function isValidOreSpot(zoneIndex: number, x: number, z: number, ignoreModel: Model?): boolean
	if math.abs(x) < ORE_PATH_HALF_WIDTH or math.abs(x) > ORE_X_LIMIT then
		return false
	end

	local centerZ = zoneCenterZ(zoneIndex)
	if math.abs(z - centerZ) > ORE_Z_LIMIT then
		return false
	end

	local point = Vector2.new(x, z)
	for _, avoid in zoneAvoidPoints(zoneIndex, centerZ) do
		if (point - avoid).Magnitude < ORE_PAD_CLEARANCE then
			return false
		end
	end

	for _, other in ores do
		if other.zoneIndex == zoneIndex and other.model ~= ignoreModel then
			local otherPosition = other.core.Position
			if (Vector2.new(otherPosition.X, otherPosition.Z) - point).Magnitude < ORE_MIN_SPACING then
				return false
			end
		end
	end

	-- Evita paredes, decoración, placas elevadas y otros minerales.
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	if ignoreModel then
		params.FilterDescendantsInstances = { ignoreModel }
	end
	params.MaxParts = 8
	local hits = Workspace:GetPartBoundsInBox(CFrame.new(x, 3, z), Vector3.new(5.5, 3, 5.5), params)
	return #hits == 0
end

--- Elige un punto libre. Con `origin`, reaparece cerca del sitio anterior.
local function chooseOrePosition(zoneIndex: number, origin: Vector3?, ignoreModel: Model?): Vector3
	local centerZ = zoneCenterZ(zoneIndex)

	for _ = 1, ORE_PLACEMENT_TRIES do
		local x: number
		local z: number
		if origin then
			local angle = oreRandom:NextNumber(0, math.pi * 2)
			local distance = oreRandom:NextNumber(ORE_RESPAWN_MIN, ORE_RESPAWN_MAX)
			x = origin.X + math.cos(angle) * distance
			z = origin.Z + math.sin(angle) * distance
		else
			local side = if oreRandom:NextInteger(0, 1) == 0 then -1 else 1
			x = side * oreRandom:NextNumber(ORE_PATH_HALF_WIDTH, ORE_X_LIMIT)
			z = centerZ + oreRandom:NextNumber(-ORE_Z_LIMIT, ORE_Z_LIMIT)
		end
		if isValidOreSpot(zoneIndex, x, z, ignoreModel) then
			return Vector3.new(x, 0, z)
		end
	end

	-- Si el origen quedó acorralado, busca en cualquier punto libre de la zona.
	for _ = 1, ORE_PLACEMENT_TRIES * 2 do
		local side = if oreRandom:NextInteger(0, 1) == 0 then -1 else 1
		local x = side * oreRandom:NextNumber(ORE_PATH_HALF_WIDTH, ORE_X_LIMIT)
		local z = centerZ + oreRandom:NextNumber(-ORE_Z_LIMIT, ORE_Z_LIMIT)
		if isValidOreSpot(zoneIndex, x, z, ignoreModel) then
			return Vector3.new(x, 0, z)
		end
	end

	return if origin then Vector3.new(origin.X, 0, origin.Z) else Vector3.new(ORE_X_LIMIT - 10, 0, centerZ)
end

local applyOreVariant: (Model, OreState, number) -> ()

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

		-- Reaparece cerca del sitio anterior, pero en un punto libre distinto.
		local oldPosition = state.core.Position
		local spot = chooseOrePosition(state.zoneIndex, Vector3.new(oldPosition.X, 0, oldPosition.Z), state.model)
		state.model:PivotTo(CFrame.new(spot.X, 2.2, spot.Z))

		-- Cada reaparición cambia de silueta para que la zona no parezca clonada.
		local nextVariant = oreRandom:NextInteger(1, 5)
		if nextVariant == state.variant then
			nextVariant = nextVariant % 5 + 1
		end
		applyOreVariant(state.model, state, nextVariant)

		state.health = state.maxHealth
		state.active = true
		updateOreBar(state)
		setOreHidden(state, false)
	end)
end

applyOreVariant = function(model: Model, state: OreState, variant: number)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= state.core then
			child:Destroy()
		end
	end
	state.variant = variant
	buildOreVariant(model, state.zoneIndex, variant, state.core.Position, state.seed)
	local palette = ORE_PALETTES[state.zoneIndex] or ORE_PALETTES[1]
	state.color = palette.CrystalColors[(state.seed + variant) % #palette.CrystalColors + 1]
end

local function createOre(parent: Instance, zoneIndex: number, oreIndex: number, position: Vector3)
	local zone = Config.Zones[zoneIndex]
	if not zone then
		return
	end

	local palette = ORE_PALETTES[zoneIndex] or ORE_PALETTES[1]
	local color = palette.CrystalColors[(oreIndex % #palette.CrystalColors) + 1]

	local model = Instance.new("Model")
	model.Name = `Ore{zoneIndex}_{oreIndex}`
	model.Parent = parent

	-- Núcleo invisible y grande: recibe los clics; las rocas y cristales son solo decorado.
	local corePosition = Vector3.new(position.X, 2.2, position.Z)
	local core = createPart(
		model,
		"Core",
		Vector3.new(4.6, 4.6, 4.6),
		CFrame.new(corePosition),
		color,
		Enum.Material.SmoothPlastic
	)
	core.CanCollide = false
	core.CanQuery = true
	core.Transparency = 1
	core:SetAttribute("BaseTransparency", 1)
	model.PrimaryPart = core
	model.WorldPivot = CFrame.new(corePosition)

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
		seed = oreIndex,
		variant = 0,
	}
	ores[zoneIndex * 1000 + oreIndex] = state

	-- La primera silueta se reparte entre las cinco variantes de la zona.
	applyOreVariant(model, state, ((oreIndex - 1) % 5) + 1)
	updateOreBar(state)

	local detector = Instance.new("ClickDetector")
	detector.Name = "MineClick"
	detector.MaxActivationDistance = Config.Mining.MaxDistance
	detector.Parent = core
	detector.MouseClick:Connect(function(player: Player)
		breakOre(state, player)
	end)
	table.insert(state.detectors, detector)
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
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	sign.CanCollide = false
	createSurfaceSign(sign, `{nextZone.Name}\n{costText}`, Enum.NormalId.Back, CANVAS, nil, Enum.Font.Garamond)

	-- La compuerta del campamento se cruza caminando: sin pad verde ni texto flotante.
	if zoneIndex > 1 then
		local pad = createPartAt(
			parent,
			`GatePad{zoneIndex}`,
			Vector3.new(10, 0.35, 10),
			Vector3.new(0, FLOOR_TOP + 0.175, boundary + 22),
			nextTheme.Accent,
			Enum.Material.Cobblestone
		)
		local padLabel = if nextZone.UnlockCost <= 0 then "ENTRAR" else "DESBLOQUEAR"
		local prompt = createPrompt(pad, padLabel, `{nextZone.Name} · {costText}`, 0.4, 10)
		prompt.Triggered:Connect(function(player: Player)
			local wasUnlocked = isZoneUnlockedFor(player, zoneIndex)
			if EconomyService.enterZone(player, zoneIndex) and wasUnlocked then
				EconomyService.notify(player, `{nextZone.Name} ya está abierta · cruza caminando`)
			end
		end)
	end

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
		-- Cantera: hierba, flores, rocas y una mina vieja que sigue en uso.
		createTree(parent, at(-58, 0, 22), 1.1, Color3.fromRGB(68, 140, 70))
		createTree(parent, at(-58, 0, -32), 0.9, Color3.fromRGB(78, 150, 78))
		createTree(parent, at(56, 0, -58), 1.0, Color3.fromRGB(72, 145, 74))
		createRock(parent, at(-54, 1.2, 56), Vector3.new(8, 2.6, 6), Color3.fromRGB(108, 104, 92), Enum.Material.Rock)
		createRock(parent, at(50, 1.2, -58), Vector3.new(7, 2.4, 5), Color3.fromRGB(118, 112, 98), Enum.Material.Rock)
		createRock(parent, at(62, 1.6, 18), Vector3.new(5, 3.5, 5), Color3.fromRGB(104, 100, 90), Enum.Material.Rock)

		for index = 1, 30 do
			local side = if index % 2 == 0 then 1 else -1
			local x = side * (19 + ((index * 17) % 41))
			local z = -58 + ((index * 23) % 112)
			createGrassTuft(
				parent,
				at(x, FLOOR_TOP, z),
				0.75 + (index % 3) * 0.2,
				if side > 0 then Color3.fromRGB(72, 132, 64) else Color3.fromRGB(84, 142, 70)
			)
		end
		for index = 1, 10 do
			local side = if index % 2 == 0 then 1 else -1
			local x = side * (22 + ((index * 13) % 34))
			local z = -50 + ((index * 31) % 96)
			createFlower(
				parent,
				at(x, FLOOR_TOP, z),
				if index % 3 == 0
					then Color3.fromRGB(246, 196, 88)
					elseif index % 3 == 1 then Color3.fromRGB(224, 112, 156)
					else Color3.fromRGB(150, 190, 255)
			)
		end
		for index = 1, 5 do
			local side = if index % 2 == 0 then 1 else -1
			local x = side * (30 + index * 5)
			local z = -42 + index * 17
			createBush(parent, at(x, FLOOR_TOP, z), 0.75 + (index % 3) * 0.15, Color3.fromRGB(70, 128, 64))
		end

		createMineEntrance(parent, at(-65, FLOOR_TOP, -32), 1)
		createRailSegment(parent, at(-53, FLOOR_TOP, -32), 22, true)
		createMineCart(parent, at(-41, FLOOR_TOP, -32), 1.2, Color3.fromRGB(150, 205, 235))
		createBonePile(parent, at(44, FLOOR_TOP, -55), 0.75, Color3.fromRGB(216, 204, 176))

		-- Vagoneta de repuesto y tablones apilados junto al muro.
		createCrate(parent, at(61, FLOOR_TOP, -44.5), 2.2, WOOD_LIGHT)
		createCrate(parent, at(62, FLOOR_TOP, -41.2), 1.6, WOOD)
		createBarrel(parent, at(-61, FLOOR_TOP, 44), 1.2, WOOD_DARK)
	elseif zoneIndex == 2 then
		-- Cueva: estalactitas, hongos luminosos, charcas y vagonetas abandonadas.
		local rockColor = Color3.fromRGB(88, 76, 68)
		createRock(parent, at(-58, 7, 32), Vector3.new(5, 14, 5), rockColor, Enum.Material.Rock)
		createRock(parent, at(58, 6, -34), Vector3.new(4, 12, 4), rockColor, Enum.Material.Rock)
		createRock(parent, at(-56, 4, -36), Vector3.new(6, 8, 6), rockColor, Enum.Material.Rock)
		createRock(parent, at(56, 3, 36), Vector3.new(7, 6, 5), rockColor, Enum.Material.Rock)
		createRock(parent, at(-52, 1.2, 54), Vector3.new(9, 2.4, 6), rockColor, Enum.Material.Rock)
		createRock(parent, at(62, 2.2, 4), Vector3.new(4, 5, 5), Color3.fromRGB(78, 68, 62), Enum.Material.Rock)

		for index = 1, 11 do
			local side = if index % 2 == 0 then 1 else -1
			local x = side * (21 + ((index * 19) % 38))
			local z = -56 + ((index * 27) % 112)
			createStalactite(
				parent,
				at(x, WALL_HEIGHT, z),
				4.5 + (index % 4) * 1.7,
				Color3.fromRGB(82, 72, 66),
				Enum.Material.Rock
			)
		end
		for index = 1, 4 do
			local side = if index % 2 == 0 then 1 else -1
			createHangingRock(
				parent,
				at(side * (38 + index * 4), 16 + (index % 2) * 4, -42 + index * 26),
				4.2 + (index % 3) * 0.8,
				Color3.fromRGB(66, 58, 54),
				Enum.Material.Rock
			)
		end

		local mushroomColors: { Color3 } = {
			Color3.fromRGB(118, 230, 210),
			Color3.fromRGB(176, 130, 255),
			Color3.fromRGB(245, 198, 96),
			Color3.fromRGB(120, 200, 255),
		}
		for index = 1, 12 do
			local side = if index % 2 == 0 then 1 else -1
			local x = side * (54 + (index % 5) * 2)
			local z = -54 + ((index * 21) % 108)
			createMushroom(
				parent,
				at(x, FLOOR_TOP, z),
				0.7 + (index % 4) * 0.22,
				mushroomColors[(index % #mushroomColors) + 1],
				index % 2 == 0
			)
		end
		for index = 1, 3 do
			local side = if index % 2 == 0 then 1 else -1
			createHangingPlant(parent, at(side * (56 + index * 2), WALL_HEIGHT, -34 + index * 30), 6 + index * 1.4)
		end

		for index = 1, 2 do
			local position = at(if index == 1 then -34 else 38, FLOOR_TOP + 0.04, if index == 1 then -24 else 26)
			local puddle = createPart(
				parent,
				"CavePuddle",
				Vector3.new(0.18, 11, 11),
				CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(58, 84, 94),
				Enum.Material.Glass,
				Enum.PartType.Cylinder
			)
			puddle.CanCollide = false
			puddle.Transparency = 0.2
			for rockIndex = 1, 6 do
				local angle = rockIndex * 1.2
				createRock(
					parent,
					position + Vector3.new(math.cos(angle) * 5.4, 0.3, math.sin(angle) * 5.4),
					Vector3.new(1.8, 0.8, 1.6),
					Color3.fromRGB(76, 68, 62),
					Enum.Material.Rock
				)
			end
		end

		createRailSegment(parent, at(-54, FLOOR_TOP, -50), 16, true)
		createMineCart(parent, at(-44, FLOOR_TOP, -50), 1.15, Color3.fromRGB(130, 220, 235))
		createBonePile(parent, at(42, FLOOR_TOP, -56), 0.85, Color3.fromRGB(208, 198, 174))
		createBonePile(parent, at(-48, FLOOR_TOP, 54), 0.65, Color3.fromRGB(198, 188, 164))
	elseif zoneIndex == 3 then
		-- Volcán: lava elevada, picos de magma, cascada y grietas incandescentes.
		createLavaBasin(parent, at(-53, FLOOR_TOP, 34), 6.2, 3.2)
		createLavaBasin(parent, at(55, FLOOR_TOP, -43), 5.0, 2.4)
		createLavaPool(parent, at(-58, FLOOR_TOP + 0.03, 8), 5.0)
		createLavaPool(parent, at(38, FLOOR_TOP + 0.03, 52), 3.6)

		createRock(parent, at(-59, 18, 8), Vector3.new(13, 5, 15), Color3.fromRGB(48, 36, 34), Enum.Material.Basalt)
		createLavaFall(parent, at(-54, 19, 8), at(-54, FLOOR_TOP + 0.4, 8), 5.2)

		local spikes = {
			{ X = -40, Z = -22, Height = 10, Drip = true },
			{ X = 42, Z = 20, Height = 13, Drip = true },
			{ X = -58, Z = -50, Height = 7, Drip = false },
			{ X = 58, Z = 50, Height = 9, Drip = true },
			{ X = 28, Z = -52, Height = 6, Drip = false },
		}
		for _, spike in spikes do
			createMagmaSpike(parent, at(spike.X, FLOOR_TOP, spike.Z), spike.Height, spike.Drip)
		end

		for index = 1, 5 do
			local side = if index % 2 == 0 then 1 else -1
			createStalactite(
				parent,
				at(side * (32 + index * 5), WALL_HEIGHT, -48 + index * 24),
				3.5 + (index % 3) * 1.3,
				Color3.fromRGB(255, 104, 32),
				Enum.Material.Neon
			)
		end

		for index = 1, 7 do
			local side = if index % 2 == 0 then 1 else -1
			local length = 4 + (index % 4) * 2.2
			local crack = createPart(
				parent,
				"LavaCrack",
				Vector3.new(length, 0.06, 0.32 + (index % 3) * 0.12),
				CFrame.new(at(side * (18 + index * 5), FLOOR_TOP + 0.04, -52 + index * 14))
					* CFrame.Angles(0, math.rad(index * 27), 0),
				Color3.fromRGB(255, 118, 34),
				Enum.Material.Neon
			)
			crack.CanCollide = false
			local ember = createPart(
				parent,
				"LavaCrackGlow",
				Vector3.new(0.7, 0.7, 0.7),
				CFrame.new(at(side * (18 + index * 5), FLOOR_TOP + 0.12, -52 + index * 14)),
				Color3.fromRGB(255, 150, 60),
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
			ember.CanCollide = false
			if index % 2 == 0 then
				addLight(ember, Color3.fromRGB(255, 110, 40), 0.8, 10)
			end
		end

		createTree(parent, at(-59, 0, -44), 0.7, Color3.fromRGB(48, 36, 34))
		createTree(parent, at(58, 0, 40), 0.75, Color3.fromRGB(42, 32, 30))
		createMineCart(parent, at(45, FLOOR_TOP, -55), 1.2, Color3.fromRGB(255, 140, 40))
		createBonePile(parent, at(-44, FLOOR_TOP, 55), 0.8, Color3.fromRGB(202, 186, 158))

		local warningPost = createPartAt(
			parent,
			"LavaWarningPost",
			Vector3.new(0.4, 4.4, 0.4),
			at(14, FLOOR_TOP + 2.2, 22),
			WOOD_DARK,
			Enum.Material.Wood
		)
		warningPost.CanCollide = false
		local warning = createPart(
			parent,
			"LavaWarning",
			Vector3.new(6.4, 2.1, 0.28),
			CFrame.lookAt(at(14, FLOOR_TOP + 4.2, 22), at(0, FLOOR_TOP + 4.2, 22)),
			WOOD,
			Enum.Material.WoodPlanks
		)
		createSurfaceSign(
			warning,
			"PELIGRO · LAVA",
			Enum.NormalId.Front,
			Color3.fromRGB(255, 226, 166),
			Color3.fromRGB(126, 36, 28),
			Enum.Font.Fantasy
		)
	elseif zoneIndex == 4 then
		-- Cristal: formaciones de hielo, laguna congelada, carámbanos y nieve.
		createCrystal(parent, at(-58, 0, 32), 14, Color3.fromRGB(130, 230, 255), 10, 6)
		createCrystal(parent, at(-56, 0, -30), 9, Color3.fromRGB(180, 245, 255), 45, -8)
		createCrystal(parent, at(58, 0, 30), 16, Color3.fromRGB(110, 215, 255), 80, 5)
		createCrystal(parent, at(56, 0, -34), 10, Color3.fromRGB(160, 240, 255), 130, -6)
		createRock(parent, at(-42, 1, 54), Vector3.new(8, 2, 5), Color3.fromRGB(140, 205, 225), Enum.Material.Ice)

		for index = 1, 9 do
			local side = if index % 2 == 0 then 1 else -1
			createCrystal(
				parent,
				at(side * (42 + index * 2), 0, -54 + index * 12),
				3.5 + (index % 4) * 1.8,
				if index % 2 == 0 then Color3.fromRGB(156, 238, 255) else Color3.fromRGB(196, 248, 255),
				index * 31,
				if index % 2 == 0 then 7 else -6
			)
		end

		local pondPosition = at(-36, FLOOR_TOP + 0.07, -26)
		local pond = createPart(
			parent,
			"FrozenPond",
			Vector3.new(0.22, 15, 15),
			CFrame.new(pondPosition) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(168, 226, 244),
			Enum.Material.Ice,
			Enum.PartType.Cylinder
		)
		pond.CanCollide = false
		pond.Transparency = 0.15
		for index = 1, 8 do
			local angle = index * 0.9
			createRock(
				parent,
				pondPosition + Vector3.new(math.cos(angle) * 7.3, 0.4, math.sin(angle) * 7.3),
				Vector3.new(2.2, 1.0, 1.8),
				Color3.fromRGB(216, 242, 250),
				Enum.Material.Ice
			)
		end

		for index = 1, 8 do
			local side = if index % 2 == 0 then 1 else -1
			createStalactite(
				parent,
				at(side * (24 + index * 4), WALL_HEIGHT, -52 + index * 13),
				3.5 + (index % 4) * 1.4,
				Color3.fromRGB(196, 240, 250),
				Enum.Material.Ice
			)
		end
		for index = 1, 6 do
			local side = if index % 2 == 0 then 1 else -1
			createRock(
				parent,
				at(side * (46 + index * 3), 0.9, -50 + index * 18),
				Vector3.new(5 + index, 1.4 + (index % 3) * 0.5, 4),
				Color3.fromRGB(224, 246, 252),
				Enum.Material.Snow
			)
		end

		createTree(parent, at(-56, 0, -54), 0.7, Color3.fromRGB(180, 230, 245))
		createTree(parent, at(59, 0, 48), 0.65, Color3.fromRGB(196, 238, 250))
		createMineCart(parent, at(47, FLOOR_TOP, -55), 1.1, Color3.fromRGB(130, 225, 250))
		createBonePile(parent, at(44, FLOOR_TOP, 2), 0.7, Color3.fromRGB(224, 236, 242))

		local snowField = createPart(
			parent,
			"SnowField",
			Vector3.new(120, 0.2, 100),
			CFrame.new(at(0, WALL_HEIGHT - 2, 0)),
			Color3.fromRGB(255, 255, 255),
			Enum.Material.SmoothPlastic
		)
		snowField.CanCollide = false
		snowField.Transparency = 1
		addSnow(snowField, 20)
	elseif zoneIndex == 5 then
		-- Abismo: rocas encadenadas, simas, puentes rotos y cristales de vacío.
		createCrystal(parent, at(-58, 0, 30), 13, Color3.fromRGB(190, 120, 255), 15, 8)
		createCrystal(parent, at(58, 0, -30), 15, Color3.fromRGB(160, 100, 255), 85, -7)
		createCrystal(parent, at(-56, 0, -32), 9, Color3.fromRGB(210, 140, 255), 140, 5)
		createCrystal(parent, at(54, 0, 44), 7, Color3.fromRGB(146, 96, 226), 55, -4)

		for _, offset in
			{
				Vector3.new(-46, 16, -34),
				Vector3.new(46, 19, 28),
				Vector3.new(-52, 21, 40),
				Vector3.new(42, 14, -42),
			}
		do
			createHangingRock(
				parent,
				at(offset.X, offset.Y, offset.Z),
				4.8 + (offset.Y % 3),
				Color3.fromRGB(62, 48, 82),
				Enum.Material.Slate
			)
		end
		createHangingOrb(parent, at(-30, 23, -10), 2.4, Color3.fromRGB(186, 120, 255))
		createHangingOrb(parent, at(34, 26, 36), 1.8, Color3.fromRGB(140, 100, 240))

		local pit = createPart(
			parent,
			"AbyssPit",
			Vector3.new(22, 0.08, 26),
			CFrame.new(at(38, FLOOR_TOP + 0.03, -10)),
			Color3.fromRGB(12, 10, 18),
			Enum.Material.Slate
		)
		pit.CanCollide = false
		for index = 1, 8 do
			local angle = index * 1.7
			createRock(
				parent,
				at(38 + math.cos(angle) * 11.5, FLOOR_TOP + 0.4, -10 + math.sin(angle) * 13.5),
				Vector3.new(3.2, 1.2, 2.6),
				Color3.fromRGB(52, 42, 66),
				Enum.Material.Slate
			)
		end
		for side = -1, 1, 2 do
			createPart(
				parent,
				"BrokenBridgeBeam",
				Vector3.new(0.6, 0.5, 27),
				CFrame.new(at(38 + side * 1.3, FLOOR_TOP + 0.3, -10)),
				WOOD_DARK,
				Enum.Material.Wood
			)
		end
		for index = 1, 5 do
			local plank = createPart(
				parent,
				"BrokenBridgePlank",
				Vector3.new(3.4, 0.22, 3.8),
				CFrame.new(at(36.5 + (index % 2) * 0.8, FLOOR_TOP + 0.4 + (index % 3) * 0.12, 2 - index * 4.4))
					* CFrame.Angles(math.rad((index % 2) * 6 - 3), math.rad(index * 9), math.rad((index % 3) * 8 - 8)),
				WOOD_DARK,
				Enum.Material.WoodPlanks
			)
			plank.CanCollide = false
		end

		for index = 1, 5 do
			local side = if index % 2 == 0 then 1 else -1
			local rift = createCrystal(
				parent,
				at(side * (40 + index * 4), 0, -52 + index * 19),
				3 + (index % 3) * 1.4,
				Color3.fromRGB(206, 130, 255),
				index * 37,
				index % 2 == 0 and 9 or -9
			)
			rift.Transparency = 0.25
		end
		createBonePile(parent, at(-40, FLOOR_TOP, 54), 0.85, Color3.fromRGB(198, 190, 208))
		createBonePile(parent, at(48, FLOOR_TOP, -50), 0.65, Color3.fromRGB(188, 180, 198))
	elseif zoneIndex == 6 then
		-- Estelar: orbes sobre pedestales, telescopio, mapas y polvo de estrellas.
		createCrystal(parent, at(-42, 0, -54), 10, Color3.fromRGB(150, 210, 255), 30, 4)
		createCrystal(parent, at(42, 0, 54), 8, Color3.fromRGB(180, 230, 255), 100, -5)
		createCrystal(parent, at(-56, 0, 36), 7, Color3.fromRGB(130, 190, 255), 60, 6)
		createCrystal(parent, at(56, 0, -40), 9, Color3.fromRGB(160, 220, 255), 140, -6)

		local orbs = {
			{ X = -52, Z = 30, Size = 5, Color = Color3.fromRGB(120, 190, 255) },
			{ X = 52, Z = -30, Size = 4, Color = Color3.fromRGB(190, 160, 255) },
			{ X = -52, Z = -30, Size = 3.5, Color = Color3.fromRGB(140, 220, 255) },
			{ X = 52, Z = 30, Size = 5.5, Color = Color3.fromRGB(110, 170, 255) },
		}
		for index, def in orbs do
			local height = 9 + (index % 3) * 1.4
			local pedestal = createPart(
				parent,
				"OrbPedestal",
				Vector3.new(2.2, 3.4, 3.4),
				CFrame.new(at(def.X, FLOOR_TOP + 1.1, def.Z)),
				Color3.fromRGB(72, 84, 112),
				Enum.Material.Marble,
				Enum.PartType.Cylinder
			)
			pedestal.CFrame = pedestal.CFrame * CFrame.Angles(0, 0, math.rad(90))
			createPart(
				parent,
				"OrbBeam",
				Vector3.new(0.35, height - 2, 0.35),
				CFrame.new(at(def.X, FLOOR_TOP + 2.2 + (height - 2) / 2, def.Z)),
				def.Color,
				Enum.Material.Neon
			).Transparency =
				0.62
			createOrb(parent, at(def.X, FLOOR_TOP + height, def.Z), def.Size, def.Color, index % 2 == 0)
			local rune = createPartAt(
				parent,
				"OrbRune",
				Vector3.new(0.9, 0.12, 0.9),
				at(def.X, FLOOR_TOP + 2.28, def.Z),
				def.Color,
				Enum.Material.Neon
			)
			rune.CanCollide = false
		end

		createPartAt(
			parent,
			"TelescopePlatform",
			Vector3.new(10, 0.5, 10),
			at(46, FLOOR_TOP + 0.25, -50),
			Color3.fromRGB(74, 82, 108),
			Enum.Material.Marble
		)
		createTelescope(parent, at(46, FLOOR_TOP + 0.5, -50), 210)
		createPartAt(
			parent,
			"TelescopeRim",
			Vector3.new(10.8, 0.18, 10.8),
			at(46, FLOOR_TOP + 0.55, -50),
			BRASS,
			Enum.Material.Metal
		)

		createPartAt(
			parent,
			"StarMapTable",
			Vector3.new(4.4, 0.3, 2.6),
			at(-44, FLOOR_TOP + 1.5, -48),
			WOOD,
			Enum.Material.WoodPlanks
		)
		for side = -1, 1, 2 do
			createPartAt(
				parent,
				"StarMapLeg",
				Vector3.new(0.32, 1.4, 0.32),
				at(-44 + side * 1.7, FLOOR_TOP + 0.7, -48),
				WOOD_DARK,
				Enum.Material.Wood
			)
		end
		local starMap = createPart(
			parent,
			"StarMap",
			Vector3.new(3.8, 0.04, 2.1),
			CFrame.new(at(-44, FLOOR_TOP + 1.68, -48)),
			Color3.fromRGB(24, 34, 64),
			Enum.Material.Fabric
		)
		starMap.CanCollide = false
		for index = 1, 9 do
			local angle = index * 1.3
			local star = createPart(
				parent,
				"MapStar",
				Vector3.new(0.16, 0.16, 0.16),
				CFrame.new(
					at(-44 + math.cos(angle) * (0.4 + index * 0.16), FLOOR_TOP + 1.72, -48 + math.sin(angle) * 0.8)
				),
				if index % 2 == 0 then Color3.fromRGB(160, 220, 255) else Color3.fromRGB(255, 220, 140),
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
			star.CanCollide = false
		end

		createHangingOrb(parent, at(-28, 27, 6), 2.0, Color3.fromRGB(146, 196, 255))
		createHangingOrb(parent, at(30, 25, 44), 1.6, Color3.fromRGB(200, 160, 255))

		local starField = createPart(
			parent,
			"StarField",
			Vector3.new(118, 0.2, 96),
			CFrame.new(at(0, WALL_HEIGHT - 2, 0)),
			Color3.fromRGB(240, 245, 255),
			Enum.Material.SmoothPlastic
		)
		starField.CanCollide = false
		starField.Transparency = 1
		addSnow(starField, 16)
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
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	sign.CanCollide = false
	createSurfaceSign(
		sign,
		`ZONA {zoneIndex} · {zone.Name} · ${zone.OreValue}/mineral`,
		Enum.NormalId.Back,
		CANVAS,
		nil,
		Enum.Font.Garamond
	)
end

local function createRebirthMonument(parent: Instance, centerZ: number)
	local monumentZ = centerZ - 48
	local platform = createPartAt(
		parent,
		"RebirthPlatform",
		Vector3.new(12, 1, 12),
		Vector3.new(0, FLOOR_TOP + 0.5, monumentZ),
		Color3.fromRGB(82, 60, 105),
		Enum.Material.Slate
	)
	createPartAt(
		parent,
		"RebirthPedestal",
		Vector3.new(5, 4, 5),
		Vector3.new(0, FLOOR_TOP + 3, monumentZ),
		Color3.fromRGB(120, 100, 150),
		Enum.Material.Marble
	)
	createPart(
		parent,
		"RebirthBeam",
		Vector3.new(1.2, 1.4, 1.2),
		CFrame.new(0, FLOOR_TOP + 6.1, monumentZ),
		Color3.fromRGB(200, 130, 255),
		Enum.Material.Neon
	).Transparency =
		0.55
	local core = createPart(
		parent,
		"RebirthCore",
		Vector3.new(4, 4, 4),
		CFrame.new(0, FLOOR_TOP + 8, monumentZ),
		Color3.fromRGB(200, 130, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	core.CanCollide = false
	addLight(core, Color3.fromRGB(200, 130, 255), 2.2, 26)
	addSparkles(core, Color3.fromRGB(220, 160, 255), 8)

	local prompt = createPrompt(platform, "Renacer", "Todas las zonas", 0.8, 10)
	prompt.Triggered:Connect(function(player: Player)
		if EconomyService.rebirth(player) then
			FxService.burst(core.Position, Color3.fromRGB(200, 130, 255), 30)
			FxService.playSound(core.Position, Config.Fx.Sounds.Upgrade, 0.4)
		end
	end)
end

local campSeats: { Seat } = {}

local CAMP_ROCK_COLORS: { Color3 } = {
	Color3.fromRGB(96, 88, 78),
	Color3.fromRGB(84, 76, 68),
	Color3.fromRGB(108, 98, 86),
	Color3.fromRGB(76, 70, 64),
	Color3.fromRGB(118, 104, 88),
}

local function caveNoise(seed: number): number
	local value = math.sin(seed * 12.9898 + 4.1414) * 43758.5453
	return value - math.floor(value)
end

local function angleDelta(a: number, b: number): number
	return math.abs((a - b + math.pi) % (math.pi * 2) - math.pi)
end

local function domeHeight(radius: number): number
	local t = math.clamp(radius / SHOP_RADIUS, 0, 1)
	return 32.5 - t * t * 8.5
end

--- Tronco-banco alrededor de la hoguera. Es un Seat: el jugador aparece sentado.
local function createCampSeat(parent: Instance, position: Vector3, firePosition: Vector3, index: number)
	local seatCFrame = CFrame.lookAt(
		Vector3.new(position.X, FLOOR_TOP, position.Z),
		Vector3.new(firePosition.X, FLOOR_TOP, firePosition.Z)
	)
	local logColor = if index % 2 == 0 then Color3.fromRGB(86, 58, 38) else Color3.fromRGB(98, 68, 44)
	local logPart = createPart(
		parent,
		"CampLog",
		Vector3.new(6.8, 2.0, 2.0),
		seatCFrame * CFrame.new(0, 1.0, 0),
		logColor,
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	logPart.CanCollide = true
	for side = -1, 1, 2 do
		createPart(
			parent,
			"CampLogRing",
			Vector3.new(0.14, 2.06, 2.06),
			seatCFrame * CFrame.new(side * 3.3, 1.0, 0),
			Color3.fromRGB(150, 112, 70),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
	end
	for indexBark = 1, 5 do
		local angle = indexBark * math.pi * 2 / 5
		local bark = createPart(
			parent,
			"CampLogBark",
			Vector3.new(5.9, 0.18, 0.22),
			seatCFrame
				* CFrame.new(0, 1.0 + math.cos(angle) * 0.92, math.sin(angle) * 0.92)
				* CFrame.Angles(math.rad(indexBark * 11 - 22), 0, 0),
			Color3.fromRGB(62, 44, 30),
			Enum.Material.Wood
		)
		bark.CanCollide = false
	end

	local seat = Instance.new("Seat")
	seat.Name = "CampLogSeat"
	seat.Size = Vector3.new(5.0, 0.34, 1.62)
	seat.CFrame = seatCFrame * CFrame.new(0, 2.08, 0)
	seat.Anchored = true
	seat.Color = Color3.fromRGB(152, 112, 70)
	seat.Material = Enum.Material.WoodPlanks
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.BottomSurface = Enum.SurfaceType.Smooth
	seat.Transparency = 0
	seat.Parent = parent

	for indexPlank = 1, 3 do
		createPart(
			parent,
			"CampSeatPlankEdge",
			Vector3.new(5.0, 0.1, 0.08),
			seatCFrame * CFrame.new(0, 2.26, -0.76 + (indexPlank - 1) * 0.76),
			Color3.fromRGB(112, 78, 48),
			Enum.Material.WoodPlanks
		)
	end

	table.insert(campSeats, seat)
end

--- Cáscara de la caverna: suelo redondo, muros de roca saliente, cúpula y estalactitas.
local function createCaveShell(parent: Instance, centerZ: number)
	local floorDiameter = (SHOP_RADIUS + 4) * 2
	createPart(
		parent,
		"ShopBase",
		Vector3.new(floorDiameter + 20, 4, floorDiameter + 20),
		CFrame.new(0, -1.5, centerZ),
		Color3.fromRGB(48, 46, 44),
		Enum.Material.Ground
	)
	createPart(
		parent,
		"ShopFloor",
		Vector3.new(FLOOR_TOP, floorDiameter, floorDiameter),
		CFrame.new(0, FLOOR_TOP / 2, centerZ) * CFrame.Angles(0, 0, math.rad(90)),
		SHOP_THEME.Floor,
		Enum.Material.Cobblestone,
		Enum.PartType.Cylinder
	)

	-- Muros: tres hiladas de bloques de roca con radio irregular y colores distintos.
	local segments = 84
	for index = 1, segments do
		local angle = (index - 1) / segments * math.pi * 2
		if angleDelta(angle, -math.pi / 2) > 0.27 then
			local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local wobble = 1 + math.sin(angle * 5 + 1.2) * 0.035 + math.sin(angle * 11) * 0.025
			local radius = (SHOP_RADIUS + 2) * wobble
			for layer = 1, 3 do
				local height = 10 + caveNoise(index * 7.1 + layer * 3.7) * 5
				local pos = Vector3.new(
					radial.X * radius,
					3.6 + (layer - 1) * 8.6 + caveNoise(index * 5.2 + layer) * 2.2,
					centerZ + radial.Z * radius
				)
				local size = Vector3.new(
					7.8 + caveNoise(index * 3.4 + layer) * 4.4,
					height,
					7.0 + caveNoise(index * 11.7 + layer) * 3.4
				)
				local cframe = CFrame.lookAt(pos, pos + radial)
					* CFrame.Angles(
						math.rad((caveNoise(index * 2.2 + layer) - 0.5) * 12),
						0,
						math.rad((caveNoise(index * 4.8 + layer) - 0.5) * 12)
					)
				createPart(
					parent,
					"CaveWallRock",
					size,
					cframe,
					CAMP_ROCK_COLORS[(index + layer) % #CAMP_ROCK_COLORS + 1],
					Enum.Material.Rock
				)
			end
		end
	end

	-- Piedras que salen hacia dentro en 3D: nada de una pared plana pintada.
	for index = 1, 30 do
		local angle = index / 30 * math.pi * 2 + caveNoise(index * 2.9) * 0.14
		if angleDelta(angle, -math.pi / 2) > 0.3 then
			local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local radius = SHOP_RADIUS - 1 + caveNoise(index * 8.3) * 4
			local pos = Vector3.new(radial.X * radius, 1.6 + caveNoise(index * 5.9) * 2.4, centerZ + radial.Z * radius)
			createPart(
				parent,
				"CaveOutcrop",
				Vector3.new(
					4.5 + caveNoise(index * 4.1) * 4.5,
					3.4 + caveNoise(index * 6.7) * 3.8,
					4.2 + caveNoise(index * 9.1) * 3.2
				),
				CFrame.new(pos)
					* CFrame.Angles(
						math.rad(caveNoise(index * 12.1) * 40 - 20),
						math.rad(angle * 57.3),
						math.rad(caveNoise(index * 7.7) * 36 - 18)
					),
				CAMP_ROCK_COLORS[(index + 2) % #CAMP_ROCK_COLORS + 1],
				Enum.Material.Rock
			)
		end
	end

	for index = 1, 22 do
		local angle = index / 22 * math.pi * 2 + caveNoise(index * 6.1) * 0.2
		if angleDelta(angle, -math.pi / 2) > 0.32 then
			local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local radius = SHOP_RADIUS - 3 + caveNoise(index * 3.7) * 3
			local height = 5.5 + caveNoise(index * 9.4) * 6.5
			createPart(
				parent,
				"CaveSpur",
				Vector3.new(2.2 + caveNoise(index * 8.8) * 1.8, height, 3.0 + caveNoise(index * 5.5) * 2.0),
				CFrame.new(radial.X * radius, 6 + height / 2, centerZ + radial.Z * radius)
					* CFrame.Angles(
						math.rad(caveNoise(index * 14.2) * 20 - 10),
						math.rad(angle * 57.3),
						math.rad(caveNoise(index * 11.3) * 20 - 10)
					),
				CAMP_ROCK_COLORS[(index + 1) % #CAMP_ROCK_COLORS + 1],
				Enum.Material.Rock
			)
		end
	end

	-- Cúpula por anillos de lajas inclinadas, con solape para que no se vea el cielo.
	for _, radius in { 54, 45, 36, 27, 18, 9 } do
		local count = math.max(10, math.floor(math.pi * 2 * radius / 8))
		local y = domeHeight(radius)
		for index = 1, count do
			local angle = index / count * math.pi * 2 + radius * 0.09
			local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local pos = Vector3.new(
				radial.X * radius,
				y + (caveNoise(radius * 3.1 + index) - 0.5) * 1.3,
				centerZ + radial.Z * radius
			)
			local size =
				Vector3.new((math.pi * 2 * radius / count) * 1.5, 2.6 + caveNoise(radius + index * 2.4) * 1.7, 13)
			createPart(
				parent,
				"CaveCeilingSlab",
				size,
				CFrame.lookAt(pos, pos + radial)
					* CFrame.Angles(
						math.rad((caveNoise(radius * 2.2 + index) - 0.5) * 7),
						0,
						math.rad((caveNoise(radius * 5.6 + index) - 0.5) * 7)
					),
				CAMP_ROCK_COLORS[(index + math.floor(radius)) % #CAMP_ROCK_COLORS + 1],
				Enum.Material.Rock
			)
		end
	end

	createPart(
		parent,
		"CaveCrown",
		Vector3.new(3.6, 24, 24),
		CFrame.new(0, domeHeight(0) + 1.2, centerZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(78, 72, 66),
		Enum.Material.Rock,
		Enum.PartType.Cylinder
	)
	for index = 1, 5 do
		local angle = index / 5 * math.pi * 2
		createRock(
			parent,
			Vector3.new(math.cos(angle) * 5.5, domeHeight(0) - 0.4, centerZ + math.sin(angle) * 5.5),
			Vector3.new(9, 4.5, 8),
			CAMP_ROCK_COLORS[index % #CAMP_ROCK_COLORS + 1],
			Enum.Material.Rock
		)
	end

	-- Estalactitas colgando de la cúpula.
	for index = 1, 16 do
		local angle = caveNoise(index * 4.17) * math.pi * 2
		local radius = 5 + caveNoise(index * 8.73) * 39
		local x = math.cos(angle) * radius
		local z = centerZ + math.sin(angle) * radius
		createStalactite(
			parent,
			Vector3.new(x, domeHeight(radius) + 0.6, z),
			3.2 + caveNoise(index * 3.31) * 5.4,
			CAMP_ROCK_COLORS[index % #CAMP_ROCK_COLORS + 1],
			Enum.Material.Rock
		)
	end

	-- Túnel de salida hacia la compuerta de la Cantera.
	createPartAt(
		parent,
		"CaveTunnelFloor",
		Vector3.new(20, FLOOR_TOP, 20),
		Vector3.new(0, FLOOR_TOP / 2 + 0.03, centerZ - SHOP_RADIUS + 2),
		SHOP_THEME.Floor,
		Enum.Material.Cobblestone
	)
	for side = -1, 1, 2 do
		createPartAt(
			parent,
			"CaveTunnelWall",
			Vector3.new(7, 18, 20),
			Vector3.new(side * 13.5, 9, centerZ - SHOP_RADIUS + 2),
			Color3.fromRGB(88, 80, 72),
			Enum.Material.Rock
		)
	end
	createPartAt(
		parent,
		"CaveTunnelLintel",
		Vector3.new(34, 6, 20),
		Vector3.new(0, 21, centerZ - SHOP_RADIUS + 2),
		Color3.fromRGB(82, 75, 68),
		Enum.Material.Rock
	)
	for side = -1, 1, 2 do
		createPartAt(
			parent,
			"GateTimber",
			Vector3.new(1.1, 17, 1.1),
			Vector3.new(side * 10.5, 8.5, centerZ - SHOP_RADIUS + 5),
			WOOD_DARK,
			Enum.Material.Wood
		)
		createRock(
			parent,
			Vector3.new(side * 16, 3.5, centerZ - SHOP_RADIUS + 5),
			Vector3.new(6, 8, 7),
			Color3.fromRGB(92, 84, 76),
			Enum.Material.Rock
		)
	end
	createPartAt(
		parent,
		"GateTimberLintel",
		Vector3.new(22, 1.1, 1.1),
		Vector3.new(0, 17.2, centerZ - SHOP_RADIUS + 5),
		WOOD_DARK,
		Enum.Material.Wood
	)

	-- Foco cálido central: ilumina el corazón de la cueva y deja oscuras las esquinas.
	local glowPart = createPartAt(
		parent,
		"CaveWarmLight",
		Vector3.new(1, 1, 1),
		Vector3.new(0, 12, centerZ),
		Color3.fromRGB(255, 196, 120),
		Enum.Material.Neon
	)
	glowPart.Transparency = 1
	glowPart.CanCollide = false
	local centralLight = Instance.new("PointLight")
	centralLight.Name = "CaveGlow"
	centralLight.Color = Color3.fromRGB(255, 176, 96)
	centralLight.Brightness = 2.6
	centralLight.Range = 62
	centralLight.Shadows = true
	centralLight.Parent = glowPart
end

local function buildShopPlatform(parent: Instance, centerZ: number)
	table.clear(campSeats)
	createCaveShell(parent, centerZ)

	local firePosition = Vector3.new(0, FLOOR_TOP, centerZ)

	-- Círculo empedrado central, con borde de losas irregulares.
	createPart(
		parent,
		"CampCircle",
		Vector3.new(0.14, 29, 29),
		CFrame.new(0, 0.67, centerZ) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(132, 124, 112),
		Enum.Material.Cobblestone,
		Enum.PartType.Cylinder
	)
	for index = 1, 34 do
		local angle = index / 34 * math.pi * 2
		local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		createPart(
			parent,
			"CampCircleEdge",
			Vector3.new(2.2, 0.22, 1.05),
			CFrame.new(radial.X * 14.6, 0.74, centerZ + radial.Z * 14.6)
				* CFrame.Angles(0, -angle, math.rad((index % 3 - 1) * 4)),
			if index % 2 == 0 then Color3.fromRGB(96, 90, 82) else Color3.fromRGB(112, 104, 94),
			Enum.Material.Cobblestone
		)
	end

	createCampfire(parent, firePosition, 1.12)
	for index = 1, 4 do
		local angle = math.rad(45 + (index - 1) * 90)
		createCampSeat(
			parent,
			Vector3.new(math.cos(angle) * 9.0, FLOOR_TOP, centerZ + math.sin(angle) * 9.0),
			firePosition,
			index
		)
	end

	-- El camino que sale de la hoguera hacia la compuerta.
	createBranchPath(parent, Vector2.new(0, centerZ - 14.2), Vector2.new(0, centerZ - SHOP_RADIUS + 0.5), 10)

	local kiosks: { KioskDef } = {
		{
			Kind = "pickaxes",
			Label = "PICOS",
			Color = Color3.fromRGB(60, 200, 190),
			ActionText = "Abrir tienda de picos",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				EconomyService.openPickaxes(player)
			end,
		},
		{
			Kind = "shop",
			Label = "TIENDA",
			Color = Color3.fromRGB(64, 128, 220),
			ActionText = "Abrir tienda",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				EconomyService.openShop(player)
			end,
		},
		{
			Kind = "fusion",
			Label = "FUSIÓN",
			Color = Color3.fromRGB(255, 210, 70),
			ActionText = "Abrir fusión y huevos",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				EconomyService.openEggs(player)
			end,
		},
		{
			Kind = "pets",
			Label = "MASCOTAS",
			Color = Color3.fromRGB(225, 110, 190),
			ActionText = "Abrir mascotas",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				EconomyService.openPets(player)
			end,
		},
		{
			Kind = "event",
			Label = "EVENTO",
			Color = Color3.fromRGB(235, 90, 90),
			ActionText = "Abrir evento del día",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				EconomyService.openEvent(player)
			end,
		},
		{
			Kind = "shortcuts",
			Label = "ATAJOS",
			Color = Color3.fromRGB(140, 110, 240),
			ActionText = "Abrir atajos",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				if openShortcutsEvent then
					openShortcutsEvent:FireClient(player)
				end
			end,
		},
		{
			Kind = "daily",
			Label = "DIARIAS",
			Color = Color3.fromRGB(100, 200, 255),
			ActionText = "Abrir misiones diarias",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				EconomyService.openDaily(player)
			end,
		},
		{
			Kind = "achievements",
			Label = "LOGROS",
			Color = Color3.fromRGB(250, 200, 60),
			ActionText = "Abrir logros",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				EconomyService.openAchievements(player)
			end,
		},
		{
			Kind = "streak",
			Label = "RACHA",
			Color = Color3.fromRGB(255, 170, 60),
			ActionText = "Abrir racha diaria",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				EconomyService.openStreak(player)
			end,
		},
		{
			Kind = "weekly",
			Label = "SEMANAL",
			Color = Color3.fromRGB(160, 120, 255),
			ActionText = "Abrir misiones semanales",
			X = 0,
			Z = 0,
			OnTriggered = function(player)
				EconomyService.openWeekly(player)
			end,
		},
	}

	-- Diez puestos en círculo, con un hueco de 80° centrado en la compuerta sur.
	-- Así ninguno tapa el túnel que baja a la Cantera.
	local shopAngles: { number } = { -50, -18.9, 12.2, 43.3, 74.4, 105.6, 136.7, 167.8, 198.9, 230 }
	for index, def in kiosks do
		local angle = math.rad(shopAngles[index])
		local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local shopX = radial.X * SHOP_RING_RADIUS
		local shopZ = centerZ + radial.Z * SHOP_RING_RADIUS
		def.X = shopX
		def.Z = shopZ

		createBranchPath(
			parent,
			Vector2.new(radial.X * 14.5, centerZ + radial.Z * 14.5),
			Vector2.new(radial.X * 34.4, centerZ + radial.Z * 34.4),
			7
		)
		createPathRubble(
			parent,
			Vector2.new(radial.X * 15.5, centerZ + radial.Z * 15.5),
			Vector2.new(radial.X * 33.4, centerZ + radial.Z * 33.4),
			7,
			index * 2.7
		)

		createKiosk(parent, Vector3.new(shopX, FLOOR_TOP, shopZ), Vector3.new(0, FLOOR_TOP, centerZ), def)

		-- Suministros detrás de cada puesto, contra la roca: cada rincón tiene su almacén.
		-- Van justo detrás de su puesto para no amontonarse con el almacén vecino.
		local propRadial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local propPosition = Vector3.new(propRadial.X * 50, FLOOR_TOP, centerZ + propRadial.Z * 50)
		local propYaw = angle + math.rad(index * 37)
		if index % 5 == 1 then
			createBarrel(parent, propPosition, 1.4, WOOD)
			createBarrel(parent, propPosition + Vector3.new(2.8, 0, 1.0), 1.0, WOOD_DARK)
			createMetalCrate(parent, propPosition + Vector3.new(1.0, 0, -2.7), 1.75, Color3.fromRGB(96, 82, 64))
		elseif index % 5 == 2 then
			createCrate(parent, propPosition, 2.6, WOOD_LIGHT)
			createCrate(parent, propPosition + Vector3.new(3.0, 0, 0.6), 1.8, WOOD)
			createSack(parent, propPosition + Vector3.new(-2.0, 0, 1.6), 1.1, Color3.fromRGB(184, 158, 116))
		elseif index % 5 == 3 then
			createRadiationBarrel(parent, propPosition, 1.4, propYaw)
			createMetalCrate(parent, propPosition + Vector3.new(2.9, 0, 1.0), 1.8, Color3.fromRGB(84, 76, 66))
			createBucket(parent, propPosition + Vector3.new(-2.2, 0, 1.3), 1.2)
		elseif index % 5 == 4 then
			createPlankPile(parent, propPosition, 1.2, propYaw)
			createLoosePickaxe(parent, propPosition + Vector3.new(3.3, 0, -1.5), propYaw + math.rad(35), 1.1)
			createCrate(parent, propPosition + Vector3.new(-3.1, 0, 1.3), 1.9, WOOD)
		else
			createBarrel(parent, propPosition, 1.3, WOOD_DARK)
			createSack(parent, propPosition + Vector3.new(2.4, 0, 0.9), 1.1, Color3.fromRGB(170, 146, 104))
			createBucket(parent, propPosition + Vector3.new(-2.1, 0, -0.9), 1.15)
			createLoosePickaxe(parent, propPosition + Vector3.new(0.9, 0, -2.7), propYaw - math.rad(28), 1.1)
		end
	end

	-- Vagonetas junto a la salida: el campamento vive de la mina.
	createMineCart(parent, Vector3.new(-12.5, FLOOR_TOP, centerZ - 22), 1.35, Color3.fromRGB(255, 205, 90))
	createMineCart(parent, Vector3.new(12.5, FLOOR_TOP, centerZ - 22), 1.35, Color3.fromRGB(130, 200, 245))

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(4, 1, 4)
	spawn.Position = Vector3.new(0, FLOOR_TOP + 2.2, centerZ + 11)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = parent
end

--- Sienta al jugador en un tronco libre distinto cada vez que aparece.
local function seatPlayerAtCamp(player: Player)
	local character = player.Character
	if not character or not character.Parent then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 or humanoid.SeatPart then
		return
	end
	-- Si ya se marchó a otra zona, no lo devolvemos al campamento.
	if (root.Position - SPAWN_POSITION).Magnitude > 40 then
		return
	end

	local freeSeats: { Seat } = {}
	for _, seat in campSeats do
		if seat.Occupant == nil then
			table.insert(freeSeats, seat)
		end
	end
	if #freeSeats == 0 then
		return
	end

	local seat = freeSeats[math.random(1, #freeSeats)]
	character:PivotTo(seat.CFrame * CFrame.new(0, 2.6, 0))
	seat:Sit(humanoid)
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
			Enum.Material.Metal
		)
		edge.CanCollide = false
	end

	createSideWalls(parent, zoneIndex, centerZ)
	createZoneSign(parent, zoneIndex, centerZ)
	createCeiling(parent, centerZ, `Zone{zoneIndex}`, theme.Wall, theme.Accent, theme.WallMaterial)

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

	decorateZone(parent, zoneIndex, centerZ)

	-- El monumento de rebirth está al final del mapa, en la última zona.
	if zoneIndex == ZONE_COUNT then
		createRebirthMonument(parent, centerZ)
	end

	-- 20 minerales repartidos al azar y separados de paredes, camino y placas.
	for oreIndex = 1, 20 do
		createOre(parent, zoneIndex, oreIndex, chooseOrePosition(zoneIndex))
	end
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
	-- Ambiente de mina: oscuro y cálido; la luz sale de la hoguera y los faroles.
	Lighting.Ambient = Color3.fromRGB(96, 92, 90)
	Lighting.OutdoorAmbient = Color3.fromRGB(108, 104, 112)
	Lighting.Brightness = 1.8
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.3
	Lighting.ClockTime = 17.8
	Lighting.GeographicLatitude = 18
	Lighting.FogColor = Color3.fromRGB(88, 82, 78)
	Lighting.FogStart = 120
	Lighting.FogEnd = 520

	for _, name in { "WorldAtmosphere", "WorldBloom", "WorldColor" } do
		local existing = Lighting:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "WorldAtmosphere"
	atmosphere.Density = 0.36
	atmosphere.Offset = 0.12
	atmosphere.Color = Color3.fromRGB(126, 116, 106)
	atmosphere.Decay = Color3.fromRGB(62, 56, 52)
	atmosphere.Glare = 0.08
	atmosphere.Haze = 1.1
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "WorldBloom"
	bloom.Intensity = 0.5
	bloom.Size = 20
	bloom.Threshold = 1.2
	bloom.Parent = Lighting

	local color = Instance.new("ColorCorrectionEffect")
	color.Name = "WorldColor"
	color.Brightness = -0.005
	color.Contrast = 0.09
	color.Saturation = 0.05
	color.TintColor = Color3.fromRGB(255, 242, 226)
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
		Vector3.new(20, 3.2, 0.4),
		Vector3.new(0, 34, FIRST_WALL_Z - WALL_THICKNESS / 2 - 0.3),
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	entranceSign.CanCollide = false
	createSurfaceSign(entranceSign, `{Config.Game.Name} · v{Config.Game.Version}`)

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
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	endSign.CanCollide = false
	createSurfaceSign(endSign, "FIN DEL MAPA · ZONA ESTELAR", Enum.NormalId.Back, CANVAS, nil, Enum.Font.Garamond)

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
	local function bindCampSpawn(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			task.wait(1.1)
			if player.Character ~= character then
				return
			end
			seatPlayerAtCamp(player)
		end)
	end
	Players.PlayerAdded:Connect(bindCampSpawn)
	for _, player in Players:GetPlayers() do
		bindCampSpawn(player)
		if player.Character then
			task.delay(1.5, function()
				seatPlayerAtCamp(player)
			end)
		end
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		lastSwing[player] = nil
		lastGateBlocked[player] = nil
		lastTravel[player] = nil
	end)
	local oreCount = 20 * ZONE_COUNT
	log:info(`Mundo lineal listo: {ZONE_COUNT} zonas ocultas en fila y {oreCount} minerales`)
end

return WorldService
