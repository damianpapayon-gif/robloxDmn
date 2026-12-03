--!strict
-- Panel de huevos y fusión: abrir huevos con cash y combinar copias repetidas
-- para subir el nivel de una mascota. El servidor valida coste, tirada y copias.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Eggs = require(Shared:WaitForChild("Eggs"))
local Fusion = require(Shared:WaitForChild("Fusion"))
local Logger = require(Shared:WaitForChild("Logger"))
local Pets = require(Shared:WaitForChild("Pets"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local log = Logger.new("EggController")

local EggController = {
	name = "EggController",
}

local CARD_COLOR = Color3.fromRGB(30, 34, 46)
local PANEL_COLOR = Color3.fromRGB(18, 20, 28)
local GREEN = Color3.fromRGB(46, 160, 86)
local GOLD = Color3.fromRGB(255, 210, 70)
local PINK = Color3.fromRGB(225, 110, 190)
local MUTED = Color3.fromRGB(70, 76, 92)
local TEXT_DIM = Color3.fromRGB(170, 178, 195)
local BLUE = Color3.fromRGB(110, 170, 255)

local RARITY_COLORS: { [string]: Color3 } = {
	["Común"] = Color3.fromRGB(160, 200, 160),
	["Raro"] = Color3.fromRGB(110, 170, 255),
	["Épico"] = Color3.fromRGB(200, 140, 255),
	["Legendario"] = Color3.fromRGB(255, 180, 80),
	["Limitado"] = Color3.fromRGB(255, 120, 120),
}

type EggCard = {
	id: string,
	frame: Frame,
	costLabel: TextLabel,
	actionButton: TextButton,
}

type FusionCard = {
	id: string,
	frame: Frame,
	infoLabel: TextLabel,
	copiesLabel: TextLabel,
	actionButton: TextButton,
}

local function addCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addText(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	text: string,
	textSize: number,
	color: Color3,
	bold: boolean
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = if bold then Enum.Font.GothamBold else Enum.Font.GothamMedium
	label.Text = text
	label.TextColor3 = color
	label.TextSize = textSize
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = parent
	return label
end

--- 12500 -> "12.500"
local function formatNumber(value: number): string
	local reversed = tostring(math.floor(value)):reverse():gsub("(%d%d%d)", "%1,")
	return (reversed:reverse():gsub("^,", ""))
end

local function addSection(parent: Instance, text: string, order: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = "Section"
	label.Size = UDim2.new(1, 0, 0, 26)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = color
	label.TextSize = 16
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.LayoutOrder = order
	label.Parent = parent
	return label
end

local function createEggCard(parent: Instance, order: number, egg: Config.Egg, onHatch: (string) -> ()): EggCard
	local card = Instance.new("Frame")
	card.Name = egg.Id
	card.Size = UDim2.new(1, 0, 0, 104)
	card.BackgroundColor3 = CARD_COLOR
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.Parent = parent
	addCorner(card, 10)

	addText(card, "Name", UDim2.fromOffset(14, 8), UDim2.new(1, -170, 0, 22), egg.Name, 18, Color3.new(1, 1, 1), true)
	addText(card, "Desc", UDim2.fromOffset(14, 32), UDim2.new(1, -170, 0, 18), egg.Description, 13, TEXT_DIM, false)

	local oddsText: { string } = {}
	for _, drop in egg.Drops do
		local pet = Pets.find(drop.PetId, Config.Pets)
		local name = if pet then pet.Name else drop.PetId
		local chance = math.floor(Eggs.chance(drop, egg.Drops) * 100 + 0.5)
		table.insert(oddsText, `{name} {chance}%`)
	end
	addText(
		card,
		"Odds",
		UDim2.fromOffset(14, 50),
		UDim2.new(1, -170, 0, 18),
		table.concat(oddsText, " · "),
		13,
		BLUE,
		false
	)

	local costLabel = addText(
		card,
		"Cost",
		UDim2.fromOffset(14, 72),
		UDim2.new(1, -170, 0, 20),
		`Coste: ${formatNumber(egg.Cost)}`,
		14,
		GOLD,
		true
	)

	local actionButton = Instance.new("TextButton")
	actionButton.Name = "Action"
	actionButton.AnchorPoint = Vector2.new(1, 0.5)
	actionButton.Position = UDim2.new(1, -14, 0.5, 0)
	actionButton.Size = UDim2.fromOffset(136, 44)
	actionButton.BackgroundColor3 = GREEN
	actionButton.BorderSizePixel = 0
	actionButton.Font = Enum.Font.GothamBold
	actionButton.Text = "ABRIR"
	actionButton.TextColor3 = Color3.new(1, 1, 1)
	actionButton.TextSize = 15
	actionButton.Parent = card
	addCorner(actionButton, 8)
	actionButton.Activated:Connect(function()
		onHatch(egg.Id)
	end)

	return {
		id = egg.Id,
		frame = card,
		costLabel = costLabel,
		actionButton = actionButton,
	}
end

local function createFusionCard(parent: Instance, order: number, pet: Config.Pet, onFuse: (string) -> ()): FusionCard
	local card = Instance.new("Frame")
	card.Name = pet.Id
	card.Size = UDim2.new(1, 0, 0, 104)
	card.BackgroundColor3 = CARD_COLOR
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.Parent = parent
	addCorner(card, 10)

	addText(card, "Name", UDim2.fromOffset(14, 8), UDim2.new(1, -170, 0, 22), pet.Name, 18, Color3.new(1, 1, 1), true)
	local rarity = addText(
		card,
		"Rarity",
		UDim2.fromOffset(14, 32),
		UDim2.new(1, -170, 0, 18),
		pet.Rarity,
		13,
		RARITY_COLORS[pet.Rarity] or TEXT_DIM,
		true
	)
	rarity.TextXAlignment = Enum.TextXAlignment.Left

	local infoLabel = addText(card, "Info", UDim2.fromOffset(14, 52), UDim2.new(1, -170, 0, 18), "", 13, BLUE, true)
	local copiesLabel = addText(card, "Copies", UDim2.fromOffset(14, 74), UDim2.new(1, -170, 0, 18), "", 13, GOLD, true)

	local actionButton = Instance.new("TextButton")
	actionButton.Name = "Action"
	actionButton.AnchorPoint = Vector2.new(1, 0.5)
	actionButton.Position = UDim2.new(1, -14, 0.5, 0)
	actionButton.Size = UDim2.fromOffset(136, 44)
	actionButton.BackgroundColor3 = GREEN
	actionButton.BorderSizePixel = 0
	actionButton.Font = Enum.Font.GothamBold
	actionButton.Text = "FUSIONAR"
	actionButton.TextColor3 = Color3.new(1, 1, 1)
	actionButton.TextSize = 15
	actionButton.Parent = card
	addCorner(actionButton, 8)
	actionButton.Activated:Connect(function()
		onFuse(pet.Id)
	end)

	return {
		id = pet.Id,
		frame = card,
		infoLabel = infoLabel,
		copiesLabel = copiesLabel,
		actionButton = actionButton,
	}
end

function EggController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local eggActionRemote: RemoteFunction? = nil
	local lastState: Types.StatePayload? = nil
	local eggCards: { EggCard } = {}
	local fusionCards: { FusionCard } = {}
	local widgets: { Instance } = {}
	local currentSignature: string? = nil

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "EggGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 12
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(540, 600)
	panel.BackgroundColor3 = PANEL_COLOR
	panel.BackgroundTransparency = 0.05
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = screenGui
	addCorner(panel, 14)

	addText(
		panel,
		"Title",
		UDim2.fromOffset(18, 14),
		UDim2.fromOffset(300, 30),
		"HUEVOS Y FUSIÓN",
		24,
		Color3.new(1, 1, 1),
		true
	)
	addText(
		panel,
		"Subtitle",
		UDim2.fromOffset(18, 44),
		UDim2.new(1, -80, 0, 20),
		"Abre huevos y combina copias para subir el nivel de tus mascotas.",
		14,
		TEXT_DIM,
		false
	)

	local closeButton = Instance.new("TextButton")
	closeButton.Name = "Close"
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.new(1, -14, 0, 14)
	closeButton.Size = UDim2.fromOffset(34, 34)
	closeButton.BackgroundColor3 = MUTED
	closeButton.BorderSizePixel = 0
	closeButton.Font = Enum.Font.GothamBold
	closeButton.Text = "X"
	closeButton.TextColor3 = Color3.new(1, 1, 1)
	closeButton.TextSize = 16
	closeButton.Parent = panel
	addCorner(closeButton, 8)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Content"
	scroll.Position = UDim2.fromOffset(14, 74)
	scroll.Size = UDim2.new(1, -28, 1, -88)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Color3.fromRGB(90, 98, 118)
	scroll.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	local function setOpen(value: boolean)
		panel.Visible = value
	end

	local function isOpen(): boolean
		return panel.Visible
	end

	local function requestAction(action: string, id: string)
		local remote = eggActionRemote
		if not remote then
			return
		end
		local success, err = pcall(function()
			remote:InvokeServer(action, id)
		end)
		if not success then
			log:warn(`No se pudo procesar {action} {id}: {err}`)
		end
	end

	local function requestHatch(eggId: string)
		requestAction("hatch", eggId)
	end

	local function requestFuse(petId: string)
		requestAction("fuse", petId)
	end

	local function signature(state: Types.StatePayload): string
		local parts: { string } = {}
		for _, pet in Config.Pets do
			if Pets.isOwned(pet.Id, state.ownedPets) then
				local level = Pets.levelFor(pet.Id, state.petLevels)
				local copies = state.petCopies[pet.Id] or 1
				table.insert(parts, `{pet.Id}:{level}:{copies}`)
			end
		end
		return table.concat(parts, "|")
	end

	local function rebuild(state: Types.StatePayload)
		for _, widget in widgets do
			widget:Destroy()
		end
		table.clear(widgets)
		table.clear(eggCards)
		table.clear(fusionCards)

		local order = 0

		order += 1
		table.insert(widgets, addSection(scroll, "HUEVOS", order, GOLD))

		for _, egg in Config.Eggs do
			order += 1
			local card = createEggCard(scroll, order, egg, requestHatch)
			table.insert(widgets, card.frame)
			table.insert(eggCards, card)
		end

		order += 1
		table.insert(
			widgets,
			addSection(scroll, `FUSIÓN · {Config.PetFusion.CopiesRequired} copias = +1 nivel`, order, PINK)
		)

		local ownedCount = 0
		for _, pet in Config.Pets do
			if Pets.isOwned(pet.Id, state.ownedPets) then
				ownedCount += 1
				order += 1
				local card = createFusionCard(scroll, order, pet, requestFuse)
				table.insert(widgets, card.frame)
				table.insert(fusionCards, card)
			end
		end

		if ownedCount == 0 then
			order += 1
			local empty = addText(
				scroll,
				"Empty",
				UDim2.fromOffset(0, 0),
				UDim2.new(1, 0, 0, 30),
				"Compra una mascota o abre un huevo para empezar a fusionar.",
				14,
				TEXT_DIM,
				false
			)
			empty.LayoutOrder = order
			table.insert(widgets, empty)
		end
	end

	local function refresh()
		local state = lastState
		if not state then
			return
		end

		for _, card in eggCards do
			local egg = Eggs.find(card.id, Config.Eggs)
			if egg then
				card.actionButton.BackgroundColor3 = if state.cash >= egg.Cost then GREEN else MUTED
			end
		end

		local rule = Config.PetFusion
		for _, card in fusionCards do
			local level = Pets.levelFor(card.id, state.petLevels)
			local copies = state.petCopies[card.id] or 1
			local multiplier = Pets.multiplierFor(card.id, Config.Pets, state.petLevels, rule.BonusPerLevel)

			card.infoLabel.Text = `Nivel {level}/{rule.MaxLevel} · x{string.format("%.2f", multiplier)} en ventas`

			if level >= rule.MaxLevel then
				card.copiesLabel.Text = `Copias: {copies} · nivel máximo`
				card.actionButton.Text = "MÁXIMO"
				card.actionButton.BackgroundColor3 = MUTED
			else
				local needed = Fusion.copiesNeeded(copies, rule)
				card.copiesLabel.Text = if needed > 0
					then `Copias: {copies}/{rule.CopiesRequired} · faltan {needed}`
					else `Copias: {copies}/{rule.CopiesRequired} · listo`
				card.actionButton.Text = if needed > 0 then `FALTAN {needed}` else "FUSIONAR"
				card.actionButton.BackgroundColor3 = if needed > 0 then MUTED else GREEN
			end
		end
	end

	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "Toggle"
	toggleButton.AnchorPoint = Vector2.new(1, 1)
	toggleButton.Position = UDim2.new(1, -16, 1, -380)
	toggleButton.Size = UDim2.fromOffset(160, 44)
	toggleButton.BackgroundColor3 = GOLD
	toggleButton.BorderSizePixel = 0
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.Text = "HUEVOS  [H]"
	toggleButton.TextColor3 = Color3.fromRGB(30, 26, 10)
	toggleButton.TextSize = 15
	toggleButton.Parent = screenGui
	addCorner(toggleButton, 10)

	toggleButton.Activated:Connect(function()
		setOpen(not isOpen())
	end)

	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	ContextActionService:BindAction("ToggleEggs", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setOpen(not isOpen())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.H)

	eggActionRemote = Remotes.waitForFunction("EggAction")

	Remotes.waitForEvent("OpenEggs").OnClientEvent:Connect(function()
		setOpen(true)
	end)

	Remotes.waitForEvent("StateChanged").OnClientEvent:Connect(function(payload)
		lastState = payload
		local nextSignature = signature(payload)
		if nextSignature ~= currentSignature then
			currentSignature = nextSignature
			rebuild(payload)
		end
		refresh()
	end)

	log:debug("Panel de huevos listo")
end

return EggController
