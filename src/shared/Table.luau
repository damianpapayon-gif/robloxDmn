--!strict
-- Utilidades de tablas. Puras (sin APIs de Roblox) y testeables con Lune.

local Table = {}

--- Congela recursivamente una tabla (y sus sub-tablas).
function Table.deepFreeze<T>(target: T): T
	if type(target) ~= "table" then
		return target
	end
	if table.isfrozen(target :: any) then
		return target
	end
	for _, value in target :: any do
		if type(value) == "table" then
			Table.deepFreeze(value)
		end
	end
	return table.freeze(target :: any) :: any
end

--- Copia recursivamente una tabla (sin compartir referencias).
function Table.deepCopy<T>(target: T): T
	if type(target) ~= "table" then
		return target
	end
	local copy = {}
	for key, value in target :: any do
		copy[key] = Table.deepCopy(value)
	end
	return copy :: any
end

--- Devuelve el número de claves de una tabla (no usa # para diccionarios).
function Table.count(target: { [any]: any }): number
	local total = 0
	for _ in target do
		total += 1
	end
	return total
end

return Table
