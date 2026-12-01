--!strict
-- Efectos visuales y sonoros creados desde el servidor (se replican a todos).
-- Son puramente decorativos: si un asset falta, el juego sigue funcionando.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Logger = require(Shared:WaitForChild("Logger"))

local log = Logger.new("FxService")

local FxService = {
	name = "FxService",
}

local effects: Folder? = nil

local function effectsFolder(): Folder
	local current = effects
	if current and current.Parent then
		return current
	end

	local existing = Workspace:FindFirstChild("Effects")
	if existing and existing:IsA("Folder") then
		effects = existing
		return existing
	end

	local created = Instance.new("Folder")
	created.Name = "Effects"
	created.Parent = Workspace
	effects = created
	return created
end

local function tempPart(position: Vector3): Part
	local part = Instance.new("Part")
	part.Name = "Fx"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Position = position
	part.Parent = effectsFolder()
	return part
end

--- Explosión de chispas del color indicado.
function FxService.burst(position: Vector3, color: Color3, count: number)
	if not Config.Fx.Enabled then
		return
	end

	local part = tempPart(position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Burst"
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.6
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.35, 0.6)
	emitter.Speed = NumberRange.new(8, 14)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -30, 0)
	emitter.Drag = 1.5
	emitter.Rate = 0
	emitter.Parent = part
	emitter:Emit(math.max(count, 1))

	Debris:AddItem(part, 2)
end

--- Texto flotante que sube y se desvanece (ej. "+250").
function FxService.floatingText(position: Vector3, text: string, color: Color3)
	if not Config.Fx.Enabled then
		return
	end

	local part = tempPart(position)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FxLabel"
	billboard.Size = UDim2.fromOffset(240, 42)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 90
	billboard.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.25
	label.TextScaled = true
	label.Parent = billboard

	local info = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(part, info, { Position = position + Vector3.new(0, 5, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()

	Debris:AddItem(part, 1.3)
end

--- Sonido 3D en una posición (con pequeña variación de tono).
function FxService.playSound(position: Vector3, soundId: string, volume: number?)
	if not Config.Fx.Enabled or soundId == "" then
		return
	end

	local part = tempPart(position)

	local sound = Instance.new("Sound")
	sound.Name = "FxSound"
	sound.SoundId = soundId
	sound.Volume = volume or 0.5
	sound.PlaybackSpeed = 0.9 + math.random() * 0.2
	sound.RollOffMinDistance = 5
	sound.RollOffMaxDistance = 70
	sound.Parent = part
	sound:Play()

	Debris:AddItem(part, 4)
end

function FxService.start()
	log:info(if Config.Fx.Enabled then "Efectos activados" else "Efectos desactivados")
end

return FxService
