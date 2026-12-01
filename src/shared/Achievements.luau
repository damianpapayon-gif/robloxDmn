--!strict
-- Reglas puras de logros (sin APIs de Roblox, testeable con Lune).

export type Def = {
	Id: string,
	Name: string,
	Description: string,
	Stat: string,
	Goal: number,
	Reward: number,
}

export type Stats = {
	totalMined: number,
	totalSold: number,
	totalEarned: number,
	rebirths: number,
	ownedPets: { string },
	unlockedZones: { number },
}

local Achievements = {}

--- Valor actual de la estadística que mide un logro.
function Achievements.value(def: Def, stats: Stats): number
	if def.Stat == "totalMined" then
		return stats.totalMined
	elseif def.Stat == "totalSold" then
		return stats.totalSold
	elseif def.Stat == "totalEarned" then
		return stats.totalEarned
	elseif def.Stat == "zones" then
		return #stats.unlockedZones
	elseif def.Stat == "pets" then
		return #stats.ownedPets
	elseif def.Stat == "rebirths" then
		return stats.rebirths
	end
	return 0
end

function Achievements.isClaimed(id: string, claimed: { string }): boolean
	return table.find(claimed, id) ~= nil
end

--- Logros completados que aún no se han reclamado.
function Achievements.newlyCompleted(defs: { Def }, claimed: { string }, stats: Stats): { Def }
	local result: { Def } = {}
	for _, def in defs do
		if not Achievements.isClaimed(def.Id, claimed) and Achievements.value(def, stats) >= def.Goal then
			table.insert(result, def)
		end
	end
	return result
end

return Achievements
