--!strict
--[[
	FilterPanel
	Owner: Person 4 (Economy and Progression), in Person 3's component style

	The sorting and filtering column of the Market: one tap each. What people use most is in view; look, level and
	condition are behind "More filters". It changes a PartFilter state and calls OnChanged; the screen draws the list.

	  local panel = FilterPanel.new(parent, {
	      State = PartFilter.new("Cheapest"), Sorts = { "Cheapest", ... },
	      Price = true?, Status = true?, OnChanged = function() end })
	  panel.Frame      a ScrollingFrame (place and size it)
	  panel.Update()   redraw the choices after changing the state in code
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Components = require(ReplicatedStorage.Config.Components)
local Rarities = require(ReplicatedStorage.Config.Rarities) :: any
local PartEconomy = require(ReplicatedStorage.Config.PartEconomy)
local Fluid = require(script.Parent.Fluid)
local CurrencyIcon = require(script.Parent.CurrencyIcon)
local Ui = require(script.Parent.Parent.Lib.Ui)
local PartFilter = require(script.Parent.Parent.Lib.PartFilter)
local Theme = Ui.Theme
local P = Ui.P

local FilterPanel = {}

local CHIP = 44

export type Options = { State: PartFilter.State, Sorts: { string }, Price: boolean?, Status: boolean?, OnChanged: () -> () }

local RARITIES = {}
for id, tier in Rarities.Tiers do
	table.insert(RARITIES, { Id = id, Order = tier.Order })
end
table.sort(RARITIES, function(a, b)
	return a.Order < b.Order
end)

function FilterPanel.new(parent: Instance, options: Options): any
	local state = options.State
	local updates: { () -> () } = {}
	local frame: ScrollingFrame = Ui.make("ScrollingFrame", {
		Name = "Filters", BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.25, BorderSizePixel = 0, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = parent,
	})
	Ui.corner(frame, 10)
	Ui.padding(frame, 10)
	Ui.list(frame, Enum.FillDirection.Vertical, 6)

	local function update()
		for _, fn in updates do
			fn()
		end
	end
	local function changed()
		update()
		options.OnChanged()
	end

	local order = 0
	local host: GuiObject = frame -- where the next rows go
	local function nextOrder(): number
		order += 1
		return order
	end
	local function heading(text: string)
		Ui.label({ Text = text, Font = Theme.Fonts.Display, TextSize = 13, TextColor3 = P.Steel400:Lerp(P.White, 0.3), LayoutOrder = nextOrder(), Parent = host })
	end
	-- A row of small buttons, `columns` side by side. isOn() says whether one is lit.
	local function chips(columns: number, list: { { Text: string, Color: Color3?, IsOn: () -> boolean, Pick: () -> () } })
		local grid = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = nextOrder(), Parent = host })
		Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / columns, -5, 0, CHIP), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
		for i, chip in list do
			local color = chip.Color or P.ElectricBlue
			local b = Ui.make("TextButton", {
				Text = chip.Text, Font = Theme.Fonts.Heading, TextWrapped = true, AutoButtonColor = true,
				BackgroundColor3 = P.Steel700, BorderSizePixel = 0, LayoutOrder = i, Parent = grid,
			})
			Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3), Parent = b })
			Fluid.fitText(b, 14, 10)
			Ui.corner(b, 6)
			Ui.sounds(b)
			local stroke = Ui.stroke(b, color, 1.5)
			b.Activated:Connect(function()
				chip.Pick()
				changed()
			end)
			table.insert(updates, function()
				local on = chip.IsOn()
				b.BackgroundColor3 = if on then color:Lerp(P.Steel900, 0.45) else P.Steel700
				b.TextColor3 = if on then P.White elseif chip.Color then color else P.Steel400:Lerp(P.White, 0.4)
				stroke.Transparency = if on then 0 else 0.85
			end)
		end
	end
	-- One choice out of several, stored in state[key]; tapping the lit one turns it off again.
	local function choice(key: string, columns: number, list: { any }, required: boolean?)
		local out = {}
		for _, option in list do
			table.insert(out, {
				Text = option.Text,
				IsOn = function()
					return (state :: any)[key] == option.Id
				end,
				Pick = function()
					(state :: any)[key] = if (state :: any)[key] == option.Id and not required then option.Off else option.Id
				end,
			})
		end
		chips(columns, out)
	end
	local function box(props: { [string]: any }, digits: boolean, read: () -> string, write: (string) -> ()): TextBox
		local input: TextBox = Ui.make("TextBox", {
			Text = read(), ClearTextOnFocus = false, Font = Theme.Fonts.Heading, TextSize = 15, TextColor3 = P.White, PlaceholderColor3 = P.Steel400,
			BackgroundColor3 = P.Steel700, BorderSizePixel = 0, TextTruncate = Enum.TextTruncate.AtEnd,
		})
		for k, v in props do
			(input :: any)[k] = v
		end
		Ui.corner(input, 6)
		local settling = false
		input:GetPropertyChangedSignal("Text"):Connect(function()
			if digits then
				local clean = string.sub((string.gsub(input.Text, "%D", "")), 1, 9)
				if clean ~= input.Text then
					input.Text = clean
					return
				end
			end
			if input.Text == read() then
				return
			end
			write(input.Text)
			if settling then
				return
			end
			-- Wait for a pause in the typing before redrawing the list.
			settling = true
			task.delay(0.25, function()
				settling = false
				if input.Parent then
					changed()
				end
			end)
		end)
		table.insert(updates, function()
			if input.Text ~= read() and not input:IsFocused() then
				input.Text = read()
			end
		end)
		return input
	end

	box({ PlaceholderText = "🔍 Name, ability, seller...", Size = UDim2.new(1, -6, 0, 44), LayoutOrder = nextOrder(), Parent = frame }, false, function()
		return state.Search
	end, function(text)
		state.Search = string.sub(text, 1, 40)
	end)

	local clear = Ui.button({ Text = "Clear filters", TextSize = 15, Size = UDim2.new(1, -6, 0, CHIP), LayoutOrder = nextOrder(), Parent = frame }, "Danger")
	clear.Activated:Connect(function()
		PartFilter.clear(state)
		changed()
	end)
	table.insert(updates, function()
		local n = PartFilter.active(state)
		clear.Visible = n > 0
		clear.Text = string.format("Clear %d filter%s", n, if n == 1 then "" else "s")
	end)

	heading("SORT BY")
	local sorts = {}
	for _, id in options.Sorts do
		table.insert(sorts, { Id = id, Text = PartFilter.Sorts[id] })
	end
	choice("Sort", 2, sorts, true)

	if options.Status then
		heading("STATUS")
		choice("Status", 2, PartFilter.Statuses)
	end

	if options.Price then
		CurrencyIcon.line({ Font = Theme.Fonts.Display, TextSize = 13, TextColor3 = P.Steel400:Lerp(P.White, 0.3), LayoutOrder = nextOrder(), Parent = host }, "PRICE {Cores}")
		local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 44), LayoutOrder = nextOrder(), Parent = frame })
		for i, key in { "MinPrice", "MaxPrice" } do
			box({ PlaceholderText = if i == 1 then "From" else "To", Size = UDim2.new(0.5, -3, 1, 0), Position = UDim2.new((i - 1) * 0.5, (i - 1) * 3, 0, 0), Parent = row }, true, function()
				local value = (state :: any)[key]
				return if value then tostring(value) else ""
			end, function(text)
				(state :: any)[key] = tonumber(text)
			end)
		end
	end

	heading("KIND")
	local slots = {}
	for _, slot in Components.Categories do
		table.insert(slots, { Id = slot, Text = slot })
	end
	choice("Slot", 2, slots)

	heading("RARITY (pick any)")
	local rarities = {}
	for _, rarity in RARITIES do
		local id = rarity.Id
		table.insert(rarities, {
			Text = id,
			Color = if id == "Secret" then P.White else Theme.GetRarity(id).Color,
			IsOn = function()
				return state.Rarities[id] == true
			end,
			Pick = function()
				state.Rarities[id] = if state.Rarities[id] then nil else true
			end,
		})
	end
	chips(2, rarities)

	-- The rarely used ones. They stay open while one of them is on.
	local more = Ui.button({ Name = "More", Text = "More filters", TextSize = 15, Size = UDim2.new(1, -6, 0, CHIP), LayoutOrder = nextOrder(), Parent = frame }, "Ghost")
	local extra = Ui.make("Frame", { Name = "Extra", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = nextOrder(), Visible = false, Parent = frame })
	Ui.list(extra, Enum.FillDirection.Vertical, 6)
	local open = false
	table.insert(updates, function()
		local inUse = (if state.Finish then 1 else 0) + (if state.MinLevel > 0 then 1 else 0) + (if state.MinCondition > 0 then 1 else 0)
		extra.Visible = open or inUse > 0
		more.Text = if inUse > 0 then string.format("%d more in use", inUse) elseif open then "Fewer filters" else "More filters"
	end)
	more.Activated:Connect(function()
		open = not extra.Visible
		update()
	end)
	host = extra

	heading("LOOK")
	choice("Finish", 2, PartFilter.Finishes)

	heading("LEVEL AT LEAST")
	local max = PartEconomy.Upgrade.MaxLevel
	local levels = {}
	for i = 1, 4 do
		local level = math.max(1, math.floor(max * i / 4 + 0.5))
		table.insert(levels, { Id = level, Text = tostring(level) .. (if level < max then "+" else ""), Off = 0 })
	end
	choice("MinLevel", 4, levels)

	heading("CONDITION AT LEAST")
	local conditions = {}
	for _, condition in { 40, 60, 80, 95 } do
		table.insert(conditions, { Id = condition, Text = condition .. "%", Off = 0 })
	end
	choice("MinCondition", 4, conditions)

	update()
	return { Frame = frame, Update = update }
end

return FilterPanel
