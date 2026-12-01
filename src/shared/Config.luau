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
	Zones: { Zone },
	Data: {
		StoreName: string,
		UseMockInStudio: boolean,
	},
}

local Config: Config = {
	Game = {
		Name = "Robloxdamian",
		Version = "0.5.0",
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
	},
	Zones = {
		{ Name = "Cantera", OreValue = 5, UnlockCost = 0 },
		{ Name = "Cueva", OreValue = 15, UnlockCost = 500 },
		{ Name = "Volcán", OreValue = 40, UnlockCost = 5000 },
		{ Name = "Cristal", OreValue = 120, UnlockCost = 50000 },
	},
	Data = {
		StoreName = "PlayerData",
		-- true: en Studio usa ProfileStore.Mock (no toca datos reales).
		-- Ponlo en false y activa "Studio Access to API Services" para probar guardado real.
		UseMockInStudio = true,
	},
}

return table.freeze(Config)
