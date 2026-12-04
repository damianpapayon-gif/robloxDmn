--!strict
-- Persistencia de datos con ProfileStore (sesión bloqueada, autoguardado,
-- reintentos). En Studio usa ProfileStore.Mock por defecto para no tocar
-- datos reales (Config.Data.UseMockInStudio).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local ProfileStore = require(ServerScriptService.Packages.ProfileStore)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))
local PlayerData = require(Shared:WaitForChild("PlayerData"))

local log = Logger.new("DataService")

local DataService = {
	name = "DataService",
}

-- ProfileStore no publica tipos Luau; usamos any en esta frontera.
type Profile = any

local petIds: { string } = {}
for _, pet in Config.Pets do
	table.insert(petIds, pet.Id)
end

local achievementIds: { string } = {}
for _, achievement in Config.Achievements do
	table.insert(achievementIds, achievement.Id)
end

local dailyMissionIds: { string } = {}
for _, mission in Config.Daily.Missions do
	table.insert(dailyMissionIds, mission.Id)
end

local weeklyMissionIds: { string } = {}
for _, mission in Config.Weekly.Missions do
	table.insert(weeklyMissionIds, mission.Id)
end

local pickaxeIds: { string } = { Config.Pickaxes.Default.Id }
for _, zonePickaxes in Config.Pickaxes.Zones do
	for _, pickaxe in zonePickaxes do
		table.insert(pickaxeIds, pickaxe.Id)
	end
end

local liveStore = ProfileStore.New(Config.Data.StoreName, PlayerData.defaults())
local useMock = RunService:IsStudio() and Config.Data.UseMockInStudio
local store = if useMock then liveStore.Mock else liveStore
if useMock then
	log:info("Studio: usando ProfileStore.Mock (los datos no salen de este servidor)")
end

local profiles: { [Player]: Profile } = {}
local profileLoaded = Instance.new("BindableEvent")

--- Devuelve la tabla de datos viva del jugador (o nil si aún no cargó).
function DataService.getData(player: Player): PlayerData.PlayerData?
	local profile = profiles[player]
	if not profile then
		return nil
	end
	return profile.Data :: PlayerData.PlayerData
end

--- Se dispara (player) cuando los datos de un jugador terminan de cargar.
function DataService.onLoaded(callback: (Player) -> ()): RBXScriptConnection
	return profileLoaded.Event:Connect(callback)
end

local function loadProfile(player: Player)
	if profiles[player] then
		return
	end

	local profile = store:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player:IsDescendantOf(Players) == false
		end,
	})

	if profile == nil then
		player:Kick("No se pudieron cargar tus datos. Vuelve a entrar en unos segundos.")
		return
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	profile.Data = PlayerData.sanitize(
		profile.Data,
		#Config.Zones,
		petIds,
		achievementIds,
		dailyMissionIds,
		weeklyMissionIds,
		Config.PetFusion.MaxLevel,
		pickaxeIds
	)

	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick("Tu partida se abrió en otro servidor. Vuelve a entrar.")
	end)

	if player:IsDescendantOf(Players) == false then
		profile:EndSession()
		return
	end

	profiles[player] = profile
	log:info(`Datos cargados para {player.Name}`)
	profileLoaded:Fire(player)
end

local function saveAndRelease(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	profiles[player] = nil
	profile:EndSession()
	log:debug(`Datos guardados para {player.Name}`)
end

function DataService.start()
	Players.PlayerAdded:Connect(loadProfile)
	Players.PlayerRemoving:Connect(saveAndRelease)

	-- Por si el servicio arranca con jugadores ya dentro.
	for _, player in Players:GetPlayers() do
		task.spawn(loadProfile, player)
	end
end

return DataService
