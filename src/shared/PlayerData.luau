--!strict
-- Datos persistentes del jugador y su saneado.
-- Puro (sin APIs de Roblox) para poder testearlo con Lune.

export type PlayerData = {
	cash: number,
	level: number,
	rebirths: number,
	speedLevel: number,
	autoMineLevel: number,
	ownedPets: { string },
	equippedPet: string,
	unlockedZones: { number },
	totalMined: number,
	totalSold: number,
}

local PlayerData = {}

--- Datos iniciales de una partida nueva.
function PlayerData.defaults(): PlayerData
	return {
		cash = 0,
		level = 1,
		rebirths = 0,
		speedLevel = 0,
		autoMineLevel = 0,
		ownedPets = {},
		equippedPet = "",
		unlockedZones = { 1 },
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

local function sanitizeOwnedPets(raw: any, petIds: { string }?): { string }
	local valid: { [string]: boolean } = {}
	if petIds then
		for _, id in petIds do
			valid[id] = true
		end
	end

	local seen: { [string]: boolean } = {}
	local result: { string } = {}

	if type(raw) == "table" then
		for _, value in raw do
			if type(value) == "string" and valid[value] and not seen[value] then
				seen[value] = true
				table.insert(result, value)
			end
		end
	end

	return result
end

local function sanitizeEquipped(raw: any, owned: { string }): string
	if type(raw) == "string" and table.find(owned, raw) then
		return raw
	end
	return ""
end

local function sanitizeZones(raw: any, zoneCount: number): { number }
	local seen: { [number]: boolean } = { [1] = true }
	local result: { number } = { 1 }

	if type(raw) == "table" then
		for _, value in raw do
			local index = tonumber(value)
			if index and index == math.floor(index) and index >= 1 and index <= zoneCount and not seen[index] then
				seen[index] = true
				table.insert(result, index)
			end
		end
	end

	table.sort(result)
	return result
end

--- Corrige datos corruptos o de versiones antiguas antes de usarlos.
--- `petIds` filtra mascotas que ya no existen en la configuración.
function PlayerData.sanitize(raw: any, zoneCount: number, petIds: { string }?): PlayerData
	local defaults = PlayerData.defaults()
	local data: any = raw
	local ownedPets = sanitizeOwnedPets(data.ownedPets, petIds)

	return {
		cash = sanitizeNumber(data.cash, defaults.cash, 0),
		level = sanitizeNumber(data.level, defaults.level, 1),
		rebirths = sanitizeNumber(data.rebirths, defaults.rebirths, 0),
		speedLevel = sanitizeNumber(data.speedLevel, defaults.speedLevel, 0),
		autoMineLevel = sanitizeNumber(data.autoMineLevel, defaults.autoMineLevel, 0),
		ownedPets = ownedPets,
		equippedPet = sanitizeEquipped(data.equippedPet, ownedPets),
		unlockedZones = sanitizeZones(data.unlockedZones, zoneCount),
		totalMined = sanitizeNumber(data.totalMined, defaults.totalMined, 0),
		totalSold = sanitizeNumber(data.totalSold, defaults.totalSold, 0),
	}
end

return PlayerData
