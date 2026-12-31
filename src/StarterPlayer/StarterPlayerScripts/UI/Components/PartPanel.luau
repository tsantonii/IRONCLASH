--!strict
--[[
	PartPanel
	Owner: Person 3 (World, UI and Events)

	Everything about one part of the player's: a large picture, name, rarity, level and condition, its stats against
	the part on the robot now, and what it can do in a fight. Under that, pinned and never scrolling, the action bar:
	Equip, Upgrade, Repair, Sell, Salvage and Lock, always in the same place, each with its price or pay-out. What can't
	be done now is greyed out with the reason.

	  local panel = PartPanel.new(parent, { Equip, Remove, Upgrade, Repair, Sell, Salvage, Lock, Blocked(kind, reason) })
	  panel.Frame                 fills its parent
	  panel.Show(item, robot, worn)   robot = the robot on the workbench, worn = the part in this slot of it (nil = empty)
	  panel.RefreshMoney()        after the balance changed
	  panel.Pop(before, after)    what an upgrade or repair gave, over the picture
	The callbacks get the item and may yield; the server decides every outcome.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ActionButton = require(script.Parent.ActionButton)
local Fluid = require(script.Parent.Fluid)
local ItemCard = require(script.Parent.ItemCard)
local PartAbility = require(script.Parent.PartAbility)
local PartIcon = require(script.Parent.PartIcon)
local StatPop = require(script.Parent.StatPop)
local BestParts = require(ReplicatedStorage.Shared.BestParts)
local PartMath = require(ReplicatedStorage.Shared.PartMath)
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local PartEconomy = require(ReplicatedStorage.Config.PartEconomy)

local Theme = Ui.Theme
local P = Ui.P

local PartPanel = {}

export type Callbacks = {
	Equip: (GameData.Item) -> (),
	Remove: (GameData.Item) -> (),
	Upgrade: (GameData.Item) -> (),
	Repair: (GameData.Item) -> (),
	Sell: (GameData.Item) -> (),
	Salvage: (GameData.Item) -> (),
	Lock: (GameData.Item) -> (),
	Blocked: (GameData.Item, string, string) -> (),
}

local function number(value: number): string
	return string.format("%g", math.floor(value * 10 + 0.5) / 10)
end

local function spaced(id: string): string
	return (string.gsub(id, "(%l)(%u)", "%1 %2"))
end

-- A label with a value at the right and a thin bar under both.
local function meter(parent: Instance, order: number, name: string, color: Color3): (string, number) -> ()
	local row = Ui.make("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order, Parent = parent })
	Ui.label({ Text = name, TextSize = 14, TextColor3 = P.Steel400, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.new(0.5, 0, 0, 16), Parent = row })
	local value = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromScale(0.3, 0), Size = UDim2.new(0.7, 0, 0, 16), Parent = row })
	local back = Ui.make("Frame", { BackgroundColor3 = P.Steel700, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 17), Size = UDim2.new(1, 0, 0, 4), Parent = row })
	Ui.corner(back, 2)
	local fill = Ui.make("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = back })
	Ui.corner(fill, 2)
	return function(text: string, share: number)
		value.Text = text
		fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
	end
end

function PartPanel.new(parent: Instance, callbacks: Callbacks): any
	local frame: Frame = Ui.make("Frame", { Name = "PartPanel", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = parent })
	local info: ScrollingFrame = Ui.make("ScrollingFrame", { Name = "Info", BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 4, ScrollBarImageColor3 = P.Steel600, Parent = frame })
	Ui.padding(info, 10)
	local gaps = Ui.list(info, Enum.FillDirection.Vertical, 8)
	local bar = Ui.make("Frame", { Name = "Actions", BackgroundColor3 = P.Steel800, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Parent = frame })
	Ui.corner(bar, 10)

	-- The part.
	local head = Ui.make("Frame", { Name = "Head", BackgroundTransparency = 1, LayoutOrder = 1, Parent = info })
	local stage = Ui.make("Frame", { Name = "Stage", BackgroundTransparency = 1, Parent = head })
	local pops = Ui.make("Frame", { Name = "StatPops", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 10, Parent = stage })
	local words = Ui.make("Frame", { Name = "Words", BackgroundTransparency = 1, Parent = head })
	Ui.make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center, Parent = words })
	local name = Ui.label({ Name = "PartName", Text = "", Font = Theme.Fonts.Display, TextYAlignment = Enum.TextYAlignment.Bottom, AutomaticSize = Enum.AutomaticSize.None, LayoutOrder = 1, Parent = words })
	local setNameSize = Fluid.fitText(name, 24)
	local kind = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 2, Parent = words })
	Fluid.fitText(kind, 15)
	local extra = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextSize = 14, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 3, Parent = words })
	local setLevel = meter(words, 4, "Level", P.NeonOrange)
	local setCondition = meter(words, 5, "Condition", P.SuccessGreen)

	-- Its stats, against the part on the robot.
	local stats = Ui.make("Frame", { Name = "Stats", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = info })
	Ui.list(stats, Enum.FillDirection.Vertical, 0)
	local rows: { { Frame: Frame, Name: TextLabel, Value: TextLabel, Change: TextLabel } } = {}
	for i = 1, 3 do -- no part has more
		local row = Ui.make("Frame", { BackgroundTransparency = 1, LayoutOrder = i, Parent = stats })
		local function text(x: number, width: number, props: { [string]: any }): TextLabel
			props.AutomaticSize, props.TextYAlignment, props.TextWrapped = Enum.AutomaticSize.None, Enum.TextYAlignment.Center, false
			props.Position, props.Size, props.Parent = UDim2.fromScale(x, 0), UDim2.fromScale(width, 1), row
			return Ui.label(props)
		end
		rows[i] = {
			Frame = row,
			Name = text(0, 0.45, { Text = "", TextSize = 15, TextColor3 = P.Steel400:Lerp(P.White, 0.4) }),
			Value = text(0.45, 0.22, { Text = "", Font = Theme.Fonts.Display, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Right }),
			Change = text(0.69, 0.31, { Text = "", Font = Theme.Fonts.Heading, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right }),
		}
	end
	local against = Ui.label({ Text = "", TextSize = 13, TextColor3 = P.Steel400, LayoutOrder = 3, Parent = info })
	local abilityHost = Ui.make("Frame", { Name = "AbilityHost", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4, Parent = info })

	-- The action bar.
	local grid = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 1, -16), Parent = bar })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / 3, -4, 0.5, -3), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	local item: GameData.Item? = nil
	local function action(order: number, id: string, button: string, style: string, currency: string?): ActionButton.ActionButton
		return ActionButton.new({ Name = button, LayoutOrder = order, TextSize = 16, Parent = grid }, style, currency, function()
			if item then
				(callbacks :: any)[id](item)
			end
		end, function(reason)
			if item then
				callbacks.Blocked(item, id, reason)
			end
		end)
	end
	local equip = action(1, "Equip", "EquipButton", "Primary")
	local remove = action(1, "Remove", "Remove", "Ghost")
	local upgrade = action(2, "Upgrade", "Upgrade", "Accent", "Credits")
	local repair = action(3, "Repair", "Repair", "Accent", "Scrap")
	local sell = action(4, "Sell", "Sell", "Ghost", "Credits")
	local salvage = action(5, "Salvage", "Salvage", "Ghost", "Scrap")
	local lock = action(6, "Lock", "Lock", "Ghost")

	local robot: GameData.Robot? = nil
	local function setActions()
		local it = item
		if not it then
			return
		end
		local have = GameData.GetCurrencies()
		local onThis = robot ~= nil and robot.Parts[it.Slot] == it.Uid
		equip.Button.Visible, remove.Button.Visible = not onThis, onThis
		equip.Set("Equip", nil, if robot then nil else "No robot")
		remove.Set("Remove")
		local cost = PartMath.upgradeCost(it.Rarity, it.Level)
		upgrade.Set("Upgrade", cost, if not cost then "Max level" elseif (have.Credits or 0) < cost then "Not enough" else nil)
		local fix = PartMath.repairCost(it.Rarity, it.Condition)
		repair.Set("Repair", fix, if not fix then "Good as it gets" elseif (have.Scrap or 0) < fix then "Not enough" else nil)
		local stuck = if it.Locked then "Locked" elseif GameData.IsEquipped(it.Uid) then "On a robot" else nil
		-- Worth nothing in Credits (PartMath): the server only takes it for Scrap.
		local worth = PartMath.sellValue(it.Raw)
		if worth > 0 then
			sell.Set("Sell", worth, stuck)
		else
			sell.Set("Sell", nil, "Salvage only")
		end
		salvage.Set("Salvage", PartMath.salvageValue(it.Raw), stuck)
		lock.Set(if it.Locked then "🔓 Unlock" else "🔒 Lock")
	end

	local short = false
	local redraw: () -> () = function() end
	Fluid.watch(frame, function(size)
		short = size.Y < 400
		local barHeight = if short then 102 else 126
		bar.Size = UDim2.new(1, 0, 0, barHeight)
		info.Size = UDim2.new(1, 0, 1, -barHeight - 4)
		local picture = if short then 100 else math.clamp(math.floor(size.X * 0.36), 150, 210)
		head.Size = UDim2.new(1, 0, 0, picture)
		stage.Size = UDim2.fromOffset(picture, picture)
		words.Position = UDim2.fromOffset(picture + 14, 0)
		words.Size = UDim2.new(1, -picture - 14, 1, 0)
		name.Size = UDim2.new(1, 0, 0, if short then 24 else 54)
		setNameSize(if short then 20 else 24)
		gaps.Padding = UDim.new(0, if short then 4 else 8)
		for _, row in rows do
			row.Frame.Size = UDim2.new(1, 0, 0, if short then 19 else 26)
		end
		redraw()
	end)

	local wornNow: GameData.Item? = nil
	local pictureKey, abilityKey = "", ""
	local panel = { Frame = frame, RefreshMoney = setActions }

	function panel.Show(new: GameData.Item, onRobot: GameData.Robot?, worn: GameData.Item?)
		if item == nil or item.Uid ~= new.Uid then
			info.CanvasPosition = Vector2.zero
		end
		item, robot, wornNow = new, onRobot, worn
		local key = string.format("%s|%d", new.Uid, math.floor(new.Condition / 5))
		if key ~= pictureKey then
			pictureKey = key
			local old = stage:FindFirstChild("Picture")
			if old then
				old:Destroy()
			end
			local picture = PartIcon.part({ Name = "Picture", Size = UDim2.fromScale(1, 1), Parent = stage }, new.Model)
			local edge = Ui.stroke(picture, P.White, 2.5)
			Ui.styleWith(edge, Theme.GetRarity(new.Rarity))
		end
		name.Text = new.DisplayName
		kind.Text = new.Rarity .. " · " .. new.Slot
		kind.TextColor3 = ItemCard.color(new.Rarity)
		local more = {}
		for _, id in { new.Mutation, new.Variant } do
			if id ~= "None" and id ~= "Standard" then
				table.insert(more, spaced(id))
			end
		end
		if new.Tag then
			table.insert(more, new.Tag)
		end
		if new.Serial then
			table.insert(more, "#" .. new.Serial .. (if new.EditionCap then "/" .. new.EditionCap else ""))
		end
		local style = Theme.GetVariant(new.Look)
		extra.Text = table.concat(more, " · ")
		extra.TextColor3 = if style then style.Color:Lerp(P.White, 0.25) else P.Gold
		extra.Visible = #more > 0 and not short
		if short and #more > 0 then
			kind.Text ..= " · " .. extra.Text -- a phone has one line for both
		end
		local max = PartEconomy.Upgrade.MaxLevel
		setLevel(new.Level .. " / " .. max, new.Level / max)
		setCondition(string.format("%d%% %s", math.floor(new.Condition + 0.5), PartMath.conditionLabel(new.Condition)), new.Condition / 100)

		local isWorn = worn ~= nil and worn.Uid == new.Uid
		local order = CombatConfig.CategoryStats[new.Slot] or {}
		for i, row in rows do
			local stat = order[i]
			row.Frame.Visible = stat ~= nil
			if stat then
				local value = new.Stats[stat] or 0
				local change = value - (if worn then worn.Stats[stat] or 0 else 0)
				row.Name.Text = spaced(stat)
				row.Value.Text = number(value)
				local flat = isWorn or math.abs(change) < 0.05
				row.Change.Text = if isWorn then "" elseif flat then "same" else (if change > 0 then "▲ +" else "▼ -") .. number(math.abs(change))
				-- Weight is the one stat where more isn't simply better: heavier robots hit harder but slower.
				row.Change.TextColor3 = if flat or stat == "Weight" then P.Steel400 elseif change > 0 then P.SuccessGreen else P.WarningRed:Lerp(P.White, 0.25)
			end
		end
		against.Text = if isWorn then "Your robot is wearing this." elseif worn then "Compared with your " .. worn.DisplayName .. "." else "This slot is empty on your robot."
		if abilityKey ~= new.DefinitionId then
			abilityKey = new.DefinitionId
			abilityHost:ClearAllChildren()
			PartAbility.panel({ Parent = abilityHost }, new.DefinitionId)
		end
		setActions()
	end

	function redraw()
		if item then
			panel.Show(item, robot, wornNow)
		end
	end

	function panel.Pop(before: GameData.Item, after: GameData.Item)
		StatPop.Play(pops, BestParts.gains({ [before.Slot] = before }, { [after.Slot] = after }, { after.Slot }))
	end

	return panel
end

return PartPanel
