--!strict
-- Panel de mascotas: comprar, equipar y quitar. Las mascotas multiplican
-- el valor de venta; el servidor valida el cash y el estado.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Events = require(Shared:WaitForChild("Events"))
local Logger = require(Shared:WaitForChild("Logger"))
local Pets = require(Shared:WaitForChild("Pets"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local log = Logger.new("PetController")

local PetController = {
	name = "PetController",
}

local CARD_COLOR = Color3.fromRGB(30, 34, 46)
local PANEL_COLOR = Color3.fromRGB(18, 20, 28)
local GREEN = Color3.fromRGB(46, 160, 86)
local BLUE = Color3.fromRGB(64, 128, 220)
local PINK = Color3.fromRGB(225, 110, 190)
local MUTED = Color3.fromRGB(70, 76, 92)
local TEXT_DIM = Color3.fromRGB(170, 178, 195)

local RARITY_COLORS: { [string]: Color3 } = {
	["Común"] = Color3.fromRGB(160, 200, 160),
	["Raro"] = Color3.fromRGB(110, 170, 255),
	["Épico"] = Color3.fromRGB(200, 140, 255),
	["Legendario"] = Color3.fromRGB(255, 180, 80),
	["Limitado"] = Color3.fromRGB(255, 120, 120),
}

type PetCard = {
	id: string,
	frame: Frame,
	infoLabel: TextLabel,
	costLabel: TextLabel,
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
	label.Parent = parent
	return label
end

--- 12500 -> "12.500"
local function formatNumber(value: number): string
	local reversed = tostring(math.floor(value)):reverse():gsub("(%d%d%d)", "%1,")
	return (reversed:reverse():gsub("^,", ""))
end

local function createCard(parent: Instance, order: number, pet: Config.Pet, onAction: (string) -> ()): PetCard
	local card = Instance.new("Frame")
	card.Name = pet.Id
	card.Size = UDim2.new(1, 0, 0, 92)
	card.BackgroundColor3 = CARD_COLOR
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.Parent = parent
	addCorner(card, 10)

	addText(card, "Name", UDim2.fromOffset(14, 8), UDim2.new(1, -160, 0, 22), pet.Name, 18, Color3.new(1, 1, 1), true)

	local rarity = addText(
		card,
		"Rarity",
		UDim2.fromOffset(14, 32),
		UDim2.new(1, -160, 0, 18),
		pet.Rarity,
		13,
		RARITY_COLORS[pet.Rarity] or TEXT_DIM,
		true
	)
	rarity.TextXAlignment = Enum.TextXAlignment.Left

	local infoLabel = addText(card, "Info", UDim2.fromOffset(14, 52), UDim2.new(1, -160, 0, 18), "", 13, BLUE, true)
	infoLabel.TextXAlignment = Enum.TextXAlignment.Left

	local costLabel = addText(
		card,
		"Cost",
		UDim2.fromOffset(14, 70),
		UDim2.new(1, -160, 0, 16),
		"",
		13,
		Color3.fromRGB(240, 200, 110),
		true
	)
	costLabel.TextXAlignment = Enum.TextXAlignment.Left

	local actionButton = Instance.new("TextButton")
	actionButton.Name = "Action"
	actionButton.AnchorPoint = Vector2.new(1, 0.5)
	actionButton.Position = UDim2.new(1, -14, 0.5, 4)
	actionButton.Size = UDim2.fromOffset(126, 40)
	actionButton.BackgroundColor3 = GREEN
	actionButton.BorderSizePixel = 0
	actionButton.Font = Enum.Font.GothamBold
	actionButton.Text = "COMPRAR"
	actionButton.TextColor3 = Color3.new(1, 1, 1)
	actionButton.TextSize = 15
	actionButton.Parent = card
	addCorner(actionButton, 8)
	actionButton.Activated:Connect(function()
		onAction(pet.Id)
	end)

	return {
		id = pet.Id,
		frame = card,
		infoLabel = infoLabel,
		costLabel = costLabel,
		actionButton = actionButton,
	}
end

function PetController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local petActionRemote: RemoteFunction? = nil
	local lastState: Types.StatePayload? = nil
	local cards: { PetCard } = {}
	local currentEventId = ""
	local currentOwnedCount = -1

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PetGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 11
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(460, 496)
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
		UDim2.fromOffset(220, 30),
		"MASCOTAS",
		24,
		Color3.new(1, 1, 1),
		true
	)

	addText(
		panel,
		"Subtitle",
		UDim2.fromOffset(18, 44),
		UDim2.new(1, -80, 0, 20),
		"Equipa una mascota para multiplicar tus ventas.",
		15,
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

	local cardsHolder = Instance.new("Frame")
	cardsHolder.Name = "Cards"
	cardsHolder.Position = UDim2.fromOffset(14, 74)
	cardsHolder.Size = UDim2.new(1, -28, 1, -88)
	cardsHolder.BackgroundTransparency = 1
	cardsHolder.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = cardsHolder

	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "Toggle"
	toggleButton.AnchorPoint = Vector2.new(1, 1)
	toggleButton.Position = UDim2.new(1, -16, 1, -68)
	toggleButton.Size = UDim2.fromOffset(160, 44)
	toggleButton.BackgroundColor3 = PINK
	toggleButton.BorderSizePixel = 0
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.Text = "MASCOTAS  [M]"
	toggleButton.TextColor3 = Color3.new(1, 1, 1)
	toggleButton.TextSize = 15
	toggleButton.Parent = screenGui
	addCorner(toggleButton, 10)

	local function setOpen(value: boolean)
		panel.Visible = value
	end

	local function isOpen(): boolean
		return panel.Visible
	end

	local function requestAction(petId: string)
		local state = lastState
		if not state or not petActionRemote then
			return
		end

		local owned = Pets.isOwned(petId, state.ownedPets)
		local action: string
		local payloadId: string

		if not owned then
			action = "buy"
			payloadId = petId
		elseif state.equippedPet == petId then
			action = "equip"
			payloadId = ""
		else
			action = "equip"
			payloadId = petId
		end

		local success, err = pcall(function()
			petActionRemote:InvokeServer(action, payloadId)
		end)
		if not success then
			log:warn(`No se pudo procesar la mascota {petId}: {err}`)
		end
	end

	--- Recrea las tarjetas visibles: las normales y las limitadas de su evento.
	local function rebuild(event: Types.GameEvent, ownedPets: { string })
		for _, card in cards do
			card.frame:Destroy()
		end
		table.clear(cards)

		local order = 0
		for _, pet in Config.Pets do
			if Events.petAvailable(pet, event) or Pets.isOwned(pet.Id, ownedPets) then
				order += 1
				table.insert(cards, createCard(cardsHolder, order, pet, requestAction))
			end
		end
	end

	local function refresh()
		local state = lastState
		if not state then
			return
		end

		for _, card in cards do
			local pet = Pets.find(card.id, Config.Pets)
			if not pet then
				continue
			end

			local owned = Pets.isOwned(card.id, state.ownedPets)
			local equipped = state.equippedPet == card.id

			local level = Pets.levelFor(card.id, state.petLevels)
			local multiplier = Pets.multiplierFor(card.id, Config.Pets, state.petLevels, Config.PetFusion.BonusPerLevel)
			local copies = state.petCopies[card.id] or 1

			card.infoLabel.Text = if level > 1
				then `Lv.{level} · x{string.format("%.2f", multiplier)} en ventas`
				else `x{string.format("%.2f", multiplier)} en ventas`
			card.costLabel.Text = if owned
				then `Copias: {copies}/{Config.PetFusion.CopiesRequired} · fusiona con H`
				else `Coste: ${formatNumber(pet.Cost)}`

			if equipped then
				card.actionButton.Text = "QUITAR"
				card.actionButton.BackgroundColor3 = PINK
			elseif owned then
				card.actionButton.Text = "EQUIPAR"
				card.actionButton.BackgroundColor3 = BLUE
			else
				card.actionButton.Text = "COMPRAR"
				card.actionButton.BackgroundColor3 = if state.cash >= pet.Cost then GREEN else MUTED
			end
		end
	end

	toggleButton.Activated:Connect(function()
		setOpen(not isOpen())
	end)

	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	ContextActionService:BindAction("TogglePets", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setOpen(not isOpen())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.M)

	petActionRemote = Remotes.waitForFunction("PetAction")

	Remotes.waitForEvent("OpenPets").OnClientEvent:Connect(function()
		setOpen(true)
	end)

	Remotes.waitForEvent("StateChanged").OnClientEvent:Connect(function(payload)
		lastState = payload
		if payload.event.Id ~= currentEventId or #payload.ownedPets ~= currentOwnedCount then
			currentEventId = payload.event.Id
			currentOwnedCount = #payload.ownedPets
			rebuild(payload.event, payload.ownedPets)
		end
		refresh()
	end)

	log:debug("Panel de mascotas listo")
end

return PetController
