--!strict
-- Reglas puras de los eventos temporales (sin APIs de Roblox, testeable con Lune).
-- El evento del día es determinista: todos los servidores ven el mismo.

export type Event = {
	Id: string,
	Name: string,
	Description: string,
	Kind: string,
	Multiplier: number,
	PetId: string?,
}

export type Pet = {
	Id: string,
	Name: string,
	Rarity: string,
	Multiplier: number,
	Cost: number,
	EventId: string?,
}

local SECONDS_PER_DAY = 86400

local Events = {}

--- Evento que toca para un día concreto (rota de forma determinista).
function Events.forDay(pool: { Event }, day: number): Event?
	local size = #pool
	if size == 0 then
		return nil
	end
	local index = ((day % size) + size) % size + 1
	return pool[index]
end

--- Multiplicador que aplica el evento a una acción ("sell", "ore"...).
function Events.bonusMultiplier(event: Event?, kind: string): number
	if event and event.Kind == kind and event.Multiplier > 1 then
		return event.Multiplier
	end
	return 1
end

--- ¿Está disponible esta mascota con el evento activo?
function Events.petAvailable(pet: Pet, event: Event?): boolean
	if pet.EventId == nil then
		return true
	end
	return event ~= nil and event.Id == pet.EventId
end

--- Segundos que quedan del día UTC actual (para la cuenta atrás del panel).
function Events.secondsLeft(timestamp: number): number
	return SECONDS_PER_DAY - (timestamp % SECONDS_PER_DAY)
end

return Events
