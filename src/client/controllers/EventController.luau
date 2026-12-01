--!strict
-- Panel del evento del día: muestra el bonus activo, la cuenta atrás y, si el
-- evento es de mascota, permite comprarla o equiparla. El servidor valida todo.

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

local log = Logger.new("EventController")

local EventController = {
	name = "EventController",
}

local CARD_COLOR = Color3.fromRGB(30, 34, 46)
local PANEL_COLOR = Color3.fromRGB(18, 20, 28)
local RED = Color3.fromRGB(235, 90, 90)
local GREEN = Color3.fromRGB(46, 160, 86)
local BLUE = Color3.fromRGB(64, 128, 220)
local PINK = Color3.fromRGB(225, 110, 190)
local GOLD = Color3.fromRGB(255, 200, 80)
local MUTED = Color3.fromRGB(70, 76, 92)
local TEXT_DIM = Color3.fromRGB(170, 178, 195)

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

local function formatTime(seconds: number): string
	local total = math.max(math.floor(seconds), 0)
	local hours = math.floor(total / 3600)
	local minutes = math.floor((total % 3600) / 60)
	local secs = total % 60
	return string.format("%02d:%02d:%02d", hours, minutes, secs)
end

local function bonusText(event: Types.GameEvent): string
	if event.Kind == "sell" then
		return `Bonus: ventas x{event.Multiplier}`
	elseif event.Kind == "ore" then
		return `Bonus: mineral x{event.Multiplier}`
	elseif event.Kind == "pet" then
		return "Mascota limitada disponible"
	end
	return "Sin bonus: día tranquilo"
end

function EventController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local petActionRemote: RemoteFunction? = nil
	local lastState: Types.StatePayload? = nil

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "EventGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 15
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(440, 400)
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
		UDim2.fromOffset(260, 30),
		"EVENTO DEL DÍA",
		24,
		Color3.new(1, 1, 1),
		true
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

	local nameLabel = addText(panel, "Name", UDim2.fromOffset(18, 54), UDim2.new(1, -36, 0, 30), "", 22, RED, true)

	local descriptionLabel =
		addText(panel, "Description", UDim2.fromOffset(18, 88), UDim2.new(1, -36, 0, 44), "", 15, TEXT_DIM, false)
	descriptionLabel.TextWrapped = true
	descriptionLabel.TextYAlignment = Enum.TextYAlignment.Top

	local bonusLabel = addText(panel, "Bonus", UDim2.fromOffset(18, 138), UDim2.new(1, -36, 0, 22), "", 17, GOLD, true)

	local countdownLabel =
		addText(panel, "Countdown", UDim2.fromOffset(18, 164), UDim2.new(1, -36, 0, 20), "", 14, TEXT_DIM, false)

	local petCard = Instance.new("Frame")
	petCard.Name = "PetCard"
	petCard.Position = UDim2.fromOffset(18, 200)
	petCard.Size = UDim2.new(1, -36, 0, 120)
	petCard.BackgroundColor3 = CARD_COLOR
	petCard.BorderSizePixel = 0
	petCard.Visible = false
	petCard.Parent = panel
	addCorner(petCard, 10)

	local petName = addText(
		petCard,
		"PetName",
		UDim2.fromOffset(14, 10),
		UDim2.new(1, -160, 0, 24),
		"",
		18,
		Color3.new(1, 1, 1),
		true
	)

	local petRarity = addText(
		petCard,
		"PetRarity",
		UDim2.fromOffset(14, 36),
		UDim2.new(1, -160, 0, 18),
		"",
		13,
		Color3.fromRGB(255, 120, 120),
		true
	)

	local petInfo = addText(petCard, "PetInfo", UDim2.fromOffset(14, 58), UDim2.new(1, -160, 0, 18), "", 13, BLUE, true)

	local petCost = addText(petCard, "PetCost", UDim2.fromOffset(14, 80), UDim2.new(1, -160, 0, 18), "", 13, GOLD, true)

	local petButton = Instance.new("TextButton")
	petButton.Name = "PetAction"
	petButton.AnchorPoint = Vector2.new(1, 0.5)
	petButton.Position = UDim2.new(1, -14, 0.5, 6)
	petButton.Size = UDim2.fromOffset(126, 40)
	petButton.BackgroundColor3 = GREEN
	petButton.BorderSizePixel = 0
	petButton.Font = Enum.Font.GothamBold
	petButton.Text = "COMPRAR"
	petButton.TextColor3 = Color3.new(1, 1, 1)
	petButton.TextSize = 15
	petButton.Parent = petCard
	addCorner(petButton, 8)

	local hintLabel = addText(
		panel,
		"Hint",
		UDim2.fromOffset(18, 340),
		UDim2.new(1, -36, 0, 40),
		"El evento cambia cada día a las 00:00 UTC.",
		13,
		TEXT_DIM,
		false
	)
	hintLabel.TextWrapped = true

	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "Toggle"
	toggleButton.AnchorPoint = Vector2.new(1, 1)
	toggleButton.Position = UDim2.new(1, -16, 1, -276)
	toggleButton.Size = UDim2.fromOffset(160, 44)
	toggleButton.BackgroundColor3 = RED
	toggleButton.BorderSizePixel = 0
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.Text = "EVENTO  [T]"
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

	local function requestPetAction(petId: string)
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

	petButton.Activated:Connect(function()
		local state = lastState
		local petId = if state then state.event.PetId else nil
		local pet = if petId then Pets.find(petId, Config.Pets) else nil
		if pet then
			requestPetAction(pet.Id)
		end
	end)

	local function refresh()
		local state = lastState
		if not state then
			return
		end

		local event = state.event
		nameLabel.Text = event.Name
		descriptionLabel.Text = event.Description
		bonusLabel.Text = bonusText(event)

		local petId = event.PetId
		local pet = if petId then Pets.find(petId, Config.Pets) else nil
		if pet then
			petCard.Visible = true
			petName.Text = pet.Name
			petRarity.Text = pet.Rarity
			petInfo.Text = `x{pet.Multiplier} en ventas`

			local owned = Pets.isOwned(pet.Id, state.ownedPets)
			local equipped = state.equippedPet == pet.Id

			petCost.Text = if owned then "En tu inventario" else `Coste: ${formatNumber(pet.Cost)}`

			if equipped then
				petButton.Text = "QUITAR"
				petButton.BackgroundColor3 = PINK
			elseif owned then
				petButton.Text = "EQUIPAR"
				petButton.BackgroundColor3 = BLUE
			else
				petButton.Text = "COMPRAR"
				petButton.BackgroundColor3 = if state.cash >= pet.Cost then GREEN else MUTED
			end
		else
			petCard.Visible = false
		end
	end

	toggleButton.Activated:Connect(function()
		setOpen(not isOpen())
	end)

	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	ContextActionService:BindAction("ToggleEvent", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setOpen(not isOpen())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.T)

	petActionRemote = Remotes.waitForFunction("PetAction")

	Remotes.waitForEvent("OpenEvent").OnClientEvent:Connect(function()
		setOpen(true)
	end)

	Remotes.waitForEvent("StateChanged").OnClientEvent:Connect(function(payload)
		lastState = payload
		refresh()
	end)

	task.spawn(function()
		while screenGui.Parent do
			countdownLabel.Text = `Termina en {formatTime(Events.secondsLeft(os.time()))}`
			task.wait(1)
		end
	end)

	log:debug("Panel de evento listo")
end

return EventController
