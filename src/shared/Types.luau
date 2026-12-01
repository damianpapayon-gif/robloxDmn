--!strict
-- Tipos compartidos entre cliente y servidor.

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
	multiplier: number,
	message: string?,
}

return {}
