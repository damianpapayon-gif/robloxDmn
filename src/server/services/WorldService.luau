--!strict
-- Construye el mundo demo: plaza (venta, mejora, rebirth), portales de zona
-- y campos de minerales. Todo por código para no depender de Studio.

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
local ZONE_START_Z = -30
local ZONE_SPACING_Z = 90

local ZONE_COLORS = {
	Color3.fromRGB(110, 123, 139),
	Color3.fromRGB(150, 110, 80),
	Color3.fromRGB(200, 90, 50),
	Color3.fromRGB(90, 200, 220),
	Color3.fromRGB(110, 70, 160),
	Color3.fromRGB(180, 230, 255),
}

local function zoneCenter(zoneIndex: number): Vector3
	return Vector3.new(0, 1, ZONE_START_Z - (zoneIndex - 1) * ZONE_SPACING_Z)
end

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

local function createLabel(parent: Instance, text: string, offsetY: number): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = UDim2.fromOffset(220, 44)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = parent

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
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

local function createPad(
	parent: Instance,
	name: string,
	position: Vector3,
	size: Vector3,
	color: Color3,
	label: string,
	actionText: string,
	onTriggered: (Player) -> ()
): Part
	local pad = createBasePart(parent, name, size, position)
	pad.Material = Enum.Material.SmoothPlastic
	pad.Color = color

	createLabel(pad, label, size.Y / 2 + 2.5)
	createPrompt(pad, actionText, label, 0).Triggered:Connect(onTriggered)
	return pad
end

local function teleportPlayer(player: Player, position: Vector3)
	local character = player.Character
	if not character then
		return
	end
	character:PivotTo(CFrame.new(position))
end

local function createOre(parent: Instance, position: Vector3, zoneIndex: number, oreIndex: number)
	local zone = Config.Zones[zoneIndex]
	if not zone then
		return
	end

	local ore = createBasePart(parent, `Ore{zoneIndex}_{oreIndex}`, Vector3.new(3, 2, 3), position)
	ore.Material = Enum.Material.Slate
	ore.Color = ZONE_COLORS[zoneIndex] or ZONE_COLORS[1]
	ore.CanCollide = false

	local prompt = createPrompt(ore, "Minar", `{zone.Name} (+${zone.OreValue})`, 0.35)

	type OreEntry = { active: boolean }
	local entry: OreEntry = { active = true }

	prompt.Triggered:Connect(function(player: Player)
		if not entry.active then
			return
		end
		if not EconomyService.addOre(player, zoneIndex, 1) then
			return
		end

		FxService.burst(ore.Position, ore.Color, 10)
		FxService.playSound(ore.Position, Config.Fx.Sounds.Mine, 0.35)

		entry.active = false
		prompt.Enabled = false
		ore.Transparency = 1

		task.delay(Config.Economy.OreRespawnSeconds, function()
			if not ore.Parent then
				return
			end
			entry.active = true
			prompt.Enabled = true
			ore.Transparency = 0.85
			TweenService:Create(ore, TweenInfo.new(0.25), { Transparency = 0 }):Play()
		end)
	end)
end

local function buildZone(parent: Instance, zoneIndex: number)
	local center = zoneCenter(zoneIndex)
	local startX = -((ORE_COLUMNS - 1) * ORE_SPACING) / 2

	for row = 1, ORE_ROWS do
		for column = 1, ORE_COLUMNS do
			local position =
				Vector3.new(startX + (column - 1) * ORE_SPACING, center.Y, center.Z - (row - 1) * ORE_SPACING)
			createOre(parent, position, zoneIndex, (row - 1) * ORE_COLUMNS + column)
		end
	end

	local zone = Config.Zones[zoneIndex]
	local sign = createBasePart(parent, `Sign{zoneIndex}`, Vector3.new(2, 4, 0.5), center + Vector3.new(0, 4, 12))
	sign.Color = ZONE_COLORS[zoneIndex] or ZONE_COLORS[1]
	sign.Material = Enum.Material.Neon
	createLabel(sign, `{zone.Name} · ${zone.OreValue}/mineral`, 0)
end

