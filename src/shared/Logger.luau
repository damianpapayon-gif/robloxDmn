--!strict
-- Logger ligero con niveles y ámbito (scope).
--
-- Uso:
--   local log = Logger.new("Server")
--   log:info("Servidor iniciado")
--   log:debug("Valor:", someValue)  -- valores extra se concatenan
--
-- El nivel mínimo se controla con Config.Logging.MinLevel.

local Config = require(script.Parent.Config)

local LEVEL_VALUES = {
	Debug = 10,
	Info = 20,
	Warn = 30,
	Error = 40,
}

export type Logger = {
	scope: string,
	debug: (self: Logger, message: string, ...any) -> (),
	info: (self: Logger, message: string, ...any) -> (),
	warn: (self: Logger, message: string, ...any) -> (),
	error: (self: Logger, message: string, ...any) -> (),
}

local Logger = {}
Logger.__index = Logger

local function joinArgs(message: string, ...: any): string
	local parts = { message }
	for index = 1, select("#", ...) do
		parts[#parts + 1] = tostring((select(index, ...)))
	end
	return table.concat(parts, " ")
end

function Logger.new(scope: string): Logger
	local self = setmetatable({}, Logger) :: any
	self.scope = scope
	return self
end

function Logger:_write(level: string, message: string, ...: any)
	local minLevel = LEVEL_VALUES[Config.Logging.MinLevel] or LEVEL_VALUES.Info
	local levelValue = LEVEL_VALUES[level] or LEVEL_VALUES.Info
	if levelValue < minLevel then
		return
	end

	local text = string.format("[%s][%s] %s", self.scope, level, joinArgs(message, ...))
	if level == "Warn" or level == "Error" then
		warn(text)
	else
		print(text)
	end
end

function Logger:debug(message: string, ...: any)
	self:_write("Debug", message, ...)
end

function Logger:info(message: string, ...: any)
	self:_write("Info", message, ...)
end

function Logger:warn(message: string, ...: any)
	self:_write("Warn", message, ...)
end

function Logger:error(message: string, ...: any)
	self:_write("Error", message, ...)
end

return Logger
