--!strict
-- Runner de tests fuera de Roblox con Lune.
-- Ejecutar:  lune run tests/run

local Achievements = require("../src/shared/Achievements")
local Config = require("../src/shared/Config")
local Dailies = require("../src/shared/Dailies")
local Economy = require("../src/shared/Economy")
local Eggs = require("../src/shared/Eggs")
local Events = require("../src/shared/Events")
local Fusion = require("../src/shared/Fusion")
local Pets = require("../src/shared/Pets")
local Pickaxes = require("../src/shared/Pickaxes")
local PlayerData = require("../src/shared/PlayerData")
local Streaks = require("../src/shared/Streaks")
local Table = require("../src/shared/Table")
local Weeklies = require("../src/shared/Weeklies")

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

test("Pets.multiplierFor aplica el nivel de fusión", function()
	assert(Pets.levelFor("dog", nil) == 1)
	assert(Pets.levelFor("dog", { dog = 2.9 }) == 2)
	assert(Pets.multiplierFor("dog", Config.Pets, { dog = 1 }, 0.25) == 1.25)
	assert(Pets.multiplierFor("dog", Config.Pets, { dog = 2 }, 0.25) == 1.5625)
	assert(Pets.multiplierFor("dog", Config.Pets, {}, 0.25) == 1.25)
	assert(Pets.multiplierFor("", Config.Pets, { dog = 2 }, 0.25) == 1)
end)

