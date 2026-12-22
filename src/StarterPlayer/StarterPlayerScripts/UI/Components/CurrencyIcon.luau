--!strict
--[[
	CurrencyIcon
	Owner: Person 3 (World, UI and Events)

	The pictures of the currencies, drawn from frames so they stay sharp at any size, each with its own small
	movement: Scrap is a gear that keeps turning, Credits a coin that catches the light and now and then spins,
	Cores a crystal that breathes light with a spark going round it. Event Tokens are a rocking medal.
	With "Reduce effects" on they stand still.

	  CurrencyIcon.new({ Size = 28, Position?, AnchorPoint?, LayoutOrder?, ZIndex?, Parent }, "Scrap") -> Frame
	  CurrencyIcon.onButton(button, "Credits", size?)   at the left end of a price button
	  CurrencyIcon.bump(icon)            a little jump, when the amount goes up
	  CurrencyIcon.Colors[id]            the currency's main colour
]]

local RunService = game:GetService("RunService")

local Ui = require(script.Parent.Parent.Lib.Ui)
local Settings = require(script.Parent.Parent.Lib.Settings)

local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)

local CurrencyIcon = {}

CurrencyIcon.Colors = {
	Scrap = rgb(255, 146, 54), Credits = rgb(64, 178, 255), Cores = rgb(176, 104, 255), EventTokens = rgb(255, 206, 92),
} :: { [string]: Color3 }

type Mover = (t: number) -> ()
local moving: { [Frame]: Mover } = {}
local running = false

local function run()
	if running then
		return
	end
	running = true
	local since = 0
	RunService.PreRender:Connect(function(dt)
		since += dt
		if since < 1 / 30 or Settings.Get("ReduceEffects") then
			return
		end
		since = 0
		local now = os.clock()
		for _, move in moving do
			move(now)
		end
	end)
end

-- A centred shape; sizes and places are fractions of its parent.
local function shape(parent: Instance, w: number, h: number, color: Color3, round: number?, extra: { [string]: any }?): Frame
	local f = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(w, h), BackgroundColor3 = color, BorderSizePixel = 0 })
	for k, v in extra or {} do
		(f :: any)[k] = v
	end
	if round then
		Ui.make("UICorner", { CornerRadius = UDim.new(round, 0), Parent = f })
	end
	f.Parent = parent
	return f
end

local function shade(parent: Instance, top: Color3, bottom: Color3, rotation: number?): UIGradient
	return Ui.make("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = rotation or 90, Parent = parent })
end

-- A band of light over a shape. Returns a setter: 0..1 across it.
local function shine(parent: Instance, round: number, rotation: number): (number) -> ()
	local f = shape(parent, 1, 1, WHITE, round, { ZIndex = 5 })
	local g = Ui.make("UIGradient", {
		Rotation = rotation,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(0.6, 1), NumberSequenceKeypoint.new(1, 1) }),
		Offset = Vector2.new(-1, 0),
		Parent = f,
	})
	return function(a: number)
		g.Offset = Vector2.new(-1 + 2 * a, 0)
	end
end

local BUILD: { [string]: (Frame) -> Mover } = {}

function BUILD.Scrap(root)
	local wheel = shape(root, 1, 1, WHITE, nil, { BackgroundTransparency = 1 })
	for i = 0, 3 do
		shade(shape(wheel, 0.25, 0.98, WHITE, 0.25, { Rotation = i * 45 }), rgb(255, 178, 96), rgb(206, 92, 24), 90 - i * 45)
	end
	shade(shape(root, 0.74, 0.74, WHITE, 0.5, { ZIndex = 2 }), rgb(255, 190, 110), rgb(224, 104, 30))
	local rim = shape(root, 0.52, 0.52, rgb(120, 48, 14), 0.5, { ZIndex = 3 })
	shade(shape(rim, 0.62, 0.62, WHITE, 0.5, { ZIndex = 3 }), rgb(46, 30, 26), rgb(88, 48, 28))
	local glint = shine(shape(root, 0.74, 0.74, WHITE, 0.5, { ZIndex = 4, BackgroundTransparency = 1, ClipsDescendants = true }), 0.5, 25)
	return function(t)
		wheel.Rotation = t * 26 % 360
		glint(math.min(1, (t % 4.2) / 0.9))
	end
end

