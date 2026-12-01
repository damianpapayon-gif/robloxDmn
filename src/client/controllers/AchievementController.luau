--!strict
-- Panel de logros: muestra progreso y recompensa. Los logros se completan solos
-- (el servidor paga la recompensa y los guarda en el perfil).

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Achievements = require(Shared:WaitForChild("Achievements"))
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local log = Logger.new("AchievementController")

local AchievementController = {
	name = "AchievementController",
}

local CARD_COLOR = Color3.fromRGB(30, 34, 46)
local PANEL_COLOR = Color3.fromRGB(18, 20, 28)
local GOLD = Color3.fromRGB(255, 200, 80)
local GREEN = Color3.fromRGB(94, 220, 140)
local MUTED = Color3.fromRGB(70, 76, 92)
local TEXT_DIM = Color3.fromRGB(170, 178, 195)

type Row = {
	def: Achievements.Def,
	nameLabel: TextLabel,
	progressLabel: TextLabel,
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

local function createRow(parent: Instance, order: number, def: Achievements.Def): Row
	local row = Instance.new("Frame")
	row.Name = def.Id
	row.Size = UDim2.new(1, 0, 0, 54)
	row.BackgroundColor3 = CARD_COLOR
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	row.Parent = parent
	addCorner(row, 10)

	local nameLabel = addText(
		row,
		"Name",
		UDim2.fromOffset(14, 6),
		UDim2.new(1, -170, 0, 20),
		def.Name,
		15,
		Color3.new(1, 1, 1),
		true
	)

	addText(
		row,
		"Description",
		UDim2.fromOffset(14, 27),
		UDim2.new(1, -170, 0, 18),
		def.Description,
		12,
		TEXT_DIM,
		false
	)

	local rewardLabel = addText(
		row,
		"Reward",
		UDim2.new(1, -14, 0, 8),
		UDim2.fromOffset(140, 18),
		`+{formatNumber(def.Reward)} $`,
		13,
		GOLD,
		true
	)
	rewardLabel.AnchorPoint = Vector2.new(1, 0)
	rewardLabel.TextXAlignment = Enum.TextXAlignment.Right

	local progressLabel =
		addText(row, "Progress", UDim2.new(1, -14, 0, 28), UDim2.fromOffset(140, 18), "", 12, TEXT_DIM, true)
	progressLabel.AnchorPoint = Vector2.new(1, 0)
	progressLabel.TextXAlignment = Enum.TextXAlignment.Right

	return {
		def = def,
		nameLabel = nameLabel,
		progressLabel = progressLabel,
	}
end

function AchievementController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local lastState: Types.StatePayload? = nil
	local rows: { Row } = {}

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "AchievementGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 12
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(480, 520)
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
		UDim2.fromOffset(240, 30),
		"LOGROS",
		24,
		Color3.new(1, 1, 1),
		true
	)

	addText(
		panel,
		"Subtitle",
		UDim2.fromOffset(18, 44),
		UDim2.new(1, -80, 0, 20),
		"Se completan solos y pagan su recompensa.",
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

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(14, 74)
	list.Size = UDim2.new(1, -28, 1, -88)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = MUTED
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "Toggle"
	toggleButton.AnchorPoint = Vector2.new(1, 1)
	toggleButton.Position = UDim2.new(1, -16, 1, -120)
	toggleButton.Size = UDim2.fromOffset(160, 44)
	toggleButton.BackgroundColor3 = GOLD
	toggleButton.BorderSizePixel = 0
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.Text = "LOGROS  [L]"
	toggleButton.TextColor3 = Color3.fromRGB(30, 24, 10)
	toggleButton.TextSize = 15
	toggleButton.Parent = screenGui
	addCorner(toggleButton, 10)

	local function setOpen(value: boolean)
		panel.Visible = value
	end

	local function isOpen(): boolean
		return panel.Visible
	end

	local function refresh()
		local state = lastState
		if not state then
			return
		end

		local stats: Achievements.Stats = {
			totalMined = state.totalMined,
			totalSold = state.totalSold,
			totalEarned = state.totalEarned,
			rebirths = state.rebirths,
			ownedPets = state.ownedPets,
			unlockedZones = state.unlockedZones,
		}

		for _, row in rows do
			local value = Achievements.value(row.def, stats)
			local completed = Achievements.isClaimed(row.def.Id, state.achievements)
			local shown = math.min(value, row.def.Goal)

			row.progressLabel.Text = if completed then "COMPLETADO" else `{shown}/{row.def.Goal}`
			row.progressLabel.TextColor3 = if completed then GREEN else TEXT_DIM
			row.nameLabel.TextColor3 = if completed then GREEN else Color3.new(1, 1, 1)
		end
	end

	for index, def in Config.Achievements do
		table.insert(rows, createRow(list, index, def))
	end

	toggleButton.Activated:Connect(function()
		setOpen(not isOpen())
	end)

	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	ContextActionService:BindAction("ToggleAchievements", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setOpen(not isOpen())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.L)

	Remotes.waitForEvent("OpenAchievements").OnClientEvent:Connect(function()
		setOpen(true)
	end)

	Remotes.waitForEvent("StateChanged").OnClientEvent:Connect(function(payload)
		lastState = payload
		refresh()
	end)

	log:debug("Panel de logros listo")
end

return AchievementController
