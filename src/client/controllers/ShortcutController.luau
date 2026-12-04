--!strict
-- Atajos: viaja al campamento o a cualquier zona ya desbloqueada.
-- El servidor valida el desbloqueo; aquí solo se pinta la lista y se pide el viaje.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local log = Logger.new("ShortcutController")

local ShortcutController = {
	name = "ShortcutController",
}

local CARD_COLOR = Color3.fromRGB(30, 34, 46)
local PANEL_COLOR = Color3.fromRGB(18, 20, 28)
local PURPLE = Color3.fromRGB(140, 110, 240)
local GREEN = Color3.fromRGB(94, 220, 140)
local MUTED = Color3.fromRGB(60, 64, 78)
local TEXT_DIM = Color3.fromRGB(170, 178, 195)

type Row = {
	zoneIndex: number,
	button: TextButton,
	statusLabel: TextLabel,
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

local function createRow(parent: Instance, order: number, zoneIndex: number, title: string): Row
	local button = Instance.new("TextButton")
	button.Name = `Zone{zoneIndex}`
	button.Size = UDim2.new(1, 0, 0, 44)
	button.BackgroundColor3 = CARD_COLOR
	button.BorderSizePixel = 0
	button.Text = ""
	button.LayoutOrder = order
	button.Parent = parent
	addCorner(button, 8)

	local nameLabel =
		addText(button, "Name", UDim2.fromOffset(14, 0), UDim2.fromScale(0.55, 1), title, 16, Color3.new(1, 1, 1), true)
	nameLabel.TextYAlignment = Enum.TextYAlignment.Center

	local statusLabel =
		addText(button, "Status", UDim2.fromScale(0.55, 0), UDim2.new(0.45, -14, 1, 0), "", 13, TEXT_DIM, true)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Right
	statusLabel.TextYAlignment = Enum.TextYAlignment.Center

	return {
		zoneIndex = zoneIndex,
		button = button,
		statusLabel = statusLabel,
	}
end

function ShortcutController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local lastState: Types.StatePayload? = nil
	local rows: { Row } = {}
	local travelRemote: RemoteFunction? = nil
	local travelRequested = false

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ShortcutGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 16
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(420, 470)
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
		UDim2.fromOffset(260, 30),
		"ATAJOS",
		24,
		Color3.new(1, 1, 1),
		true
	)
	title.TextXAlignment = Enum.TextXAlignment.Left

	local subtitle = addText(
		panel,
		"Subtitle",
		UDim2.fromOffset(18, 44),
		UDim2.new(1, -36, 0, 20),
		"Viaja a cualquier zona desbloqueada",
		14,
		TEXT_DIM,
		false
	)
	subtitle.TextXAlignment = Enum.TextXAlignment.Left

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

	local rowsHolder = Instance.new("Frame")
	rowsHolder.Name = "Rows"
	rowsHolder.Position = UDim2.fromOffset(14, 74)
	rowsHolder.Size = UDim2.new(1, -28, 0, 344)
	rowsHolder.BackgroundTransparency = 1
	rowsHolder.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = rowsHolder

	table.insert(rows, createRow(rowsHolder, 0, 0, "Campamento · tiendas"))
	for zoneIndex, zone in Config.Zones do
		table.insert(rows, createRow(rowsHolder, zoneIndex, zoneIndex, `{zoneIndex}. {zone.Name}`))
	end

	local statusLabel = addText(
		panel,
		"Status",
		UDim2.fromOffset(18, 424),
		UDim2.new(1, -36, 0, 26),
		"Selecciona un destino",
		14,
		TEXT_DIM,
		true
	)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.TextYAlignment = Enum.TextYAlignment.Center

	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "Toggle"
	toggleButton.AnchorPoint = Vector2.new(1, 1)
	toggleButton.Position = UDim2.new(1, -16, 1, -432)
	toggleButton.Size = UDim2.fromOffset(160, 44)
	toggleButton.BackgroundColor3 = PURPLE
	toggleButton.BorderSizePixel = 0
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.Text = "ATAJOS  [Z]"
	toggleButton.TextColor3 = Color3.new(1, 1, 1)
	toggleButton.TextSize = 15
	toggleButton.Parent = screenGui
	addCorner(toggleButton, 10)

	local function isUnlocked(zoneIndex: number): boolean
		if zoneIndex == 0 or zoneIndex == 1 then
			return true
		end
		local state = lastState
		return state ~= nil and table.find(state.unlockedZones, zoneIndex) ~= nil
	end

	local function refresh()
		for _, row in rows do
			if isUnlocked(row.zoneIndex) then
				row.statusLabel.Text = if row.zoneIndex == 0 then "Siempre disponible" else "Desbloqueada · viajar"
				row.statusLabel.TextColor3 = GREEN
				row.button.BackgroundColor3 = CARD_COLOR
				row.button.Active = true
			else
				local zone = Config.Zones[row.zoneIndex]
				row.statusLabel.Text = if zone then `Bloqueada · ${formatNumber(zone.UnlockCost)}` else "Bloqueada"
				row.statusLabel.TextColor3 = TEXT_DIM
				row.button.BackgroundColor3 = MUTED
				row.button.Active = false
			end
		end
	end

	local function setOpen(value: boolean)
		panel.Visible = value
		if value then
			refresh()
		end
	end

	local function requestTravel(zoneIndex: number)
		if travelRequested then
			return
		end
		local remote = travelRemote
		if not remote then
			statusLabel.Text = "Cargando atajos..."
			return
		end
		if not isUnlocked(zoneIndex) then
			statusLabel.Text = "Esa zona todavía está bloqueada"
			return
		end

		travelRequested = true
		statusLabel.Text = "Viajando..."
		local success, ok, reason = pcall(function()
			return remote:InvokeServer(zoneIndex)
		end)
		travelRequested = false

		if not success then
			statusLabel.Text = "No se pudo viajar"
			return
		end
		if ok then
			statusLabel.Text = `Viajaste a {tostring(reason)}`
			setOpen(false)
		else
			statusLabel.Text = tostring(reason)
		end
	end

	for _, row in rows do
		row.button.Activated:Connect(function()
			requestTravel(row.zoneIndex)
		end)
	end

	toggleButton.Activated:Connect(function()
		setOpen(not panel.Visible)
	end)

	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	ContextActionService:BindAction("ToggleShortcuts", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setOpen(not panel.Visible)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Z)

	travelRemote = Remotes.waitForFunction("TravelToZone")
	Remotes.waitForEvent("OpenShortcuts").OnClientEvent:Connect(function()
		setOpen(true)
	end)
	Remotes.waitForEvent("StateChanged").OnClientEvent:Connect(function(payload)
		lastState = payload
		if panel.Visible then
			refresh()
		end
	end)

	log:debug("Atajos listos")
end

return ShortcutController
