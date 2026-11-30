--!strict
-- Tipos compartidos entre cliente y servidor.

--- Estado autoritativo de un jugador (vive en el servidor).
export type PlayerState = {
	cash: number,
	ore: number,
	level: number,
}

--- Lo que el servidor envía al cliente para pintar el HUD.
export type StatePayload = {
	cash: number,
	ore: number,
	capacity: number,
	level: number,
	message: string?,
}

return {}
