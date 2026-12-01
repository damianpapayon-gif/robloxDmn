--!strict
-- Reglas puras de misiones diarias (sin APIs de Roblox, testeable con Lune).

export type Mission = {
	Id: string,
	Name: string,
	Description: string,
	Stat: string,
	Goal: number,
	Reward: number,
}

export type Progress = {
	day: number,
	mined: number,
	sold: number,
	earned: number,
	rebirths: number,
	zones: number,
	claimed: { string },
}

local SECONDS_PER_DAY = 86400

local Dailies = {}

--- Día UTC a partir de un timestamp (os.time()).
function Dailies.today(timestamp: number): number
	return math.floor(timestamp / SECONDS_PER_DAY)
end

--- Progreso vacío para un día concreto.
function Dailies.fresh(day: number): Progress
	return {
		day = day,
		mined = 0,
		sold = 0,
		earned = 0,
		rebirths = 0,
		zones = 0,
		claimed = {},
	}
end

--- Devuelve el progreso del día; si es de otro día, empieza de cero.
function Dailies.ensureFresh(progress: Progress, day: number): Progress
	if progress.day ~= day then
		return Dailies.fresh(day)
	end
	return progress
end

--- Selecciona las misiones del día de forma determinista (mismo día = mismas misiones).
function Dailies.missionsForDay(pool: { Mission }, count: number, day: number): { Mission }
	local size = #pool
	local total = math.min(count, size)
	local result: { Mission } = {}
	if size == 0 or total <= 0 then
		return result
	end

	local used: { [number]: boolean } = {}
	local cursor = day % size

	for _ = 1, total do
		local step = 0
		while used[(cursor + step) % size + 1] and step < size do
			step += 1
		end

		local index = (cursor + step) % size + 1
		used[index] = true
		table.insert(result, pool[index])
		cursor = (index + 2) % size
	end

	return result
end

--- Valor actual de la estadística que mide una misión.
function Dailies.valueOf(mission: Mission, progress: Progress): number
	if mission.Stat == "mined" then
		return progress.mined
	elseif mission.Stat == "sold" then
		return progress.sold
	elseif mission.Stat == "earned" then
		return progress.earned
	elseif mission.Stat == "rebirths" then
		return progress.rebirths
	elseif mission.Stat == "zones" then
		return progress.zones
	end
	return 0
end

function Dailies.isComplete(mission: Mission, progress: Progress): boolean
	return Dailies.valueOf(mission, progress) >= mission.Goal
end

return Dailies
