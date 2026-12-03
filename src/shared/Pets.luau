--!strict
-- Reglas puras de mascotas (sin APIs de Roblox, testeable con Lune).

export type PetDef = {
	Id: string,
	Name: string,
	Rarity: string,
	Multiplier: number,
	Cost: number,
	EventId: string?,
}

export type PetLevels = { [string]: number }

local Pets = {}

--- Busca una mascota por id; nil si no existe.
function Pets.find(id: string, pets: { PetDef }): PetDef?
	for _, pet in pets do
		if pet.Id == id then
			return pet
		end
	end
	return nil
end

--- Indica si el jugador tiene esa mascota.
function Pets.isOwned(id: string, owned: { string }): boolean
	return table.find(owned, id) ~= nil
end

--- Nivel de fusión de una mascota (1 si no hay datos).
function Pets.levelFor(id: string, levels: PetLevels?): number
	local level = if levels then levels[id] else nil
	if type(level) == "number" and level >= 1 then
		return math.floor(level)
	end
	return 1
end

--- Multiplicador de venta efectivo: base de la mascota + bonus por nivel de fusión.
--- Sin niveles ni bonus devuelve el multiplicador base (comportamiento antiguo).
function Pets.multiplierFor(id: string, pets: { PetDef }, levels: PetLevels?, bonusPerLevel: number?): number
	local pet = Pets.find(id, pets)
	if not pet then
		return 1
	end

	local level = Pets.levelFor(id, levels)
	local bonus = bonusPerLevel or 0
	return pet.Multiplier * (1 + bonus * (level - 1))
end

return Pets
