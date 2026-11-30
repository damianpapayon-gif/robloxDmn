--!strict
-- Economía autoritativa: cash, mineral y mejoras.
-- cash/level viven en los datos persistentes (DataService);
-- el mineral es solo de la sesión actual.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local DataService = require(script.Parent.DataService)

local EconomyService = {
	name = "EconomyService",
}

local oreAmounts: { [Player]: number } = {}
local lastAction: { [Player]: number } = {}
local lastReady: { [Player]: number } = {}

local stateChanged: RemoteEvent? = nil

local function pushState(player: Player, message: string?)
	local data = DataService.getData(player)
	if not data or not stateChanged then
		return
	end

	local payload: Types.StatePayload = {
		cash = data.cash,
		ore = oreAmounts[player] or 0,
		capacity = Economy.capacityForLevel(data.level, Config.Economy),
		level = data.level,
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

--- Añade mineral a la mochila. Devuelve false si no se pudo (llena o spam).
function EconomyService.addOre(player: Player, amount: number): boolean
	local data = DataService.getData(player)
	if not data or amount <= 0 or isRateLimited(player) then
		return false
	end

	local ore = oreAmounts[player] or 0
	local capacity = Economy.capacityForLevel(data.level, Config.Economy)
	if Economy.remainingSpace(ore, capacity) <= 0 then
		pushState(player, "Mochila llena: vende en el pad verde")
		return false
	end

	ore = math.min(ore + amount, capacity)
	oreAmounts[player] = ore
	data.totalMined += amount
	pushState(player, `+{amount} mineral`)
	return true
end

--- Vende todo el mineral. Devuelve el dinero ganado.
function EconomyService.sell(player: Player): number
	local data = DataService.getData(player)
	if not data or isRateLimited(player) then
		return 0
	end

	local ore = oreAmounts[player] or 0
	if ore <= 0 then
		pushState(player, "No llevas mineral: mina primero")
		return 0
	end

	local earned = Economy.sellValue(ore, Config.Economy)
	data.cash += earned
	data.totalSold += ore
	oreAmounts[player] = 0
	pushState(player, `Vendiste {ore} mineral -> +${earned}`)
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
		pushState(player, `Te faltan {cost - data.cash} para la mejora`)
		return false
	end

	data.cash -= cost
	data.level += 1
	local capacity = Economy.capacityForLevel(data.level, Config.Economy)
	pushState(player, `Mochila nivel {data.level}: capacidad {capacity}`)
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
		oreAmounts[player] = 0
		pushState(player, "¡Bienvenido! Mina con E y vende en el pad verde")
	end)

	Players.PlayerRemoving:Connect(function(player)
		oreAmounts[player] = nil
		lastAction[player] = nil
		lastReady[player] = nil
	end)
end

return EconomyService
