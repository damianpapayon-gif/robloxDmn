--!strict
-- Reglas puras de picos (sin APIs de Roblox, testeable con Lune).
-- El pico por defecto siempre está disponible; los demás se compran en la
-- tienda de picos y solo se pueden usar si están en `owned`.

export type PickaxeDef = {
	Id: string,
	Name: string,
	ZoneIndex: number,
	Tier: number,
	Cost: number,
	Damage: number,
	Cooldown: number,
}

export type PickaxeConfig = {
	Default: PickaxeDef,
	Zones: { { PickaxeDef } },
}

local Pickaxes = {}

--- Busca un pico por id; nil si no existe.
function Pickaxes.find(id: string, config: PickaxeConfig): PickaxeDef?
	if id == config.Default.Id then
		return config.Default
	end

	for _, zonePickaxes in config.Zones do
		for _, pickaxe in zonePickaxes do
			if pickaxe.Id == id then
				return pickaxe
			end
		end
	end
	return nil
end

--- Lista los picos de una zona (vacía si la zona no existe).
function Pickaxes.forZone(zoneIndex: number, config: PickaxeConfig): { PickaxeDef }
	return config.Zones[zoneIndex] or {}
end

--- Todos los ids válidos, incluido el pico por defecto.
function Pickaxes.allIds(config: PickaxeConfig): { string }
	local ids: { string } = { config.Default.Id }
	for _, zonePickaxes in config.Zones do
		for _, pickaxe in zonePickaxes do
			table.insert(ids, pickaxe.Id)
		end
	end
	return ids
end

--- Indica si el jugador puede usar ese pico. El de madera siempre cuenta.
function Pickaxes.isOwned(id: string, owned: { string }, config: PickaxeConfig): boolean
	if id == config.Default.Id then
		return true
	end
	return table.find(owned, id) ~= nil
end

--- Pico realmente equipado: si el guardado no es válido, usa el de madera.
function Pickaxes.equipped(id: string, owned: { string }, config: PickaxeConfig): PickaxeDef
	if id ~= "" then
		local pickaxe = Pickaxes.find(id, config)
		if pickaxe and Pickaxes.isOwned(pickaxe.Id, owned, config) then
			return pickaxe
		end
	end
	return config.Default
end

--- Daño por golpe del pico equipado.
function Pickaxes.damageFor(id: string, owned: { string }, config: PickaxeConfig): number
	return Pickaxes.equipped(id, owned, config).Damage
end

--- Segundos mínimos entre dos golpes con el pico equipado.
function Pickaxes.cooldownFor(id: string, owned: { string }, config: PickaxeConfig): number
	return Pickaxes.equipped(id, owned, config).Cooldown
end

--- Golpes necesarios para romper un mineral con ese daño.
function Pickaxes.hitsToBreak(damage: number, health: number): number
	if damage <= 0 then
		return math.huge
	end
	return math.max(math.ceil(health / damage), 1)
end

return Pickaxes
