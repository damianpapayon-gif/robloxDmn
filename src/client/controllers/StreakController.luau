--!strict
-- Panel de la racha diaria: muestra los 7 premios y en qué día vas.
-- La recompensa se paga automáticamente al entrar una vez por día.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Streaks = require(Shared:WaitForChild("Streaks"))
local Types = require(Shared:WaitForChild("Types"))

local log = Logger.new("StreakController")

local StreakController = {
	name = "StreakController",
}

local CARD_COLOR = Color3.fromRGB(30, 34, 46)
local PANEL_COLOR = Color3.fromRGB(18, 20, 28)
local ORANGE = Color3.fromRGB(255, 170, 60)
local GREEN = Color3.fromRGB(94, 220, 140)
local MUTED = Color3.fromRGB(70, 76, 92)
local TEXT_DIM = Color3.fromRGB(170, 178, 195)

type Row = {
	index: number,
	dayLabel: TextLabel,
	rewardLabel: TextLabel,
	statusLabel: TextLabel,
	frame: Frame,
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

local function createRow(parent: Instance, order: number, day: number, reward: number): Row
	local frame = Instance.new("Frame")
	frame.Name = `Day{day}`
	frame.Size = UDim2.new(1, 0, 0, 38)
	frame.BackgroundColor3 = CARD_COLOR
	frame.BorderSizePixel = 0
	frame.LayoutOrder = order
	frame.Parent = parent
	addCorner(frame, 8)

	local dayLabel = addText(
		frame,
		"Day",
		UDim2.fromOffset(14, 0),
		UDim2.fromOffset(90, 38),
		`Día {day}`,
		15,
		Color3.new(1, 1, 1),
		true
	)

	local rewardLabel = addText(
		frame,
		"Reward",
		UDim2.fromOffset(110, 0),
		UDim2.new(1, -240, 0, 38),
		`+{formatNumber(reward)} $`,
		15,
		Color3.fromRGB(240, 200, 110),
		true
	)

	local statusLabel =
		addText(frame, "Status", UDim2.new(1, -126, 0, 0), UDim2.fromOffset(112, 38), "", 13, TEXT_DIM, true)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Right

	return {
		index = day,
		dayLabel = dayLabel,
		rewardLabel = rewardLabel,
		statusLabel = statusLabel,
		frame = frame,
	}
end

function StreakController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local lastState: Types.StatePayload? = nil
	local rows: { Row } = {}

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "StreakGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 14
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(440, 430)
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
		"RACHA DIARIA",
		24,
		Color3.new(1, 1, 1),
		true
	)

	addText(
		panel,
		"Subtitle",
		UDim2.fromOffset(18, 44),
		UDim2.new(1, -80, 0, 20),
		"Entra cada día para subir la racha. Se paga sola.",
		15,
		TEXT_DIM,
		false
	)

	local streakLabel = addText(
		panel,
		"Streak",
		UDim2.fromOffset(18, 68),
		UDim2.new(1, -36, 0, 22),
		"Racha: 0 días · récord 0",
		17,
		ORANGE,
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

	local list = Instance.new("Frame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(14, 100)
	list.Size = UDim2.new(1, -28, 1, -114)
	list.BackgroundTransparency = 1
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "Toggle"
	toggleButton.AnchorPoint = Vector2.new(1, 1)
	toggleButton.Position = UDim2.new(1, -16, 1, -224)
	toggleButton.Size = UDim2.fromOffset(160, 44)
	toggleButton.BackgroundColor3 = ORANGE
	toggleButton.BorderSizePixel = 0
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.Text = "RACHA  [R]"
	toggleButton.TextColor3 = Color3.fromRGB(40, 24, 8)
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

		local login = state.login
		local _, currentIndex = Streaks.rewardFor(login.streak, Config.Streak.Rewards)

		streakLabel.Text = `Racha: {login.streak} días · récord {login.best}`

		for _, row in rows do
			if row.index < currentIndex then
				row.statusLabel.Text = "HECHO"
				row.statusLabel.TextColor3 = GREEN
				row.dayLabel.TextColor3 = GREEN
			elseif row.index == currentIndex then
				row.statusLabel.Text = if login.streak > 0 then "HOY" else "PRÓXIMO"
				row.statusLabel.TextColor3 = ORANGE
				row.dayLabel.TextColor3 = Color3.new(1, 1, 1)
			else
				row.statusLabel.Text = "PRÓXIMO"
				row.statusLabel.TextColor3 = TEXT_DIM
				row.dayLabel.TextColor3 = Color3.new(1, 1, 1)
			end
		end
	end

	for index, reward in Config.Streak.Rewards do
		table.insert(rows, createRow(list, index, index, reward))
	end

	toggleButton.Activated:Connect(function()
		setOpen(not isOpen())
	end)

	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	ContextActionService:BindAction("ToggleStreak", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setOpen(not isOpen())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.R)

	Remotes.waitForEvent("OpenStreak").OnClientEvent:Connect(function()
		setOpen(true)
	end)

	Remotes.waitForEvent("StateChanged").OnClientEvent:Connect(function(payload)
		lastState = payload
		refresh()
	end)

	log:debug("Panel de racha listo")
end

return StreakController
