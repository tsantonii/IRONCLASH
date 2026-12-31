--!strict
--[[
	PartGrid
	Owner: Person 3 (World, UI and Events)

	A scrolling grid of the player's parts that stays quick with hundreds of them and never jumps: every part keeps its
	own card for as long as the player has it, so a filter, a sort, an upgrade or a sale only moves or changes cards.
	The cards in sight are made at once, the others a few per frame.

	  local grid = PartGrid.new(parent, onTap(item))
	  grid.Frame                      the ScrollingFrame (place and size it)
	  grid.Set(list, inventory)       what to show, in order; inventory = every part there is, { [uid] = item }
	  grid.Mark(fn)                   fn(item) -> "Selected" | "Picked" | "Dim" | nil, asked for every card
	  grid.Reveal(uid)                scrolls to that part if it is out of sight
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ItemCard = require(script.Parent.ItemCard)
local Fluid = require(script.Parent.Fluid)

local Theme = Ui.Theme
local P = Ui.P

local PartGrid = {}

local GAP = 8
local EDGE = 4 -- room for the borders of the outer cards
local CARDS_PER_FRAME = 6

type Cell = { Frame: Frame, Look: string, Card: TextButton?, Item: GameData.Item }

local function look(item: GameData.Item): string
	return table.concat({ item.DefinitionId, item.Rarity, item.Mutation, item.Variant, item.Tag or "", tostring(math.floor(item.Condition / 10)) }, "|")
end

function PartGrid.new(parent: Instance, onTap: (GameData.Item) -> ()): any
	local frame: ScrollingFrame = Ui.make("ScrollingFrame", {
		Name = "Parts", BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 6, ScrollBarImageColor3 = P.Steel600, Parent = parent,
	})
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, EDGE), PaddingLeft = UDim.new(0, EDGE), PaddingRight = UDim.new(0, EDGE + 8), PaddingBottom = UDim.new(0, EDGE), Parent = frame })
	local layout: UIGridLayout = Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(132, 150), CellPadding = UDim2.fromOffset(GAP, GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })

	local cells: { [string]: Cell } = {}
	local shown: { string } = {} -- uids in the order they are on show
	local columns = 4
	local marker: ((GameData.Item) -> string?)? = nil
	local filling = false

	local function mark(cell: Cell)
		local card = cell.Card
		if not card then
			return
		end
		local kind = marker and marker(cell.Item)
		if card:GetAttribute("Mark") == kind then
			return
		end
		card:SetAttribute("Mark", kind)
		for _, name in { "Ring", "Tick", "Shade" } do
			local old = card:FindFirstChild(name)
			if old then
				old:Destroy()
			end
		end
		if kind == "Selected" or kind == "Picked" then
			local ring = Ui.make("Frame", { Name = "Ring", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = card })
			Ui.corner(ring, 10)
			Ui.stroke(ring, if kind == "Picked" then P.SuccessGreen else P.White, 3.5)
		end
		if kind == "Picked" then
			local tick = Ui.make("TextLabel", { Name = "Tick", Text = "✓", Font = Theme.Fonts.Display, TextSize = 26, TextColor3 = P.White, BackgroundColor3 = P.SuccessGreen, BorderSizePixel = 0, Size = UDim2.fromOffset(36, 36), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.32), ZIndex = 6, Parent = card })
			Ui.corner(tick, 18)
		elseif kind == "Dim" then
			local shade = Ui.make("Frame", { Name = "Shade", BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.4, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = card })
			Ui.corner(shade, 10)
		end
	end

	local function badges(cell: Cell)
		local item = cell.Item
		ItemCard.update(cell.Card :: TextButton, { Level = item.Level, Condition = item.Condition, Kept = item.Locked, Equipped = GameData.IsEquipped(item.Uid) })
	end

	local function make(cell: Cell)
		local item = cell.Item
		local card = ItemCard.new({
			DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag,
			Level = item.Level, Condition = item.Condition, Kept = item.Locked, Equipped = GameData.IsEquipped(item.Uid), Size = UDim2.fromScale(1, 1),
		})
		cell.Card = card
		card.Activated:Connect(function()
			onTap(cell.Item)
		end)
		mark(cell)
		card.Parent = cell.Frame
	end

	-- The first and last card in sight.
	local function inSight(): (number, number)
		local size = Fluid.size(frame)
		local row = layout.CellSize.Y.Offset + GAP
		local top = frame.CanvasPosition.Y / Fluid.scale(frame)
		return math.max(0, math.floor((top - EDGE) / row)) * columns + 1, math.ceil((top + size.Y) / row) * columns
	end

	local function fill()
		local from, to = inSight()
		for i = from, math.min(to, #shown) do
			local cell = cells[shown[i]]
			if not cell.Card then
				make(cell)
			end
		end
		if filling then
			return
		end
		filling = true
		task.spawn(function()
			while frame.Parent do
				task.wait()
				local made = 0
				local seen, last = inSight() -- where the player has scrolled to comes first
				for i = seen, math.min(last, #shown) do
					local cell = cells[shown[i]]
					if not cell.Card and made < CARDS_PER_FRAME then
						make(cell)
						made += 1
					end
				end
				for _, uid in shown do
					if made >= CARDS_PER_FRAME then
						break
					elseif not cells[uid].Card then
						make(cells[uid])
						made += 1
					end
				end
				if made == 0 then
					break
				end
			end
			filling = false
		end)
	end

	Fluid.watch(frame, function(size)
		local wide = size.X >= 700
		local least = if wide then 146 else 122
		local room = size.X - 2 * EDGE - 8
		columns = math.max(2, math.floor((room + GAP) / (least + GAP)))
		local width = math.floor((room - (columns - 1) * GAP) / columns) - 1
		layout.CellSize = UDim2.fromOffset(width, math.floor(width * (if wide then 1.12 else 1.27)))
		if #shown > 0 then
			fill()
		end
	end)

	local grid = { Frame = frame }

	function grid.Set(list: { GameData.Item }, inventory: { [string]: GameData.Item })
		for uid, cell in cells do
			if inventory[uid] == nil or look(inventory[uid]) ~= cell.Look then
				cell.Frame:Destroy()
				cells[uid] = nil
			else
				cell.Frame.Visible = false
			end
		end
		table.clear(shown)
		for i, item in list do
			local cell = cells[item.Uid]
			if not cell then
				cell = { Frame = Ui.make("Frame", { Name = "Cell", BackgroundTransparency = 1, LayoutOrder = i, Parent = frame }), Look = look(item), Card = nil, Item = item }
				cells[item.Uid] = cell
			end
			cell.Item = item
			cell.Frame.LayoutOrder = i
			cell.Frame.Visible = true
			shown[i] = item.Uid
			if cell.Card then
				badges(cell)
				mark(cell)
			end
		end
		fill()
	end

	function grid.Mark(fn: (GameData.Item) -> string?)
		marker = fn
		for _, cell in cells do
			mark(cell)
		end
	end

	function grid.Reveal(uid: string)
		local i = table.find(shown, uid)
		if not i then
			return
		end
		local scale = Fluid.scale(frame)
		local row = layout.CellSize.Y.Offset + GAP
		local top = (math.ceil(i / columns) - 1) * row
		local at, height = frame.CanvasPosition.Y / scale, Fluid.size(frame).Y
		if top < at then
			frame.CanvasPosition = Vector2.new(0, top * scale)
		elseif top + row > at + height then
			frame.CanvasPosition = Vector2.new(0, (top + row - height + EDGE) * scale)
		end
	end

	return grid
end

return PartGrid
