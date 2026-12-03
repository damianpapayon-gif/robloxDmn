--!strict
-- Mundo visual del simulador: plaza central con kioscos y portales, caminos y
-- 6 zonas temáticas. Todo se genera por código para no depender de Studio.
-- La lógica de economía sigue viviendo en EconomyService.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))

local EconomyService = require(script.Parent.EconomyService)
local FxService = require(script.Parent.FxService)

local log = Logger.new("WorldService")

local WorldService = {
	name = "WorldService",
}

local ORE_ROWS = 4
local ORE_COLUMNS = 5
local ORE_SPACING = 9
local ZONE_RADIUS = 185
local PLAZA_RADIUS = 62
local PORTAL_RADIUS = 52
local KIOSK_RADIUS = 34
local FLOOR_SIZE = 560
local PLAZA_TOP = 0.6
local ZONE_TOP = 0.6
local SPAWN_POSITION = Vector3.new(0, 3, 54)

local ZONE_COLORS = {
	Color3.fromRGB(150, 170, 140),
	Color3.fromRGB(175, 135, 100),
	Color3.fromRGB(235, 95, 45),
	Color3.fromRGB(95, 210, 235),
	Color3.fromRGB(145, 90, 210),
	Color3.fromRGB(125, 175, 255),
}

local ZONE_FLOOR_COLORS = {
	Color3.fromRGB(86, 122, 82),
	Color3.fromRGB(82, 68, 60),
	Color3.fromRGB(58, 48, 48),
	Color3.fromRGB(150, 210, 230),
	Color3.fromRGB(48, 38, 62),
	Color3.fromRGB(55, 65, 105),
}

local ZONE_FLOOR_MATERIALS = {
	Enum.Material.Grass,
	Enum.Material.Rock,
	Enum.Material.Basalt,
	Enum.Material.Ice,
	Enum.Material.Slate,
	Enum.Material.Foil,
}

local ZONE_ORE_MATERIALS = {
	Enum.Material.Slate,
	Enum.Material.Rock,
	Enum.Material.Basalt,
	Enum.Material.Ice,
	Enum.Material.Slate,
	Enum.Material.Granite,
}

local function zoneAngle(zoneIndex: number): number
	return math.rad(-90 + (zoneIndex - 1) * 60)
end

local function zoneCenter(zoneIndex: number): Vector3
	local angle = zoneAngle(zoneIndex)
	return Vector3.new(math.cos(angle) * ZONE_RADIUS, 0, math.sin(angle) * ZONE_RADIUS)
end

--- CFrame de la zona: el eje -Z mira hacia la plaza (para colocar entrada y cartel).
local function zoneFrame(zoneIndex: number): CFrame
	local center = zoneCenter(zoneIndex)
	local outward = Vector3.new(math.cos(zoneAngle(zoneIndex)), 0, math.sin(zoneAngle(zoneIndex)))
	return CFrame.lookAt(center, center - outward)
end

local function zoneArrival(zoneIndex: number): Vector3
	return (zoneFrame(zoneIndex) * CFrame.new(0, 3, -46)).Position
end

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

local function createLabel(parent: Instance, text: string, offsetY: number): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = UDim2.fromOffset(250, 56)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 140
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
	holdDuration: number
): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = holdDuration
	prompt.MaxActivationDistance = 9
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

