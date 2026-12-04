--!strict
-- Datos persistentes del jugador y su saneado.
-- Puro (sin APIs de Roblox) para poder testearlo con Lune.

export type DailyProgress = {
	day: number,
	mined: number,
	sold: number,
	earned: number,
	rebirths: number,
	zones: number,
	claimed: { string },
}

export type LoginStreak = {
	streak: number,
	lastDay: number,
	best: number,
}

export type WeeklyProgress = {
	week: number,
	mined: number,
	sold: number,
	earned: number,
	rebirths: number,
	zones: number,
	claimed: { string },
}

export type PlayerData = {
	cash: number,
	level: number,
	rebirths: number,
	speedLevel: number,
	autoMineLevel: number,
	ownedPets: { string },
	equippedPet: string,
	ownedPickaxes: { string },
	equippedPickaxe: string,
	petLevels: { [string]: number },
	petCopies: { [string]: number },
	achievements: { string },
	daily: DailyProgress,
	weekly: WeeklyProgress,
	login: LoginStreak,
	unlockedZones: { number },
	totalMined: number,
	totalSold: number,
	totalEarned: number,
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
		ownedPickaxes = {},
		equippedPickaxe = "",
		petLevels = {},
		petCopies = {},
		achievements = {},
		daily = {
			day = 0,
			mined = 0,
			sold = 0,
			earned = 0,
			rebirths = 0,
			zones = 0,
			claimed = {},
		},
		login = {
			streak = 0,
			lastDay = 0,
			best = 0,
		},
		weekly = {
			week = 0,
			mined = 0,
			sold = 0,
			earned = 0,
			rebirths = 0,
			zones = 0,
			claimed = {},
		},
		unlockedZones = { 1 },
		totalMined = 0,
		totalSold = 0,
		totalEarned = 0,
	}
end

local function sanitizeNumber(value: any, fallback: number, minimum: number): number
	local number = tonumber(value)
	if number == nil or number ~= number then -- nil o NaN
		return fallback
	end
	return math.max(math.floor(number), minimum)
end

local function sanitizeIds(raw: any, validIds: { string }?): { string }
	local valid: { [string]: boolean } = {}
	if validIds then
		for _, id in validIds do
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

--- Niveles de fusión: solo mascotas poseídas, entre 1 y el máximo.
local function sanitizePetLevels(raw: any, owned: { string }, maxLevel: number): { [string]: number }
	local data: any = if type(raw) == "table" then raw else {}
	local cap = math.max(math.floor(maxLevel), 1)
	local result: { [string]: number } = {}

	for _, id in owned do
		result[id] = math.clamp(sanitizeNumber(data[id], 1, 1), 1, cap)
	end

	return result
end

--- Copias totales por mascota: al menos 1 si la posees.
local function sanitizePetCopies(raw: any, owned: { string }): { [string]: number }
	local data: any = if type(raw) == "table" then raw else {}
	local result: { [string]: number } = {}

	for _, id in owned do
		result[id] = sanitizeNumber(data[id], 1, 1)
	end

	return result
end

local function sanitizeDaily(raw: any, missionIds: { string }?): DailyProgress
	local data: any = if type(raw) == "table" then raw else {}

	return {
		day = sanitizeNumber(data.day, 0, 0),
		mined = sanitizeNumber(data.mined, 0, 0),
		sold = sanitizeNumber(data.sold, 0, 0),
		earned = sanitizeNumber(data.earned, 0, 0),
		rebirths = sanitizeNumber(data.rebirths, 0, 0),
		zones = sanitizeNumber(data.zones, 0, 0),
		claimed = sanitizeIds(data.claimed, missionIds),
	}
end

local function sanitizeWeekly(raw: any, missionIds: { string }?): WeeklyProgress
	local data: any = if type(raw) == "table" then raw else {}

	return {
		week = sanitizeNumber(data.week, 0, 0),
		mined = sanitizeNumber(data.mined, 0, 0),
		sold = sanitizeNumber(data.sold, 0, 0),
		earned = sanitizeNumber(data.earned, 0, 0),
		rebirths = sanitizeNumber(data.rebirths, 0, 0),
		zones = sanitizeNumber(data.zones, 0, 0),
		claimed = sanitizeIds(data.claimed, missionIds),
	}
end

local function sanitizeLogin(raw: any): LoginStreak
	local data: any = if type(raw) == "table" then raw else {}
	local streak = sanitizeNumber(data.streak, 0, 0)
	local best = math.max(sanitizeNumber(data.best, 0, 0), streak)

	return {
		streak = streak,
		lastDay = sanitizeNumber(data.lastDay, 0, 0),
		best = best,
	}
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
--- Los ids filtran valores que ya no existen en la configuración.
function PlayerData.sanitize(
	raw: any,
	zoneCount: number,
	petIds: { string }?,
	achievementIds: { string }?,
	dailyMissionIds: { string }?,
	weeklyMissionIds: { string }?,
	fusionMaxLevel: number?,
	pickaxeIds: { string }?
): PlayerData
	local defaults = PlayerData.defaults()
	local data: any = if type(raw) == "table" then raw else {}
	local ownedPets = sanitizeIds(data.ownedPets, petIds)
	local maxPetLevel = fusionMaxLevel or 1
	local ownedPickaxes = sanitizeIds(data.ownedPickaxes, pickaxeIds)
	local equippedPickaxe = ""
	if type(data.equippedPickaxe) == "string" and table.find(ownedPickaxes, data.equippedPickaxe) then
		equippedPickaxe = data.equippedPickaxe
	end

	return {
		cash = sanitizeNumber(data.cash, defaults.cash, 0),
		level = sanitizeNumber(data.level, defaults.level, 1),
		rebirths = sanitizeNumber(data.rebirths, defaults.rebirths, 0),
		speedLevel = sanitizeNumber(data.speedLevel, defaults.speedLevel, 0),
		autoMineLevel = sanitizeNumber(data.autoMineLevel, defaults.autoMineLevel, 0),
		ownedPets = ownedPets,
		equippedPet = sanitizeEquipped(data.equippedPet, ownedPets),
		ownedPickaxes = ownedPickaxes,
		equippedPickaxe = equippedPickaxe,
		petLevels = sanitizePetLevels(data.petLevels, ownedPets, maxPetLevel),
		petCopies = sanitizePetCopies(data.petCopies, ownedPets),
		achievements = sanitizeIds(data.achievements, achievementIds),
		daily = sanitizeDaily(data.daily, dailyMissionIds),
		weekly = sanitizeWeekly(data.weekly, weeklyMissionIds),
		login = sanitizeLogin(data.login),
		unlockedZones = sanitizeZones(data.unlockedZones, zoneCount),
		totalMined = sanitizeNumber(data.totalMined, defaults.totalMined, 0),
		totalSold = sanitizeNumber(data.totalSold, defaults.totalSold, 0),
		totalEarned = sanitizeNumber(data.totalEarned, defaults.totalEarned, 0),
	}
end

return PlayerData
