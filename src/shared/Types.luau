--!strict
-- Tipos compartidos entre cliente y servidor.

--- Lo que el servidor envía al cliente para pintar el HUD.
export type StatePayload = {
	cash: number,
	ore: number,
	capacity: number,
	level: number,
	message: string?,
}

return {}
