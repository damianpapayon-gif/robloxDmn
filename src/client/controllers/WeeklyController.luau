--!strict
-- Panel de misiones semanales: 3 retos que rotan cada lunes (UTC).
-- El servidor valida el progreso y paga la recompensa al reclamar.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))
local Weeklies = require(Shared:WaitForChild("Weeklies"))

local log = Logger.new("WeeklyController")

local WeeklyController = {
	name = "WeeklyController",
}

local CARD_COLOR = Color3.fromRGB(30, 34, 46)
local PANEL_COLOR = Color3.fromRGB(18, 20, 28)
local PURPLE = Color3.fromRGB(160, 120, 255)
local GREEN = Color3.fromRGB(94, 220, 140)
local MUTED = Color3.fromRGB(70, 76, 92)
local TEXT_DIM = Color3.fromRGB(170, 178, 195)

type Row = {
	id: string,
	frame: Frame,
	nameLabel: TextLabel,
	progressLabel: TextLabel,
	rewardLabel: TextLabel,
	claimButton: TextButton,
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

local function formatTime(seconds: number): string
	local total = math.max(math.floor(seconds), 0)
	local days = math.floor(total / 86400)
	local hours = math.floor((total % 86400) / 3600)
	local minutes = math.floor((total % 3600) / 60)
	return `{days}d {string.format("%02d", hours)}h {string.format("%02d", minutes)}m`
end

local function createRow(parent: Instance, order: number, mission: Weeklies.Mission, onClaim: (string) -> ()): Row
	local row = Instance.new("Frame")
	row.Name = mission.Id
	row.Size = UDim2.new(1, 0, 0, 92)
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
		mission.Name,
		16,
		Color3.new(1, 1, 1),
		true
	)

	addText(
		row,
		"Description",
		UDim2.fromOffset(14, 27),
		UDim2.new(1, -170, 0, 18),
		mission.Description,
		12,
		TEXT_DIM,
		false
	)

	local rewardLabel = addText(
		row,
		"Reward",
		UDim2.fromOffset(14, 48),
		UDim2.new(1, -170, 0, 18),
		`+{formatNumber(mission.Reward)} $`,
		14,
		Color3.fromRGB(240, 200, 110),
		true
	)

	local progressLabel =
		addText(row, "Progress", UDim2.fromOffset(14, 68), UDim2.new(1, -170, 0, 18), "", 12, TEXT_DIM, true)

	local claimButton = Instance.new("TextButton")
	claimButton.Name = "Claim"
	claimButton.AnchorPoint = Vector2.new(1, 0.5)
	claimButton.Position = UDim2.new(1, -14, 0.5, 0)
	claimButton.Size = UDim2.fromOffset(126, 40)
	claimButton.BackgroundColor3 = PURPLE
	claimButton.BorderSizePixel = 0
	claimButton.Font = Enum.Font.GothamBold
	claimButton.Text = "RECLAMAR"
	claimButton.TextColor3 = Color3.new(1, 1, 1)
	claimButton.TextSize = 15
	claimButton.Parent = row
	addCorner(claimButton, 8)
	claimButton.Activated:Connect(function()
		onClaim(mission.Id)
	end)

	return {
		id = mission.Id,
		frame = row,
		nameLabel = nameLabel,
		progressLabel = progressLabel,
		rewardLabel = rewardLabel,
		claimButton = claimButton,
	}
end

