--!strict
-- Configuración central del juego. Solo datos, sin APIs de Roblox,
-- para que pueda probarse fuera del motor (Lune).
--
-- Regla: aquí NO va lógica, solo valores que quieras ajustar rápido.

export type LogLevel = "Debug" | "Info" | "Warn" | "Error"

export type Zone = {
	Name: string,
	OreValue: number,
	UnlockCost: number,
}

export type Pet = {
	Id: string,
	Name: string,
	Rarity: string,
	Multiplier: number,
	Cost: number,
	EventId: string?,
}

export type GameEvent = {
	Id: string,
	Name: string,
	Description: string,
	Kind: string,
	Multiplier: number,
	PetId: string?,
}

export type EggDrop = {
	PetId: string,
	Weight: number,
}

export type Egg = {
	Id: string,
	Name: string,
	Description: string,
	Cost: number,
	Drops: { EggDrop },
}

export type Achievement = {
	Id: string,
	Name: string,
	Description: string,
	Stat: string,
	Goal: number,
	Reward: number,
}

export type DailyMission = {
	Id: string,
	Name: string,
	Description: string,
	Stat: string,
	Goal: number,
	Reward: number,
}

export type WeeklyMission = {
	Id: string,
	Name: string,
	Description: string,
	Stat: string,
	Goal: number,
	Reward: number,
}

export type Config = {
	Game: {
		Name: string,
		Version: string,
	},
	Logging: {
		MinLevel: LogLevel,
	},
	Player: {
		RespawnDelay: number,
		WalkSpeed: number,
		JumpPower: number,
	},
	Economy: {
		StartingCash: number,
		StartingCapacity: number,
		OreValue: number,
		OreRespawnSeconds: number,
		Upgrade: {
			BaseCost: number,
			CostMultiplier: number,
			CapacityPerLevel: number,
		},
	},
	Rebirth: {
		BaseRequirement: number,
		RequirementMultiplier: number,
		MultiplierPerRebirth: number,
	},
	Shop: {
		Speed: {
			BaseCost: number,
			CostMultiplier: number,
			SpeedPerLevel: number,
			MaxLevel: number,
		},
		AutoMine: {
			BaseCost: number,
			CostMultiplier: number,
			OrePerTick: number,
			IntervalSeconds: number,
			MaxLevel: number,
		},
	},
	Fx: {
		Enabled: boolean,
		Sounds: {
			Mine: string,
			Sell: string,
			Upgrade: string,
			Rebirth: string,
		},
	},
	Pets: { Pet },
	Eggs: { Egg },
	PetFusion: {
		CopiesRequired: number,
		MaxLevel: number,
		BonusPerLevel: number,
	},
	Achievements: { Achievement },
	Daily: {
		Count: number,
		Missions: { DailyMission },
	},
	Weekly: {
		Count: number,
		Missions: { WeeklyMission },
	},
	Streak: {
		Rewards: { number },
	},
	Events: { GameEvent },
	Zones: { Zone },
	Data: {
		StoreName: string,
		UseMockInStudio: boolean,
	},
}

