--!strict
-- Reglas de economía puras (sin APIs de Roblox, sin dependencias).
-- Reciben las reglas como parámetro para poder testearlas con Lune.

export type Rules = {
	OreValue: number,
	StartingCapacity: number,
	Upgrade: {
		BaseCost: number,
		CostMultiplier: number,
		CapacityPerLevel: number,
	},
}

local Economy = {}

--- Capacidad de la mochila según el nivel.
function Economy.capacityForLevel(level: number, rules: Rules): number
	return rules.StartingCapacity + (math.max(level, 1) - 1) * rules.Upgrade.CapacityPerLevel
end

--- Dinero que se obtiene al vender `ore` unidades.
function Economy.sellValue(ore: number, rules: Rules): number
	if ore <= 0 then
		return 0
	end
	return ore * rules.OreValue
end

--- Coste de la siguiente mejora de mochila.
function Economy.upgradeCost(level: number, rules: Rules): number
	local upgrade = rules.Upgrade
	return math.floor(upgrade.BaseCost * upgrade.CostMultiplier ^ math.max(level - 1, 0))
end

--- Cuánto mineral cabe todavía.
function Economy.remainingSpace(ore: number, capacity: number): number
	return math.max(capacity - ore, 0)
end

return Economy
