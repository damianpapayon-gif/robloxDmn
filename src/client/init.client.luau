--!strict
-- Punto de entrada del cliente (StarterPlayerScripts).
--
-- Patrón: cada controlador vive en src/client/controllers/<Nombre>.luau,
-- expone un campo `name` y una función `start()`. Se registran aquí.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared:WaitForChild("Logger"))
local Config = require(Shared:WaitForChild("Config"))

local log = Logger.new("Client")

local HudController = require(script.controllers.HudController)
local ShopController = require(script.controllers.ShopController)
local ShortcutController = require(script.controllers.ShortcutController)
local PickaxeController = require(script.controllers.PickaxeController)
local PetController = require(script.controllers.PetController)
local AchievementController = require(script.controllers.AchievementController)
local DailyController = require(script.controllers.DailyController)
local StreakController = require(script.controllers.StreakController)
local EventController = require(script.controllers.EventController)
local WeeklyController = require(script.controllers.WeeklyController)
local EggController = require(script.controllers.EggController)

local controllers: { { name: string, start: () -> () } } = {
	HudController,
	ShopController,
	ShortcutController,
	PickaxeController,
	PetController,
	AchievementController,
	DailyController,
	StreakController,
	EventController,
	WeeklyController,
	EggController,
}

local function start()
	local player = Players.LocalPlayer
	log:info(`Cliente listo para {player.Name} ({Config.Game.Name} v{Config.Game.Version})`)

	for _, controller in controllers do
		controller.start()
		log:debug(`Controlador iniciado: {controller.name}`)
	end
end

start()
