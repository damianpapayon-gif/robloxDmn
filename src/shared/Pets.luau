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

--- Multiplicador de venta de la mascota equipada (1 si no hay ninguna).
function Pets.multiplierFor(id: string, pets: { PetDef }): number
	local pet = Pets.find(id, pets)
	if pet then
		return pet.Multiplier
	end
	return 1
end

return Pets