local function createMonument(parent: Instance)
	local base = createPartAt(
		parent,
		"MonumentBase",
		Vector3.new(18, 1, 18),
		Vector3.new(0, PLAZA_TOP + 0.5, 0),
		Color3.fromRGB(82, 86, 98),
		Enum.Material.Slate
	)
	local prompt = createPrompt(base, "Renacer", "Monumento", 0.8)
	prompt.Triggered:Connect(function(player: Player)
		if EconomyService.rebirth(player) then
			FxService.burst(base.Position + Vector3.new(0, 3, 0), Color3.fromRGB(200, 130, 255), 30)
		end
	end)
	createPartAt(
		parent,
		"MonumentPedestal",
		Vector3.new(7, 5, 7),
		Vector3.new(0, PLAZA_TOP + 3.5, 0),
		Color3.fromRGB(120, 124, 136),
		Enum.Material.Marble
	)

	local core = createPart(
		parent,
		"MonumentCore",
		Vector3.new(6, 6, 6),
		CFrame.new(0, PLAZA_TOP + 9, 0),
		Color3.fromRGB(255, 215, 90),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	core.CanCollide = false
	addLight(core, Color3.fromRGB(255, 210, 100), 2.5, 32)
	addSparkles(core, Color3.fromRGB(255, 220, 130), 10)
	createLabel(core, Config.Game.Name, 0)

	for index = 1, 4 do
		local angle = math.rad(index * 90)
		local orb = createPart(
			parent,
			"MonumentOrb",
			Vector3.new(1.6, 1.6, 1.6),
			CFrame.new(math.cos(angle) * 7, PLAZA_TOP + 9, math.sin(angle) * 7),
			Color3.fromRGB(255, 230, 160),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		orb.CanCollide = false
	end
end

local function createKiosk(
	parent: Instance,
	position: Vector3,
	color: Color3,
	label: string,
	actionText: string,
	onTriggered: (Player) -> ()
): Part
	local base = CFrame.lookAt(Vector3.new(position.X, PLAZA_TOP, position.Z), Vector3.new(0, PLAZA_TOP, 0))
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
	addLight(roof, color, 0.8, 14)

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

local function createPortal(
	parent: Instance,
	zoneIndex: number,
	color: Color3,
	label: string,
	onTriggered: (Player) -> ()
)
	local angle = zoneAngle(zoneIndex)
	local position = Vector3.new(math.cos(angle) * PORTAL_RADIUS, PLAZA_TOP, math.sin(angle) * PORTAL_RADIUS)
	local base = CFrame.lookAt(position, Vector3.new(0, PLAZA_TOP, 0))
	local pad = createPart(
		parent,
		`Portal{zoneIndex}Pad`,
		Vector3.new(8, 0.35, 8),
		base * CFrame.new(0, 0.175, 0),
		color,
		Enum.Material.SmoothPlastic
	)
	local prompt = createPrompt(pad, "Entrar", label, 0)
	prompt.Triggered:Connect(onTriggered)

	local dark = color:Lerp(Color3.new(0, 0, 0), 0.62)
	for index = -1, 1, 2 do
		createPart(
			parent,
			"PortalPillar",
			Vector3.new(1.2, 9, 1.2),
			base * CFrame.new(index * 4.2, 4.5, 0),
			dark,
			Enum.Material.Slate
		)
	end
	createPart(
		parent,
		"PortalBeam",
		Vector3.new(9.6, 1.2, 1.2),
		base * CFrame.new(0, 9.6, 0),
		color,
		Enum.Material.Slate
	)

	local plane = createPart(
		parent,
		"PortalPlane",
		Vector3.new(7.2, 8, 0.25),
		base * CFrame.new(0, 4.6, 0),
		color,
		Enum.Material.Neon
	)
	plane.Transparency = 0.55
	plane.CanCollide = false
	addLight(plane, color, 1.5, 16)
	addSparkles(plane, color, 8)

	local sign = createPart(
		parent,
		"PortalSign",
		Vector3.new(9, 1.8, 0.25),
		base * CFrame.new(0, 10.9, 0),
		Color3.fromRGB(22, 24, 32),
		Enum.Material.SmoothPlastic
	)
	sign.CanCollide = false
	createLabel(sign, label, 0)

	local strip = createPart(
		parent,
		"PortalStrip",
		Vector3.new(7.4, 0.08, 0.3),
		base * CFrame.new(0, 0.37, -3.85),
		color,
		Enum.Material.Neon
	)
	strip.CanCollide = false
end

local function createOre(parent: Instance, zoneIndex: number, oreIndex: number, cframe: CFrame)
	local zone = Config.Zones[zoneIndex]
	if not zone then
		return
	end

	local color = ZONE_COLORS[zoneIndex] or ZONE_COLORS[1]
	local material = ZONE_ORE_MATERIALS[zoneIndex] or Enum.Material.Slate

	local model = Instance.new("Model")
	model.Name = `Ore{zoneIndex}_{oreIndex}`
	model.Parent = parent

	local core = createPart(model, "Core", Vector3.new(3, 3, 3), cframe, color, material)
	core.CanCollide = false
	model.PrimaryPart = core

	for index = 1, 3 do
		local offset = Vector3.new(math.cos(index * 2.1) * 1.7, 0.55 + index * 0.35, math.sin(index * 2.1) * 1.7)
		local shard = createPart(
			model,
			`Shard{index}`,
			Vector3.new(1, 2.6, 1),
			cframe * CFrame.new(offset) * CFrame.Angles(math.rad(20 * index), math.rad(35 * index), math.rad(15)),
			color,
			Enum.Material.Neon
		)
		shard.CanCollide = false
		shard.Transparency = 0.15
	end

	local prompt = createPrompt(core, "Minar", `{zone.Name} (+${zone.OreValue})`, 0.35)
	local active = true

	prompt.Triggered:Connect(function(player: Player)
		if not active then
			return
		end
		if not EconomyService.addOre(player, zoneIndex, 1) then
			return
		end

		FxService.burst(core.Position, color, 12)
		FxService.playSound(core.Position, Config.Fx.Sounds.Mine, 0.35)

		active = false
		prompt.Enabled = false
		for _, child in model:GetChildren() do
			if child:IsA("BasePart") then
				child.Transparency = 1
			end
		end

		task.delay(Config.Economy.OreRespawnSeconds, function()
			if not model.Parent then
				return
			end
			active = true
			prompt.Enabled = true
			for _, child in model:GetChildren() do
				if child:IsA("BasePart") then
					local target = if child.Name == "Core" then 0 else 0.15
					TweenService:Create(child, TweenInfo.new(0.3), { Transparency = target }):Play()
				end
			end
		end)
	end)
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

local function createZoneTrim(parent: Instance, frame: CFrame, color: Color3)
	for _, offset in { Vector3.new(0, 0.62, -56), Vector3.new(0, 0.62, 56) } do
		local strip = createPart(
			parent,
			"ZoneTrim",
			Vector3.new(112, 0.08, 0.5),
			frame * CFrame.new(offset),
			color,
			Enum.Material.Neon
		)
		strip.CanCollide = false
	end
	for _, offset in { Vector3.new(-56, 0.62, 0), Vector3.new(56, 0.62, 0) } do
		local strip = createPart(
			parent,
			"ZoneTrim",
			Vector3.new(0.5, 0.08, 112),
			frame * CFrame.new(offset),
			color,
			Enum.Material.Neon
		)
		strip.CanCollide = false
	end
end

local function decorateZone(parent: Instance, zoneIndex: number, frame: CFrame)
	local function at(offset: Vector3): Vector3
		return (frame * CFrame.new(offset)).Position
	end

	if zoneIndex == 1 then
		createTree(parent, at(Vector3.new(-40, 0, -34)), 1.1, Color3.fromRGB(68, 140, 70))
		createTree(parent, at(Vector3.new(40, 0, -34)), 0.9, Color3.fromRGB(78, 150, 78))
		createTree(parent, at(Vector3.new(-40, 0, 36)), 1.0, Color3.fromRGB(72, 145, 74))
		createTree(parent, at(Vector3.new(40, 0, 36)), 1.2, Color3.fromRGB(64, 132, 68))
		createRock(
			parent,
			at(Vector3.new(0, 1.6, 42)),
			Vector3.new(9, 3, 6),
			Color3.fromRGB(108, 104, 92),
			Enum.Material.Rock
		)
		createRock(
			parent,
			at(Vector3.new(-24, 1.1, -46)),
			Vector3.new(6, 2, 5),
			Color3.fromRGB(118, 112, 98),
			Enum.Material.Rock
		)
	elseif zoneIndex == 2 then
		local rockColor = Color3.fromRGB(88, 76, 68)
		createRock(parent, at(Vector3.new(-40, 7, 34)), Vector3.new(5, 14, 5), rockColor, Enum.Material.Rock)
		createRock(parent, at(Vector3.new(40, 6, 34)), Vector3.new(4, 12, 4), rockColor, Enum.Material.Rock)
		createRock(parent, at(Vector3.new(-40, 4, -36)), Vector3.new(6, 8, 6), rockColor, Enum.Material.Rock)
		createRock(parent, at(Vector3.new(40, 3, -36)), Vector3.new(7, 6, 5), rockColor, Enum.Material.Rock)
		createRock(parent, at(Vector3.new(0, 1.5, 44)), Vector3.new(12, 3, 7), rockColor, Enum.Material.Rock)
		createRock(parent, at(Vector3.new(-20, 1, 42)), Vector3.new(5, 2, 4), rockColor, Enum.Material.Rock)
	elseif zoneIndex == 3 then
		createLavaPool(parent, at(Vector3.new(-38, 0.75, 32)), 9)
		createLavaPool(parent, at(Vector3.new(38, 0.75, -34)), 7)
		createRock(
			parent,
			at(Vector3.new(-38, 3, -34)),
			Vector3.new(6, 6, 6),
			Color3.fromRGB(45, 40, 40),
			Enum.Material.Basalt
		)
		createRock(
			parent,
			at(Vector3.new(38, 4, 34)),
			Vector3.new(5, 8, 5),
			Color3.fromRGB(45, 40, 40),
			Enum.Material.Basalt
		)
		createRock(
			parent,
			at(Vector3.new(0, 1.4, 44)),
			Vector3.new(11, 2.8, 6),
			Color3.fromRGB(54, 46, 44),
			Enum.Material.Basalt
		)
	elseif zoneIndex == 4 then
		createCrystal(parent, at(Vector3.new(-38, 0, -34)), 14, Color3.fromRGB(130, 230, 255), 10, 6)
		createCrystal(parent, at(Vector3.new(-34, 0, -26)), 9, Color3.fromRGB(180, 245, 255), 35, -8)
		createCrystal(parent, at(Vector3.new(38, 0, -34)), 17, Color3.fromRGB(110, 215, 255), 70, 5)
		createCrystal(parent, at(Vector3.new(38, 0, 34)), 12, Color3.fromRGB(160, 240, 255), 120, -6)
		createCrystal(parent, at(Vector3.new(-38, 0, 34)), 10, Color3.fromRGB(120, 220, 255), 150, 8)
		createRock(
			parent,
			at(Vector3.new(0, 1, 44)),
			Vector3.new(10, 2, 6),
			Color3.fromRGB(140, 205, 225),
			Enum.Material.Ice
		)
	elseif zoneIndex == 5 then
		createCrystal(parent, at(Vector3.new(-38, 0, -34)), 13, Color3.fromRGB(190, 120, 255), 15, 8)
		createCrystal(parent, at(Vector3.new(38, 0, 34)), 15, Color3.fromRGB(160, 100, 255), 85, -7)
		createCrystal(parent, at(Vector3.new(-38, 0, 34)), 9, Color3.fromRGB(210, 140, 255), 140, 5)
		for _, offset in
			{
				Vector3.new(-36, 9, 30),
				Vector3.new(36, 12, -30),
				Vector3.new(-36, 7, -30),
				Vector3.new(36, 10, 30),
			}
		do
			local rock = createPart(
				parent,
				"FloatingRock",
				Vector3.new(8, 5, 8),
				CFrame.new(at(offset)) * CFrame.Angles(math.rad(20), math.rad(45), math.rad(10)),
				Color3.fromRGB(62, 48, 82),
				Enum.Material.Slate
			)
			rock.CanCollide = false
			addSparkles(rock, Color3.fromRGB(180, 120, 255), 1.5)
		end
	elseif zoneIndex == 6 then
		createOrb(parent, at(Vector3.new(-36, 9, 30)), 5, Color3.fromRGB(120, 190, 255), true)
		createOrb(parent, at(Vector3.new(36, 12, 30)), 4, Color3.fromRGB(190, 160, 255), false)
		createOrb(parent, at(Vector3.new(-36, 7, -32)), 3.5, Color3.fromRGB(140, 220, 255), false)
		createOrb(parent, at(Vector3.new(36, 9, -32)), 5.5, Color3.fromRGB(110, 170, 255), true)
		createCrystal(parent, at(Vector3.new(0, 0, 44)), 12, Color3.fromRGB(150, 210, 255), 30, 4)
		createCrystal(parent, at(Vector3.new(-40, 0, -34)), 10, Color3.fromRGB(180, 230, 255), 100, -5)
	end
end

local function buildZone(parent: Instance, zoneIndex: number)
	local zone = Config.Zones[zoneIndex]
	local center = zoneCenter(zoneIndex)
	local frame = zoneFrame(zoneIndex)
	local color = ZONE_COLORS[zoneIndex] or ZONE_COLORS[1]
	local floorColor = ZONE_FLOOR_COLORS[zoneIndex] or ZONE_FLOOR_COLORS[1]
	local floorMaterial = ZONE_FLOOR_MATERIALS[zoneIndex] or Enum.Material.Ground

	createPartAt(
		parent,
		`Zone{zoneIndex}Base`,
		Vector3.new(122, 0.5, 122),
		Vector3.new(center.X, 0.1, center.Z),
		Color3.fromRGB(54, 56, 64),
		Enum.Material.Ground
	)
	createPartAt(
		parent,
		`Zone{zoneIndex}Floor`,
		Vector3.new(112, ZONE_TOP, 112),
		Vector3.new(center.X, ZONE_TOP / 2, center.Z),
		floorColor,
		floorMaterial
	)
	createZoneTrim(parent, frame, color)

	local startX = -((ORE_COLUMNS - 1) * ORE_SPACING) / 2
	for row = 1, ORE_ROWS do
		for column = 1, ORE_COLUMNS do
			local localX = startX + (column - 1) * ORE_SPACING
			local localZ = 10 - (row - 1) * ORE_SPACING
			createOre(parent, zoneIndex, (row - 1) * ORE_COLUMNS + column, frame * CFrame.new(localX, 2.2, localZ))
		end
	end

	local signPosition = (frame * CFrame.new(0, 4, -30)).Position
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
	createLabel(sign, `{zone.Name} · ${zone.OreValue}/mineral`, 0)

	local returnPosition = (frame * CFrame.new(0, 0, -40)).Position
	local returnPad = createPartAt(
		parent,
		`Return{zoneIndex}`,
		Vector3.new(8, 0.35, 8),
		Vector3.new(returnPosition.X, PLAZA_TOP + 0.175, returnPosition.Z),
		color,
		Enum.Material.SmoothPlastic
	)
	local prompt = createPrompt(returnPad, "Volver", "Plaza central", 0)
	prompt.Triggered:Connect(function(player)
		teleportPlayer(player, SPAWN_POSITION)
		FxService.burst(SPAWN_POSITION, color, 18)
	end)

	decorateZone(parent, zoneIndex, frame)
end

local function buildPaths(parent: Instance)
	for zoneIndex = 1, #Config.Zones do
		local angle = zoneAngle(zoneIndex)
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local near = direction * (PLAZA_RADIUS - 4)
		local far = direction * (ZONE_RADIUS - 55)
		local mid = (near + far) * 0.5
		local length = (far - near).Magnitude

		createPart(
			parent,
			`Path{zoneIndex}`,
			Vector3.new(14, 0.2, length),
			CFrame.lookAt(Vector3.new(mid.X, 0.1, mid.Z), Vector3.new(far.X, 0.1, far.Z)),
			Color3.fromRGB(126, 120, 110),
			Enum.Material.Cobblestone
		)
	end
end

type KioskDef = {
	Label: string,
	Color: Color3,
	ActionText: string,
	OnTriggered: (Player) -> (),
}

local function buildPlaza(parent: Instance)
	local plaza = createPart(
		parent,
		"PlazaDisc",
		Vector3.new(0.6, PLAZA_RADIUS * 2, PLAZA_RADIUS * 2),
		CFrame.new(0, PLAZA_TOP - 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(112, 114, 124),
		Enum.Material.Slate,
		Enum.PartType.Cylinder
	)
	plaza.CanCollide = true

	createPart(
		parent,
		"PlazaTrim",
		Vector3.new(0.9, PLAZA_RADIUS * 2 + 10, PLAZA_RADIUS * 2 + 10),
		CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(74, 76, 86),
		Enum.Material.Concrete,
		Enum.PartType.Cylinder
	)

	createMonument(parent)

	local kioskAngles: { number } = { 0, 40, 80, 120, 160, 200, 240, 280, 320 }
	local kiosks: { KioskDef } = {
		{
			Label = "VENDER",
			Color = Color3.fromRGB(46, 160, 86),
			ActionText = "Vender",
			OnTriggered = function(player)
				EconomyService.sell(player)
			end,
		},
		{
			Label = "TIENDA",
			Color = Color3.fromRGB(64, 128, 220),
			ActionText = "Abrir tienda",
			OnTriggered = function(player)
				EconomyService.openShop(player)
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
		local angle = math.rad(kioskAngles[index])
		local position = Vector3.new(math.cos(angle) * KIOSK_RADIUS, PLAZA_TOP, math.sin(angle) * KIOSK_RADIUS)
		createKiosk(parent, position, def.Color, def.Label, def.ActionText, def.OnTriggered)
	end

	for zoneIndex, zone in Config.Zones do
		local color = ZONE_COLORS[zoneIndex] or ZONE_COLORS[1]
		local costText = if zone.UnlockCost <= 0 then "Gratis" else `Desbloquear: ${zone.UnlockCost}`
		createPortal(parent, zoneIndex, color, `{zone.Name} · {costText}`, function(player)
			if EconomyService.enterZone(player, zoneIndex) then
				local arrival = zoneArrival(zoneIndex)
				teleportPlayer(player, arrival)
				FxService.burst(arrival, color, 24)
			end
		end)
	end

	for _, angleDeg in { 45, 135, 225, 315 } do
		local angle = math.rad(angleDeg)
		createLamp(parent, Vector3.new(math.cos(angle) * 44, PLAZA_TOP, math.sin(angle) * 44))
		createTree(
			parent,
			Vector3.new(math.cos(angle) * 78, 0, math.sin(angle) * 78),
			0.95,
			Color3.fromRGB(60, 130, 64)
		)
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.Position = Vector3.new(0, PLAZA_TOP + 0.5, 54)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Color = Color3.fromRGB(230, 230, 230)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = parent

	local welcome = createPartAt(
		parent,
		"WelcomeSign",
		Vector3.new(13, 3, 0.4),
		Vector3.new(0, 4, 60),
		Color3.fromRGB(24, 26, 34),
		Enum.Material.SmoothPlastic
	)
	welcome.CanCollide = false
	createPartAt(
		parent,
		"WelcomeSignPost",
		Vector3.new(0.6, 4, 0.6),
		Vector3.new(0, 2, 60),
		Color3.fromRGB(48, 50, 60),
		Enum.Material.Metal
	)
	createLabel(welcome, `{Config.Game.Name} · v{Config.Game.Version}`, 0)
end

local function buildAmbient(parent: Instance)
	for index = 1, 16 do
		local angle = math.rad(index * 22.5)
		local radius = 262
		createRock(
			parent,
			Vector3.new(math.cos(angle) * radius, 2, math.sin(angle) * radius),
			Vector3.new(10, 8, 8),
			Color3.fromRGB(84, 88, 76),
			Enum.Material.Rock
		)
	end
end

local function setupLighting()
	Lighting.Ambient = Color3.fromRGB(90, 92, 108)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 158, 176)
	Lighting.Brightness = 2.2
	Lighting.ClockTime = 15.2
	Lighting.GeographicLatitude = 18
	Lighting.FogColor = Color3.fromRGB(130, 145, 170)
	Lighting.FogStart = 280
	Lighting.FogEnd = 900

	for _, name in { "WorldAtmosphere", "WorldBloom", "WorldColor" } do
		local existing = Lighting:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "WorldAtmosphere"
	atmosphere.Density = 0.32
	atmosphere.Offset = 0.08
	atmosphere.Color = Color3.fromRGB(190, 200, 220)
	atmosphere.Decay = Color3.fromRGB(105, 112, 128)
	atmosphere.Glare = 0.15
	atmosphere.Haze = 1.2
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "WorldBloom"
	bloom.Intensity = 0.45
	bloom.Size = 20
	bloom.Threshold = 1.3
	bloom.Parent = Lighting

	local color = Instance.new("ColorCorrectionEffect")
	color.Name = "WorldColor"
	color.Brightness = 0.02
	color.Contrast = 0.06
	color.Saturation = 0.08
	color.TintColor = Color3.fromRGB(255, 245, 235)
	color.Parent = Lighting
end

local function buildWorld(): Folder
	local existing = Workspace:FindFirstChild("GameWorld")
	if existing then
		existing:Destroy()
	end

	local world = Instance.new("Folder")
	world.Name = "GameWorld"
	world.Parent = Workspace

	setupLighting()

	createPartAt(
		world,
		"Ground",
		Vector3.new(FLOOR_SIZE, 2, FLOOR_SIZE),
		Vector3.new(0, -1, 0),
		Color3.fromRGB(72, 110, 72),
		Enum.Material.Grass
	)

	buildPlaza(world)
	buildPaths(world)
	for zoneIndex = 1, #Config.Zones do
		buildZone(world, zoneIndex)
	end
	buildAmbient(world)

	return world
end

function WorldService.start()
	buildWorld()
	local oreCount = ORE_ROWS * ORE_COLUMNS * #Config.Zones
	log:info(`Mundo listo: plaza central, {#Config.Zones} zonas temáticas y {oreCount} minerales`)
end

return WorldService
