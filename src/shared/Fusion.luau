--!strict
-- Reglas puras de fusión de mascotas (sin APIs de Roblox, testeable con Lune).
--
-- `copies` cuenta las copias totales que tienes de una mascota (la base incluida).
-- Para fusionar se necesitan `CopiesRequired` copias: se gastan `CopiesRequired - 1`
-- repetidas y la copia base sube un nivel (se conserva).

export type Rule = {
	CopiesRequired: number,
	MaxLevel: number,
	BonusPerLevel: number,
}

export type Result = {
	level: number,
	copies: number,
}

local Fusion = {}

--- Copias que faltan para la siguiente fusión (0 si ya se puede).
function Fusion.copiesNeeded(copies: number, rule: Rule): number
	return math.max(rule.CopiesRequired - copies, 0)
end

--- ¿Se puede fusionar esta mascota ahora?
function Fusion.canFuse(owned: boolean, level: number, copies: number, rule: Rule): boolean
	return owned and rule.CopiesRequired >= 2 and level < rule.MaxLevel and copies >= rule.CopiesRequired
end

--- Resultado de fusionar: nivel y copias restantes; nil si no se puede.
function Fusion.result(level: number, copies: number, rule: Rule): Result?
	if not Fusion.canFuse(true, level, copies, rule) then
		return nil
	end

	return {
		level = level + 1,
		copies = copies - (rule.CopiesRequired - 1),
	}
end

--- Multiplicador de una mascota para un nivel concreto (limitado al máximo).
function Fusion.multiplier(baseMultiplier: number, level: number, rule: Rule): number
	local maxLevel = math.max(rule.MaxLevel, 1)
	local clamped = math.clamp(level, 1, maxLevel)
	return baseMultiplier * (1 + rule.BonusPerLevel * (clamped - 1))
end

return Fusion
