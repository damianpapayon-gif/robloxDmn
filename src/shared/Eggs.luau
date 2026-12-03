--!strict
-- Reglas puras de huevos de mascotas (sin APIs de Roblox, testeable con Lune).
-- La tirada real usa math.random en el servidor; aquí solo se resuelve el peso.

export type Drop = {
	PetId: string,
	Weight: number,
}

export type Egg = {
	Id: string,
	Name: string,
	Description: string,
	Cost: number,
	Drops: { Drop },
}

local Eggs = {}

--- Busca un huevo por id; nil si no existe.
function Eggs.find(id: string, eggs: { Egg }): Egg?
	for _, egg in eggs do
		if egg.Id == id then
			return egg
		end
	end
	return nil
end

--- Peso total de las recompensas de un huevo.
function Eggs.totalWeight(drops: { Drop }): number
	local total = 0
	for _, drop in drops do
		if drop.Weight > 0 then
			total += drop.Weight
		end
	end
	return total
end

--- Probabilidad (0-1) de una recompensa dentro de su huevo.
function Eggs.chance(drop: Drop, drops: { Drop }): number
	local total = Eggs.totalWeight(drops)
	if total <= 0 or drop.Weight <= 0 then
		return 0
	end
	return drop.Weight / total
end

--- Resuelve la tirada: `roll` debe ir de 0 al peso total del huevo.
function Eggs.pick(drops: { Drop }, roll: number): string?
	local total = Eggs.totalWeight(drops)
	if total <= 0 then
		return nil
	end

	local clamped = math.clamp(roll, 0, total - 0.000001)
	local cursor = 0
	for _, drop in drops do
		if drop.Weight > 0 then
			cursor += drop.Weight
			if clamped < cursor then
				return drop.PetId
			end
		end
	end

	return nil
end

return Eggs
