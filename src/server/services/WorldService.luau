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
local SIDE_WALL_INNER_X = ZONE_WIDTH / 2 - SIDE_WALL_THICKNESS / 2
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
-- El campamento de tiendas es una celda más, detrás de la Cantera (zona 1).
-- La Cantera sigue centrada en z=0; el campamento es más largo para separar los puestos.
local SHOP_DEPTH = 220
local SHOP_CENTER_Z = CELL_DEPTH / 2 + SHOP_DEPTH / 2
local FIRST_WALL_Z = SHOP_CENTER_Z + SHOP_DEPTH / 2
local SHOP_SPAWN_Z = SHOP_CENTER_Z + 88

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

local function zoneCenterZ(zoneIndex: number): number
	return -(zoneIndex - 1) * CELL_DEPTH
end

--- Entrada de una zona: justo después de la compuerta que la conecta con la anterior.
local function zoneArrival(zoneIndex: number): Vector3
	return Vector3.new(0, 3, zoneCenterZ(zoneIndex) + CELL_DEPTH / 2 - 14)
end

local SPAWN_POSITION = Vector3.new(0, 3, SHOP_SPAWN_Z)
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

--- Cable de luces con bombillas pequeñas; se hunde un poco en el centro.
local function createStringLights(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	sag: number,
	bulbs: number,
	color: Color3
)
	local segments = 4
	local previous = from
	for segment = 1, segments do
		local t = segment / segments
		local point = from:Lerp(to, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
		local delta = point - previous
		local cable = createPart(
			parent,
			"LightCable",
			Vector3.new(0.08, 0.08, delta.Magnitude),
			CFrame.lookAt(previous + delta / 2, point),
			Color3.fromRGB(42, 38, 34),
			Enum.Material.Fabric
		)
		cable.CanCollide = false
		previous = point
	end

	for index = 1, bulbs do
		local t = index / (bulbs + 1)
		local point = from:Lerp(to, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0) - Vector3.new(0, 0.18, 0)
		local bulb = createPartAt(
			parent,
			"StringLightBulb",
			Vector3.new(0.22, 0.3, 0.22),
			point,
			color,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		bulb.CanCollide = false
		if index % 5 == 0 then
			addLight(bulb, color, 0.6, 8)
		end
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

--- Caja de madera con flejes metálicos.
local function createCrate(parent: Instance, position: Vector3, size: number, tone: Color3)
	local crate = createPartAt(
		parent,
		"Crate",
		Vector3.new(size, size, size),
		position + Vector3.new(0, size / 2, 0),
		tone,
		Enum.Material.WoodPlanks
	)
	for band = 1, 2 do
		createPartAt(
			parent,
			"CrateBand",
			Vector3.new(size + 0.06, 0.12, size + 0.06),
			position + Vector3.new(0, size * (band * 0.32), 0),
			WOOD_DARK,
			Enum.Material.Metal
		)
	end
	return crate
end

local function createBarrel(parent: Instance, position: Vector3, scale: number, tone: Color3)
	local height = 2.4 * scale
	local diameter = 1.7 * scale
	local barrel = createPart(
		parent,
		"Barrel",
		Vector3.new(height, diameter, diameter),
		CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		tone,
		Enum.Material.WoodPlanks,
		Enum.PartType.Cylinder
	)
	barrel.CanCollide = false
	for band = 1, 2 do
		local ring = createPart(
			parent,
			"BarrelRing",
			Vector3.new(0.12 * scale, diameter + 0.08, diameter + 0.08),
			CFrame.new(position + Vector3.new(0, height * band * 0.32, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			IRON,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		ring.CanCollide = false
	end
end

local function createSack(parent: Instance, position: Vector3, scale: number, tone: Color3)
	local body = createPart(
		parent,
		"Sack",
		Vector3.new(1.5 * scale, 1.8 * scale, 1.5 * scale),
		CFrame.new(position + Vector3.new(0, 0.9 * scale, 0)),
		tone,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	body.CanCollide = false
	createPartAt(
		parent,
		"SackNeck",
		Vector3.new(0.42 * scale, 0.5 * scale, 0.42 * scale),
		position + Vector3.new(0, 1.8 * scale, 0),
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
	for side = -1, 1, 2 do
		for front = -1, 1, 2 do
			local wheel = createPart(
				parent,
				"MineCartWheel",
				Vector3.new(0.28 * scale, 0.62 * scale, 0.62 * scale),
				CFrame.new(position + Vector3.new(side * 0.9 * scale, 0.34 * scale, front * 0.6 * scale))
					* CFrame.Angles(0, 0, math.rad(90)),
				IRON,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
			wheel.CanCollide = false
		end
	end
	for index = 1, 3 do
		local chunk = createPart(
			parent,
			"CartOre",
			Vector3.new(0.7, 0.7, 0.7),
			CFrame.new(position + Vector3.new((index - 2) * 0.55, 1.8 * scale, (index % 2) * 0.5 - 0.25)),
			oreColor,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		chunk.CanCollide = false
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

--- Póster enmarcado con texto, pegado a una pared.
local function createPoster(
	parent: Instance,
	position: Vector3,
	inward: Vector3,
	width: number,
	height: number,
	text: string,
	accent: Color3,
	background: Color3
)
	local cframe = CFrame.lookAt(position, position + inward)
	createPart(
		parent,
		"PosterFrame",
		Vector3.new(width + 0.45, height + 0.45, 0.16),
		cframe,
		WOOD_DARK,
		Enum.Material.Wood
	)
	local paper = createPart(
		parent,
		"Poster",
		Vector3.new(width, height, 0.05),
		cframe * CFrame.new(0, 0, -0.11),
		background,
		Enum.Material.Fabric
	)
	paper.CanCollide = false
	createSurfaceSign(paper, text, Enum.NormalId.Front, accent, nil, Enum.Font.Fantasy)
end

--- Grafiti con chorretones de pintura y manchas, para las esquinas del lobby.
local function createGraffiti(
	parent: Instance,
	position: Vector3,
	inward: Vector3,
	width: number,
	height: number,
	text: string,
	color: Color3
)
	local cframe = CFrame.lookAt(position, position + inward)
	-- Mancha oscura de fondo para que la pintura se lea sobre la piedra.
	local panel = createPart(
		parent,
		"GraffitiPanel",
		Vector3.new(width + 2.2, height + 1.8, 0.05),
		cframe,
		Color3.fromRGB(34, 31, 33),
		Enum.Material.Concrete
	)
	panel.CanCollide = false

	local tag = createPart(
		parent,
		"GraffitiTag",
		Vector3.new(width, height, 0.02),
		cframe * CFrame.new(0, 0, -0.05) * CFrame.Angles(0, 0, math.rad(-2)),
		Color3.fromRGB(24, 20, 24),
		Enum.Material.Fabric
	)
	tag.CanCollide = false
	createSurfaceSign(tag, text, Enum.NormalId.Front, color, nil, Enum.Font.Fantasy)

	-- Segundo tag más pequeño, girado como pintado a mano.
	local second = createPart(
		parent,
		"GraffitiTag",
		Vector3.new(width * 0.54, height * 0.34, 0.02),
		cframe * CFrame.new(width * 0.16, -height * 0.3, -0.08) * CFrame.Angles(0, 0, math.rad(5)),
		Color3.fromRGB(24, 20, 26),
		Enum.Material.Fabric
	)
	second.CanCollide = false
	createSurfaceSign(second, "¡A PICAR!", Enum.NormalId.Front, CANVAS, nil, Enum.Font.Arcade)

	for index = 1, 6 do
		local dripLength = 0.5 + (index % 3) * 0.55 + height * 0.05
		local drip = createPart(
			parent,
			"PaintDrip",
			Vector3.new(0.16 + (index % 3) * 0.05, dripLength, 0.03),
			cframe * CFrame.new((index - 3.5) * width * 0.14, -height / 2 - dripLength / 2, -0.04),
			if index % 2 == 0 then color else color:Lerp(CANVAS, 0.35),
			Enum.Material.Fabric
		)
		drip.CanCollide = false
	end

	for index = 1, 4 do
		local angle = index * 1.9
		local splat = createPart(
			parent,
			"PaintSplat",
			Vector3.new(0.3 + (index % 2) * 0.16, 0.3 + (index % 3) * 0.1, 0.03),
			cframe * CFrame.new(math.cos(angle) * width * 0.48, -height * 0.34 + math.sin(angle) * height * 0.3, -0.04),
			color,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		splat.CanCollide = false
	end
end

--- Brasero de hierro con carbones encendidos para el camino del campamento.
local function createBrazier(parent: Instance, position: Vector3, scale: number)
	local s = scale
	local base = createPart(
		parent,
		"BrazierBase",
		Vector3.new(0.35 * s, 2.4 * s, 2.4 * s),
		CFrame.new(position + Vector3.new(0, 0.18 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		STONE,
		Enum.Material.Cobblestone,
		Enum.PartType.Cylinder
	)
	base.CanCollide = false
	for index = 1, 3 do
		local angle = index * math.pi * 2 / 3
		local leg = createPart(
			parent,
			"BrazierLeg",
			Vector3.new(0.16 * s, 1.7 * s, 0.16 * s),
			CFrame.new(position + Vector3.new(math.cos(angle) * 0.62 * s, 0.95 * s, math.sin(angle) * 0.62 * s))
				* CFrame.Angles(0, 0, math.rad(-math.cos(angle) * 12)),
			IRON,
			Enum.Material.Metal
		)
		leg.CanCollide = false
	end
	local bowl = createPart(
		parent,
		"BrazierBowl",
		Vector3.new(0.8 * s, 2.1 * s, 2.1 * s),
		CFrame.new(position + Vector3.new(0, 1.82 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		IRON,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	bowl.CanCollide = false
	local coals = createPart(
		parent,
		"BrazierCoals",
		Vector3.new(1.7 * s, 0.35 * s, 1.7 * s),
		CFrame.new(position + Vector3.new(0, 2.22 * s, 0)),
		Color3.fromRGB(255, 108, 40),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	coals.CanCollide = false
	addFire(coals, Color3.fromRGB(255, 118, 38), Color3.fromRGB(255, 214, 110), 4.5 * s)
	addEmbers(coals, Color3.fromRGB(255, 152, 62), 8)
	addLight(coals, Color3.fromRGB(255, 156, 76), 1.6, 24 * s)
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

--- Banco de tablones con respaldo; se coloca alrededor de la hoguera.
local function createBench(parent: Instance, position: Vector3, yaw: number, length: number)
	local base = CFrame.new(position) * CFrame.Angles(0, math.rad(yaw), 0)
	for index = -1, 1 do
		createPart(
			parent,
			"BenchSeat",
			Vector3.new(length, 0.26, 0.55),
			base * CFrame.new(0, 1.15, index * 0.42),
			WOOD_LIGHT,
			Enum.Material.WoodPlanks
		)
	end
	for side = -1, 1, 2 do
		createPart(
			parent,
			"BenchLeg",
			Vector3.new(0.34, 1.15, 1.3),
			base * CFrame.new(side * (length / 2 - 0.7), 0.58, 0),
			WOOD_DARK,
			Enum.Material.Wood
		)
		createPart(
			parent,
			"BenchBackPost",
			Vector3.new(0.26, 1.5, 0.26),
			base * CFrame.new(side * (length / 2 - 0.7), 1.55, -0.55),
			WOOD_DARK,
			Enum.Material.Wood
		)
	end
	createPart(
		parent,
		"BenchBackRest",
		Vector3.new(length, 0.28, 0.3),
		base * CFrame.new(0, 2.25, -0.55),
		WOOD_LIGHT,
		Enum.Material.WoodPlanks
	)
end

--- Estandarte de tela colgado de una barra de hierro.
local function createBanner(
	parent: Instance,
	position: Vector3,
	inward: Vector3,
	width: number,
	height: number,
	color: Color3,
	text: string
)
	local cframe = CFrame.lookAt(position, position + inward)
	createPart(
		parent,
		"BannerBar",
		Vector3.new(width + 0.9, 0.18, 0.18),
		cframe * CFrame.new(0, height / 2 + 0.25, 0.06),
		IRON,
		Enum.Material.Metal
	)
	local cloth = createPart(parent, "Banner", Vector3.new(width, height, 0.07), cframe, color, Enum.Material.Fabric)
	cloth.CanCollide = false
	createSurfaceSign(cloth, text, Enum.NormalId.Front, CANVAS, nil, Enum.Font.Garamond)
	for side = -1, 1, 2 do
		createPart(
			parent,
			"BannerTail",
			Vector3.new(width * 0.32, height * 0.16, 0.07),
			cframe
				* CFrame.new(side * width * 0.34, -height / 2 - height * 0.08, 0)
				* CFrame.Angles(0, 0, math.rad(side * 18)),
			color,
			Enum.Material.Fabric
		).CanCollide =
			false
	end
end

--- Tablón de anuncios con notas y tejadillo.
local function createNoticeBoard(parent: Instance, position: Vector3, yaw: number)
	local base = CFrame.new(position) * CFrame.Angles(0, math.rad(yaw), 0)
	for side = -1, 1, 2 do
		createPart(
			parent,
			"NoticePost",
			Vector3.new(0.3, 6.2, 0.3),
			base * CFrame.new(side * 2.4, 3.1, 0.35),
			WOOD_DARK,
			Enum.Material.Wood
		)
	end
	local board = createPart(
		parent,
		"NoticeBoard",
		Vector3.new(6.2, 3.4, 0.22),
		base * CFrame.new(0, 4.9, 0.1),
		WOOD,
		Enum.Material.WoodPlanks
	)
	board.CanCollide = false
	createSurfaceSign(
		board,
		"TABLÓN DE ANUNCIOS",
		Enum.NormalId.Front,
		Color3.fromRGB(250, 236, 200),
		Color3.fromRGB(62, 44, 30),
		Enum.Font.Fantasy
	)
	for index = 1, 3 do
		createPart(
			parent,
			"NoticeNote",
			Vector3.new(1.1, 1.3, 0.04),
			base
				* CFrame.new(-1.7 + (index - 1) * 1.7, 4.35 + (index % 2) * 0.7, -0.06)
				* CFrame.Angles(0, 0, math.rad((index % 3) * 5 - 5)),
			if index % 2 == 0 then Color3.fromRGB(240, 222, 176) else Color3.fromRGB(226, 208, 168),
			Enum.Material.Fabric
		).CanCollide =
			false
	end
	createPart(
		parent,
		"NoticeRoof",
		Vector3.new(7, 0.22, 1.4),
		base * CFrame.new(0, 6.8, 0.45) * CFrame.Angles(math.rad(-12), 0, 0),
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
end

--- Arco de madera con cartel a dos caras, marca la entrada del mercado.
local function createMarketArch(parent: Instance, z: number, title: string)
	for side = -1, 1, 2 do
		createRock(
			parent,
			Vector3.new(side * 16, 1.1, z),
			Vector3.new(3.2, 1.6, 3.2),
			Color3.fromRGB(92, 86, 78),
			Enum.Material.Rock
		)
		createPartAt(
			parent,
			"ArchPost",
			Vector3.new(1.0, 18.5, 1.0),
			Vector3.new(side * 16, FLOOR_TOP + 9.25, z),
			WOOD_DARK,
			Enum.Material.Wood
		)
		createPartAt(
			parent,
			"ArchBrace",
			Vector3.new(0.7, 3.4, 0.7),
			Vector3.new(side * 14.2, FLOOR_TOP + 16.1, z),
			WOOD,
			Enum.Material.Wood
		)
	end
	createPartAt(
		parent,
		"ArchBeam",
		Vector3.new(36, 1.3, 1.3),
		Vector3.new(0, FLOOR_TOP + 18.4, z),
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	local sign = createPartAt(
		parent,
		"ArchSign",
		Vector3.new(22, 3.2, 0.45),
		Vector3.new(0, FLOOR_TOP + 15.6, z),
		WOOD,
		Enum.Material.WoodPlanks
	)
	sign.CFrame = sign.CFrame * CFrame.Angles(0, math.rad(180), 0)
	createSurfaceSign(sign, title, Enum.NormalId.Front, CANVAS, nil, Enum.Font.Garamond)
	createSurfaceSign(sign, title, Enum.NormalId.Back, CANVAS, nil, Enum.Font.Garamond)
	for side = -1, 1, 2 do
		createPartAt(
			parent,
			"ArchChain",
			Vector3.new(0.1, 1.6, 0.1),
			Vector3.new(side * 9.5, FLOOR_TOP + 17.4, z),
			IRON,
			Enum.Material.Metal
		).CanCollide =
			false
	end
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

	local function part(
		name: string,
		size: Vector3,
		cframe: CFrame,
		partColor: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	): Part
		return createPart(parent, name, size, cframe, partColor, material, shape)
	end

	local function at(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end

	local function world(x: number, y: number, z: number): Vector3
		return (base * CFrame.new(x, y, z)).Position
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

	-- Estructura de madera y lona.
	for side = -1, 1, 2 do
		part("KioskPostFront", Vector3.new(0.55, 5.4, 0.55), at(side * 4.3, 2.7, -3.6), WOOD, Enum.Material.Wood)
		part("KioskPostBack", Vector3.new(0.55, 6.2, 0.55), at(side * 4.3, 3.1, 4.5), WOOD_DARK, Enum.Material.Wood)
	end

	for index = 1, 5 do
		local x = -3.6 + (index - 1) * 1.8
		part(
			"KioskBackPlank",
			Vector3.new(1.72, 4.5, 0.22),
			at(x, 2.25, 4.55),
			if index % 2 == 0 then WOOD else WOOD:Lerp(WOOD_LIGHT, 0.28),
			Enum.Material.WoodPlanks
		)
	end

	part("KioskCounter", Vector3.new(8.6, 1.1, 1.5), at(0, 0.55, 1.55), WOOD, Enum.Material.WoodPlanks)
	part("KioskCounterTop", Vector3.new(9.2, 0.16, 1.9), at(0, 1.18, 1.55), WOOD_LIGHT, Enum.Material.Wood)
	part(
		"KioskCounterPanel",
		Vector3.new(8.2, 0.62, 0.08),
		at(0, 0.6, 0.79),
		color:Lerp(WOOD, 0.3),
		Enum.Material.Fabric
	)
	part("KioskCounterRunner", Vector3.new(8.5, 0.04, 1.4), at(0, 1.27, 1.55), color, Enum.Material.Fabric)
	part("KioskCounterTrim", Vector3.new(8.5, 0.06, 0.16), at(0, 1.28, 0.9), CANVAS, Enum.Material.Fabric)

	local canopy = at(0, 5.8, 0.4) * CFrame.Angles(math.rad(-5), 0, 0)
	part("KioskCanopy", Vector3.new(10.6, 0.16, 9.6), canopy, CANVAS, Enum.Material.Fabric)
	for index = 1, 6 do
		local x = -4.25 + (index - 1) * 1.7
		part(
			"KioskStripe",
			Vector3.new(1.7, 0.18, 9.6),
			canopy * CFrame.new(x, 0.01, 0),
			if index % 2 == 0 then color else CANVAS,
			Enum.Material.Fabric
		)
	end
	for index = 1, 8 do
		local x = -5.1 + (index - 0.5) * 1.275
		part(
			"KioskValance",
			Vector3.new(1.18, 0.55, 0.12),
			at(x, 5.2, -4.35),
			if index % 2 == 0 then color else CANVAS,
			Enum.Material.Fabric
		)
	end

	local sign = part("KioskSign", Vector3.new(6.8, 1.25, 0.22), at(0, 4.4, -3.9), WOOD_DARK, Enum.Material.Wood)
	createSurfaceSign(sign, label, Enum.NormalId.Front, CANVAS, nil, Enum.Font.Garamond)
	for side = -1, 1, 2 do
		part(
			"SignRope",
			Vector3.new(0.07, 0.4, 0.07),
			at(side * 2.7, 5.18, -3.9),
			Color3.fromRGB(70, 54, 34),
			Enum.Material.Fabric
		)
	end

	createHangingLamp(parent, world(4.05, 5.5, -2.8), 0.85, color:Lerp(IRON, 0.4), false)
	createBell(parent, world(3.35, 1.26, 1.55))

	local crateSide = if (def.X + def.Z) % 2 == 0 then -1 else 1
	createCrate(parent, world(crateSide * 3.65, 0, -0.55), 1.6, WOOD_LIGHT)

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
		createSack(parent, world(-3.6, 0, 2.8), 0.8, Color3.fromRGB(190, 164, 116))
		createSack(parent, world(3.5, 0, 3.1), 0.7, Color3.fromRGB(170, 146, 104))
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
		createCrate(parent, world(-3.5, 0, 3.2), 1.4, WOOD_LIGHT)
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
		createCrate(parent, world(3.4, 0, 3.2), 1.5, WOOD_LIGHT)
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
		createSack(parent, world(-3.5, 0, 2.8), 0.8, Color3.fromRGB(186, 164, 116))
		createSack(parent, world(3.4, 0, 3.0), 0.7, Color3.fromRGB(170, 146, 104))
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
		createMineCart(parent, world(2.7, 0, 3.3), 0.7, Color3.fromRGB(255, 205, 80))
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

	return pad
end

--- Caminito de piedra desde el camino central hasta cada puesto.
local function createBranchPath(parent: Instance, x: number, z: number)
	local inner = 6
	local outer = math.abs(x) - 4
	if outer <= inner then
		return
	end
	local length = outer - inner
	local centerX = if x < 0 then -(inner + length / 2) else inner + length / 2
	createPartAt(
		parent,
		"ShopBranchPath",
		Vector3.new(length, 0.12, 6),
		Vector3.new(centerX, 0.66, z),
		Color3.fromRGB(126, 120, 110),
		Enum.Material.Cobblestone
	)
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
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	sign.CanCollide = false
	createLabel(sign, `{nextZone.Name} · {costText}`, 0)

	local pad = createPartAt(
		parent,
		`GatePad{zoneIndex}`,
		Vector3.new(10, 0.35, 10),
		Vector3.new(0, FLOOR_TOP + 0.175, boundary + 22),
		nextTheme.Accent,
		Enum.Material.Cobblestone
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
		createMineCart(parent, at(-41, FLOOR_TOP, -32), 0.8, Color3.fromRGB(150, 205, 235))
		createBonePile(parent, at(44, FLOOR_TOP, -55), 0.75, Color3.fromRGB(216, 204, 176))

		-- Vagoneta de repuesto y tablones apilados junto al muro.
		createCrate(parent, at(61, FLOOR_TOP, -44), 1.8, WOOD_LIGHT)
		createCrate(parent, at(61.5, FLOOR_TOP, -41.5), 1.2, WOOD)
		createBarrel(parent, at(-61, FLOOR_TOP, 44), 0.85, WOOD_DARK)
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
		createMineCart(parent, at(-44, FLOOR_TOP, -50), 0.75, Color3.fromRGB(130, 220, 235))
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
		createMineCart(parent, at(45, FLOOR_TOP, -55), 0.8, Color3.fromRGB(255, 140, 40))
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
		createMineCart(parent, at(47, FLOOR_TOP, -55), 0.7, Color3.fromRGB(130, 225, 250))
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
	createLabel(sign, `ZONA {zoneIndex} · {zone.Name} · ${zone.OreValue}/mineral`, 0)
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
	createLabel(core, "RENACER FINAL", 0)

	local prompt = createPrompt(platform, "Renacer", "Todas las zonas", 0.8, 10)
	prompt.Triggered:Connect(function(player: Player)
		if EconomyService.rebirth(player) then
			FxService.burst(core.Position, Color3.fromRGB(200, 130, 255), 30)
			FxService.playSound(core.Position, Config.Fx.Sounds.Upgrade, 0.4)
		end
	end)
end

local function buildShopPlatform(parent: Instance, centerZ: number)
	local halfDepth = SHOP_DEPTH / 2

	createPartAt(
		parent,
		"ShopBase",
		Vector3.new(ZONE_WIDTH + 12, 0.5, SHOP_DEPTH + 8),
		Vector3.new(0, 0.1, centerZ),
		Color3.fromRGB(54, 56, 64),
		Enum.Material.Ground
	)
	createPartAt(
		parent,
		"ShopFloor",
		Vector3.new(ZONE_WIDTH, FLOOR_TOP, SHOP_DEPTH),
		Vector3.new(0, FLOOR_TOP / 2, centerZ),
		SHOP_THEME.Floor,
		SHOP_THEME.FloorMaterial
	)

	-- Losas claras y juntas de piedra: el suelo del mercado no es una plancha lisa.
	for index = 1, 7 do
		local z = -halfDepth + 20 + (index - 1) * ((SHOP_DEPTH - 40) / 6)
		createPartAt(
			parent,
			"ShopFloorTile",
			Vector3.new(22, 0.05, 22),
			Vector3.new(0, 0.63, centerZ + z),
			Color3.fromRGB(104, 98, 90),
			Enum.Material.Cobblestone
		)
	end
	for side = -1, 1, 2 do
		for index = 1, 8 do
			local z = -halfDepth + 12 + (index - 0.5) * ((SHOP_DEPTH - 24) / 8)
			createPartAt(
				parent,
				"ShopFloorPatch",
				Vector3.new(14, 0.04, 8),
				Vector3.new(side * 37, 0.64, centerZ + z),
				Color3.fromRGB(82, 76, 70),
				Enum.Material.Cobblestone
			)
		end
	end

	createPartAt(
		parent,
		"ShopPath",
		Vector3.new(12, 0.12, SHOP_DEPTH),
		Vector3.new(0, 0.66, centerZ),
		Color3.fromRGB(126, 120, 110),
		Enum.Material.Cobblestone
	)
	for side = -1, 1, 2 do
		local edge = createPartAt(
			parent,
			"ShopPathEdge",
			Vector3.new(0.4, 0.14, SHOP_DEPTH - 6),
			Vector3.new(side * 6.6, 0.66, centerZ),
			BRASS,
			Enum.Material.Metal
		)
		edge.CanCollide = false
	end

	for side = -1, 1, 2 do
		createPartAt(
			parent,
			"ShopSideWall",
			Vector3.new(SIDE_WALL_THICKNESS, SIDE_WALL_HEIGHT, SHOP_DEPTH),
			Vector3.new(side * ZONE_WIDTH / 2, SIDE_WALL_HEIGHT / 2, centerZ),
			SHOP_THEME.Wall,
			SHOP_THEME.WallMaterial
		)
		-- Todo el revestimiento va pegado a la cara interior del muro (x = 66),
		-- no dentro de la piedra.
		createPartAt(
			parent,
			"ShopWallBase",
			Vector3.new(0.9, 2.4, SHOP_DEPTH),
			Vector3.new(side * (SIDE_WALL_INNER_X - 0.45), FLOOR_TOP + 1.2, centerZ),
			WOOD_DARK,
			Enum.Material.WoodPlanks
		)
		createPartAt(
			parent,
			"ShopWallBeam",
			Vector3.new(0.5, 0.6, SHOP_DEPTH),
			Vector3.new(side * (SIDE_WALL_INNER_X - 0.25), 15.5, centerZ),
			WOOD,
			Enum.Material.Wood
		)
		createPartAt(
			parent,
			"ShopWallRail",
			Vector3.new(0.35, 0.3, SHOP_DEPTH),
			Vector3.new(side * (SIDE_WALL_INNER_X - 0.18), 9.2, centerZ),
			BRASS,
			Enum.Material.Metal
		)

		-- Contrafuertes de piedra y postes de madera para romper el muro continuo.
		for index = 1, 4 do
			local z = -halfDepth + 25 + (index - 1) * ((SHOP_DEPTH - 50) / 3)
			createRock(
				parent,
				Vector3.new(side * (SIDE_WALL_INNER_X - 1.6), 2.6, centerZ + z),
				Vector3.new(4.5, 5.5, 5),
				Color3.fromRGB(96, 88, 78),
				Enum.Material.Rock
			)
			createPartAt(
				parent,
				"ShopWallPost",
				Vector3.new(0.7, 16, 0.7),
				Vector3.new(side * (SIDE_WALL_INNER_X - 0.35), FLOOR_TOP + 8, centerZ + z + 6),
				WOOD,
				Enum.Material.Wood
			)
		end
	end

	-- Vigas de madera bajo el techo, de pared a pared.
	for index = 1, 6 do
		local z = -halfDepth + 22 + (index - 1) * ((SHOP_DEPTH - 44) / 5)
		createPartAt(
			parent,
			"ShopCeilingBeam",
			Vector3.new(ZONE_WIDTH - 4, 0.8, 0.8),
			Vector3.new(0, WALL_HEIGHT - 0.4, centerZ + z),
			WOOD_DARK,
			Enum.Material.WoodPlanks
		)
		for side = -1, 1, 2 do
			createPartAt(
				parent,
				"ShopCeilingBracket",
				Vector3.new(0.5, 1.6, 0.5),
				Vector3.new(side * (ZONE_WIDTH / 2 - 3), WALL_HEIGHT - 0.8, centerZ + z),
				WOOD,
				Enum.Material.Wood
			)
		end
	end

	createCeiling(parent, centerZ, "Shop", SHOP_THEME.Wall, SHOP_THEME.Accent, SHOP_THEME.WallMaterial, SHOP_DEPTH)

	-- Cartel grande en la pared de entrada, para no estorbar a los puestos.
	local shopSign = createPartAt(
		parent,
		"ShopSign",
		Vector3.new(30, 3.4, 0.5),
		Vector3.new(0, 24, FIRST_WALL_Z - WALL_THICKNESS / 2 - 0.35),
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	shopSign.CanCollide = false
	createSurfaceSign(
		shopSign,
		"CAMPAMENTO · TIENDAS Y SERVICIOS",
		Enum.NormalId.Front,
		CANVAS,
		nil,
		Enum.Font.Garamond
	)
	for side = -1, 1, 2 do
		createPartAt(
			parent,
			"ShopSignBracket",
			Vector3.new(0.7, 1.6, 0.7),
			Vector3.new(side * 15.6, 23.4, FIRST_WALL_Z - WALL_THICKNESS / 2 - 1),
			IRON,
			Enum.Material.Metal
		)
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(11, 1, 11)
	spawn.Position = Vector3.new(0, FLOOR_TOP + 0.5, centerZ + 88)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Color = Color3.fromRGB(188, 178, 158)
	spawn.Material = Enum.Material.Cobblestone
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = parent
	for side = -1, 1, 2 do
		createPartAt(
			parent,
			"SpawnRim",
			Vector3.new(1.2, 0.4, 11.4),
			Vector3.new(side * 5.6, FLOOR_TOP + 0.2, centerZ + 88),
			WOOD,
			Enum.Material.WoodPlanks
		)
	end

	local kiosks: { KioskDef } = {
		{
			Kind = "sell",
			Label = "VENDER",
			Color = Color3.fromRGB(46, 160, 86),
			ActionText = "Vender mineral",
			X = 50,
			Z = 62,
			OnTriggered = function(player)
				EconomyService.sell(player)
			end,
		},
		{
			Kind = "shop",
			Label = "TIENDA",
			Color = Color3.fromRGB(64, 128, 220),
			ActionText = "Abrir tienda",
			X = 55,
			Z = 34,
			OnTriggered = function(player)
				EconomyService.openShop(player)
			end,
		},
		{
			Kind = "fusion",
			Label = "FUSIÓN",
			Color = Color3.fromRGB(255, 210, 70),
			ActionText = "Abrir fusión y huevos",
			X = 49,
			Z = 6,
			OnTriggered = function(player)
				EconomyService.openEggs(player)
			end,
		},
		{
			Kind = "pickaxes",
			Label = "PICOS",
			Color = Color3.fromRGB(60, 200, 190),
			ActionText = "Abrir tienda de picos",
			X = 55,
			Z = -24,
			OnTriggered = function(player)
				EconomyService.openPickaxes(player)
			end,
		},
		{
			Kind = "daily",
			Label = "DIARIAS",
			Color = Color3.fromRGB(100, 200, 255),
			ActionText = "Abrir misiones diarias",
			X = 50,
			Z = -54,
			OnTriggered = function(player)
				EconomyService.openDaily(player)
			end,
		},
		{
			Kind = "event",
			Label = "EVENTO",
			Color = Color3.fromRGB(235, 90, 90),
			ActionText = "Abrir evento del día",
			X = 56,
			Z = -82,
			OnTriggered = function(player)
				EconomyService.openEvent(player)
			end,
		},
		{
			Kind = "shortcuts",
			Label = "ATAJOS",
			Color = Color3.fromRGB(140, 110, 240),
			ActionText = "Abrir atajos",
			X = -54,
			Z = 48,
			OnTriggered = function(player)
				if openShortcutsEvent then
					openShortcutsEvent:FireClient(player)
				end
			end,
		},
		{
			Kind = "pets",
			Label = "MASCOTAS",
			Color = Color3.fromRGB(225, 110, 190),
			ActionText = "Abrir mascotas",
			X = -48,
			Z = 20,
			OnTriggered = function(player)
				EconomyService.openPets(player)
			end,
		},
		{
			Kind = "streak",
			Label = "RACHA",
			Color = Color3.fromRGB(255, 170, 60),
			ActionText = "Abrir racha diaria",
			X = -55,
			Z = -8,
			OnTriggered = function(player)
				EconomyService.openStreak(player)
			end,
		},
		{
			Kind = "achievements",
			Label = "LOGROS",
			Color = Color3.fromRGB(250, 200, 60),
			ActionText = "Abrir logros",
			X = -49,
			Z = -38,
			OnTriggered = function(player)
				EconomyService.openAchievements(player)
			end,
		},
		{
			Kind = "weekly",
			Label = "SEMANAL",
			Color = Color3.fromRGB(160, 120, 255),
			ActionText = "Abrir misiones semanales",
			X = -54,
			Z = -68,
			OnTriggered = function(player)
				EconomyService.openWeekly(player)
			end,
		},
	}

	for index, def in kiosks do
		local z = centerZ + def.Z
		local side = if def.X > 0 then 1 else -1
		createBranchPath(parent, def.X, z)
		createKiosk(parent, Vector3.new(def.X, FLOOR_TOP, z), Vector3.new(0, FLOOR_TOP, z), def)

		-- Cajas, barriles y sacos entre puesto y puesto, contra la pared.
		if index % 2 == 0 then
			createCrate(parent, Vector3.new(side * 63, FLOOR_TOP, z + 13), 1.5, WOOD_LIGHT)
			createSack(parent, Vector3.new(side * 63.5, FLOOR_TOP, z + 15.2), 0.7, Color3.fromRGB(178, 154, 112))
		else
			createBarrel(parent, Vector3.new(side * 63.4, FLOOR_TOP, z - 13), 0.9, WOOD)
			createBarrel(parent, Vector3.new(side * 63.0, FLOOR_TOP, z - 15.4), 0.75, WOOD_DARK)
		end
	end

	-- Focos colgantes con estructura metálica sobre el pasillo central.
	for index = 1, 4 do
		local zOffset = -72 + (index - 1) * 48
		createHangingLamp(
			parent,
			Vector3.new(0, WALL_HEIGHT, centerZ + zOffset),
			7,
			if index % 2 == 0 then BRASS else IRON
		)
	end

	-- Guirnaldas de luz cálida de pared a pared.
	for index = 1, 3 do
		local zOffset = -60 + (index - 1) * 60
		createStringLights(
			parent,
			Vector3.new(-SIDE_WALL_INNER_X + 0.1, 23, centerZ + zOffset),
			Vector3.new(SIDE_WALL_INNER_X - 0.1, 23, centerZ + zOffset),
			4.5,
			13,
			Color3.fromRGB(255, 196, 112)
		)
	end

	createPoster(
		parent,
		Vector3.new(0, 13.5, FIRST_WALL_Z - WALL_THICKNESS / 2 - 0.5),
		Vector3.new(0, 0, -1),
		13,
		5.4,
		"BIENVENIDO, MINERO",
		Color3.fromRGB(250, 220, 160),
		Color3.fromRGB(58, 74, 68)
	)
	createPoster(
		parent,
		Vector3.new(-(SIDE_WALL_INNER_X - 0.15), 12, centerZ + 78),
		Vector3.new(1, 0, 0),
		9,
		5,
		"PICOS · MINERALES · MASCOTAS",
		BRASS,
		Color3.fromRGB(52, 60, 70)
	)
	createPoster(
		parent,
		Vector3.new(SIDE_WALL_INNER_X - 0.15, 12, centerZ + 78),
		Vector3.new(-1, 0, 0),
		9,
		5,
		"MERCADO ABIERTO",
		Color3.fromRGB(120, 230, 180),
		Color3.fromRGB(58, 50, 46)
	)

	-- Grafitis en las cuatro esquinas laterales y en la pared del fondo.
	createGraffiti(
		parent,
		Vector3.new(-(SIDE_WALL_INNER_X - 0.15), 6.4, centerZ - 86),
		Vector3.new(1, 0, 0),
		10,
		4,
		"PICO O NADA",
		Color3.fromRGB(220, 90, 80)
	)
	createGraffiti(
		parent,
		Vector3.new(SIDE_WALL_INNER_X - 0.15, 6.4, centerZ - 86),
		Vector3.new(-1, 0, 0),
		10,
		4,
		"NO ROMPAS EL MURO",
		Color3.fromRGB(120, 180, 240)
	)
	createGraffiti(
		parent,
		Vector3.new(-(SIDE_WALL_INNER_X - 0.15), 6.4, centerZ + 86),
		Vector3.new(1, 0, 0),
		10,
		4,
		"ORO O BARRO",
		Color3.fromRGB(250, 196, 70)
	)
	createGraffiti(
		parent,
		Vector3.new(SIDE_WALL_INNER_X - 0.15, 6.4, centerZ + 86),
		Vector3.new(-1, 0, 0),
		10,
		4,
		"MINA 24",
		Color3.fromRGB(140, 220, 120)
	)
	for side = -1, 1, 2 do
		createGraffiti(
			parent,
			Vector3.new(side * 38, 7, FIRST_WALL_Z - WALL_THICKNESS / 2 - 0.15),
			Vector3.new(0, 0, -1),
			11,
			4,
			if side < 0 then "TURNO DE NOCHE" else "PAGA LA RONDA",
			if side < 0 then Color3.fromRGB(190, 120, 240) else Color3.fromRGB(235, 120, 90)
		)
	end

	-- Estandartes verticales sobre el zócalo de madera.
	for index, def in
		{
			{ Z = -70, Color = Color3.fromRGB(186, 72, 62), Text = "PICOS" },
			{ Z = -30, Color = Color3.fromRGB(64, 132, 184), Text = "MINERAL" },
			{ Z = 30, Color = Color3.fromRGB(92, 152, 88), Text = "MASCOTAS" },
			{ Z = 70, Color = Color3.fromRGB(190, 148, 60), Text = "MERCADO" },
		}
	do
		local side = if index % 2 == 0 then 1 else -1
		createBanner(
			parent,
			Vector3.new(side * (SIDE_WALL_INNER_X - 0.25), 10, centerZ + def.Z),
			Vector3.new(-side, 0, 0),
			4.2,
			7.5,
			def.Color,
			def.Text
		)
	end

	-- Arco de bienvenida y hoguera: la referencia visual al aparecer.
	createMarketArch(parent, centerZ + 72, "MERCADO DEL CAMPAMENTO")
	createCampfire(parent, Vector3.new(0, FLOOR_TOP, centerZ + 52), 1)
	for index = 1, 3 do
		local angle = index * math.pi * 2 / 3 + math.rad(20)
		createBench(
			parent,
			Vector3.new(math.cos(angle) * 8.4, FLOOR_TOP, centerZ + 52 + math.sin(angle) * 8.4),
			math.deg(-math.pi / 2 - angle),
			4.6
		)
	end

	-- Braseros a los lados del camino, separados de los caminitos de los puestos.
	for _, zOffset in { 0, -48 } do
		for side = -1, 1, 2 do
			createBrazier(parent, Vector3.new(side * 9.5, FLOOR_TOP, centerZ + zOffset), 0.9)
		end
	end

	createNoticeBoard(parent, Vector3.new(-24, FLOOR_TOP, centerZ + 76), 180)

	createLamp(parent, Vector3.new(-10, FLOOR_TOP, centerZ + 36))
	createLamp(parent, Vector3.new(10, FLOOR_TOP, centerZ - 36))
	createLamp(parent, Vector3.new(-10, FLOOR_TOP, centerZ - 92))
	createLamp(parent, Vector3.new(10, FLOOR_TOP, centerZ + 92))

	-- Pilas de suministros junto a la puerta de la Cantera y al fondo.
	for _, pile in
		{
			{ X = -30, Z = -96 },
			{ X = 30, Z = -96 },
			{ X = -32, Z = 92 },
			{ X = 32, Z = 92 },
		}
	do
		local z = centerZ + pile.Z
		local side = if pile.X < 0 then -1 else 1
		createCrate(parent, Vector3.new(pile.X, FLOOR_TOP, z), 1.5, WOOD_LIGHT)
		createCrate(parent, Vector3.new(pile.X + side * 1.9, FLOOR_TOP, z + 0.6), 1.1, WOOD)
		createSack(parent, Vector3.new(pile.X - side * 1.7, FLOOR_TOP, z + 1.6), 0.75, Color3.fromRGB(178, 154, 112))
		createBarrel(parent, Vector3.new(pile.X + side * 3.4, FLOOR_TOP, z - 1.4), 0.85, WOOD_DARK)
	end

	-- Árboles en maceteros de madera en las cuatro esquinas.
	for _, corner in
		{
			Vector3.new(-62, FLOOR_TOP, centerZ + 98),
			Vector3.new(62, FLOOR_TOP, centerZ + 98),
			Vector3.new(-62, FLOOR_TOP, centerZ - 98),
			Vector3.new(62, FLOOR_TOP, centerZ - 98),
		}
	do
		createPartAt(
			parent,
			"TreePlanter",
			Vector3.new(6.5, 1.5, 6.5),
			corner + Vector3.new(0, 0.55, 0),
			WOOD,
			Enum.Material.WoodPlanks
		)
		createPartAt(
			parent,
			"TreePlanterSoil",
			Vector3.new(5.5, 0.2, 5.5),
			corner + Vector3.new(0, 1.35, 0),
			Color3.fromRGB(58, 42, 28),
			Enum.Material.Ground
		)
		createTree(parent, corner + Vector3.new(0, 1.2, 0), 0.85, Color3.fromRGB(74, 142, 78))
		for index = 1, 4 do
			local angle = index * math.pi / 2 + 0.4
			createFlower(
				parent,
				corner + Vector3.new(math.cos(angle) * 2.1, 1.3, math.sin(angle) * 2.1),
				if index % 2 == 0 then Color3.fromRGB(246, 190, 90) else Color3.fromRGB(220, 110, 150)
			)
		end
	end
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
	-- Las celdas ahora tienen techo: la luz ambiental debe sostener el interior.
	Lighting.Ambient = Color3.fromRGB(138, 140, 158)
	Lighting.OutdoorAmbient = Color3.fromRGB(155, 160, 175)
	Lighting.Brightness = 2.4
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.35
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
