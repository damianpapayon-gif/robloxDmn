--!strict
-- Datos persistentes del jugador y su saneado.
-- Puro (sin APIs de Roblox) para poder testearlo con Lune.

export type PlayerData = {
	cash: number,
	level: number,
	totalMined: number,
	totalSold: number,
}

local PlayerData = {}

--- Datos iniciales de una partida nueva.
function PlayerData.defaults(): PlayerData
	return {
		cash = 0,
		level = 1,
		totalMined = 0,
		totalSold = 0,
	}
end

local function sanitizeNumber(value: any, fallback: number, minimum: number): number
	local number = tonumber(value)
	if number == nil or number ~= number then -- nil o NaN
		return fallback
	end
	return math.max(math.floor(number), minimum)
end

--- Corrige datos corruptos o de versiones antiguas antes de usarlos.
function PlayerData.sanitize(raw: any): PlayerData
	local defaults = PlayerData.defaults()
	local data: any = raw

	local cash = sanitizeNumber(data.cash, defaults.cash, 0)
	local level = sanitizeNumber(data.level, defaults.level, 1)
	return {
		cash = cash,
		level = level,
		totalMined = sanitizeNumber(data.totalMined, defaults.totalMined, 0),
		totalSold = sanitizeNumber(data.totalSold, defaults.totalSold, 0),
	}
end

return PlayerData
