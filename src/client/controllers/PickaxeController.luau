--!strict
-- Tienda de picos: muestra los picos de cada zona, compra y equipa.
-- El servidor valida cash, zona desbloqueada y propiedad; aquí solo se pinta.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))
local Pickaxes = require(Shared:WaitForChild("Pickaxes"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local log = Logger.new("PickaxeController")

local PickaxeController = {
	name = "PickaxeController",
}

local PANEL_COLOR = Color3.fromRGB(18, 20, 28)
local CARD_COLOR = Color3.fromRGB(30, 34, 46)
local HEADER_COLOR = Color3.fromRGB(24, 28, 38)
local GREEN = Color3.fromRGB(46, 160, 86)
local BLUE = Color3.fromRGB(64, 128, 220)
local MUTED = Color3.fromRGB(70, 76, 92)
local TEXT_DIM = Color3.fromRGB(170, 178, 195)
local TEAL = Color3.fromRGB(60, 200, 190)

type Card = {
	pickaxeId: string,
	zoneIndex: number,
	detailLabel: TextLabel,
	costLabel: TextLabel,
	button: TextButton,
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

local function createCard(parent: Instance, order: number, pickaxe: Pickaxes.PickaxeDef): Card
	local card = Instance.new("Frame")
	card.Name = pickaxe.Id
	card.Size = UDim2.new(1, 0, 0, 78)
	card.BackgroundColor3 = CARD_COLOR
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.Parent = parent
	addCorner(card, 10)

	addText(
		card,
		"Title",
		UDim2.fromOffset(14, 7),
		UDim2.new(1, -170, 0, 22),
		pickaxe.Name,
		17,
		Color3.new(1, 1, 1),
		true
	)

	local detailLabel =
		addText(card, "Detail", UDim2.fromOffset(14, 30), UDim2.new(1, -170, 0, 18), "", 13, BLUE, false)
	local costLabel = addText(
		card,
		"Cost",
		UDim2.fromOffset(14, 50),
		UDim2.new(1, -170, 0, 18),
		"",
		13,
		Color3.fromRGB(240, 200, 110),
		true
	)

	local button = Instance.new("TextButton")
	button.Name = "Action"
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -14, 0.5, 0)
	button.Size = UDim2.fromOffset(136, 40)
	button.BackgroundColor3 = GREEN
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.Text = "COMPRAR"
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextSize = 14
	button.Parent = card
	addCorner(button, 8)

	return {
		pickaxeId = pickaxe.Id,
		zoneIndex = pickaxe.ZoneIndex,
		detailLabel = detailLabel,
		costLabel = costLabel,
		button = button,
	}
end

function PickaxeController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local actionRemote: RemoteFunction? = nil
	local lastState: Types.StatePayload? = nil
	local cards: { Card } = {}

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PickaxeGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 11
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(540, 560)
	panel.BackgroundColor3 = PANEL_COLOR
	panel.BackgroundTransparency = 0.05
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = screenGui
	addCorner(panel, 14)

	local title = addText(
		panel,
		"Title",
		UDim2.fromOffset(18, 12),
		UDim2.fromOffset(260, 30),
		"TIENDA DE PICOS",
		23,
		Color3.new(1, 1, 1),
		true
	)
	title.TextXAlignment = Enum.TextXAlignment.Left

	local cashLabel = addText(
		panel,
		"Cash",
		UDim2.fromOffset(18, 42),
		UDim2.fromOffset(320, 20),
		"Cash: 0",
		15,
		Color3.fromRGB(94, 220, 140),
		true
	)

	local equippedLabel = addText(
		panel,
		"Equipped",
		UDim2.fromOffset(18, 62),
		UDim2.new(1, -60, 0, 18),
		"Equipado: -",
		13,
		TEXT_DIM,
		false
	)

	local closeButton = Instance.new("TextButton")
	closeButton.Name = "Close"
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.new(1, -14, 0, 12)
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
	scroll.Name = "List"
	scroll.Position = UDim2.fromOffset(14, 88)
	scroll.Size = UDim2.new(1, -28, 1, -102)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = MUTED
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "Toggle"
	toggleButton.AnchorPoint = Vector2.new(1, 1)
	toggleButton.Position = UDim2.new(1, -16, 1, -68)
	toggleButton.Size = UDim2.fromOffset(160, 44)
	toggleButton.BackgroundColor3 = TEAL
	toggleButton.BorderSizePixel = 0
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.Text = "PICOS  [P]"
	toggleButton.TextColor3 = Color3.new(1, 1, 1)
	toggleButton.TextSize = 15
	toggleButton.Parent = screenGui
	addCorner(toggleButton, 10)

	local order = 0

	local function addHeader(text: string)
		order += 1
		local header = Instance.new("TextLabel")
		header.Name = "Header"
		header.Size = UDim2.new(1, 0, 0, 26)
		header.BackgroundColor3 = HEADER_COLOR
		header.BackgroundTransparency = 0.15
		header.BorderSizePixel = 0
		header.Font = Enum.Font.GothamBold
		header.Text = text
		header.TextColor3 = TEAL
		header.TextSize = 14
		header.TextXAlignment = Enum.TextXAlignment.Left
		header.LayoutOrder = order
		header.Parent = scroll
		addCorner(header, 6)

		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 10)
		padding.Parent = header
	end

	local function addCard(pickaxe: Pickaxes.PickaxeDef, zone: Config.Zone?)
		order += 1
		local card = createCard(scroll, order, pickaxe)
		card.button.Activated:Connect(function()
			if not lastState or not actionRemote then
				return
			end

			local owned = pickaxe.Id == Config.Pickaxes.Default.Id
				or table.find(lastState.ownedPickaxes, pickaxe.Id) ~= nil
			local action = if owned then "equip" else "buy"
			local success, err = pcall(function()
				actionRemote:InvokeServer(action, pickaxe.Id)
			end)
			if not success then
				log:warn(`Pico {pickaxe.Id}: {err}`)
			end

			if zone and not owned then
				card.costLabel.Text = `Coste: ${formatNumber(pickaxe.Cost)}`
			end
		end)
		table.insert(cards, card)
	end

	-- Pico inicial: siempre disponible y gratis.
	addHeader("BÁSICO · siempre disponible")
	addCard(Config.Pickaxes.Default, nil)

	for zoneIndex = 1, #Config.Zones do
		local zone = Config.Zones[zoneIndex]
		addHeader(`ZONA {zoneIndex} · {zone.Name} · bloque {zone.Health} HP`)
		for _, pickaxe in Pickaxes.forZone(zoneIndex, Config.Pickaxes) do
			addCard(pickaxe, zone)
		end
	end

	local function setOpen(value: boolean)
		panel.Visible = value
		if value then
			scroll.CanvasPosition = Vector2.zero
		end
	end

	local function isOpen(): boolean
		return panel.Visible
	end

	local function refresh()
		local state = lastState
		if not state then
			return
		end

		cashLabel.Text = `Cash: {formatNumber(state.cash)}`

		local equipped = Pickaxes.equipped(state.equippedPickaxe, state.ownedPickaxes, Config.Pickaxes)
		equippedLabel.Text = `Equipado: {equipped.Name} · daño {equipped.Damage}`

		for _, card in cards do
			local pickaxe = Pickaxes.find(card.pickaxeId, Config.Pickaxes)
			if not pickaxe then
				continue
			end

			local isDefault = pickaxe.Id == Config.Pickaxes.Default.Id
			local owned = isDefault or table.find(state.ownedPickaxes, pickaxe.Id) ~= nil
			local isEquipped = equipped.Id == pickaxe.Id
			local zoneUnlocked = pickaxe.ZoneIndex == 0 or table.find(state.unlockedZones, pickaxe.ZoneIndex) ~= nil
			local zone = Config.Zones[pickaxe.ZoneIndex]
			local health = if zone then zone.Health else 1
			local hits = Pickaxes.hitsToBreak(pickaxe.Damage, health)

			card.detailLabel.Text = `Daño {pickaxe.Damage} · {hits} golpe(s) · cada {pickaxe.Cooldown}s`
			card.costLabel.Text = if isDefault then "Gratis" else `Coste: ${formatNumber(pickaxe.Cost)}`

			if isEquipped then
				card.button.Text = "EQUIPADO"
				card.button.BackgroundColor3 = BLUE
				card.button.Active = false
				card.button.AutoButtonColor = false
			elseif owned then
				card.button.Text = "EQUIPAR"
				card.button.BackgroundColor3 = GREEN
				card.button.Active = true
				card.button.AutoButtonColor = true
			elseif not zoneUnlocked then
				card.button.Text = "ZONA BLOQUEADA"
				card.button.BackgroundColor3 = MUTED
				card.button.Active = false
				card.button.AutoButtonColor = false
			else
				card.button.Text = "COMPRAR"
				card.button.BackgroundColor3 = if state.cash >= pickaxe.Cost then GREEN else MUTED
				card.button.Active = true
				card.button.AutoButtonColor = true
			end
		end
	end

	toggleButton.Activated:Connect(function()
		setOpen(not isOpen())
	end)
	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	ContextActionService:BindAction("TogglePickaxes", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setOpen(not isOpen())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.P)

	actionRemote = Remotes.waitForFunction("PickaxeAction")

	Remotes.waitForEvent("OpenPickaxes").OnClientEvent:Connect(function()
		setOpen(true)
	end)

	Remotes.waitForEvent("StateChanged").OnClientEvent:Connect(function(payload)
		lastState = payload
		refresh()
	end)

	log:debug("Tienda de picos lista")
end

return PickaxeController
