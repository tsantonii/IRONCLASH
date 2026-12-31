--!strict
--[[
	RobotsBench: the robot's side of the Robots screen
	Owner: Person 3 (World, UI and Events)

	At the top, always there: the robot presets, "Equip best" and the robot's five slots. Below them, when no part is
	selected, the robot itself with its rating and a pinned row: fight with this one, or delete it.

	  local bench = RobotsBench.new(parent, { PickRobot(id), NewRobot(), EquipBest(), PickSlot(slot, item?), Use(robot), Delete(robot) })
	  bench.Top, bench.View     the two frames; the screen places them
	  bench.Render(robot, parts, viewing, slot, uid)
	      parts = { [slot] = item }, viewing = the robot view is on show, slot and uid = what is picked in the list
	  bench.Layout(short) -> height of Top
	  bench.Gains(before, after)     what got better, over the robot
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ActionButton = require(script.Parent.Parent.Components.ActionButton)
local Fluid = require(script.Parent.Parent.Components.Fluid)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local StatPop = require(script.Parent.Parent.Components.StatPop)
local BestParts = require(ReplicatedStorage.Shared.BestParts)

local Theme = Ui.Theme
local P = Ui.P

local RobotsBench = {}

export type Parts = { [string]: GameData.Item }
export type Callbacks = {
	PickRobot: (number) -> (),
	NewRobot: () -> (),
	EquipBest: () -> (),
	PickSlot: (string, GameData.Item?) -> (),
	Use: (GameData.Robot) -> (),
	Delete: (GameData.Robot) -> (),
}

local ROW = 44 -- presets and Equip best
local GAP = 6
local BEST = 138

function RobotsBench.new(parent: Instance, callbacks: Callbacks): any
	local top = Ui.make("Frame", { Name = "RobotTop", BackgroundTransparency = 1, Parent = parent })
	local presets: ScrollingFrame = Ui.make("ScrollingFrame", { Name = "Presets", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, -BEST - 8, 0, ROW), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = 3, ScrollBarImageColor3 = P.Steel600, Parent = top })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2), Parent = presets })
	Ui.list(presets, Enum.FillDirection.Horizontal, 6, nil, Enum.VerticalAlignment.Center)
	local best = ActionButton.new({ Name = "EquipBest", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(BEST, ROW), Parent = top }, "Accent", nil, callbacks.EquipBest)
	best.Set("Equip best")

	local slots = Ui.make("Frame", { Name = "Slots", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, ROW + GAP), Parent = top })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.2, -5, 1, 0), CellPadding = UDim2.fromOffset(6, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = slots })
	type Tile = { Button: TextButton, Stroke: UIStroke, Picture: Frame?, Key: string, Empty: TextLabel, Item: GameData.Item? }
	local tiles: { [string]: Tile } = {}
	for i, slot in GameData.GetSlots() do
		local button: TextButton = Ui.make("TextButton", { Name = slot, Text = "", AutoButtonColor = true, BackgroundColor3 = P.Steel900, BorderSizePixel = 0, LayoutOrder = i, Parent = slots })
		Ui.corner(button, 8)
		Ui.sounds(button)
		local caption = Ui.label({ Text = slot, Font = Theme.Fonts.Heading, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 3, 1, -2), Size = UDim2.new(1, -6, 0, 17), Parent = button })
		Fluid.fitText(caption, 13)
		local tile: Tile = {
			Button = button,
			Stroke = Ui.stroke(button, P.Steel600, 2),
			Picture = nil,
			Key = "",
			Empty = Ui.label({ Text = "+", Font = Theme.Fonts.Display, TextSize = 24, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.new(1, 0, 1, -18), Parent = button }),
			Item = nil,
		}
		tiles[slot] = tile
		button.Activated:Connect(function()
			callbacks.PickSlot(slot, tile.Item)
		end)
	end

	-- The robot, when no part is selected.
	local view = Ui.make("Frame", { Name = "RobotView", BackgroundTransparency = 1, Parent = parent })
	local preview, setPreview = PartIcon.robot({ Name = "RobotPreview", Position = UDim2.fromOffset(8, 8), Size = UDim2.new(0.56, -8, 1, -84), Parent = view }, {})
	Ui.stroke(preview, P.Steel600, 1.5, 0.3)
	local pops = Ui.make("Frame", { Name = "StatPops", BackgroundTransparency = 1, Position = preview.Position, Size = preview.Size, ZIndex = 10, Parent = view })
	local facts = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0.56, 14, 0, 8), Size = UDim2.new(0.44, -22, 1, -84), Parent = view })
	Ui.make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center, Parent = facts })
	local title = Ui.label({ Text = "", Font = Theme.Fonts.Display, TextSize = 22, LayoutOrder = 1, Parent = facts })
	Ui.label({ Text = "Power rating", TextSize = 14, TextColor3 = P.Steel400, LayoutOrder = 2, Parent = facts })
	local rating = Ui.label({ Text = "0", Font = Theme.Fonts.Display, TextSize = 38, TextColor3 = P.ElectricBlue, LayoutOrder = 3, Parent = facts })
	local ready = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextSize = 16, LayoutOrder = 4, Parent = facts })
	Ui.label({ Text = "Tap a part to upgrade, repair or sell it.", TextSize = 14, TextColor3 = P.Steel400, LayoutOrder = 5, Parent = facts })
	local shown: GameData.Robot? = nil
	local bar = Ui.make("Frame", { Name = "RobotActions", BackgroundColor3 = P.Steel800, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 68), Parent = view })
	Ui.corner(bar, 10)
	local use = ActionButton.new({ Name = "FightWithThis", Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -130, 1, -16), Parent = bar }, "Primary", nil, function()
		if shown then
			callbacks.Use(shown)
		end
	end)
	local delete = ActionButton.new({ Name = "DeleteRobot", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(104, 52), Parent = bar }, "Danger", nil, function()
		if shown then
			callbacks.Delete(shown)
		end
	end)

	local bench = { Top = top, View = view }
	local presetKey, previewKey = "", ""

	function bench.Layout(short: boolean): number
		local tile = if short then 52 else 92
		slots.Size = UDim2.new(1, 0, 0, tile)
		top.Size = UDim2.new(1, 0, 0, ROW + GAP + tile)
		title.TextSize = if short then 18 else 22
		rating.TextSize = if short then 28 else 38
		return ROW + GAP + tile
	end

	local function renderPresets(robot: GameData.Robot?, viewing: boolean)
		local robots = GameData.GetRobots()
		local keys = { tostring(GameData.GetMaxRobots()), tostring(viewing), robot and tostring(robot.Id) or "" }
		for _, r in robots do
			table.insert(keys, r.Id .. tostring(r.Active))
		end
		local key = table.concat(keys, "|")
		if key == presetKey then
			return
		end
		presetKey = key
		for _, c in presets:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		for i, r in robots do
			local on = robot ~= nil and r.Id == robot.Id
			-- The one on the workbench says its whole name; the others are short, so many fit.
			local b = Ui.button({ Name = "Robot" .. r.Id, Text = (if on then r.Name else tostring(r.Id)) .. (if r.Active then " ★" else ""), TextSize = 15, Size = UDim2.fromOffset(if on then 112 else 50, 40), LayoutOrder = i, Parent = presets }, if on and viewing then "Primary" else "Ghost")
			if on and not viewing then
				local edge = b:FindFirstChildOfClass("UIStroke")
				if edge then
					edge.Color, edge.Thickness = P.ElectricBlue, 2.5
				end
			end
			b.Activated:Connect(function()
				callbacks.PickRobot(r.Id)
			end)
		end
		if #robots > 0 and #robots < GameData.GetMaxRobots() then
			Ui.button({ Name = "NewRobot", Text = "+", Font = Theme.Fonts.Display, TextSize = 22, Size = UDim2.fromOffset(44, 40), LayoutOrder = 90, Parent = presets }, "Ghost").Activated:Connect(callbacks.NewRobot)
		end
	end

	function bench.Render(robot: GameData.Robot?, parts: Parts, viewing: boolean, slot: string, uid: string?)
		shown = robot
		renderPresets(robot, viewing)
		best.Set("Equip best", nil, if robot then nil else "")
		local visual, filled, keys = {}, 0, {}
		for _, name in GameData.GetSlots() do
			local tile, item = tiles[name], parts[name]
			local key = if item then item.Uid .. math.floor(item.Condition / 5) else ""
			tile.Item = item
			if item then
				filled += 1
				visual[name] = item.Model
			end
			table.insert(keys, key)
			if key ~= tile.Key then
				tile.Key = key
				if tile.Picture then
					tile.Picture:Destroy()
					tile.Picture = nil
				end
				if item then
					tile.Picture = PartIcon.part({ Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -23), Active = false, Parent = tile.Button }, item.Model)
				end
			end
			tile.Empty.Visible = item == nil
			local picked = (item ~= nil and item.Uid == uid) or (item == nil and slot == name)
			tile.Stroke.Color = if picked then P.White elseif item then Theme.GetRarity(item.Rarity).Color else P.Steel600
			tile.Stroke.Thickness = if picked then 3 else 2
		end

		view.Visible = viewing
		local key = table.concat(keys, "|")
		if key ~= previewKey then
			previewKey = key
			setPreview(visual)
		end
		local total = #GameData.GetSlots()
		title.Text = if robot then robot.Name else (if GameData.IsReady() then "No robot yet" else "Loading...")
		rating.Text = Ui.formatNumber(if filled > 0 then BestParts.power(parts) else 0)
		ready.Text = if filled == total then "✓ Ready to fight" else string.format("%d of %d slots filled", filled, total)
		ready.TextColor3 = if filled == total then P.SuccessGreen else P.NeonOrange
		if robot and robot.Active then
			use.Set("★ Fights for you", nil, "")
		else
			use.Set("Fight with this robot", nil, if robot then nil else "")
		end
		delete.Set("Delete", nil, if #GameData.GetRobots() <= 1 then "Your only one" else nil)
	end

	function bench.Gains(before: Parts, after: Parts)
		StatPop.Play(pops, BestParts.gains(before, after, GameData.GetSlots()), BestParts.power(after) - BestParts.power(before))
	end

	return bench
end

return RobotsBench
