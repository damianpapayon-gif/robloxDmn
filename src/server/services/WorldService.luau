--!strict
-- Construye el mundo demo del prototipo: suelo, spawn, campo de minerales
-- y pads de venta/mejora. Todo por código para no depender de Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))

local EconomyService = require(script.Parent.EconomyService)

local log = Logger.new("WorldService")

local WorldService = {
	name = "WorldService",
}

local ORE_ROWS = 4
local ORE_COLUMNS = 5
local ORE_SPACING = 9
local ORE_FIELD_Z = -34

local function createBasePart(parent: Instance, name: string, size: Vector3, position: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function createPad(
	parent: Instance,
	name: string,
	position: Vector3,
	color: Color3,
	label: string,
	actionText: string,
	onTriggered: (Player) -> ()
)
	local pad = createBasePart(parent, name, Vector3.new(9, 1, 9), position)
	pad.Material = Enum.Material.SmoothPlastic
	pad.Color = color

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = UDim2.fromOffset(200, 44)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = pad

	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = label
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.TextScaled = true
	text.Font = Enum.Font.GothamBold
	text.Parent = billboard

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = label
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad

	prompt.Triggered:Connect(onTriggered)
	return pad
end

local function createOre(parent: Instance, position: Vector3, index: number)
	local ore = createBasePart(parent, `Ore{index}`, Vector3.new(3, 2, 3), position)
	ore.Material = Enum.Material.Slate
	ore.Color = Color3.fromRGB(64, 76, 92)
	ore.CanCollide = false

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Minar"
	prompt.ObjectText = "Mineral"
	prompt.HoldDuration = 0.35
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = ore

	type OreEntry = { active: boolean }
	local entry: OreEntry = { active = true }

	prompt.Triggered:Connect(function(player: Player)
		if not entry.active then
			return
		end
		if not EconomyService.addOre(player, 1) then
			return
		end

		entry.active = false
		prompt.Enabled = false
		ore.Transparency = 1

		task.delay(Config.Economy.OreRespawnSeconds, function()
			if not ore.Parent then
				return
			end
			entry.active = true
			prompt.Enabled = true
			ore.Transparency = 0
		end)
	end)
end

local function buildOreField(parent: Instance)
	local startX = -((ORE_COLUMNS - 1) * ORE_SPACING) / 2

	for row = 1, ORE_ROWS do
		for column = 1, ORE_COLUMNS do
			local position = Vector3.new(startX + (column - 1) * ORE_SPACING, 1, ORE_FIELD_Z - (row - 1) * ORE_SPACING)
			createOre(parent, position, (row - 1) * ORE_COLUMNS + column)
		end
	end
end

local function buildWorld(): Folder
	local existing = Workspace:FindFirstChild("GameWorld")
	if existing then
		existing:Destroy()
	end

	local world = Instance.new("Folder")
	world.Name = "GameWorld"
	world.Parent = Workspace

	local floor = createBasePart(world, "Floor", Vector3.new(160, 1, 160), Vector3.new(0, -0.5, 0))
	floor.Material = Enum.Material.Grass
	floor.Color = Color3.fromRGB(74, 122, 74)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = Vector3.new(0, 0.5, 34)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Color = Color3.fromRGB(230, 230, 230)
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = world

	createPad(
		world,
		"SellPad",
		Vector3.new(-9, 0.5, 14),
		Color3.fromRGB(46, 160, 86),
		"VENDER",
		"Vender",
		function(player)
			EconomyService.sell(player)
		end
	)

	createPad(
		world,
		"UpgradePad",
		Vector3.new(9, 0.5, 14),
		Color3.fromRGB(64, 128, 220),
		"MEJORAR",
		"Mejorar",
		function(player)
			EconomyService.upgrade(player)
		end
	)

	buildOreField(world)
	return world
end

function WorldService.start()
	buildWorld()
	log:info(`Mundo listo: {ORE_ROWS * ORE_COLUMNS} minerales, venta y mejora`)
end

return WorldService
