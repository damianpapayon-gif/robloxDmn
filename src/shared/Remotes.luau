--!strict
-- Creación y obtención de remotes. El servidor los crea; el cliente los espera.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FOLDER_NAME = "Remotes"

local Remotes = {}

--- Devuelve (creándola si hace falta) la carpeta de remotes. Solo servidor.
function Remotes.serverFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage
	return folder
end

--- Devuelve (creándolo si hace falta) un RemoteEvent. Solo servidor.
function Remotes.getOrCreateEvent(name: string): RemoteEvent
	local folder = Remotes.serverFolder()
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

--- Devuelve (creándola si hace falta) una RemoteFunction. Solo servidor.
function Remotes.getOrCreateFunction(name: string): RemoteFunction
	local folder = Remotes.serverFolder()
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteFunction") then
		return existing
	end

	local remote = Instance.new("RemoteFunction")
	remote.Name = name
	remote.Parent = folder
	return remote
end

--- Espera un RemoteEvent creado por el servidor. Solo cliente.
function Remotes.waitForEvent(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name) :: RemoteEvent
end

--- Espera una RemoteFunction creada por el servidor. Solo cliente.
function Remotes.waitForFunction(name: string): RemoteFunction
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name) :: RemoteFunction
end

return Remotes
