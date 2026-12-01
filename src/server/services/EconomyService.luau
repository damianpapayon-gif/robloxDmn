--!strict
-- Economía autoritativa: cash, mineral por zona, mejoras, desbloqueo de zonas y rebirth.
-- cash/level/rebirths/zonas viven en los datos persistentes (DataService);
-- el mineral es solo de la sesión actual.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Logger = require(Shared:WaitForChild("Logger"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local DataService = require(script.Parent.DataService)

local log = Logger.new("EconomyService")

local EconomyService = {
	name = "EconomyService",
}

--- Mineral en la mochila, desglosado por zona: oreByZone[player][zoneIndex] = cantidad
local oreByZone: { [Player]: { [number]: number } } = {}
local lastAction: { [Player]: number } = {}
local lastReady: { [Player]: number } = {}

local stateChanged: RemoteEvent? = nil

local function totalOre(player: Player): number
	local zones = oreByZone[player]
	if not zones then
		return 0
	end

	local total = 0
	for _, amount in zones do
		total += amount
	end
	return total
end

local function pushState(player: Player, message: string?)
	local data = DataService.getData(player)
	if not data or not stateChanged then
		return
	end

	local payload: Types.StatePayload = {
		cash = data.cash,
		ore = totalOre(player),
		capacity = Economy.capacityForLevel(data.level, Config.Economy),
		level = data.level,
		rebirths = data.rebirths,
		multiplier = Economy.rebirthMultiplier(data.rebirths, Config.Rebirth),
		message = message,
	}
	stateChanged:FireClient(player, payload)
end

local function isRateLimited(player: Player): boolean
	local now = os.clock()
	local previous = lastAction[player]
	if previous and now - previous < 0.1 then
		return true
	end
	lastAction[player] = now
	return false
end

local function isZoneUnlocked(data: { unlockedZones: { number } }, zoneIndex: number): boolean
	return table.find(data.unlockedZones, zoneIndex) ~= nil
end

--- Añade mineral de una zona a la mochila.
function EconomyService.addOre(player: Player, zoneIndex: number, amount: number): boolean
	local data = DataService.getData(player)
	if not data or amount <= 0 or isRateLimited(player) then
		return false
	end
	if not isZoneUnlocked(data, zoneIndex) then
		return false
	end

	local capacity = Economy.capacityForLevel(data.level, Config.Economy)
	local ore = totalOre(player)
	if Economy.remainingSpace(ore, capacity) <= 0 then
		pushState(player, "Mochila llena: vende en el pad verde")
		return false
	end

	local zones = oreByZone[player]
	if not zones then
		zones = {}
		oreByZone[player] = zones
	end

	zones[zoneIndex] = (zones[zoneIndex] or 0) + amount
	data.totalMined += amount
	pushState(player, `+{amount} mineral`)
	return true
end

--- Vende todo el mineral (cada zona a su valor, con multiplicador de rebirth).
function EconomyService.sell(player: Player): number
	local data = DataService.getData(player)
	if not data or isRateLimited(player) then
		return 0
	end

	local zones = oreByZone[player]
	if not zones or totalOre(player) <= 0 then
		pushState(player, "No llevas mineral: mina primero")
		return 0
	end

	local multiplier = Economy.rebirthMultiplier(data.rebirths, Config.Rebirth)
	local earned = 0
	local sold = 0

	for zoneIndex, amount in zones do
		local zone = Config.Zones[zoneIndex]
		if zone and amount > 0 then
			earned += Economy.sellValue(amount, zone.OreValue * multiplier)
			sold += amount
		end
	end

	oreByZone[player] = {}
	data.cash += earned
	data.totalSold += sold
	pushState(player, `Vendiste {sold} mineral -> +${earned}`)
	return earned
end

--- Compra la siguiente mejora de mochila.
function EconomyService.upgrade(player: Player): boolean
	local data = DataService.getData(player)
	if not data or isRateLimited(player) then
		return false
	end

	local cost = Economy.upgradeCost(data.level, Config.Economy)
	if data.cash < cost then
		pushState(player, `Te faltan ${cost - data.cash} para la mejora`)
		return false
	end

	data.cash -= cost
	data.level += 1
	local capacity = Economy.capacityForLevel(data.level, Config.Economy)
	pushState(player, `Mochila nivel {data.level}: capacidad {capacity}`)
	return true
end

--- Entra en una zona; si está bloqueada intenta comprarla.
--- Devuelve true si el jugador puede estar en la zona (y hay que teletransportarlo).
function EconomyService.enterZone(player: Player, zoneIndex: number): boolean
	local data = DataService.getData(player)
	local zone = Config.Zones[zoneIndex]
	if not data or not zone or isRateLimited(player) then
		return false
	end

	if isZoneUnlocked(data, zoneIndex) then
		return true
	end

	if data.cash < zone.UnlockCost then
		pushState(player, `Necesitas ${zone.UnlockCost - data.cash} para desbloquear {zone.Name}`)
		return false
	end

	data.cash -= zone.UnlockCost
	table.insert(data.unlockedZones, zoneIndex)
	table.sort(data.unlockedZones)
	pushState(player, `Zona {zone.Name} desbloqueada`)
	return true
end

--- Reinicia cash y mochila a cambio de un multiplicador permanente.
function EconomyService.rebirth(player: Player): boolean
	local data = DataService.getData(player)
	if not data or isRateLimited(player) then
		return false
	end

	local requirement = Economy.rebirthRequirement(data.rebirths, Config.Rebirth)
	if data.cash < requirement then
		pushState(player, `Necesitas ${requirement - data.cash} más para renacer`)
		return false
	end

	data.cash = 0
	data.level = 1
	data.rebirths += 1
	oreByZone[player] = {}

	local multiplier = Economy.rebirthMultiplier(data.rebirths, Config.Rebirth)
	pushState(player, `¡Rebirth {data.rebirths}! Multiplicador x{multiplier}`)
	return true
end

function EconomyService.start()
	local readyEvent = Remotes.getOrCreateEvent("Ready")
	stateChanged = Remotes.getOrCreateEvent("StateChanged")

	readyEvent.OnServerEvent:Connect(function(player)
		local now = os.clock()
		local previous = lastReady[player]
		if previous and now - previous < 0.5 then
			return
		end
		lastReady[player] = now
		pushState(player, nil)
	end)

	DataService.onLoaded(function(player)
		oreByZone[player] = {}
		pushState(player, "¡Bienvenido! Mina con E y vende en el pad verde")
	end)

	Players.PlayerRemoving:Connect(function(player)
		oreByZone[player] = nil
		lastAction[player] = nil
		lastReady[player] = nil
	end)

	log:info(`Economía lista con {#Config.Zones} zonas`)
end

return EconomyService
