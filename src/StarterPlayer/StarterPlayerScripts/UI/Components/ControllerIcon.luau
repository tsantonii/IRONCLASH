--!strict
--[[
	ControllerIcon
	Owner: Person 3 (World, UI and Events)

	The picture of a controller (Config.Controllers), drawn from frames in its own colours. Epic and better ones
	have glowing edges that move; "Reduce effects" stops them.

	  ControllerIcon.new({ Size (about 7 wide : 5 high), Position?, ..., Parent }, id, locked?) -> Frame
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local Controllers = require(ReplicatedStorage.Config.Controllers)
local Rarities = require(ReplicatedStorage.Config.Rarities) :: any

local ControllerIcon = {}

local function shape(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, round: number, z: number, rotation: number?): Frame
	local f = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h), BackgroundColor3 = color, BorderSizePixel = 0, Rotation = rotation or 0, ZIndex = z, Parent = parent })
	Ui.make("UICorner", { CornerRadius = UDim.new(round, 0), Parent = f })
	return f
end

function ControllerIcon.new(props: { [string]: any }, id: string, locked: boolean?): Frame
	local controller = Controllers.List[id]
	local look = controller.Look
	local grey = Color3.fromRGB(58, 64, 76)
	local function paint(color: Color3): Color3
		return if locked then grey:Lerp(color, 0.12) else color
	end
	local merged: { [string]: any } = { Name = "Controller", BackgroundTransparency = 1 }
	for k, v in props do
		merged[k] = v
	end
	local root: Frame = Ui.make("Frame", merged)
	local order = Rarities.Tiers[controller.Rarity].Order
	local body, dark, accent, accent2 = paint(look.Body), paint(look.Dark), paint(look.Accent), paint(look.Accent2)

	-- Shoulder buttons behind, then the grips and the body between them.
	shape(root, 0.24, 0.2, 0.26, 0.2, dark, 0.4, 1)
	shape(root, 0.76, 0.2, 0.26, 0.2, dark, 0.4, 1)
	for side = -1, 1, 2 do
		local grip = shape(root, 0.5 + side * 0.33, 0.6, 0.27, 0.72, Color3.new(1, 1, 1), 0.5, 2, side * -16)
		Ui.gradient(grip, { body, body:Lerp(dark, 0.55) }, false, 90)
	end
	local plate = shape(root, 0.5, 0.42, 0.78, 0.5, Color3.new(1, 1, 1), 0.42, 3)
	Ui.gradient(plate, { body:Lerp(Color3.new(1, 1, 1), 0.22), body, body:Lerp(dark, 0.35) }, false, 90)
	if order >= Rarities.Tiers.Epic.Order and not locked then
		local edge = Ui.make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1.6, Parent = plate })
		Ui.gradient(edge, { accent, accent2, accent }, true)
	end
	-- Direction pad, four buttons, two sticks, and a light in the middle.
	shape(root, 0.27, 0.36, 0.17, 0.075, dark, 0.3, 4)
	shape(root, 0.27, 0.36, 0.055, 0.23, dark, 0.3, 4)
	for i, at in { { 0, -0.1 }, { 0.068, 0 }, { 0, 0.1 }, { -0.068, 0 } } do
		shape(root, 0.73 + at[1], 0.36 + at[2], 0.06, 0.085, if i % 2 == 1 then accent else accent2, 0.5, 4)
	end
	for side = -1, 1, 2 do
		shape(root, 0.5 + side * 0.125, 0.55, 0.14, 0.2, dark, 0.5, 4)
		shape(root, 0.5 + side * 0.125, 0.535, 0.09, 0.13, body:Lerp(accent, 0.45), 0.5, 5)
	end
	shape(root, 0.5, 0.31, 0.15, 0.06, accent, 0.5, 4)
	return root
end

return ControllerIcon
