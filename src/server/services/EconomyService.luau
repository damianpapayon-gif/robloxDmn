--!strict
-- Economía autoritativa: cash, mineral por zona, tienda de mejoras, desbloqueo
-- de zonas y rebirth. cash/niveles/rebirths/zonas viven en los datos
-- persistentes (DataService); el mineral es solo de la sesión actual.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Achievements = require(Shared:WaitForChild("Achievements"))
local Config = require(Shared:WaitForChild("Config"))
local Dailies = require(Shared:WaitForChild("Dailies"))
local Economy = require(Shared:WaitForChild("Economy"))
local Eggs = require(Shared:WaitForChild("Eggs"))
local Events = require(Shared:WaitForChild("Events"))
local Fusion = require(Shared:WaitForChild("Fusion"))
local Logger = require(Shared:WaitForChild("Logger"))
local Pets = require(Shared:WaitForChild("Pets"))
local Pickaxes = require(Shared:WaitForChild("Pickaxes"))
local PlayerData = require(Shared:WaitForChild("PlayerData"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Streaks = require(Shared:WaitForChild("Streaks"))
local Types = require(Shared:WaitForChild("Types"))
local Weeklies = require(Shared:WaitForChild("Weeklies"))

local DataService = require(script.Parent.DataService)
local FxService = require(script.Parent.FxService)

local log = Logger.new("EconomyService")

local EconomyService = {
	name = "EconomyService",
}

--- Mineral en la mochila, desglosado por zona: oreByZone[player][zoneIndex] = cantidad
local oreByZone: { [Player]: { [number]: number } } = {}
local lastAction: { [Player]: number } = {}
local lastReady: { [Player]: number } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}
local rng = Random.new()

local stateChanged: RemoteEvent? = nil
local openShopEvent: RemoteEvent? = nil
local openPetsEvent: RemoteEvent? = nil
local openAchievementsEvent: RemoteEvent? = nil
local openDailyEvent: RemoteEvent? = nil
local openStreakEvent: RemoteEvent? = nil
local openEventEvent: RemoteEvent? = nil
local openWeeklyEvent: RemoteEvent? = nil
local openEggsEvent: RemoteEvent? = nil
local openPickaxesEvent: RemoteEvent? = nil

local function totalOre(player: Player): number
	local zones = oreByZone[player]
	if not zones then
		return 0
	end

	local total = 0
	for _, amount in zones do
		total += amount
	end
	return total
end

local function petMultiplierFor(data: PlayerData.PlayerData): number
	return Pets.multiplierFor(data.equippedPet, Config.Pets, data.petLevels, Config.PetFusion.BonusPerLevel)
end

--- Multiplicador efectivo de una mascota concreta (con su nivel de fusión).
local function petMultiplierById(data: PlayerData.PlayerData, petId: string): number
	return Pets.multiplierFor(petId, Config.Pets, data.petLevels, Config.PetFusion.BonusPerLevel)
end

--- Devuelve el progreso diario del día actual (lo reinicia si cambió el día).
local function ensureDaily(data: PlayerData.PlayerData): PlayerData.DailyProgress
	local today = Dailies.today(os.time())
	data.daily = Dailies.ensureFresh(data.daily, today)
	return data.daily
end

--- Devuelve el progreso semanal actual (lo reinicia si cambió la semana).
local function ensureWeekly(data: PlayerData.PlayerData): PlayerData.WeeklyProgress
	local week = Weeklies.currentWeek(os.time())
	data.weekly = Weeklies.ensureFresh(data.weekly, week)
	return data.weekly
end

--- Evento temporal activo hoy (determinista por día UTC).
local function currentEvent(): Events.Event
	local today = Dailies.today(os.time())
	return Events.forDay(Config.Events, today)
		or {
			Id = "none",
			Name = "Sin evento",
			Description = "No hay evento activo",
			Kind = "none",
			Multiplier = 1,
		}
end

local function pushState(player: Player, message: string?)
	local data = DataService.getData(player)
	if not data or not stateChanged then
		return
	end

	ensureDaily(data)
	ensureWeekly(data)
	local petMultiplier = petMultiplierFor(data)
	local pickaxe = Pickaxes.equipped(data.equippedPickaxe, data.ownedPickaxes, Config.Pickaxes)
	local payload: Types.StatePayload = {
		cash = data.cash,
		ore = totalOre(player),
		capacity = Economy.capacityForLevel(data.level, Config.Economy),
		level = data.level,
		rebirths = data.rebirths,
		speedLevel = data.speedLevel,
		autoMineLevel = data.autoMineLevel,
		petMultiplier = petMultiplier,
		equippedPet = data.equippedPet,
		ownedPets = data.ownedPets,
		equippedPickaxe = pickaxe.Id,
		ownedPickaxes = data.ownedPickaxes,
		pickaxeDamage = pickaxe.Damage,
		pickaxeCooldown = pickaxe.Cooldown,
		petLevels = data.petLevels,
		petCopies = data.petCopies,
		totalMined = data.totalMined,
		totalSold = data.totalSold,
		totalEarned = data.totalEarned,
		unlockedZones = data.unlockedZones,
		achievements = data.achievements,
		daily = data.daily,
		weekly = data.weekly,
		login = data.login,
		event = currentEvent(),
		multiplier = Economy.rebirthMultiplier(data.rebirths, Config.Rebirth) * petMultiplier,
		message = message,
	}
	stateChanged:FireClient(player, payload)
end

local function isRateLimited(player: Player): boolean
	local now = os.clock()
	local previous = lastAction[player]
	if previous and now - previous < 0.1 then
		return true
	end
	lastAction[player] = now
	return false
end

local function isZoneUnlocked(data: { unlockedZones: { number } }, zoneIndex: number): boolean
	return table.find(data.unlockedZones, zoneIndex) ~= nil
end

--- Zona desbloqueada de mayor valor (las zonas están ordenadas por valor).
local function bestUnlockedZone(data: { unlockedZones: { number } }): number
	local best = 1
	for _, zoneIndex in data.unlockedZones do
		if Config.Zones[zoneIndex] and zoneIndex > best then
			best = zoneIndex
		end
	end
	return best
end

local function characterPosition(player: Player): Vector3?
	local character = player.Character
	if not character then
		return nil
	end
	return character:GetPivot().Position
end

local function burstAtPlayer(player: Player, color: Color3, count: number)
	local position = characterPosition(player)
	if position then
		FxService.burst(position + Vector3.new(0, 2, 0), color, count)
	end
end

local function soundAtPlayer(player: Player, soundId: string, volume: number)
	local position = characterPosition(player)
	if position then
		FxService.playSound(position, soundId, volume)
	end
end

local function statsFor(data: PlayerData.PlayerData): Achievements.Stats
	return {
		totalMined = data.totalMined,
		totalSold = data.totalSold,
		totalEarned = data.totalEarned,
		rebirths = data.rebirths,
		ownedPets = data.ownedPets,
		unlockedZones = data.unlockedZones,
	}
end

--- Reclama automáticamente los logros completados y paga su recompensa.
local function checkAchievements(player: Player)
	local data = DataService.getData(player)
	if not data then
		return
	end

	local pending = Achievements.newlyCompleted(Config.Achievements, data.achievements, statsFor(data))
	if #pending == 0 then
		return
	end

	local reward = 0
	local names: { string } = {}
	for _, def in pending do
		reward += def.Reward
		table.insert(data.achievements, def.Id)
		table.insert(names, def.Name)
	end
	data.cash += reward

	burstAtPlayer(player, Color3.fromRGB(255, 210, 90), 30)
	soundAtPlayer(player, Config.Fx.Sounds.Sell, 0.7)

	local label = table.concat(names, " · ")
	pushState(player, `¡Logro {label}! +${reward}`)
end

--- Suma la racha de conexión del día y paga su recompensa (una vez al día).
local function applyLoginStreak(player: Player)
	local data = DataService.getData(player)
	if not data then
		return
	end

	local today = Dailies.today(os.time())
	local result = Streaks.advance(data.login, today, Config.Streak.Rewards)
	if not result.counted then
		return
	end

	data.login = result.login
	data.cash += result.reward

	burstAtPlayer(player, Color3.fromRGB(255, 200, 80), 24)
	soundAtPlayer(player, Config.Fx.Sounds.Upgrade, 0.6)

	pushState(player, `Racha de {result.login.streak} días: +${result.reward}`)
end

--- Aplica la velocidad mejorada al personaje actual (si existe).
function EconomyService.applyWalkSpeed(player: Player)
	local data = DataService.getData(player)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not data or not humanoid then
		return
	end
	humanoid.WalkSpeed = Economy.speedForLevel(Config.Player.WalkSpeed, data.speedLevel, Config.Shop.Speed)
end

local function addOreInternal(player: Player, zoneIndex: number, amount: number, quiet: boolean): boolean
	local data = DataService.getData(player)
	if not data or amount <= 0 then
		return false
	end
	if not isZoneUnlocked(data, zoneIndex) then
		return false
	end

	local capacity = Economy.capacityForLevel(data.level, Config.Economy)
	local space = Economy.remainingSpace(totalOre(player), capacity)
	if space <= 0 then
		if not quiet then
			pushState(player, "Mochila llena: vende en el pad verde")
		end
		return false
	end

	local added = math.min(amount * Events.bonusMultiplier(currentEvent(), "ore"), space)
	local zones = oreByZone[player]
	if not zones then
		zones = {}
		oreByZone[player] = zones
	end

	zones[zoneIndex] = (zones[zoneIndex] or 0) + added
	data.totalMined += added
	ensureDaily(data).mined += added
	ensureWeekly(data).mined += added
	pushState(player, if quiet then nil else `+{added} mineral`)
	checkAchievements(player)
	return true
end

--- Añade mineral de una zona a la mochila (acción del jugador).
function EconomyService.addOre(player: Player, zoneIndex: number, amount: number): boolean
	if isRateLimited(player) then
		return false
	end
	return addOreInternal(player, zoneIndex, amount, false)
end

--- Pico equipado por el jugador (autoridad del servidor).
function EconomyService.pickaxeFor(player: Player): Pickaxes.PickaxeDef?
	local data = DataService.getData(player)
	if not data then
		return nil
	end
	return Pickaxes.equipped(data.equippedPickaxe, data.ownedPickaxes, Config.Pickaxes)
end

--- Comprueba si el jugador puede minar en esa zona ahora mismo.
--- Devuelve false y el motivo si la zona está bloqueada o la mochila llena.
function EconomyService.canMine(player: Player, zoneIndex: number): (boolean, string?)
	local data = DataService.getData(player)
	local zone = Config.Zones[zoneIndex]
	if not data or not zone then
		return false, nil
	end
	if not isZoneUnlocked(data, zoneIndex) then
		return false, `Necesitas desbloquear {zone.Name}`
	end

	local capacity = Economy.capacityForLevel(data.level, Config.Economy)
	if Economy.remainingSpace(totalOre(player), capacity) <= 0 then
		return false, "Mochila llena: vende en el pad verde"
	end

	return true, nil
end

--- Envía un aviso al jugador (lo usa el mundo al golpear minerales).
function EconomyService.notify(player: Player, message: string)
	pushState(player, message)
end

--- Compra un pico. El pico por defecto no se compra.
function EconomyService.buyPickaxe(player: Player, pickaxeId: string): (boolean, string)
	local data = DataService.getData(player)
	if not data then
		return false, "Cargando tus datos..."
	end
	local pickaxe = Pickaxes.find(pickaxeId, Config.Pickaxes)
	if not pickaxe then
		return false, "Pico inválido"
	end
	if pickaxe.Id == Config.Pickaxes.Default.Id then
		return false, "El pico de madera ya es tuyo"
	end
	if isRateLimited(player) then
		return false, "Espera un momento"
	end

	local zone = Config.Zones[pickaxe.ZoneIndex]
	if not zone or not isZoneUnlocked(data, pickaxe.ZoneIndex) then
		return false, `Desbloquea primero {if zone then zone.Name else "la zona"}`
	end
	if Pickaxes.isOwned(pickaxe.Id, data.ownedPickaxes, Config.Pickaxes) then
		return false, `Ya tienes {pickaxe.Name}`
	end
	if data.cash < pickaxe.Cost then
		return false, `Te faltan ${pickaxe.Cost - data.cash} para {pickaxe.Name}`
	end

	data.cash -= pickaxe.Cost
	table.insert(data.ownedPickaxes, pickaxe.Id)
	data.equippedPickaxe = pickaxe.Id

	burstAtPlayer(player, Color3.fromRGB(150, 200, 255), 16)
	soundAtPlayer(player, Config.Fx.Sounds.Upgrade, 0.5)

	local hits = Pickaxes.hitsToBreak(pickaxe.Damage, zone.Health)
	local message = `¡{pickaxe.Name}! Daño {pickaxe.Damage} · {hits} golpe(s) por mineral`
	pushState(player, message)
	checkAchievements(player)
	return true, message
end

--- Equipa un pico ya comprado. `""` vuelve al pico de madera.
function EconomyService.equipPickaxe(player: Player, pickaxeId: string): (boolean, string)
	local data = DataService.getData(player)
	if not data then
		return false, "Cargando tus datos..."
	end
	if isRateLimited(player) then
		return false, "Espera un momento"
	end

	if pickaxeId == "" or pickaxeId == Config.Pickaxes.Default.Id then
		data.equippedPickaxe = ""
		local message = `{Config.Pickaxes.Default.Name} equipado`
		pushState(player, message)
		return true, message
	end

	local pickaxe = Pickaxes.find(pickaxeId, Config.Pickaxes)
	if not pickaxe then
		return false, "Pico inválido"
	end
	if not Pickaxes.isOwned(pickaxe.Id, data.ownedPickaxes, Config.Pickaxes) then
		return false, `No tienes {pickaxe.Name}`
	end

	data.equippedPickaxe = pickaxe.Id
	local message = `{pickaxe.Name} equipado · daño {pickaxe.Damage}`
	pushState(player, message)
	return true, message
end

--- Vende todo el mineral (cada zona a su valor, con multiplicador de rebirth).
function EconomyService.sell(player: Player): number
	local data = DataService.getData(player)
	if not data or isRateLimited(player) then
		return 0
	end

	local zones = oreByZone[player]
	if not zones or totalOre(player) <= 0 then
		pushState(player, "No llevas mineral: mina primero")
		return 0
	end

	local multiplier = Economy.rebirthMultiplier(data.rebirths, Config.Rebirth)
		* petMultiplierFor(data)
		* Events.bonusMultiplier(currentEvent(), "sell")
	local earned = 0
	local sold = 0

	for zoneIndex, amount in zones do
		local zone = Config.Zones[zoneIndex]
		if zone and amount > 0 then
			earned += Economy.sellValue(amount, zone.OreValue * multiplier)
			sold += amount
		end
	end

	oreByZone[player] = {}
	data.cash += earned
	data.totalSold += sold
	data.totalEarned += earned

	local daily = ensureDaily(data)
	daily.sold += sold
	daily.earned += earned

	local weekly = ensureWeekly(data)
	weekly.sold += sold
	weekly.earned += earned

	if earned > 0 then
		local position = characterPosition(player)
		if position then
			FxService.burst(position + Vector3.new(0, 2, 0), Color3.fromRGB(94, 220, 140), 18)
			FxService.floatingText(position + Vector3.new(0, 4, 0), `+${earned}`, Color3.fromRGB(94, 220, 140))
			FxService.playSound(position, Config.Fx.Sounds.Sell, 0.6)
		end
	end

	pushState(player, `Vendiste {sold} mineral -> +${earned}`)
	checkAchievements(player)
	return earned
end

local function buySpeed(player: Player, data: PlayerData.PlayerData): (boolean, string)
	local rules = Config.Shop.Speed
	if Economy.isMaxLevel(data.speedLevel, rules.MaxLevel) then
		return false, "Velocidad ya está al máximo"
	end

	local cost = Economy.unitCost(rules.BaseCost, rules.CostMultiplier, data.speedLevel)
	if data.cash < cost then
		return false, `Te faltan ${cost - data.cash} para la velocidad`
	end

	data.cash -= cost
	data.speedLevel += 1
	EconomyService.applyWalkSpeed(player)
	return true, `Velocidad nivel {data.speedLevel}`
end

local function buyCapacity(data: PlayerData.PlayerData): (boolean, string)
	local cost = Economy.upgradeCost(data.level, Config.Economy)
	if data.cash < cost then
		return false, `Te faltan ${cost - data.cash} para la mochila`
	end

	data.cash -= cost
	data.level += 1
	local capacity = Economy.capacityForLevel(data.level, Config.Economy)
	return true, `Mochila nivel {data.level}: capacidad {capacity}`
end

local function buyAutoMine(data: PlayerData.PlayerData): (boolean, string)
	local rules = Config.Shop.AutoMine
	if Economy.isMaxLevel(data.autoMineLevel, rules.MaxLevel) then
		return false, "Auto-minado ya está al máximo"
	end

	local cost = Economy.unitCost(rules.BaseCost, rules.CostMultiplier, data.autoMineLevel)
	if data.cash < cost then
		return false, `Te faltan ${cost - data.cash} para el auto-minado`
	end

	data.cash -= cost
	data.autoMineLevel += 1
	local perTick = Economy.autoMineAmount(data.autoMineLevel, rules)
	return true, `Auto-minado nivel {data.autoMineLevel}: {perTick} mineral cada {rules.IntervalSeconds}s`
end

--- Compra una mejora de la tienda. Devuelve éxito y mensaje para la UI.
function EconomyService.buyUpgrade(player: Player, upgradeId: string): (boolean, string)
	local data = DataService.getData(player)
	if not data then
		return false, "Cargando tus datos..."
	end
	if isRateLimited(player) then
		return false, "Espera un momento"
	end

	local ok: boolean
	local message: string

	if upgradeId == "speed" then
		ok, message = buySpeed(player, data)
	elseif upgradeId == "capacity" then
		ok, message = buyCapacity(data)
	elseif upgradeId == "autoMine" then
		ok, message = buyAutoMine(data)
	else
		ok, message = false, "Mejora desconocida"
	end

	if ok then
		burstAtPlayer(player, Color3.fromRGB(120, 180, 255), 10)
		soundAtPlayer(player, Config.Fx.Sounds.Upgrade, 0.5)
	end

	pushState(player, message)
	return ok, message
end

--- Abre la tienda en el cliente (lo llama el pad azul).
function EconomyService.openShop(player: Player)
	if openShopEvent then
		openShopEvent:FireClient(player)
	end
end

--- Abre el panel de mascotas en el cliente (lo llama el pad rosa).
function EconomyService.openPets(player: Player)
	if openPetsEvent then
		openPetsEvent:FireClient(player)
	end
end

--- Abre el panel de logros en el cliente (lo llama el pad dorado).
function EconomyService.openAchievements(player: Player)
	if openAchievementsEvent then
		openAchievementsEvent:FireClient(player)
	end
end

--- Abre el panel de misiones diarias en el cliente (lo llama el pad celeste).
function EconomyService.openDaily(player: Player)
	if openDailyEvent then
		openDailyEvent:FireClient(player)
	end
end

--- Abre el panel de la racha de conexión (lo llama el pad naranja).
function EconomyService.openStreak(player: Player)
	if openStreakEvent then
		openStreakEvent:FireClient(player)
	end
end

--- Abre el panel del evento del día (lo llama el pad rojo).
function EconomyService.openEvent(player: Player)
	if openEventEvent then
		openEventEvent:FireClient(player)
	end
end

--- Abre el panel de misiones semanales (lo llama el pad violeta).
function EconomyService.openWeekly(player: Player)
	if openWeeklyEvent then
		openWeeklyEvent:FireClient(player)
	end
end

--- Abre el panel de huevos y fusión (lo llama el pad amarillo).
function EconomyService.openEggs(player: Player)
	if openEggsEvent then
		openEggsEvent:FireClient(player)
	end
end

--- Abre la tienda de picos (lo llama el kiosco PICOS).
function EconomyService.openPickaxes(player: Player)
	if openPickaxesEvent then
		openPickaxesEvent:FireClient(player)
	end
end

--- Reclama la recompensa de una misión diaria completada.
function EconomyService.claimDaily(player: Player, missionId: string): (boolean, string)
	local data = DataService.getData(player)
	if not data then
		return false, "Cargando tus datos..."
	end
	if isRateLimited(player) then
		return false, "Espera un momento"
	end

	local daily = ensureDaily(data)
	local missions = Dailies.missionsForDay(Config.Daily.Missions, Config.Daily.Count, daily.day)
	local mission: Dailies.Mission? = nil
	for _, candidate in missions do
		if candidate.Id == missionId then
			mission = candidate
			break
		end
	end
	if not mission then
		return false, "Misión no disponible hoy"
	end
	if table.find(daily.claimed, missionId) then
		return false, "Recompensa ya reclamada"
	end
	if not Dailies.isComplete(mission, daily) then
		return false, "Misión sin completar"
	end

	table.insert(daily.claimed, missionId)
	data.cash += mission.Reward

	burstAtPlayer(player, Color3.fromRGB(120, 220, 255), 20)
	soundAtPlayer(player, Config.Fx.Sounds.Sell, 0.6)

	local message = `¡{mission.Name}! +${mission.Reward}`
	pushState(player, message)
	return true, message
end

--- Reclama la recompensa de una misión semanal completada.
function EconomyService.claimWeekly(player: Player, missionId: string): (boolean, string)
	local data = DataService.getData(player)
	if not data then
		return false, "Cargando tus datos..."
	end
	if isRateLimited(player) then
		return false, "Espera un momento"
	end

	local weekly = ensureWeekly(data)
	local missions = Weeklies.missionsForWeek(Config.Weekly.Missions, Config.Weekly.Count, weekly.week)
	local mission: Weeklies.Mission? = nil
	for _, candidate in missions do
		if candidate.Id == missionId then
			mission = candidate
			break
		end
	end
	if not mission then
		return false, "Misión no disponible esta semana"
	end
	if table.find(weekly.claimed, missionId) then
		return false, "Recompensa ya reclamada"
	end
	if not Weeklies.isComplete(mission, weekly) then
		return false, "Misión sin completar"
	end

	table.insert(weekly.claimed, missionId)
	data.cash += mission.Reward

	burstAtPlayer(player, Color3.fromRGB(180, 140, 255), 30)
	soundAtPlayer(player, Config.Fx.Sounds.Rebirth, 0.5)

	local message = `¡Semanal {mission.Name}! +${mission.Reward}`
	pushState(player, message)
	return true, message
end

--- Añade una copia de una mascota (la primera también la desbloquea).
--- Devuelve true si era nueva.
local function grantPet(data: PlayerData.PlayerData, petId: string): boolean
	local isNew = not Pets.isOwned(petId, data.ownedPets)
	if isNew then
		table.insert(data.ownedPets, petId)
		data.petLevels[petId] = 1
	elseif data.petLevels[petId] == nil then
		data.petLevels[petId] = 1
	end
	data.petCopies[petId] = (data.petCopies[petId] or 0) + 1
	return isNew
end

--- Abre un huevo: cobra su coste y entrega una mascota al azar.
function EconomyService.hatchEgg(player: Player, eggId: string): (boolean, string)
	local data = DataService.getData(player)
	if not data then
		return false, "Cargando tus datos..."
	end

	local egg = Eggs.find(eggId, Config.Eggs)
	if not egg then
		return false, "Huevo inválido"
	end
	if isRateLimited(player) then
		return false, "Espera un momento"
	end
	if data.cash < egg.Cost then
		return false, `Te faltan ${egg.Cost - data.cash} para {egg.Name}`
	end

	local total = Eggs.totalWeight(egg.Drops)
	if total <= 0 then
		return false, "Este huevo está vacío"
	end

	local petId = Eggs.pick(egg.Drops, rng:NextNumber(0, total))
	if not petId then
		return false, "El huevo no soltó nada"
	end

	local pet = Pets.find(petId, Config.Pets)
	if not pet then
		return false, "Mascota inválida en el huevo"
	end

	data.cash -= egg.Cost
	local isNew = grantPet(data, petId)

	local autoEquipped = data.equippedPet == ""
	if autoEquipped then
		data.equippedPet = petId
	end

	burstAtPlayer(player, Color3.fromRGB(255, 220, 120), 24)
	soundAtPlayer(player, Config.Fx.Sounds.Upgrade, 0.55)

	local multiplier = petMultiplierById(data, petId)
	local copies = data.petCopies[petId] or 1
	local required = Config.PetFusion.CopiesRequired
	local message = if isNew
		then `¡{egg.Name}! {pet.Name} {pet.Rarity} x{string.format("%.2f", multiplier)}`
		else `¡{pet.Name} repetido! {copies}/{required} copias`
	if autoEquipped then
		message = message .. " · equipado"
	end

	pushState(player, message)
	checkAchievements(player)
	return true, message
end

--- Fusiona copias repetidas: sube el nivel de la mascota y su multiplicador.
function EconomyService.fusePet(player: Player, petId: string): (boolean, string)
	local data = DataService.getData(player)
	if not data then
		return false, "Cargando tus datos..."
	end

	local pet = Pets.find(petId, Config.Pets)
	if not pet then
		return false, "Mascota inválida"
	end
	if isRateLimited(player) then
		return false, "Espera un momento"
	end
	if not Pets.isOwned(petId, data.ownedPets) then
		return false, `No tienes a {pet.Name}`
	end

	local rule = Config.PetFusion
	local level = Pets.levelFor(petId, data.petLevels)
	local copies = data.petCopies[petId] or 1
	if level >= rule.MaxLevel then
		return false, `{pet.Name} ya está al nivel máximo`
	end

	local result = Fusion.result(level, copies, rule)
	if not result then
		return false, `Necesitas {Fusion.copiesNeeded(copies, rule)} copias más de {pet.Name}`
	end

	data.petLevels[petId] = result.level
	data.petCopies[petId] = result.copies

	burstAtPlayer(player, Color3.fromRGB(255, 190, 100), 30)
	soundAtPlayer(player, Config.Fx.Sounds.Rebirth, 0.5)

	local multiplier = petMultiplierById(data, petId)
	local message = `¡{pet.Name} nivel {result.level}! x{string.format("%.2f", multiplier)} en ventas`
	pushState(player, message)
	checkAchievements(player)
	return true, message
end

--- Compra una mascota. Si no hay ninguna equipada, la equipa.
function EconomyService.buyPet(player: Player, petId: string): (boolean, string)
	local data = DataService.getData(player)
	local pet = Pets.find(petId, Config.Pets)
	if not data then
		return false, "Cargando tus datos..."
	end
	if not pet then
		return false, "Mascota inválida"
	end
	if not Events.petAvailable(pet, currentEvent()) then
		return false, `{pet.Name} solo está disponible durante su evento`
	end
	if isRateLimited(player) then
		return false, "Espera un momento"
	end
	if Pets.isOwned(petId, data.ownedPets) then
		return false, `Ya tienes a {pet.Name}`
	end
	if data.cash < pet.Cost then
		return false, `Te faltan ${pet.Cost - data.cash} para {pet.Name}`
	end

	data.cash -= pet.Cost
	grantPet(data, petId)

	local autoEquipped = data.equippedPet == ""
	if autoEquipped then
		data.equippedPet = petId
	end

	burstAtPlayer(player, Color3.fromRGB(230, 130, 200), 20)
	soundAtPlayer(player, Config.Fx.Sounds.Upgrade, 0.5)

	local multiplier = petMultiplierById(data, petId)
	local message = if autoEquipped
		then `¡{pet.Name} comprado y equipado! x{string.format("%.2f", multiplier)} en ventas`
		else `¡{pet.Name} comprado!`
	pushState(player, message)
	checkAchievements(player)
	return true, message
end

--- Equipa una mascota ya comprada. `petId = ""` la quita.
function EconomyService.equipPet(player: Player, petId: string): (boolean, string)
	local data = DataService.getData(player)
	if not data then
		return false, "Cargando tus datos..."
	end
	if isRateLimited(player) then
		return false, "Espera un momento"
	end

	if petId == "" then
		data.equippedPet = ""
		pushState(player, "Mascota quitada")
		return true, "Mascota quitada"
	end

	local pet = Pets.find(petId, Config.Pets)
	if not pet then
		return false, "Mascota inválida"
	end
	if not Pets.isOwned(petId, data.ownedPets) then
		return false, `No tienes a {pet.Name}`
	end

	data.equippedPet = petId
	soundAtPlayer(player, Config.Fx.Sounds.Upgrade, 0.35)

	local multiplier = petMultiplierById(data, petId)
	local message = `{pet.Name} equipado: x{string.format("%.2f", multiplier)} en ventas`
	pushState(player, message)
	return true, message
end

--- Entra en una zona; si está bloqueada intenta comprarla.
--- Devuelve true si el jugador puede estar en la zona (y hay que teletransportarlo).
function EconomyService.enterZone(player: Player, zoneIndex: number): boolean
	local data = DataService.getData(player)
	local zone = Config.Zones[zoneIndex]
	if not data or not zone or isRateLimited(player) then
		return false
	end

	if isZoneUnlocked(data, zoneIndex) then
		return true
	end

	if data.cash < zone.UnlockCost then
		pushState(player, `Necesitas ${zone.UnlockCost - data.cash} para desbloquear {zone.Name}`)
		return false
	end

	data.cash -= zone.UnlockCost
	table.insert(data.unlockedZones, zoneIndex)
	table.sort(data.unlockedZones)
	ensureDaily(data).zones += 1
	ensureWeekly(data).zones += 1

	burstAtPlayer(player, Color3.fromRGB(120, 200, 220), 14)
	soundAtPlayer(player, Config.Fx.Sounds.Upgrade, 0.4)

	pushState(player, `Zona {zone.Name} desbloqueada`)
	checkAchievements(player)
	return true
end

--- Reinicia cash y mochila a cambio de un multiplicador permanente.
function EconomyService.rebirth(player: Player): boolean
	local data = DataService.getData(player)
	if not data or isRateLimited(player) then
		return false
	end

	if #data.unlockedZones < #Config.Zones then
		pushState(player, "Para renacer debes desbloquear todas las zonas del mapa")
		return false
	end

	local requirement = Economy.rebirthRequirement(data.rebirths, Config.Rebirth)
	if data.cash < requirement then
		pushState(player, `Necesitas ${requirement - data.cash} más para renacer`)
		return false
	end

	data.cash = 0
	data.level = 1
	data.rebirths += 1
	ensureDaily(data).rebirths += 1
	ensureWeekly(data).rebirths += 1
	oreByZone[player] = {}

	local multiplier = Economy.rebirthMultiplier(data.rebirths, Config.Rebirth)
	local position = characterPosition(player)
	if position then
		FxService.burst(position + Vector3.new(0, 2, 0), Color3.fromRGB(200, 150, 250), 40)
		FxService.floatingText(
			position + Vector3.new(0, 4, 0),
			`REBIRTH x{string.format("%.1f", multiplier)}`,
			Color3.fromRGB(200, 150, 250)
		)
		FxService.playSound(position, Config.Fx.Sounds.Rebirth, 0.8)
	end

	pushState(player, `¡Rebirth {data.rebirths}! Multiplicador x{multiplier}`)
	checkAchievements(player)
	return true
end

--- Un tick de auto-minado: produce mineral de la mejor zona desbloqueada.
local function autoMineTick()
	for _, player in Players:GetPlayers() do
		local data = DataService.getData(player)
		if data and data.autoMineLevel > 0 then
			local capacity = Economy.capacityForLevel(data.level, Config.Economy)
			local space = Economy.remainingSpace(totalOre(player), capacity)
			local amount = Economy.autoMineAmount(data.autoMineLevel, Config.Shop.AutoMine)
			if space > 0 and amount > 0 then
				addOreInternal(player, bestUnlockedZone(data), math.min(amount, space), true)
			end
		end
	end
end

local function onDataLoaded(player: Player)
	oreByZone[player] = {}
	EconomyService.applyWalkSpeed(player)

	local previous = characterConnections[player]
	if previous then
		previous:Disconnect()
	end
	characterConnections[player] = player.CharacterAdded:Connect(function()
		task.defer(EconomyService.applyWalkSpeed, player)
	end)

	pushState(player, "¡Bienvenido! Golpea los minerales con clic/tap · Picos P · Mascotas M")
	applyLoginStreak(player)
	checkAchievements(player)
end

function EconomyService.start()
	local readyEvent = Remotes.getOrCreateEvent("Ready")
	stateChanged = Remotes.getOrCreateEvent("StateChanged")
	openShopEvent = Remotes.getOrCreateEvent("OpenShop")
	openPetsEvent = Remotes.getOrCreateEvent("OpenPets")
	openAchievementsEvent = Remotes.getOrCreateEvent("OpenAchievements")
	openDailyEvent = Remotes.getOrCreateEvent("OpenDaily")
	openStreakEvent = Remotes.getOrCreateEvent("OpenStreak")
	openEventEvent = Remotes.getOrCreateEvent("OpenEvent")
	openWeeklyEvent = Remotes.getOrCreateEvent("OpenWeekly")
	openEggsEvent = Remotes.getOrCreateEvent("OpenEggs")
	openPickaxesEvent = Remotes.getOrCreateEvent("OpenPickaxes")

	local buyUpgradeFunction = Remotes.getOrCreateFunction("BuyUpgrade")
	buyUpgradeFunction.OnServerInvoke = function(player: Player, upgradeId: any): (boolean, string)
		if type(upgradeId) ~= "string" then
			return false, "Mejora inválida"
		end
		return EconomyService.buyUpgrade(player, upgradeId)
	end

	local petActionFunction = Remotes.getOrCreateFunction("PetAction")
	petActionFunction.OnServerInvoke = function(player: Player, action: any, petId: any): (boolean, string)
		if type(action) ~= "string" or type(petId) ~= "string" then
			return false, "Acción inválida"
		end
		if action == "buy" then
			return EconomyService.buyPet(player, petId)
		end
		if action == "equip" then
			return EconomyService.equipPet(player, petId)
		end
		return false, "Acción desconocida"
	end

	local dailyActionFunction = Remotes.getOrCreateFunction("DailyAction")
	dailyActionFunction.OnServerInvoke = function(player: Player, missionId: any): (boolean, string)
		if type(missionId) ~= "string" then
			return false, "Misión inválida"
		end
		return EconomyService.claimDaily(player, missionId)
	end

	local weeklyActionFunction = Remotes.getOrCreateFunction("WeeklyAction")
	weeklyActionFunction.OnServerInvoke = function(player: Player, missionId: any): (boolean, string)
		if type(missionId) ~= "string" then
			return false, "Misión inválida"
		end
		return EconomyService.claimWeekly(player, missionId)
	end

	local eggActionFunction = Remotes.getOrCreateFunction("EggAction")
	eggActionFunction.OnServerInvoke = function(player: Player, action: any, id: any): (boolean, string)
		if type(action) ~= "string" or type(id) ~= "string" then
			return false, "Acción inválida"
		end
		if action == "hatch" then
			return EconomyService.hatchEgg(player, id)
		end
		if action == "fuse" then
			return EconomyService.fusePet(player, id)
		end
		return false, "Acción desconocida"
	end

	local pickaxeActionFunction = Remotes.getOrCreateFunction("PickaxeAction")
	pickaxeActionFunction.OnServerInvoke = function(player: Player, action: any, pickaxeId: any): (boolean, string)
		if type(action) ~= "string" or type(pickaxeId) ~= "string" then
			return false, "Acción inválida"
		end
		if action == "buy" then
			return EconomyService.buyPickaxe(player, pickaxeId)
		end
		if action == "equip" then
			return EconomyService.equipPickaxe(player, pickaxeId)
		end
		return false, "Acción desconocida"
	end

	readyEvent.OnServerEvent:Connect(function(player)
		local now = os.clock()
		local previous = lastReady[player]
		if previous and now - previous < 0.5 then
			return
		end
		lastReady[player] = now
		pushState(player, nil)
	end)

	DataService.onLoaded(onDataLoaded)

	Players.PlayerRemoving:Connect(function(player)
		oreByZone[player] = nil
		lastAction[player] = nil
		lastReady[player] = nil
		local connection = characterConnections[player]
		if connection then
			connection:Disconnect()
			characterConnections[player] = nil
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Config.Shop.AutoMine.IntervalSeconds)
			autoMineTick()
		end
	end)

	log:info(`Economía lista con {#Config.Zones} zonas, {#Config.Eggs} huevos y tienda de mejoras`)
end

return EconomyService