local function buildPlaza(parent: Instance)
	createPad(
		parent,
		"SellPad",
		Vector3.new(-9, 0.5, 14),
		Vector3.new(9, 1, 9),
		Color3.fromRGB(46, 160, 86),
		"VENDER",
		"Vender",
		function(player)
			EconomyService.sell(player)
		end
	)

	createPad(
		parent,
		"ShopPad",
		Vector3.new(9, 0.5, 14),
		Vector3.new(9, 1, 9),
		Color3.fromRGB(64, 128, 220),
		"TIENDA · mejoras",
		"Abrir tienda",
		function(player)
			EconomyService.openShop(player)
		end
	)

	createPad(
		parent,
		"RebirthPad",
		Vector3.new(0, 0.5, 24),
		Vector3.new(7, 1, 7),
		Color3.fromRGB(190, 120, 230),
		"REBIRTH",
		"Renacer",
		function(player)
			EconomyService.rebirth(player)
		end
	)

	createPad(
		parent,
		"PetPad",
		Vector3.new(-18, 0.5, 24),
		Vector3.new(7, 1, 7),
		Color3.fromRGB(225, 110, 190),
		"MASCOTAS",
		"Abrir mascotas",
		function(player)
			EconomyService.openPets(player)
		end
	)

	createPad(
		parent,
		"AchievementsPad",
		Vector3.new(18, 0.5, 24),
		Vector3.new(7, 1, 7),
		Color3.fromRGB(250, 200, 60),
		"LOGROS",
		"Abrir logros",
		function(player)
			EconomyService.openAchievements(player)
		end
	)

	createPad(
		parent,
		"DailyPad",
		Vector3.new(9, 0.5, 24),
		Vector3.new(7, 1, 7),
		Color3.fromRGB(100, 200, 255),
		"MISIONES",
		"Abrir misiones diarias",
		function(player)
			EconomyService.openDaily(player)
		end
	)

	createPad(
		parent,
		"StreakPad",
		Vector3.new(0, 0.5, 32),
		Vector3.new(7, 1, 7),
		Color3.fromRGB(255, 170, 60),
		"RACHA",
		"Abrir racha diaria",
		function(player)
			EconomyService.openStreak(player)
		end
	)

	createPad(
		parent,
		"EventPad",
		Vector3.new(9, 0.5, 32),
		Vector3.new(7, 1, 7),
		Color3.fromRGB(235, 90, 90),
		"EVENTO",
		"Abrir evento del día",
		function(player)
			EconomyService.openEvent(player)
		end
	)

	createPad(
		parent,
		"WeeklyPad",
		Vector3.new(-9, 0.5, 32),
		Vector3.new(7, 1, 7),
		Color3.fromRGB(160, 120, 255),
		"SEMANAL",
		"Abrir misiones semanales",
		function(player)
			EconomyService.openWeekly(player)
		end
	)

	createPad(
		parent,
		"EggPad",
		Vector3.new(-18, 0.5, 32),
		Vector3.new(7, 1, 7),
		Color3.fromRGB(255, 210, 70),
		"HUEVOS · fusión",
		"Abrir huevos y fusión",
		function(player)
			EconomyService.openEggs(player)
		end
	)

	for zoneIndex, zone in Config.Zones do
		local costText = if zone.UnlockCost <= 0 then "Gratis" else `Desbloquear: ${zone.UnlockCost}`
		local x = -27 + (zoneIndex - 1) * 18
		createPad(
			parent,
			`Portal{zoneIndex}`,
			Vector3.new(x, 0.5, 44),
			Vector3.new(7, 1, 7),
			ZONE_COLORS[zoneIndex] or ZONE_COLORS[1],
			`{zone.Name} · {costText}`,
			"Ir",
			function(player)
				if EconomyService.enterZone(player, zoneIndex) then
					local center = zoneCenter(zoneIndex)
					local arrival = center + Vector3.new(0, 3, 16)
					teleportPlayer(player, arrival)
					FxService.burst(arrival, ZONE_COLORS[zoneIndex] or ZONE_COLORS[1], 20)
				end
			end
		)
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

	local depth = 120 + #Config.Zones * ZONE_SPACING_Z
	local floor = createBasePart(world, "Floor", Vector3.new(200, 1, depth), Vector3.new(0, -0.5, 80 - depth / 2))
	floor.Material = Enum.Material.Grass
	floor.Color = Color3.fromRGB(74, 122, 74)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = Vector3.new(0, 0.5, 48)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Color = Color3.fromRGB(230, 230, 230)
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = world

	buildPlaza(world)
	for zoneIndex = 1, #Config.Zones do
		buildZone(world, zoneIndex)
	end

	return world
end

function WorldService.start()
	buildWorld()
	log:info(`Mundo listo: {#Config.Zones} zonas y {ORE_ROWS * ORE_COLUMNS * #Config.Zones} minerales`)
end

return WorldService
