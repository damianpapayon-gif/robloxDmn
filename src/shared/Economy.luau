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

export type SpeedRules = {
	BaseCost: number,
	CostMultiplier: number,
	SpeedPerLevel: number,
	MaxLevel: number,
}

export type AutoMineRules = {
	BaseCost: number,
	CostMultiplier: number,
	OrePerTick: number,
	IntervalSeconds: number,
	MaxLevel: number,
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

--- Coste de una compra a partir del coste base y su multiplicador.
--- `currentLevel` 0 o 1 pagan el coste base.
function Economy.unitCost(baseCost: number, costMultiplier: number, currentLevel: number): number
	return math.floor(baseCost * costMultiplier ^ math.max(currentLevel - 1, 0))
end

--- Coste de la siguiente mejora de mochila.
function Economy.upgradeCost(level: number, rules: Rules): number
	return Economy.unitCost(rules.Upgrade.BaseCost, rules.Upgrade.CostMultiplier, level)
end

--- Indica si una mejora ya está al máximo (0 = sin límite).
function Economy.isMaxLevel(level: number, maxLevel: number): boolean
	return maxLevel > 0 and level >= maxLevel
end

--- Velocidad de caminado con la mejora de velocidad aplicada.
function Economy.speedForLevel(baseSpeed: number, level: number, rules: SpeedRules): number
	return baseSpeed + math.max(level, 0) * rules.SpeedPerLevel
end

--- Mineral que produce el auto-minado en cada tick (0 si está apagado).
function Economy.autoMineAmount(level: number, rules: AutoMineRules): number
	if level <= 0 then
		return 0
	end
	return math.floor(level * rules.OrePerTick)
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
