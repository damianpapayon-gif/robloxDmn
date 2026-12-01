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

export type RebirthRules = {
	BaseRequirement: number,
	RequirementMultiplier: number,
	MultiplierPerRebirth: number,
}

local Economy = {}

--- Capacidad de la mochila según el nivel.
function Economy.capacityForLevel(level: number, rules: Rules): number
	return rules.StartingCapacity + (math.max(level, 1) - 1) * rules.Upgrade.CapacityPerLevel
end

--- Dinero que se obtiene al vender `ore` unidades a `valuePerOre`.
function Economy.sellValue(ore: number, valuePerOre: number): number
	if ore <= 0 or valuePerOre <= 0 then
		return 0
	end
	return math.floor(ore * valuePerOre)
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

--- Multiplicador de venta según los rebirths acumulados.
function Economy.rebirthMultiplier(rebirths: number, rules: RebirthRules): number
	return 1 + math.max(rebirths, 0) * rules.MultiplierPerRebirth
end

--- Cash necesario para el siguiente rebirth.
function Economy.rebirthRequirement(rebirths: number, rules: RebirthRules): number
	return math.floor(rules.BaseRequirement * rules.RequirementMultiplier ^ math.max(rebirths, 0))
end

return Economy