function WeeklyController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local weeklyRemote: RemoteFunction? = nil
	local lastState: Types.StatePayload? = nil
	local rows: { Row } = {}
	local currentWeek = -1

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "WeeklyGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 16
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(480, 440)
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
		UDim2.fromOffset(280, 30),
		"MISIONES SEMANALES",
		22,
		Color3.new(1, 1, 1),
		true
	)

	addText(
		panel,
		"Subtitle",
		UDim2.fromOffset(18, 44),
		UDim2.new(1, -80, 0, 20),
		"Cambian cada lunes (UTC). Reclama al completarlas.",
		15,
		TEXT_DIM,
		false
	)

	local countdownLabel =
		addText(panel, "Countdown", UDim2.fromOffset(18, 68), UDim2.new(1, -36, 0, 20), "", 13, PURPLE, true)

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
	list.Position = UDim2.fromOffset(14, 96)
	list.Size = UDim2.new(1, -28, 1, -110)
	list.BackgroundTransparency = 1
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "Toggle"
	toggleButton.AnchorPoint = Vector2.new(1, 1)
	toggleButton.Position = UDim2.new(1, -16, 1, -328)
	toggleButton.Size = UDim2.fromOffset(160, 44)
	toggleButton.BackgroundColor3 = PURPLE
	toggleButton.BorderSizePixel = 0
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.Text = "SEMANAL  [Y]"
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

	local function requestClaim(missionId: string)
		if not weeklyRemote then
			return
		end
		local success, err = pcall(function()
			weeklyRemote:InvokeServer(missionId)
		end)
		if not success then
			log:warn(`No se pudo reclamar {missionId}: {err}`)
		end
	end

	--- Reconstruye las filas si cambió la semana (las misiones rotan).
	local function rebuild(week: number)
		currentWeek = week
		for _, row in rows do
			row.frame:Destroy()
		end
		table.clear(rows)

		local missions = Weeklies.missionsForWeek(Config.Weekly.Missions, Config.Weekly.Count, week)
		for index, mission in missions do
			table.insert(rows, createRow(list, index, mission, requestClaim))
		end
	end

	local function refresh()
		local state = lastState
		if not state then
			return
		end

		local weekly = state.weekly
		if weekly.week ~= currentWeek then
			rebuild(weekly.week)
		end

		for _, row in rows do
			local mission: Weeklies.Mission? = nil
			for _, candidate in Weeklies.missionsForWeek(Config.Weekly.Missions, Config.Weekly.Count, weekly.week) do
				if candidate.Id == row.id then
					mission = candidate
					break
				end
			end
			if not mission then
				continue
			end

			local claimed = table.find(weekly.claimed, row.id) ~= nil
			local complete = Weeklies.isComplete(mission, weekly)
			local value = math.min(Weeklies.valueOf(mission, weekly), mission.Goal)

			row.progressLabel.Text = if claimed then "Recompensa reclamada" else `{value}/{mission.Goal}`
			row.progressLabel.TextColor3 = if claimed or complete then GREEN else TEXT_DIM
			row.nameLabel.TextColor3 = if claimed or complete then GREEN else Color3.new(1, 1, 1)

			if claimed then
				row.claimButton.Text = "HECHO"
				row.claimButton.BackgroundColor3 = MUTED
				row.claimButton.TextColor3 = TEXT_DIM
			elseif complete then
				row.claimButton.Text = "RECLAMAR"
				row.claimButton.BackgroundColor3 = GREEN
				row.claimButton.TextColor3 = Color3.fromRGB(16, 40, 24)
			else
				row.claimButton.Text = "EN CURSO"
				row.claimButton.BackgroundColor3 = MUTED
				row.claimButton.TextColor3 = TEXT_DIM
			end
		end
	end

	toggleButton.Activated:Connect(function()
		setOpen(not isOpen())
	end)

	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	ContextActionService:BindAction("ToggleWeekly", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setOpen(not isOpen())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Y)

	Remotes.waitForEvent("OpenWeekly").OnClientEvent:Connect(function()
		setOpen(true)
	end)

	Remotes.waitForEvent("StateChanged").OnClientEvent:Connect(function(payload)
		lastState = payload
		refresh()
	end)

	weeklyRemote = Remotes.waitForFunction("WeeklyAction")

	task.spawn(function()
		while screenGui.Parent do
			countdownLabel.Text = `Termina en {formatTime(Weeklies.secondsLeft(os.time()))}`
			task.wait(1)
		end
	end)

	log:debug("Panel de misiones semanales listo")
end

return WeeklyController
