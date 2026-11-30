--!strict
-- Economía autoritativa: cash, mineral y mejoras.
-- El cliente NUNCA envía cantidades; solo pide "estoy listo" y recibe estado.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Logger = require(Shared:WaitForChild("Logger"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local log = Logger.new("EconomyService")

local EconomyService = {
	name = "EconomyService",
}

local states: { [Player]: Types.PlayerState } = {}
local lastAction: { [Player]: number } = {}
local lastReady: { [Player]: number } = {}

local stateChanged: RemoteEvent? = nil

local function pushState(player: Player, message: string?)
	local state = states[player]
	if not state or not stateChanged then
		return
	end

	local payload: Types.StatePayload = {
		cash = state.cash,
		ore = state.ore,
		capacity = Economy.capacityForLevel(state.level, Config.Economy),
		level = state.level,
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
	local state = states[player]
	if not state or amount <= 0 or isRateLimited(player) then
		return false
	end

	local capacity = Economy.capacityForLevel(state.level, Config.Economy)
	if Economy.remainingSpace(state.ore, capacity) <= 0 then
		pushState(player, "Mochila llena: vende en el pad verde")
		return false
	end

	state.ore = math.min(state.ore + amount, capacity)
	pushState(player, `+{amount} mineral`)
	return true
end

--- Vende todo el mineral. Devuelve el dinero ganado.
function EconomyService.sell(player: Player): number
	local state = states[player]
	if not state or isRateLimited(player) then
		return 0
	end

	if state.ore <= 0 then
		pushState(player, "No llevas mineral: mina primero")
		return 0
	end

	local sold = state.ore
	local earned = Economy.sellValue(sold, Config.Economy)
	state.ore = 0
	state.cash += earned
	pushState(player, `Vendiste {sold} mineral -> +${earned}`)
	return earned
end

--- Compra la siguiente mejora de mochila.
function EconomyService.upgrade(player: Player): boolean
	local state = states[player]
	if not state or isRateLimited(player) then
		return false
	end

	local cost = Economy.upgradeCost(state.level, Config.Economy)
	if state.cash < cost then
		pushState(player, `Te faltan ${cost - state.cash} para la mejora`)
		return false
	end

	state.cash -= cost
	state.level += 1
	local capacity = Economy.capacityForLevel(state.level, Config.Economy)
	pushState(player, `Mochila nivel {state.level}: capacidad {capacity}`)
	return true
end

function EconomyService.getState(player: Player): Types.PlayerState?
	return states[player]
end

local function createState(): Types.PlayerState
	return {
		cash = Config.Economy.StartingCash,
		ore = 0,
		level = 1,
	}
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

	Players.PlayerAdded:Connect(function(player)
		states[player] = createState()
		log:info(`Economía iniciada para {player.Name}`)
		pushState(player, nil)
	end)

	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		lastAction[player] = nil
		lastReady[player] = nil
	end)

	for _, player in Players:GetPlayers() do
		if not states[player] then
			states[player] = createState()
		end
	end
end

return EconomyService