test("Config define huevos válidos", function()
	assert(#Config.Eggs >= 2)

	local seen: { [string]: boolean } = {}
	for _, egg in Config.Eggs do
		assert(type(egg.Id) == "string" and #egg.Id > 0)
		assert(not seen[egg.Id], `huevo repetido: {egg.Id}`)
		seen[egg.Id] = true
		assert(type(egg.Name) == "string" and #egg.Name > 0)
		assert(egg.Cost > 0)
		assert(#egg.Drops > 0, `huevo sin recompensas: {egg.Id}`)
		for _, drop in egg.Drops do
			assert(drop.Weight > 0, `peso inválido en {egg.Id}`)
			assert(Pets.find(drop.PetId, Config.Pets) ~= nil, `mascota inexistente en {egg.Id}: {drop.PetId}`)
		end
	end
end)

test("Eggs calcula pesos y probabilidades", function()
	local drops = { { PetId = "a", Weight = 1 }, { PetId = "b", Weight = 3 } }
	assert(Eggs.totalWeight(drops) == 4)
	assert(Eggs.chance(drops[1], drops) == 0.25)
	assert(Eggs.chance(drops[2], drops) == 0.75)
	assert(Eggs.totalWeight({}) == 0)
	assert(Eggs.chance({ PetId = "x", Weight = 1 }, {}) == 0)
end)

test("Eggs.pick respeta los límites de la tirada", function()
	local drops = { { PetId = "a", Weight = 1 }, { PetId = "b", Weight = 3 } }
	assert(Eggs.pick(drops, 0) == "a")
	assert(Eggs.pick(drops, 0.99) == "a")
	assert(Eggs.pick(drops, 1) == "b")
	assert(Eggs.pick(drops, 3.99) == "b")
	assert(Eggs.pick(drops, 4) == "b")
	assert(Eggs.pick({}, 0) == nil)
	assert(Eggs.pick({ { PetId = "a", Weight = 0 } }, 0) == nil)
end)

test("Config define reglas de fusión válidas", function()
	local rule = Config.PetFusion
	assert(rule.CopiesRequired >= 2)
	assert(rule.MaxLevel >= 2)
	assert(rule.BonusPerLevel > 0)
end)

test("Fusion calcula copias y resultado", function()
	local rule = { CopiesRequired = 3, MaxLevel = 3, BonusPerLevel = 0.25 }
	assert(Fusion.copiesNeeded(1, rule) == 2)
	assert(Fusion.copiesNeeded(3, rule) == 0)
	assert(Fusion.copiesNeeded(5, rule) == 0)
	assert(not Fusion.canFuse(false, 1, 3, rule))
	assert(not Fusion.canFuse(true, 1, 2, rule))
	assert(Fusion.canFuse(true, 1, 3, rule))
	assert(not Fusion.canFuse(true, 3, 9, rule))

	local result = Fusion.result(1, 3, rule)
	assert(result ~= nil)
	if result then
		assert(result.level == 2)
		assert(result.copies == 1)
	end
	assert(Fusion.result(3, 9, rule) == nil)
end)

test("Fusion.multiplier escala y respeta el máximo", function()
	local rule = { CopiesRequired = 3, MaxLevel = 3, BonusPerLevel = 0.25 }
	assert(Fusion.multiplier(2, 1, rule) == 2)
	assert(Fusion.multiplier(2, 2, rule) == 2.5)
	assert(Fusion.multiplier(2, 3, rule) == 3)
	assert(Fusion.multiplier(2, 99, rule) == 3)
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

test("Config define misiones diarias válidas", function()
	assert(Config.Daily.Count > 0)
	assert(#Config.Daily.Missions >= Config.Daily.Count)

	local validStats: { [string]: boolean } = {
		mined = true,
		sold = true,
		earned = true,
		rebirths = true,
		zones = true,
	}

	local seen: { [string]: boolean } = {}
	for _, mission in Config.Daily.Missions do
		assert(type(mission.Id) == "string" and #mission.Id > 0)
		assert(not seen[mission.Id], `misión repetida: {mission.Id}`)
		seen[mission.Id] = true
		assert(type(mission.Name) == "string" and #mission.Name > 0)
		assert(mission.Goal > 0)
		assert(mission.Reward > 0)
		assert(validStats[mission.Stat], `estadística desconocida: {mission.Stat}`)
	end
end)

test("Dailies.today agrupa por día UTC", function()
	assert(Dailies.today(0) == 0)
	assert(Dailies.today(86399) == 0)
	assert(Dailies.today(86400) == 1)
	assert(Dailies.today(86400 * 2 + 5) == 2)
end)

test("Dailies.ensureFresh reinicia al cambiar de día", function()
	local progress = Dailies.fresh(1)
	progress.mined = 10
	progress.claimed = { "a" }

	local same = Dailies.ensureFresh(progress, 1)
	assert(same.mined == 10)
	assert(#same.claimed == 1)

	local reset = Dailies.ensureFresh(progress, 2)
	assert(reset.day == 2)
	assert(reset.mined == 0)
	assert(#reset.claimed == 0)
end)

test("Dailies.missionsForDay es determinista y sin repetidos", function()
	local first = Dailies.missionsForDay(Config.Daily.Missions, Config.Daily.Count, 12345)
	local second = Dailies.missionsForDay(Config.Daily.Missions, Config.Daily.Count, 12345)
	assert(#first == Config.Daily.Count)

	local seen: { [string]: boolean } = {}
	for index, mission in first do
		assert(second[index].Id == mission.Id)
		assert(not seen[mission.Id], `misión duplicada en el día: {mission.Id}`)
		seen[mission.Id] = true
	end
end)

test("Dailies.missionsForDay limita al tamaño del pool", function()
	local missions = Dailies.missionsForDay(Config.Daily.Missions, 999, 7)
	assert(#missions == #Config.Daily.Missions)
end)

test("Dailies mide progreso y completado", function()
	local progress = Dailies.fresh(1)
	progress.mined = 30
	progress.sold = 10
	progress.earned = 500
	progress.rebirths = 1
	progress.zones = 2

	local mined: Dailies.Mission = { Id = "m", Name = "M", Description = "", Stat = "mined", Goal = 25, Reward = 1 }
	local sold: Dailies.Mission = { Id = "s", Name = "S", Description = "", Stat = "sold", Goal = 50, Reward = 1 }

	assert(Dailies.valueOf(mined, progress) == 30)
	assert(Dailies.isComplete(mined, progress))
	assert(Dailies.valueOf(sold, progress) == 10)
	assert(not Dailies.isComplete(sold, progress))
	assert(
		Dailies.valueOf({ Id = "x", Name = "X", Description = "", Stat = "otra", Goal = 1, Reward = 1 }, progress) == 0
	)
end)

test("Config define recompensas de racha válidas", function()
	assert(#Config.Streak.Rewards >= 3)
	for _, reward in Config.Streak.Rewards do
		assert(reward > 0)
	end
end)

test("Streaks.rewardFor cicla cada vuelta", function()
	local rewards = { 10, 20, 30 }
	assert(Streaks.rewardFor(0, rewards) == 0)
	local first, firstIndex = Streaks.rewardFor(1, rewards)
	assert(first == 10 and firstIndex == 1)
	local third, thirdIndex = Streaks.rewardFor(3, rewards)
	assert(third == 30 and thirdIndex == 3)
	local fourth, fourthIndex = Streaks.rewardFor(4, rewards)
	assert(fourth == 10 and fourthIndex == 1)
	assert(Streaks.rewardFor(5, {}) == 0)
end)

test("Streaks.advance empieza la racha el primer día", function()
	local result = Streaks.advance({ streak = 0, lastDay = 0, best = 0 }, 100, { 10, 20 })
	assert(result.counted)
	assert(result.login.streak == 1)
	assert(result.login.lastDay == 100)
	assert(result.login.best == 1)
	assert(result.reward == 10)
	assert(result.rewardIndex == 1)
end)

test("Streaks.advance suma un día consecutivo", function()
	local result = Streaks.advance({ streak = 3, lastDay = 99, best = 5 }, 100, { 10, 20, 30 })
	assert(result.counted)
	assert(result.login.streak == 4)
	assert(result.login.lastDay == 100)
	assert(result.login.best == 5)
	assert(result.reward == 10)
end)

test("Streaks.advance no cuenta dos veces el mismo día", function()
	local result = Streaks.advance({ streak = 4, lastDay = 100, best = 4 }, 100, { 10 })
	assert(not result.counted)
	assert(result.reward == 0)
	assert(result.login.streak == 4)
end)

test("Streaks.advance reinicia tras un día perdido", function()
	local result = Streaks.advance({ streak = 6, lastDay = 97, best = 6 }, 100, { 10, 20 })
	assert(result.counted)
	assert(result.login.streak == 1)
	assert(result.login.best == 6)
end)

test("Streaks.advance ignora días futuros", function()
	local result = Streaks.advance({ streak = 2, lastDay = 101, best = 2 }, 100, { 10 })
	assert(not result.counted)
	assert(result.login.lastDay == 101)
	assert(result.login.streak == 2)
end)

test("Config define eventos válidos", function()
	assert(#Config.Events >= 3)

	local validKinds: { [string]: boolean } = {
		sell = true,
		ore = true,
		pet = true,
		none = true,
	}

	local seen: { [string]: boolean } = {}
	for _, event in Config.Events do
		assert(type(event.Id) == "string" and #event.Id > 0)
		assert(not seen[event.Id], `evento repetido: {event.Id}`)
		seen[event.Id] = true
		assert(type(event.Name) == "string" and #event.Name > 0)
		assert(validKinds[event.Kind], `tipo de evento desconocido: {event.Kind}`)
		assert(event.Multiplier >= 1)
		if event.Kind == "pet" then
			local petId = event.PetId
			assert(petId ~= nil)
			if petId then
				local pet = Pets.find(petId, Config.Pets)
				assert(pet ~= nil, `mascota de evento inexistente: {petId}`)
				if pet then
					assert(pet.EventId == event.Id)
				end
			end
		end
	end
end)

test("Events.forDay rota de forma determinista", function()
	local first = Events.forDay(Config.Events, 42)
	local second = Events.forDay(Config.Events, 42)
	assert(first ~= nil and first.Id == second.Id)
	assert(Events.forDay({}, 1) == nil)
end)

test("Events.bonusMultiplier solo aplica a su tipo", function()
	local event: Events.Event = {
		Id = "e",
		Name = "E",
		Description = "",
		Kind = "sell",
		Multiplier = 2,
	}
	assert(Events.bonusMultiplier(event, "sell") == 2)
	assert(Events.bonusMultiplier(event, "ore") == 1)
	assert(Events.bonusMultiplier(nil, "sell") == 1)
end)

test("Events.petAvailable respeta la mascota limitada", function()
	local normal: Events.Pet = { Id = "dog", Name = "Perro", Rarity = "Común", Multiplier = 1.25, Cost = 1 }
	local limited: Events.Pet = {
		Id = "unicorn",
		Name = "Unicornio",
		Rarity = "Limitado",
		Multiplier = 2.5,
		Cost = 1,
		EventId = "unicorn_event",
	}
	local event: Events.Event = {
		Id = "unicorn_event",
		Name = "E",
		Description = "",
		Kind = "pet",
		Multiplier = 1,
		PetId = "unicorn",
	}
	local other: Events.Event = { Id = "otro", Name = "O", Description = "", Kind = "none", Multiplier = 1 }

	assert(Events.petAvailable(normal, nil))
	assert(Events.petAvailable(limited, event))
	assert(not Events.petAvailable(limited, nil))
	assert(not Events.petAvailable(limited, other))
end)

test("Events.secondsLeft cuenta hasta medianoche UTC", function()
	assert(Events.secondsLeft(0) == 86400)
	assert(Events.secondsLeft(86400 - 10) == 10)
	assert(Events.secondsLeft(86400 * 3 + 1) == 86399)
end)

test("Config define misiones semanales válidas", function()
	assert(Config.Weekly.Count > 0)
	assert(#Config.Weekly.Missions >= Config.Weekly.Count)

	local validStats: { [string]: boolean } = {
		mined = true,
		sold = true,
		earned = true,
		rebirths = true,
		zones = true,
	}

	local seen: { [string]: boolean } = {}
	for _, mission in Config.Weekly.Missions do
		assert(type(mission.Id) == "string" and #mission.Id > 0)
		assert(not seen[mission.Id], `misión semanal repetida: {mission.Id}`)
		seen[mission.Id] = true
		assert(type(mission.Name) == "string" and #mission.Name > 0)
		assert(mission.Goal > 0)
		assert(mission.Reward > 0)
		assert(validStats[mission.Stat], `estadística desconocida: {mission.Stat}`)
	end
end)

test("Weeklies.currentWeek empieza en lunes UTC", function()
	assert(Weeklies.currentWeek(0) == 0)
	assert(Weeklies.currentWeek(345599) == 0)
	assert(Weeklies.currentWeek(345600) == 1)
	assert(Weeklies.currentWeek(950400) == 2)
end)

test("Weeklies.secondsLeft cuenta hasta el lunes", function()
	assert(Weeklies.secondsLeft(345599) == 1)
	assert(Weeklies.secondsLeft(345600) == 604800)
	assert(Weeklies.secondsLeft(345600 + 3600) == 604800 - 3600)
end)

test("Weeklies.ensureFresh reinicia al cambiar de semana", function()
	local progress = Weeklies.fresh(1)
	progress.mined = 10
	progress.claimed = { "a" }

	local same = Weeklies.ensureFresh(progress, 1)
	assert(same.mined == 10)
	assert(#same.claimed == 1)

	local reset = Weeklies.ensureFresh(progress, 2)
	assert(reset.week == 2)
	assert(reset.mined == 0)
	assert(#reset.claimed == 0)
end)

test("Weeklies.missionsForWeek es determinista y sin repetidos", function()
	local first = Weeklies.missionsForWeek(Config.Weekly.Missions, Config.Weekly.Count, 500)
	local second = Weeklies.missionsForWeek(Config.Weekly.Missions, Config.Weekly.Count, 500)
	assert(#first == Config.Weekly.Count)

	local seen: { [string]: boolean } = {}
	for index, mission in first do
		assert(second[index].Id == mission.Id)
		assert(not seen[mission.Id], `misión duplicada en la semana: {mission.Id}`)
		seen[mission.Id] = true
	end
end)

test("Weeklies mide progreso y completado", function()
	local progress = Weeklies.fresh(1)
	progress.mined = 30
	progress.sold = 10
	progress.earned = 500
	progress.rebirths = 1
	progress.zones = 2

	local mined: Weeklies.Mission = { Id = "m", Name = "M", Description = "", Stat = "mined", Goal = 25, Reward = 1 }
	local sold: Weeklies.Mission = { Id = "s", Name = "S", Description = "", Stat = "sold", Goal = 50, Reward = 1 }

	assert(Weeklies.valueOf(mined, progress) == 30)
	assert(Weeklies.isComplete(mined, progress))
	assert(Weeklies.valueOf(sold, progress) == 10)
	assert(not Weeklies.isComplete(sold, progress))
	assert(
		Weeklies.valueOf({ Id = "x", Name = "X", Description = "", Stat = "otra", Goal = 1, Reward = 1 }, progress) == 0
	)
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
	assert(next(data.petLevels) == nil)
	assert(next(data.petCopies) == nil)
	assert(#data.achievements == 0)
	assert(data.totalEarned == 0)
	assert(data.daily.day == 0)
	assert(data.daily.mined == 0)
	assert(#data.daily.claimed == 0)
	assert(data.login.streak == 0)
	assert(data.login.lastDay == 0)
	assert(data.login.best == 0)
	assert(data.weekly.week == 0)
	assert(data.weekly.mined == 0)
	assert(#data.weekly.claimed == 0)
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

test("PlayerData.sanitize sanea niveles y copias de mascotas", function()
	local data = PlayerData.sanitize({
		ownedPets = { "dog", "cat", "phoenix" },
		petLevels = { dog = 2.7, cat = 99, phoenix = "3", bad = 2 },
		petCopies = { dog = 3.2, cat = -5, bad = 9 },
	}, #Config.Zones, { "dog", "cat", "phoenix" }, nil, nil, nil, 3)
	assert(data.petLevels.dog == 2)
	assert(data.petLevels.cat == 3)
	assert(data.petLevels.phoenix == 3)
	assert(data.petLevels.bad == nil)
	assert(data.petCopies.dog == 3)
	assert(data.petCopies.cat == 1)
	assert(data.petCopies.phoenix == 1)
	assert(data.petCopies.bad == nil)
end)

test("PlayerData.sanitize migra mascotas antiguas con 1 copia", function()
	local data = PlayerData.sanitize({ ownedPets = { "dog" } }, #Config.Zones, { "dog" })
	assert(data.petLevels.dog == 1)
	assert(data.petCopies.dog == 1)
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

test("PlayerData.sanitize sanea el progreso diario", function()
	local data = PlayerData.sanitize({
		daily = {
			day = 20000,
			mined = 12.7,
			sold = -3,
			earned = "40",
			rebirths = 1,
			zones = 2,
			claimed = { "a", "a", "z", 7 },
		},
	}, #Config.Zones, nil, nil, { "a", "b" })
	assert(data.daily.day == 20000)
	assert(data.daily.mined == 12)
	assert(data.daily.sold == 0)
	assert(data.daily.earned == 40)
	assert(data.daily.rebirths == 1)
	assert(data.daily.zones == 2)
	assert(#data.daily.claimed == 1)
	assert(data.daily.claimed[1] == "a")
end)

test("PlayerData.sanitize crea progreso diario si falta", function()
	local data = PlayerData.sanitize({ daily = "roto" }, #Config.Zones)
	assert(data.daily.day == 0)
	assert(data.daily.mined == 0)
	assert(#data.daily.claimed == 0)
end)

test("PlayerData.sanitize sanea la racha de conexión", function()
	local data = PlayerData.sanitize({
		login = { streak = 4.8, lastDay = -2, best = 2 },
	}, #Config.Zones)
	assert(data.login.streak == 4)
	assert(data.login.lastDay == 0)
	assert(data.login.best == 4)
end)

test("PlayerData.sanitize crea la racha si falta", function()
	local data = PlayerData.sanitize({ login = "roto" }, #Config.Zones)
	assert(data.login.streak == 0)
	assert(data.login.lastDay == 0)
	assert(data.login.best == 0)
end)

test("PlayerData.sanitize sanea el progreso semanal", function()
	local data = PlayerData.sanitize({
		weekly = {
			week = 900,
			mined = 15.9,
			sold = -1,
			earned = "60",
			rebirths = 2,
			zones = 1,
			claimed = { "a", "a", "z", 9 },
		},
	}, #Config.Zones, nil, nil, nil, { "a", "b" })
	assert(data.weekly.week == 900)
	assert(data.weekly.mined == 15)
	assert(data.weekly.sold == 0)
	assert(data.weekly.earned == 60)
	assert(data.weekly.rebirths == 2)
	assert(data.weekly.zones == 1)
	assert(#data.weekly.claimed == 1)
	assert(data.weekly.claimed[1] == "a")
end)

test("PlayerData.sanitize crea progreso semanal si falta", function()
	local data = PlayerData.sanitize({ weekly = 5 }, #Config.Zones)
	assert(data.weekly.week == 0)
	assert(data.weekly.mined == 0)
	assert(#data.weekly.claimed == 0)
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

test("Pickaxes.find encuentra el pico por defecto y los de zona", function()
	local default = Pickaxes.find("wood", Config.Pickaxes)
	local pickaxe = Pickaxes.find("cantera_3", Config.Pickaxes)
	assert(default and default.Id == "wood")
	assert(pickaxe and pickaxe.Damage == 3)
	assert(Pickaxes.find("no_existe", Config.Pickaxes) == nil)
end)

test("Pickaxes.forZone devuelve tres picos por zona", function()
	for zoneIndex = 1, #Config.Zones do
		local pickaxes = Pickaxes.forZone(zoneIndex, Config.Pickaxes)
		assert(#pickaxes == 3, `zona {zoneIndex} debe tener 3 picos`)
	end
end)

test("Pickaxes escala daño y coste entre zonas", function()
	local lastDamage = 0
	local lastCost = 0
	for zoneIndex = 1, #Config.Zones do
		for _, pickaxe in Pickaxes.forZone(zoneIndex, Config.Pickaxes) do
			assert(pickaxe.Damage > lastDamage, `daño de {pickaxe.Id} debe subir`)
			assert(pickaxe.Cost > lastCost, `coste de {pickaxe.Id} debe subir`)
			lastDamage = pickaxe.Damage
			lastCost = pickaxe.Cost
		end
	end
end)

test("Pickaxes.hitsToBreak respeta la vida del mineral", function()
	local zoneHealth = Config.Zones[1].Health
	assert(Pickaxes.hitsToBreak(Config.Pickaxes.Default.Damage, zoneHealth) == 3)
	assert(Pickaxes.hitsToBreak(2, zoneHealth) == 2)
	assert(Pickaxes.hitsToBreak(3, zoneHealth) == 1)
	assert(Pickaxes.hitsToBreak(4, Config.Zones[2].Health) == 2)
	assert(Pickaxes.hitsToBreak(8, Config.Zones[2].Health) == 1)
end)

test("Pickaxes.equipped cae al pico de madera si no lo tienes", function()
	local default = Config.Pickaxes.Default
	assert(Pickaxes.damageFor("", {}, Config.Pickaxes) == default.Damage)
	assert(Pickaxes.damageFor("cueva_1", {}, Config.Pickaxes) == default.Damage)
	assert(Pickaxes.damageFor("cueva_1", { "cueva_1" }, Config.Pickaxes) == 4)
end)

test("Pickaxes.allIds incluye el pico por defecto", function()
	local ids = Pickaxes.allIds(Config.Pickaxes)
	assert(#ids == 1 + 3 * #Config.Zones)
	assert(ids[1] == Config.Pickaxes.Default.Id)
end)

test("PlayerData.sanitize sanea los picos comprados", function()
	local pickaxeIds = Pickaxes.allIds(Config.Pickaxes)
	local data = PlayerData.sanitize({
		ownedPickaxes = { "cantera_1", "cantera_1", "cueva_2", "invalido", 5 },
		equippedPickaxe = "cueva_2",
	}, #Config.Zones, nil, nil, nil, nil, nil, pickaxeIds)
	assert(#data.ownedPickaxes == 2)
	assert(data.ownedPickaxes[1] == "cantera_1")
	assert(data.ownedPickaxes[2] == "cueva_2")
	assert(data.equippedPickaxe == "cueva_2")
end)

test("PlayerData.sanitize quita un pico equipado que no posees", function()
	local pickaxeIds = Pickaxes.allIds(Config.Pickaxes)
	local data = PlayerData.sanitize({
		ownedPickaxes = { "cantera_1" },
		equippedPickaxe = "estelar_3",
	}, #Config.Zones, nil, nil, nil, nil, nil, pickaxeIds)
	assert(data.equippedPickaxe == "")
end)

print(`\n{passed} pasaron, {failed} fallaron`)
if failed > 0 then
	error(`{failed} test(s) fallaron`)
end
