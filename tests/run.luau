--!strict
-- Runner de tests fuera de Roblox con Lune.
-- Ejecutar:  lune run tests/run

local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local PlayerData = require("../src/shared/PlayerData")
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

test("sellValue respeta el valor por mineral", function()
	assert(Economy.sellValue(0, Config.Economy) == 0)
	assert(Economy.sellValue(-5, Config.Economy) == 0)
	assert(Economy.sellValue(3, Config.Economy) == 3 * Config.Economy.OreValue)
end)

test("capacityForLevel crece con el nivel", function()
	assert(Economy.capacityForLevel(1, Config.Economy) == Config.Economy.StartingCapacity)
	local level3 = Config.Economy.StartingCapacity + 2 * Config.Economy.Upgrade.CapacityPerLevel
	assert(Economy.capacityForLevel(3, Config.Economy) == level3)
end)

test("upgradeCost parte de la base y aumenta", function()
	local first = Economy.upgradeCost(1, Config.Economy)
	local second = Economy.upgradeCost(2, Config.Economy)
	assert(first == Config.Economy.Upgrade.BaseCost)
	assert(second > first)
	assert(first == math.floor(first))
end)

test("remainingSpace nunca es negativo", function()
	assert(Economy.remainingSpace(5, 10) == 5)
	assert(Economy.remainingSpace(10, 10) == 0)
	assert(Economy.remainingSpace(15, 10) == 0)
end)

test("PlayerData.defaults crea una partida nueva válida", function()
	local data = PlayerData.defaults()
	assert(data.cash == Config.Economy.StartingCash)
	assert(data.level == 1)
	assert(data.totalMined == 0)
	assert(data.totalSold == 0)
end)

test("PlayerData.sanitize corrige datos corruptos", function()
	local data = PlayerData.sanitize({
		cash = -50,
		level = 0,
		totalMined = "12",
		totalSold = nil,
	})
	assert(data.cash == 0)
	assert(data.level == 1)
	assert(data.totalMined == 12)
	assert(data.totalSold == 0)
end)

test("PlayerData.sanitize redondea decimales y NaN", function()
	local data = PlayerData.sanitize({ cash = 10.9, level = 2.4, totalMined = 0 / 0 })
	assert(data.cash == 10)
	assert(data.level == 2)
	assert(data.totalMined == 0)
end)

print(`\n{passed} pasaron, {failed} fallaron`)
if failed > 0 then
	error(`{failed} test(s) fallaron`)
end
