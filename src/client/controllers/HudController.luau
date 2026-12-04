--!strict
-- HUD del prototipo: cash, mineral, nivel de mochila y avisos.
-- Se construye por código para no depender de UI hecha en Studio.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Logger = require(Shared:WaitForChild("Logger"))
local Pets = require(Shared:WaitForChild("Pets"))
local Pickaxes = require(Shared:WaitForChild("Pickaxes"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))
local Weeklies = require(Shared:WaitForChild("Weeklies"))

local log = Logger.new("HudController")

local HudController = {
	name = "HudController",
}

local function addCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addLabel(
	parent: Instance,
	name: string,
	text: string,
	textSize: number,
	color: Color3,
	order: number,
	font: Enum.Font
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, textSize + 10)
	label.Font = font
	label.Text = text
	label.TextColor3 = color
	label.TextSize = textSize
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.LayoutOrder = order
	label.Parent = parent
	return label
end

function HudController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "Hud"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Stats"
	panel.Position = UDim2.fromOffset(16, 16)
	panel.Size = UDim2.fromOffset(280, 274)
	panel.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
	panel.BackgroundTransparency = 0.15
	panel.BorderSizePixel = 0
	addCorner(panel, 10)
	panel.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingLeft = UDim.new(0, 14)
	padding.PaddingRight = UDim.new(0, 14)
	padding.Parent = panel

	local cashLabel = addLabel(panel, "Cash", "Cash: 0", 20, Color3.fromRGB(94, 220, 140), 1, Enum.Font.GothamBold)
	local oreLabel =
		addLabel(panel, "Ore", "Mineral: 0/0", 18, Color3.fromRGB(240, 200, 110), 2, Enum.Font.GothamMedium)
	local levelLabel =
		addLabel(panel, "Level", "Mochila Nv.1", 16, Color3.fromRGB(150, 180, 250), 3, Enum.Font.GothamMedium)
	local rebirthLabel = addLabel(
		panel,
		"Rebirth",
		"Rebirth 0 · Multi x1.0",
		16,
		Color3.fromRGB(200, 150, 250),
		4,
		Enum.Font.GothamMedium
	)
	local petLabel =
		addLabel(panel, "Pet", "Mascota: ninguna [M]", 15, Color3.fromRGB(240, 160, 220), 5, Enum.Font.GothamMedium)
	local pickaxeLabel = addLabel(
		panel,
		"Pickaxe",
		"Pico: madera · daño 1 [P]",
		15,
		Color3.fromRGB(120, 225, 215),
		6,
		Enum.Font.GothamMedium
	)
	local streakLabel = addLabel(
		panel,
		"Streak",
		"Racha: 0 días · récord 0 [R]",
		15,
		Color3.fromRGB(255, 200, 80),
		7,
		Enum.Font.GothamMedium
	)
	local eventLabel =
		addLabel(panel, "Event", "Evento: ninguno [T]", 15, Color3.fromRGB(255, 140, 140), 8, Enum.Font.GothamMedium)
	local weeklyLabel = addLabel(
		panel,
		"Weekly",
		"Semanal: 0/3 listas [Y]",
		15,
		Color3.fromRGB(190, 160, 255),
		9,
		Enum.Font.GothamMedium
	)

	local hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -14)
	hint.Size = UDim2.fromOffset(780, 38)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.GothamMedium
	hint.Text =
		"Clic/tap sobre el mineral: picar · Verde: vender · Azul/B: tienda · P: picos · M: mascotas · H: huevos\nK: misiones · Y: semanal · R: racha · T: evento · L: logros · Z: atajos · Compuertas: cruza caminando si están desbloqueadas"
	hint.TextColor3 = Color3.fromRGB(235, 235, 235)
	hint.TextSize = 14
	hint.TextStrokeTransparency = 0.6
	hint.Parent = screenGui

	local toast = Instance.new("TextLabel")
	toast.Name = "Toast"
	toast.AnchorPoint = Vector2.new(0.5, 1)
	toast.Position = UDim2.new(0.5, 0, 1, -48)
	toast.Size = UDim2.fromOffset(680, 30)
	toast.BackgroundTransparency = 1
	toast.Font = Enum.Font.GothamBold
	toast.Text = ""
	toast.TextColor3 = Color3.fromRGB(255, 255, 255)
	toast.TextSize = 19
	toast.TextStrokeTransparency = 0.35
	toast.Parent = screenGui

	local toastToken = 0
	local function showToast(message: string)
		toastToken += 1
		local token = toastToken
		toast.Text = message
		toast.TextTransparency = 0

		local tween = TweenService:Create(
			toast,
			TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ TextTransparency = 1 }
		)
		task.delay(1.6, function()
			if token == toastToken then
				tween:Play()
			end
		end)
	end

	local function render(payload: Types.StatePayload)
		cashLabel.Text = `Cash: ${payload.cash}`
		oreLabel.Text = `Mineral: {payload.ore}/{payload.capacity}`
		levelLabel.Text = `Mochila Nv.{payload.level} · mejora: ${Economy.upgradeCost(payload.level, Config.Economy)}`
		rebirthLabel.Text = `Rebirth {payload.rebirths} · Multi x{string.format("%.2f", payload.multiplier)}`

		local equipped = Pets.find(payload.equippedPet, Config.Pets)
		if equipped then
			local level = Pets.levelFor(equipped.Id, payload.petLevels)
			local multiplier =
				Pets.multiplierFor(equipped.Id, Config.Pets, payload.petLevels, Config.PetFusion.BonusPerLevel)
			petLabel.Text = `Mascota: {equipped.Name} Lv.{level} x{string.format("%.2f", multiplier)}`
		else
			petLabel.Text = "Mascota: ninguna [M]"
		end
		streakLabel.Text = `Racha: {payload.login.streak} días · récord {payload.login.best} [R]`
		eventLabel.Text = `Evento: {payload.event.Name} [T]`

		local equippedPickaxe = Pickaxes.equipped(payload.equippedPickaxe, payload.ownedPickaxes, Config.Pickaxes)
		pickaxeLabel.Text = `Pico: {equippedPickaxe.Name} · daño {equippedPickaxe.Damage} [P]`

		local weeklyMissions =
			Weeklies.missionsForWeek(Config.Weekly.Missions, Config.Weekly.Count, payload.weekly.week)
		local weeklyDone = 0
		for _, mission in weeklyMissions do
			if table.find(payload.weekly.claimed, mission.Id) then
				weeklyDone += 1
			end
		end
		weeklyLabel.Text = `Semanal: {weeklyDone}/{#weeklyMissions} listas [Y]`

		if payload.message and #payload.message > 0 then
			showToast(payload.message)
		end
	end

	local stateChanged = Remotes.waitForEvent("StateChanged")
	stateChanged.OnClientEvent:Connect(render)

	local readyEvent = Remotes.waitForEvent("Ready")
	readyEvent:FireServer()

	log:debug("HUD listo")
end

return HudController
