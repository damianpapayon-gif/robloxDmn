--!strict
-- Tipos compartidos entre cliente y servidor.

--- Progreso de las misiones diarias del jugador.
export type DailyProgress = {
	day: number,
	mined: number,
	sold: number,
	earned: number,
	rebirths: number,
	zones: number,
	claimed: { string },
}

--- Racha de conexión del jugador.
export type LoginStreak = {
	streak: number,
	lastDay: number,
	best: number,
}

--- Progreso de las misiones semanales del jugador.
export type WeeklyProgress = {
	week: number,
	mined: number,
	sold: number,
	earned: number,
	rebirths: number,
	zones: number,
	claimed: { string },
}

--- Evento temporal activo.
export type GameEvent = {
	Id: string,
	Name: string,
	Description: string,
	Kind: string,
	Multiplier: number,
	PetId: string?,
}

--- Lo que el servidor envía al cliente para pintar el HUD.
export type StatePayload = {
	cash: number,
	ore: number,
	capacity: number,
	level: number,
	rebirths: number,
	speedLevel: number,
	autoMineLevel: number,
	petMultiplier: number,
	equippedPet: string,
	ownedPets: { string },
	equippedPickaxe: string,
	ownedPickaxes: { string },
	pickaxeDamage: number,
	pickaxeCooldown: number,
	petLevels: { [string]: number },
	petCopies: { [string]: number },
	totalMined: number,
	totalSold: number,
	totalEarned: number,
	unlockedZones: { number },
	achievements: { string },
	daily: DailyProgress,
	weekly: WeeklyProgress,
	login: LoginStreak,
	event: GameEvent,
	multiplier: number,
	message: string?,
}

return {}
