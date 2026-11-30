--!strict
-- Configuración central del juego. Solo datos, sin APIs de Roblox,
-- para que pueda probarse fuera del motor (Lune).
--
-- Regla: aquí NO va lógica, solo valores que quieras ajustar rápido.

export type LogLevel = "Debug" | "Info" | "Warn" | "Error"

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
}

local Config: Config = {
	Game = {
		Name = "Robloxdamian",
		Version = "0.1.0",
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
}

return table.freeze(Config)
