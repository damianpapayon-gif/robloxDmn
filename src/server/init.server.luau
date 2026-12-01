--!strict
-- Punto de entrada del servidor.
--
-- Patrón: cada servicio vive en src/server/services/<Nombre>.luau,
-- expone un campo `name` y una función `start()`. Aquí se registran
-- explícitamente (sin magia de carpetas) para mantener los tipos claros.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared:WaitForChild("Logger"))
local Config = require(Shared:WaitForChild("Config"))

local FxService = require(script.services.FxService)
local PlayerService = require(script.services.PlayerService)
local DataService = require(script.services.DataService)
local EconomyService = require(script.services.EconomyService)
local WorldService = require(script.services.WorldService)

local log = Logger.new("Server")

local services: { { name: string, start: () -> () } } = {
	FxService,
	DataService,
	PlayerService,
	EconomyService,
	WorldService,
}

local function start()
	log:info(`Iniciando {Config.Game.Name} v{Config.Game.Version}`)
	for _, service in services do
		service.start()
		log:debug(`Servicio iniciado: {service.name}`)
	end
	log:info("Servidor listo")
end

start()
