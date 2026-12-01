--!strict
-- Runner de tests fuera de Roblox con Lune.
-- Ejecutar:  lune run tests/run

local Achievements = require("../src/shared/Achievements")
local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local Pets = require("../src/shared/Pets")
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

test("Config define zonas jugables", function()
	assert(#Config.Zones >= 1)
	assert(Config.Zones[1].UnlockCost == 0)

	local previousValue = 0
	for index, zone in Config.Zones do
		assert(type(zone.Name) == "string" and #zone.Name > 0, `zona {index} sin nombre`)
		assert(zone.OreValue > previousValue, `zona {index} debe valer más que la anterior`)
		assert(zone.UnlockCost >= 0)
		previousValue = zone.OreValue
	end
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

test("sellValue multiplica y redondea", function()
	assert(Economy.sellValue(0, 5) == 0)
	assert(Economy.sellValue(-5, 5) == 0)
	assert(Economy.sellValue(3, 5) == 15)
	assert(Economy.sellValue(3, 7.5) == 22)
	assert(Economy.sellValue(5, 0) == 0)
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

test("rebirthMultiplier crece con cada rebirth", function()
	assert(Economy.rebirthMultiplier(0, Config.Rebirth) == 1)
	assert(Economy.rebirthMultiplier(1, Config.Rebirth) == 1 + Config.Rebirth.MultiplierPerRebirth)
	assert(Economy.rebirthMultiplier(4, Config.Rebirth) > Economy.rebirthMultiplier(2, Config.Rebirth))
end)

test("rebirthRequirement escala por rebirth", function()
	assert(Economy.rebirthRequirement(0, Config.Rebirth) == Config.Rebirth.BaseRequirement)
	assert(Economy.rebirthRequirement(1, Config.Rebirth) > Economy.rebirthRequirement(0, Config.Rebirth))
end)

test("Config define mascotas válidas", function()
	assert(#Config.Pets >= 3)

	local seen: { [string]: boolean } = {}
	for _, pet in Config.Pets do
		assert(type(pet.Id) == "string" and #pet.Id > 0)
		assert(not seen[pet.Id], `id de mascota repetido: {pet.Id}`)
		seen[pet.Id] = true
		assert(type(pet.Name) == "string" and #pet.Name > 0)
		assert(type(pet.Rarity) == "string" and #pet.Rarity > 0)
		assert(pet.Multiplier >= 1)
		assert(pet.Cost > 0)
	end
end)

test("Pets.find encuentra por id", function()
	local pet = Pets.find("dog", Config.Pets)
	assert(pet ~= nil and pet.Name == "Perro")
	assert(Pets.find("no-existe", Config.Pets) == nil)
end)

test("Pets.multiplierFor vale 1 sin mascota", function()
	assert(Pets.multiplierFor("", Config.Pets) == 1)
	assert(Pets.multiplierFor("no-existe", Config.Pets) == 1)
	assert(Pets.multiplierFor("dog", Config.Pets) == 1.25)
end)

test("Pets.isOwned busca en la lista", function()
	assert(Pets.isOwned("dog", { "dog", "cat" }))
	assert(not Pets.isOwned("phoenix", { "dog" }))
end)

test("Config define logros válidos", function()
	assert(#Config.Achievements >= 3)

	local validStats: { [string]: boolean } = {
		totalMined = true,
		totalSold = true,
		totalEarned = true,
		zones = true,
		pets = true,
		rebirths = true,
	}

	local seen: { [string]: boolean } = {}
	for _, def in Config.Achievements do
		assert(type(def.Id) == "string" and #def.Id > 0)
		assert(not seen[def.Id], `logro repetido: {def.Id}`)
		seen[def.Id] = true
		assert(type(def.Name) == "string" and #def.Name > 0)
		assert(type(def.Description) == "string" and #def.Description > 0)
		assert(def.Goal > 0)
		assert(def.Reward > 0)
		assert(validStats[def.Stat], `estadística desconocida: {def.Stat}`)
	end
end)

test("Achievements.value lee cada estadística", function()
	local stats = {
		totalMined = 10,
		totalSold = 20,
		totalEarned = 30,
		rebirths = 2,
		ownedPets = { "dog" },
		unlockedZones = { 1, 2, 3 },
	}

	assert(
		Achievements.value({ Id = "a", Name = "", Description = "", Stat = "totalMined", Goal = 1, Reward = 1 }, stats)
			== 10
	)
	assert(
		Achievements.value({ Id = "a", Name = "", Description = "", Stat = "totalSold", Goal = 1, Reward = 1 }, stats)
			== 20
	)
	assert(
		Achievements.value({ Id = "a", Name = "", Description = "", Stat = "totalEarned", Goal = 1, Reward = 1 }, stats)
			== 30
	)
	assert(
		Achievements.value({ Id = "a", Name = "", Description = "", Stat = "rebirths", Goal = 1, Reward = 1 }, stats)
			== 2
	)
	assert(
		Achievements.value({ Id = "a", Name = "", Description = "", Stat = "zones", Goal = 1, Reward = 1 }, stats) == 3
	)
	assert(
		Achievements.value({ Id = "a", Name = "", Description = "", Stat = "pets", Goal = 1, Reward = 1 }, stats) == 1
	)
end)

test("Achievements.newlyCompleted filtra reclamados y pendientes", function()
	local defs = {
		{ Id = "a", Name = "A", Description = "A", Stat = "totalMined", Goal = 5, Reward = 1 },
		{ Id = "b", Name = "B", Description = "B", Stat = "totalMined", Goal = 50, Reward = 1 },
		{ Id = "c", Name = "C", Description = "C", Stat = "rebirths", Goal = 1, Reward = 1 },
	}
	local stats = {
		totalMined = 10,
		totalSold = 0,
		totalEarned = 0,
		rebirths = 0,
		ownedPets = {},
		unlockedZones = { 1 },
	}

	assert(#Achievements.newlyCompleted(defs, { "a" }, stats) == 0)

	local pending = Achievements.newlyCompleted(defs, {}, stats)
	assert(#pending == 1)
	assert(pending[1].Id == "a")
end)

test("Config define efectos y sonidos", function()
	assert(type(Config.Fx.Enabled) == "boolean")
	for name, soundId in Config.Fx.Sounds do
		assert(type(soundId) == "string" and #soundId > 0, `sonido {name} vacío`)
	end
end)

test("Config define tienda con valores válidos", function()
	local speed = Config.Shop.Speed
	local auto = Config.Shop.AutoMine
	assert(speed.BaseCost > 0 and speed.CostMultiplier > 1)
	assert(speed.SpeedPerLevel > 0 and speed.MaxLevel > 0)
	assert(auto.BaseCost > 0 and auto.CostMultiplier > 1)
	assert(auto.OrePerTick >= 1 and auto.IntervalSeconds > 0 and auto.MaxLevel > 0)
end)

test("unitCost coincide con upgradeCost de la mochila", function()
	local upgrade = Config.Economy.Upgrade
	for level = 1, 5 do
		assert(
			Economy.unitCost(upgrade.BaseCost, upgrade.CostMultiplier, level)
				== Economy.upgradeCost(level, Config.Economy)
		)
	end
end)

test("unitCost cobra el coste base en el primer nivel", function()
	assert(Economy.unitCost(1000, 2.2, 0) == 1000)
	assert(Economy.unitCost(1000, 2.2, 1) == 1000)
	assert(Economy.unitCost(1000, 2.2, 2) == 2200)
end)

test("speedForLevel suma velocidad por nivel", function()
	local rules = Config.Shop.Speed
	assert(Economy.speedForLevel(16, 0, rules) == 16)
	assert(Economy.speedForLevel(16, 3, rules) == 16 + 3 * rules.SpeedPerLevel)
	assert(Economy.speedForLevel(16, -2, rules) == 16)
end)

test("autoMineAmount escala y se apaga en nivel 0", function()
	local rules = Config.Shop.AutoMine
	assert(Economy.autoMineAmount(0, rules) == 0)
	assert(Economy.autoMineAmount(1, rules) == rules.OrePerTick)
	assert(Economy.autoMineAmount(4, rules) == 4 * rules.OrePerTick)
end)

test("isMaxLevel respeta el límite", function()
	assert(Economy.isMaxLevel(0, 0) == false)
	assert(Economy.isMaxLevel(9, 10) == false)
	assert(Economy.isMaxLevel(10, 10) == true)
end)

test("PlayerData.defaults crea una partida nueva válida", function()
	local data = PlayerData.defaults()
	assert(data.cash == Config.Economy.StartingCash)
	assert(data.level == 1)
	assert(data.rebirths == 0)
	assert(data.speedLevel == 0)
	assert(data.autoMineLevel == 0)
	assert(#data.ownedPets == 0)
	assert(data.equippedPet == "")
	assert(#data.achievements == 0)
	assert(data.totalEarned == 0)
	assert(data.unlockedZones[1] == 1)
	assert(#data.unlockedZones == 1)
	assert(data.totalMined == 0)
	assert(data.totalSold == 0)
end)

test("PlayerData.sanitize corrige datos corruptos", function()
	local data = PlayerData.sanitize({
		cash = -50,
		level = 0,
		totalMined = "12",
		totalSold = nil,
	}, #Config.Zones)
	assert(data.cash == 0)
	assert(data.level == 1)
	assert(data.totalMined == 12)
	assert(data.totalSold == 0)
end)

test("PlayerData.sanitize redondea decimales y NaN", function()
	local data = PlayerData.sanitize({ cash = 10.9, level = 2.4, totalMined = 0 / 0 }, #Config.Zones)
	assert(data.cash == 10)
	assert(data.level == 2)
	assert(data.totalMined == 0)
end)

test("PlayerData.sanitize limpia niveles de tienda", function()
	local data = PlayerData.sanitize({ speedLevel = -3, autoMineLevel = 4.8 }, #Config.Zones)
	assert(data.speedLevel == 0)
	assert(data.autoMineLevel == 4)
end)

test("PlayerData.sanitize filtra mascotas inválidas", function()
	local petIds = { "dog", "cat" }
	local data = PlayerData.sanitize({
		ownedPets = { "dog", "dog", "phoenix", 5, "cat" },
		equippedPet = "phoenix",
	}, #Config.Zones, petIds)
	assert(#data.ownedPets == 2)
	assert(data.ownedPets[1] == "dog")
	assert(data.ownedPets[2] == "cat")
	assert(data.equippedPet == "")
end)

test("PlayerData.sanitize conserva la mascota equipada válida", function()
	local data = PlayerData.sanitize({
		ownedPets = { "cat", "dog" },
		equippedPet = "dog",
	}, #Config.Zones, { "dog", "cat" })
	assert(data.equippedPet == "dog")
end)

test("PlayerData.sanitize filtra logros inválidos", function()
	local data = PlayerData.sanitize({
		achievements = { "a", "a", "z", 3 },
	}, #Config.Zones, nil, { "a", "b" })
	assert(#data.achievements == 1)
	assert(data.achievements[1] == "a")
end)

test("PlayerData.sanitize limpia totalEarned", function()
	local data = PlayerData.sanitize({ totalEarned = -5 }, #Config.Zones)
	assert(data.totalEarned == 0)
end)

test("PlayerData.sanitize limpia zonas inválidas", function()
	local data = PlayerData.sanitize({
		unlockedZones = { 1, 2, 2, 99, 0, -3, "3", 4.7 },
	}, 4)
	assert(#data.unlockedZones == 3)
	assert(data.unlockedZones[1] == 1)
	assert(data.unlockedZones[2] == 2)
	assert(data.unlockedZones[3] == 3)
end)

test("PlayerData.sanitize garantiza la zona 1", function()
	local data = PlayerData.sanitize({ unlockedZones = {} }, 4)
	assert(#data.unlockedZones == 1)
	assert(data.unlockedZones[1] == 1)
end)

print(`\n{passed} pasaron, {failed} fallaron`)
if failed > 0 then
	error(`{failed} test(s) fallaron`)
end
