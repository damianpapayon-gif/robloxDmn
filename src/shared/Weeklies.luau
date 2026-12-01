--!strict
-- Reglas puras de misiones semanales (sin APIs de Roblox, testeable con Lune).
-- La semana empieza el lunes a las 00:00 UTC.

export type Mission = {
	Id: string,
	Name: string,
	Description: string,
	Stat: string,
	Goal: number,
	Reward: number,
}

export type Progress = {
	week: number,
	mined: number,
	sold: number,
	earned: number,
	rebirths: number,
	zones: number,
	claimed: { string },
}

local SECONDS_PER_WEEK = 604800
-- El epoch (jueves) se desplaza 3 días para que la semana empiece en lunes.
local WEEK_OFFSET = 259200

local Weeklies = {}

--- Semana UTC (lunes 00:00) a partir de un timestamp (os.time()).
function Weeklies.currentWeek(timestamp: number): number
	return math.floor((timestamp + WEEK_OFFSET) / SECONDS_PER_WEEK)
end

--- Segundos que quedan de la semana UTC actual.
function Weeklies.secondsLeft(timestamp: number): number
	return SECONDS_PER_WEEK - ((timestamp + WEEK_OFFSET) % SECONDS_PER_WEEK)
end

--- Progreso vacío para una semana concreta.
function Weeklies.fresh(week: number): Progress
	return {
		week = week,
		mined = 0,
		sold = 0,
		earned = 0,
		rebirths = 0,
		zones = 0,
		claimed = {},
	}
end

--- Devuelve el progreso de la semana; si es de otra, empieza de cero.
function Weeklies.ensureFresh(progress: Progress, week: number): Progress
	if progress.week ~= week then
		return Weeklies.fresh(week)
	end
	return progress
end

--- Selecciona las misiones de la semana de forma determinista.
function Weeklies.missionsForWeek(pool: { Mission }, count: number, week: number): { Mission }
	local size = #pool
	local total = math.min(count, size)
	local result: { Mission } = {}
	if size == 0 or total <= 0 then
		return result
	end

	local used: { [number]: boolean } = {}
	local cursor = week % size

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
function Weeklies.valueOf(mission: Mission, progress: Progress): number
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

function Weeklies.isComplete(mission: Mission, progress: Progress): boolean
	return Weeklies.valueOf(mission, progress) >= mission.Goal
end

return Weeklies
