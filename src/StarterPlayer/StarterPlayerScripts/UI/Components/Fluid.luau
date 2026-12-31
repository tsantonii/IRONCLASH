--!strict
--[[
	Fluid
	Owner: Person 3 (World, UI and Events)

	Sizes in the units a screen is built in. AbsoluteSize is in pixels, which include every UIScale above a frame;
	these take that out again, so "1100 units wide" means the same on a phone and on a big monitor.

	  Fluid.size(gui) -> Vector2           its size in units
	  Fluid.scale(gui) -> number           pixels per unit
	  Fluid.watch(gui, fn(size))           now and whenever that size changes (not while the window only grows or shrinks)
	  Fluid.fitText(label, most, least?)   text as large as its box allows, up to `most` units (a UITextSizeConstraint counts
	                                       pixels, so on its own it would be too small on a big monitor)
	  Fluid.NARROW, Fluid.SHORT            under this width / height a screen uses its phone layout
]]

local Fluid = {}

Fluid.NARROW = 1100
Fluid.SHORT = 480

function Fluid.scale(gui: Instance): number
	local scale = 1
	local at: Instance? = gui
	while at and (at:IsA("GuiObject") or at:IsA("LayerCollector")) do
		local own = at:FindFirstChildOfClass("UIScale")
		if own then
			scale *= own.Scale
		end
		at = at.Parent
	end
	return math.max(scale, 0.001)
end

function Fluid.size(gui: GuiObject): Vector2
	return gui.AbsoluteSize / Fluid.scale(gui)
end

function Fluid.watch(gui: GuiObject, fn: (Vector2) -> ())
	local last = Vector2.zero
	local function check()
		local size = Fluid.size(gui)
		if size.X > 1 and size.Y > 1 and (math.abs(size.X - last.X) > 2 or math.abs(size.Y - last.Y) > 2) then
			last = size
			fn(size)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(check)
	check()
	task.defer(check)
end

function Fluid.fitText(label: TextLabel | TextButton, most: number, least: number?): (number) -> ()
	local limit = Instance.new("UITextSizeConstraint")
	local function update()
		local scale = Fluid.scale(label)
		limit.MaxTextSize = math.max(1, math.floor(most * scale + 0.5))
		limit.MinTextSize = math.clamp(math.floor((least or 9) * scale), 1, limit.MaxTextSize)
	end
	update()
	limit.Parent = label
	label.TextScaled = true
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	return function(size: number)
		most = size
		update()
	end
end

return Fluid
