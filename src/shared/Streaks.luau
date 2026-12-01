--!strict
-- Reglas puras de la racha de conexión (sin APIs de Roblox, testeable con Lune).
-- El día se cuenta en UTC y se calcula fuera (Dailies.today(os.time())).

export type Login = {
	streak: number,
	lastDay: number,
	best: number,
}

export type Result = {
	login: Login,
	counted: boolean,
	reward: number,
	rewardIndex: number,
}

local Streaks = {}

--- Recompensa que toca para una racha concreta (cicla cada `#rewards` días).
function Streaks.rewardFor(streak: number, rewards: { number }): (number, number)
	local size = #rewards
	if size == 0 or streak <= 0 then
		return 0, 0
	end
	local index = ((streak - 1) % size) + 1
	return rewards[index], index
end

--- Avanza la racha al entrar hoy. Si ya entró hoy (o el día guardado es
--- futuro), no cuenta ni paga recompensa.
function Streaks.advance(login: Login, today: number, rewards: { number }): Result
	local streak = math.max(login.streak, 0)
	local lastDay = math.max(login.lastDay, 0)
	local best = math.max(login.best, streak)

	if lastDay >= today then
		return {
			login = { streak = streak, lastDay = lastDay, best = best },
			counted = false,
			reward = 0,
			rewardIndex = 0,
		}
	end

	if lastDay == today - 1 and streak > 0 then
		streak += 1
	else
		streak = 1
	end

	local reward, index = Streaks.rewardFor(streak, rewards)
	best = math.max(best, streak)

	return {
		login = { streak = streak, lastDay = today, best = best },
		counted = true,
		reward = reward,
		rewardIndex = index,
	}
end

return Streaks
