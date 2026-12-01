--!strict
-- Tienda de mejoras: velocidad, capacidad y auto-minado.
-- El servidor valida el cash y aplica la mejora; aquí solo se pinta el estado
-- y se pide la compra.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Logger = require(Shared:WaitForChild("Logger"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local log = Logger.new("ShopController")

local ShopController = {
	name = "ShopController",
}

local CARD_COLOR = Color3.fromRGB(30, 34, 46)
local PANEL_COLOR = Color3.fromRGB(18, 20, 28)
local GREEN = Color3.fromRGB(46, 160, 86)
local BLUE = Color3.fromRGB(64, 128, 220)
local MUTED = Color3.fromRGB(70, 76, 92)
local TEXT_DIM = Color3.fromRGB(170, 178, 195)

type Card = {
	id: string,
	detailLabel: TextLabel,
	costLabel: TextLabel,
	buyButton: TextButton,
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

local function createCard(
	parent: Instance,
	order: number,
	id: string,
	title: string,
	description: string,
	onBuy: (string) -> ()
): Card
	local card = Instance.new("Frame")
	card.Name = id
	card.Size = UDim2.new(1, 0, 0, 104)
	card.BackgroundColor3 = CARD_COLOR
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	card.Parent = parent
	addCorner(card, 10)

	local titleLabel =
		addText(card, "Title", UDim2.fromOffset(14, 8), UDim2.new(1, -160, 0, 22), title, 18, Color3.new(1, 1, 1), true)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left

	addText(card, "Description", UDim2.fromOffset(14, 32), UDim2.new(1, -160, 0, 18), description, 13, TEXT_DIM, false)

	local detailLabel = addText(card, "Detail", UDim2.fromOffset(14, 54), UDim2.new(1, -160, 0, 18), "", 13, BLUE, true)
	local costLabel = addText(
		card,
		"Cost",
		UDim2.fromOffset(14, 76),
		UDim2.new(1, -160, 0, 18),
		"Coste: -",
		14,
		Color3.fromRGB(240, 200, 110),
		true
	)

	local buyButton = Instance.new("TextButton")
	buyButton.Name = "Buy"
	buyButton.AnchorPoint = Vector2.new(1, 0.5)
	buyButton.Position = UDim2.new(1, -14, 0.5, 6)
	buyButton.Size = UDim2.fromOffset(126, 40)
	buyButton.BackgroundColor3 = GREEN
	buyButton.BorderSizePixel = 0
	buyButton.Font = Enum.Font.GothamBold
	buyButton.Text = "COMPRAR"
	buyButton.TextColor3 = Color3.new(1, 1, 1)
	buyButton.TextSize = 15
	buyButton.AutoButtonColor = true
	buyButton.Parent = card
	addCorner(buyButton, 8)
	buyButton.Activated:Connect(function()
		onBuy(id)
	end)

	return {
		id = id,
		detailLabel = detailLabel,
		costLabel = costLabel,
		buyButton = buyButton,
	}
end

function ShopController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local buyUpgradeRemote: RemoteFunction? = nil
	local lastState: Types.StatePayload? = nil
	local cards: { Card } = {}

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ShopGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 10
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	-- Panel principal
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(460, 438)
	panel.BackgroundColor3 = PANEL_COLOR
	panel.BackgroundTransparency = 0.05
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = screenGui
	addCorner(panel, 14)

	local title = addText(
		panel,
		"Title",
		UDim2.fromOffset(18, 14),
		UDim2.fromOffset(220, 30),
		"TIENDA",
		24,
		Color3.new(1, 1, 1),
		true
	)
	title.TextXAlignment = Enum.TextXAlignment.Left

	local cashLabel = addText(
		panel,
		"Cash",
		UDim2.fromOffset(18, 44),
		UDim2.fromOffset(280, 20),
		"Cash: 0",
		15,
		Color3.fromRGB(94, 220, 140),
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

	-- Botón para abrir la tienda sin ir al pad
	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "Toggle"
	toggleButton.AnchorPoint = Vector2.new(1, 1)
	toggleButton.Position = UDim2.new(1, -16, 1, -16)
	toggleButton.Size = UDim2.fromOffset(160, 44)
	toggleButton.BackgroundColor3 = BLUE
	toggleButton.BorderSizePixel = 0
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.Text = "TIENDA  [B]"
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

	local function requestBuy(id: string)
		if not buyUpgradeRemote then
			return
		end
		local success, err = pcall(function()
			buyUpgradeRemote:InvokeServer(id)
		end)
		if not success then
			log:warn(`No se pudo comprar {id}: {err}`)
		end
	end

	local speedRules = Config.Shop.Speed
	local autoRules = Config.Shop.AutoMine

	cards = {
		createCard(cardsHolder, 1, "capacity", "Mochila", "Más espacio para llevar mineral.", requestBuy),
		createCard(cardsHolder, 2, "speed", "Velocidad", "Camina más rápido por el mapa.", requestBuy),
		createCard(cardsHolder, 3, "autoMine", "Auto-minado", "Mina tu mejor zona desbloqueada sola.", requestBuy),
	}

	local function refresh()
		local state = lastState
		if not state then
			return
		end

		cashLabel.Text = `Cash: {formatNumber(state.cash)}`

		for _, card in cards do
			local level = 0
			local maxLevel = 0
			local cost = 0
			local detail = ""

			if card.id == "capacity" then
				level = state.level
				cost = Economy.upgradeCost(level, Config.Economy)
				detail = `Nivel {level} · Capacidad {Economy.capacityForLevel(level, Config.Economy)}`
			elseif card.id == "speed" then
				level = state.speedLevel
				maxLevel = speedRules.MaxLevel
				cost = Economy.unitCost(speedRules.BaseCost, speedRules.CostMultiplier, level)
				local speed = Economy.speedForLevel(Config.Player.WalkSpeed, level, speedRules)
				detail = `Nivel {level}/{maxLevel} · Velocidad {speed}`
			elseif card.id == "autoMine" then
				level = state.autoMineLevel
				maxLevel = autoRules.MaxLevel
				cost = Economy.unitCost(autoRules.BaseCost, autoRules.CostMultiplier, level)
				local perTick = Economy.autoMineAmount(level, autoRules)
				detail = if perTick > 0
					then `Nivel {level}/{maxLevel} · {perTick} mineral cada {autoRules.IntervalSeconds}s`
					else `Nivel 0/{maxLevel} · apagado`
			end

			local maxed = maxLevel > 0 and level >= maxLevel
			card.detailLabel.Text = detail
			card.costLabel.Text = if maxed then "Máximo alcanzado" else `Coste: ${formatNumber(cost)}`
			card.buyButton.Text = if maxed then "MÁX" else "COMPRAR"
			card.buyButton.Active = not maxed
			card.buyButton.AutoButtonColor = not maxed
			card.buyButton.BackgroundColor3 = if maxed then MUTED elseif state.cash >= cost then GREEN else MUTED
		end
	end

	toggleButton.Activated:Connect(function()
		setOpen(not isOpen())
	end)

	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	ContextActionService:BindAction("ToggleShop", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setOpen(not isOpen())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.B)

	buyUpgradeRemote = Remotes.waitForFunction("BuyUpgrade")

	Remotes.waitForEvent("OpenShop").OnClientEvent:Connect(function()
		setOpen(true)
	end)

	Remotes.waitForEvent("StateChanged").OnClientEvent:Connect(function(payload)
		lastState = payload
		refresh()
	end)

	log:debug("Tienda lista")
end

return ShopController