local Config: Config = {
	Game = {
		Name = "Robloxdamian",
		Version = "0.12.0",
	},
	Logging = {
		MinLevel = "Info",
	},
	Player = {
		RespawnDelay = 3,
		WalkSpeed = 16,
		JumpPower = 50,
	},
	Economy = {
		StartingCash = 0,
		StartingCapacity = 10,
		OreValue = 5,
		OreRespawnSeconds = 6,
		Upgrade = {
			BaseCost = 150,
			CostMultiplier = 2,
			CapacityPerLevel = 10,
		},
	},
	Rebirth = {
		BaseRequirement = 10000,
		RequirementMultiplier = 3,
		MultiplierPerRebirth = 0.5,
	},
	Shop = {
		Speed = {
			BaseCost = 250,
			CostMultiplier = 1.8,
			SpeedPerLevel = 2,
			MaxLevel = 10,
		},
		AutoMine = {
			BaseCost = 1000,
			CostMultiplier = 2.2,
			OrePerTick = 1,
			IntervalSeconds = 8,
			MaxLevel = 10,
		},
	},
	Fx = {
		Enabled = true,
		-- Sonidos incluidos en el cliente de Roblox (`rbxasset://`).
		-- Cámbialos por `rbxassetid://...` con tus propios audios cuando los tengas.
		Sounds = {
			Mine = "rbxasset://sounds/swordslash.wav",
			Sell = "rbxasset://sounds/electronicpingshort.wav",
			Upgrade = "rbxasset://sounds/clickfast.wav",
			Rebirth = "rbxasset://sounds/bass.wav",
		},
	},
	Pets = {
		{ Id = "dog", Name = "Perro", Rarity = "Común", Multiplier = 1.25, Cost = 5000 },
		{ Id = "cat", Name = "Gato", Rarity = "Raro", Multiplier = 1.5, Cost = 25000 },
		{ Id = "dragon", Name = "Dragón", Rarity = "Épico", Multiplier = 2, Cost = 150000 },
		{ Id = "phoenix", Name = "Fénix", Rarity = "Legendario", Multiplier = 3, Cost = 1000000 },
		{
			Id = "unicorn",
			Name = "Unicornio",
			Rarity = "Limitado",
			Multiplier = 2.5,
			Cost = 500000,
			EventId = "unicorn_event",
		},
	},
	Eggs = {
		{
			Id = "common_egg",
			Name = "Huevo común",
			Description = "Perro o Gato",
			Cost = 25000,
			Drops = {
				{ PetId = "dog", Weight = 60 },
				{ PetId = "cat", Weight = 40 },
			},
		},
		{
			Id = "rare_egg",
			Name = "Huevo raro",
			Description = "Gato, Dragón o Fénix",
			Cost = 250000,
			Drops = {
				{ PetId = "cat", Weight = 55 },
				{ PetId = "dragon", Weight = 35 },
				{ PetId = "phoenix", Weight = 10 },
			},
		},
	},
	PetFusion = {
		-- Con 3 copias (la base + 2 repetidas) subes la mascota un nivel.
		CopiesRequired = 3,
		MaxLevel = 3,
		BonusPerLevel = 0.5,
	},
	Achievements = {
		{
			Id = "first_ore",
			Name = "Primer golpe",
			Description = "Mina tu primer mineral",
			Stat = "totalMined",
			Goal = 1,
			Reward = 100,
		},
		{
			Id = "miner_100",
			Name = "Minero",
			Description = "Mina 100 minerales",
			Stat = "totalMined",
			Goal = 100,
			Reward = 2000,
		},
		{
			Id = "seller_1000",
			Name = "Vendedor",
			Description = "Vende 1.000 minerales",
			Stat = "totalSold",
			Goal = 1000,
			Reward = 10000,
		},
		{
			Id = "earner_100k",
			Name = "Empresario",
			Description = "Gana 100.000 $ vendiendo",
			Stat = "totalEarned",
			Goal = 100000,
			Reward = 20000,
		},
		{
			Id = "explorer_3",
			Name = "Explorador",
			Description = "Desbloquea 3 zonas",
			Stat = "zones",
			Goal = 3,
			Reward = 5000,
		},
		{
			Id = "rebirth_1",
			Name = "Renacido",
			Description = "Haz tu primer rebirth",
			Stat = "rebirths",
			Goal = 1,
			Reward = 25000,
		},
		{
			Id = "pets_3",
			Name = "Coleccionista",
			Description = "Consigue 3 mascotas",
			Stat = "pets",
			Goal = 3,
			Reward = 50000,
		},
	},
	Daily = {
		Count = 3,
		Missions = {
			{
				Id = "mine_25",
				Name = "Picar piedra",
				Description = "Mina 25 minerales",
				Stat = "mined",
				Goal = 25,
				Reward = 500,
			},
			{
				Id = "mine_100",
				Name = "Turno completo",
				Description = "Mina 100 minerales",
				Stat = "mined",
				Goal = 100,
				Reward = 2500,
			},
			{
				Id = "sell_50",
				Name = "Buen viaje",
				Description = "Vende 50 minerales",
				Stat = "sold",
				Goal = 50,
				Reward = 1000,
			},
			{
				Id = "sell_250",
				Name = "Mayorista",
				Description = "Vende 250 minerales",
				Stat = "sold",
				Goal = 250,
				Reward = 5000,
			},
			{
				Id = "earn_5k",
				Name = "Caja del día",
				Description = "Gana 5.000 $ vendiendo",
				Stat = "earned",
				Goal = 5000,
				Reward = 1500,
			},
			{
				Id = "earn_25k",
				Name = "Gran jornada",
				Description = "Gana 25.000 $ vendiendo",
				Stat = "earned",
				Goal = 25000,
				Reward = 6000,
			},
			{
				Id = "rebirth_1",
				Name = "Nuevo comienzo",
				Description = "Haz un rebirth hoy",
				Stat = "rebirths",
				Goal = 1,
				Reward = 8000,
			},
			{
				Id = "zone_1",
				Name = "Ruta nueva",
				Description = "Desbloquea una zona hoy",
				Stat = "zones",
				Goal = 1,
				Reward = 3000,
			},
		},
	},
	Weekly = {
		Count = 3,
		Missions = {
			{
				Id = "mine_1000",
				Name = "Minero semanal",
				Description = "Mina 1.000 minerales",
				Stat = "mined",
				Goal = 1000,
				Reward = 50000,
			},
			{
				Id = "mine_3000",
				Name = "Turno épico",
				Description = "Mina 3.000 minerales",
				Stat = "mined",
				Goal = 3000,
				Reward = 120000,
			},
			{
				Id = "sell_2000",
				Name = "Mayorista semanal",
				Description = "Vende 2.000 minerales",
				Stat = "sold",
				Goal = 2000,
				Reward = 75000,
			},
			{
				Id = "earn_250k",
				Name = "Caja fuerte",
				Description = "Gana 250.000 $ vendiendo",
				Stat = "earned",
				Goal = 250000,
				Reward = 100000,
			},
			{
				Id = "earn_1m",
				Name = "Magnate",
				Description = "Gana 1.000.000 $ vendiendo",
				Stat = "earned",
				Goal = 1000000,
				Reward = 300000,
			},
			{
				Id = "rebirth_3",
				Name = "Renacer x3",
				Description = "Haz 3 rebirths esta semana",
				Stat = "rebirths",
				Goal = 3,
				Reward = 150000,
			},
			{
				Id = "zones_2",
				Name = "Cartógrafo",
				Description = "Desbloquea 2 zonas esta semana",
				Stat = "zones",
				Goal = 2,
				Reward = 120000,
			},
			{
				Id = "sell_5000",
				Name = "Rey del mercado",
				Description = "Vende 5.000 minerales",
				Stat = "sold",
				Goal = 5000,
				Reward = 200000,
			},
		},
	},
	Streak = {
		-- Recompensa por día consecutivo; al pasar de 7 vuelve al día 1.
		Rewards = { 500, 1000, 2000, 3500, 6000, 10000, 20000 },
	},
	Events = {
		{
			Id = "gold_rush",
			Name = "Fiebre del oro",
			Description = "Las ventas pagan x2 durante todo el día",
			Kind = "sell",
			Multiplier = 2,
		},
		{
			Id = "rich_vein",
			Name = "Veta rica",
			Description = "Minar da el doble de mineral durante todo el día",
			Kind = "ore",
			Multiplier = 2,
		},
		{
			Id = "unicorn_event",
			Name = "Unicornio salvaje",
			Description = "Mascota limitada disponible solo hoy",
			Kind = "pet",
			Multiplier = 1,
			PetId = "unicorn",
		},
		{
			Id = "calm_day",
			Name = "Día tranquilo",
			Description = "Sin bonus hoy: buen momento para renacer",
			Kind = "none",
			Multiplier = 1,
		},
	},
	Zones = {
		{ Name = "Cantera", OreValue = 5, UnlockCost = 0 },
		{ Name = "Cueva", OreValue = 15, UnlockCost = 500 },
		{ Name = "Volcán", OreValue = 40, UnlockCost = 5000 },
		{ Name = "Cristal", OreValue = 120, UnlockCost = 50000 },
		{ Name = "Abismo", OreValue = 400, UnlockCost = 400000 },
		{ Name = "Estelar", OreValue = 1200, UnlockCost = 3000000 },
	},
	Data = {
		StoreName = "PlayerData",
		-- true: en Studio usa ProfileStore.Mock (no toca datos reales).
		-- Ponlo en false y activa "Studio Access to API Services" para probar guardado real.
		UseMockInStudio = true,
	},
}

return table.freeze(Config)
