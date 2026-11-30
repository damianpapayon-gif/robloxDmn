--!strict
-- Servicio de jugadores: conexión/desconexión y ajustes básicos del personaje.
-- Sirve como plantilla para el resto de servicios del servidor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared:WaitForChild("Logger"))
local Config = require(Shared:WaitForChild("Config"))

local log = Logger.new("PlayerService")

local PlayerService = {
	name = "PlayerService",
}

local function applyCharacterSettings(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	humanoid.WalkSpeed = Config.Player.WalkSpeed
	humanoid.JumpPower = Config.Player.JumpPower
	humanoid.UseJumpPower = true
end

local function onPlayerAdded(player: Player)
	log:info(`{player.Name} entró al servidor`)

	if player.Character then
		applyCharacterSettings(player.Character)
	end
	player.CharacterAdded:Connect(applyCharacterSettings)

	log:debug(`Jugadores conectados: {#Players:GetPlayers()}`)
end

local function onPlayerRemoving(player: Player)
	log:info(`{player.Name} salió del servidor`)
end

function PlayerService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	-- Por si el servicio se inicia con jugadores ya dentro (ej. recarga en Studio).
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return PlayerService
