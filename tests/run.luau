--!strict
-- Runner de tests fuera de Roblox con Lune.
-- Ejecutar:  lune run tests/run

local Config = require("../src/shared/Config")
local Table = require("../src/shared/Table")

local passed = 0
local failed = 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print(`  ok   {name}`)
	else
		failed += 1
		print(`  FAIL {name}\n       {tostring(err)}`)
	end
end

print("Tests")

test("Config tiene nombre y versión", function()
	assert(type(Config.Game.Name) == "string" and #Config.Game.Name > 0)
	assert(type(Config.Game.Version) == "string")
end)

test("Config tiene valores de jugador válidos", function()
	assert(Config.Player.WalkSpeed > 0)
	assert(Config.Player.JumpPower > 0)
	assert(Config.Player.RespawnDelay >= 0)
end)

test("Config está congelado", function()
	assert(table.isfrozen(Config))
end)

test("deepFreeze congela recursivamente", function()
	local data = Table.deepFreeze({ nested = { value = 1 } })
	assert(table.isfrozen(data))
	assert(table.isfrozen(data.nested))
end)

test("deepCopy no comparte referencias", function()
	local original = { nested = { value = 1 } }
	local copy = Table.deepCopy(original)
	copy.nested.value = 2
	assert(original.nested.value == 1)
	assert(copy.nested.value == 2)
end)

test("count cuenta claves de diccionarios", function()
	assert(Table.count({ a = 1, b = 2, c = 3 }) == 3)
	assert(Table.count({}) == 0)
end)

print(`\n{passed} pasaron, {failed} fallaron`)
if failed > 0 then
	error(`{failed} test(s) fallaron`)
end