function BUILD.Credits(root)
	local coin = shape(root, 0.96, 0.96, WHITE, 0.5)
	shade(coin, rgb(150, 226, 255), rgb(24, 104, 220))
	local face = shape(coin, 0.76, 0.76, WHITE, 0.5, { ZIndex = 2 })
	shade(face, rgb(28, 112, 226), rgb(70, 186, 255))
	-- The mark: two bars through a small diamond.
	shape(face, 0.36, 0.36, WHITE, 0.12, { Rotation = 45, ZIndex = 3 })
	shape(face, 0.13, 0.13, rgb(28, 112, 226), 0.1, { Rotation = 45, ZIndex = 4 })
	shape(face, 0.1, 0.18, WHITE, 0.4, { Position = UDim2.fromScale(0.5, 0.14), ZIndex = 3 })
	shape(face, 0.1, 0.18, WHITE, 0.4, { Position = UDim2.fromScale(0.5, 0.86), ZIndex = 3 })
	local glint = shine(coin, 0.5, 30)
	return function(t)
		glint(math.min(1, (t % 3.4) / 0.8))
		local spin = (t % 7) / 0.9 -- one turn every seven seconds
		coin.Size = UDim2.fromScale(0.96 * (if spin < 1 then math.max(0.06, math.abs(math.cos(spin * math.pi))) else 1), 0.96)
	end
end

function BUILD.Cores(root)
	local halo = shape(root, 1.12, 1.12, rgb(150, 70, 255), 0.5, { BackgroundTransparency = 0.75, ZIndex = 0 })
	local gem = shape(root, 0.68, 0.68, WHITE, 0.14, { Rotation = 45 })
	shade(gem, rgb(226, 170, 255), rgb(104, 40, 226), 45)
	local facet = shape(gem, 0.56, 0.56, WHITE, 0.12, { ZIndex = 2 })
	shade(facet, rgb(120, 56, 236), rgb(214, 160, 255), 45)
	local heart = shape(gem, 0.26, 0.26, WHITE, 0.2, { ZIndex = 3 })
	local spark = shape(root, 0.13, 0.13, rgb(255, 232, 255), 0.5, { ZIndex = 4 })
	return function(t)
		local breath = 0.5 + 0.5 * math.sin(t * 2.2)
		halo.BackgroundTransparency = 0.86 - 0.22 * breath
		halo.Size = UDim2.fromScale(0.98 + 0.2 * breath, 0.98 + 0.2 * breath)
		heart.BackgroundTransparency = 0.45 - 0.45 * breath
		local a = t * 1.9
		spark.Position = UDim2.fromScale(0.5 + 0.47 * math.cos(a), 0.5 + 0.47 * math.sin(a) * 0.55)
		spark.ZIndex = if math.sin(a) > 0 then 4 else 0
	end
end

function BUILD.EventTokens(root)
	local medal = shape(root, 0.94, 0.94, WHITE, 0.5)
	shade(medal, rgb(255, 236, 160), rgb(226, 142, 30))
	local face = shape(medal, 0.76, 0.76, WHITE, 0.5, { ZIndex = 2 })
	shade(face, rgb(222, 60, 88), rgb(150, 22, 60))
	for i = 0, 2 do
		shape(face, 0.12, 0.74, rgb(255, 244, 214), 0.5, { Rotation = i * 60, ZIndex = 3 })
	end
	local glint = shine(medal, 0.5, 30)
	return function(t)
		medal.Rotation = 10 * math.sin(t * 1.6)
		glint(math.min(1, (t % 3.8) / 0.8))
	end
end

function CurrencyIcon.new(props: { [string]: any }, id: string): Frame
	local size = props.Size or 28
	local root: Frame = Ui.make("Frame", { Name = id .. "Icon", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size) })
	for k, v in props do
		if k ~= "Size" and k ~= "Parent" then
			(root :: any)[k] = v
		end
	end
	Ui.make("UIScale", { Parent = root })
	local move = (BUILD[id] or BUILD.EventTokens)(root)
	moving[root] = move
	root.Destroying:Connect(function()
		moving[root] = nil
	end)
	root.Parent = props.Parent
	run()
	return root
end

-- Puts the icon at the left end of a price button. The words get the room that is left and shrink to fit it,
-- so they never run under the icon, however narrow the button is.
function CurrencyIcon.onButton(button: TextButton, id: string, size: number?): Frame
	local s = size or 22
	local room = 10 + s + 6
	local pad = Ui.make("UIPadding", { PaddingLeft = UDim.new(0, room), PaddingRight = UDim.new(0, 10), Parent = button })
	Ui.make("UITextSizeConstraint", { MaxTextSize = button.TextSize, MinTextSize = 8, Parent = button })
	button.TextScaled = true
	local icon = CurrencyIcon.new({ Size = s, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10 - room, 0.5, 0), Parent = button }, id)
	icon:GetPropertyChangedSignal("Visible"):Connect(function()
		pad.PaddingLeft = UDim.new(0, if icon.Visible then room else 10)
	end)
	return icon
end

function CurrencyIcon.bump(icon: Frame)
	local scale = icon:FindFirstChildOfClass("UIScale")
	if scale and not Settings.Get("ReduceEffects") then
		scale.Scale = 1.28
		Ui.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	end
end

return CurrencyIcon
