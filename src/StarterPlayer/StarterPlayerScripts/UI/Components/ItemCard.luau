--!strict
--[[
	ItemCard
	Owner: Person 3 (World, UI and Events)

	One part as a card: picture, name and rarity, and what else is known about it. Used by every list of parts and by
	the reveal. Everything has a place of its own, whatever the card's size (120 x 140 is the smallest that reads well):

	  top left   on a robot ("EQUIPPED")     top right  its look (mutation or finish)
	  picture    its foot shows where it is from ("WINTER 2026")
	  a line     "Lv 3", a lock when it is locked, "87%"     only when Level is given; Note puts one text there instead
	  the name   up to two lines, shrunk to fit
	  the rarity

	  ItemCard.new(options) -> TextButton     Size may be in scale: the card fills its place
	  ItemCard.update(card, { Level?, Condition?, Kept?, Equipped?, Note? })    changes the badges, keeps the picture
	  ItemCard.color(rarity) -> Color3        a rarity's colour, light enough to read as text
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local Fluid = require(script.Parent.Fluid)
local PartIcon = require(script.Parent.PartIcon)

local Theme = Ui.Theme
local P = Ui.P

local ItemCard = {}

export type Options = {
	DisplayName: string,
	Rarity: string,
	Slot: string?,
	Variant: string?,
	Locked: boolean?, -- collection: not discovered yet
	Equipped: boolean?,
	Model: any?, -- what the picture shows: { DefinitionId, Rarity, Variant, Mutation, Seed, Condition }
	Tag: string?, -- where it is from: "Winter 2026", "Limited"
	Level: number?, -- shows the line with level and condition
	Condition: number?,
	Kept: boolean?, -- the player locked it: it can't be sold by accident
	Note: string?, -- shown in place of that line, in gold
	Size: UDim2?,
	LayoutOrder: number?,
}

local NAME = 32 -- two lines
local RARITY = 17
local LINE = 18

function ItemCard.color(rarity: string): Color3
	local color = Theme.GetRarity(rarity).Color
	return if color.R + color.G + color.B < 0.6 then P.White else color -- Secret is nearly black
end

-- A small badge with its own background, as wide as its text.
local function badge(card: Instance, props: { [string]: any }): TextLabel
	local merged = { Font = Theme.Fonts.Display, TextSize = 12, TextColor3 = P.White, BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 18), ZIndex = 3, Parent = card } :: { [string]: any }
	for key, value in props do
		merged[key] = value
	end
	local tag = Ui.make("TextLabel", merged)
	Ui.corner(tag, 5)
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = tag })
	return tag
end

function ItemCard.update(card: GuiObject, info: { Level: number?, Condition: number?, Kept: boolean?, Equipped: boolean?, Note: string? })
	local parts = card :: any
	local equipped = card:FindFirstChild("Equipped") :: GuiObject?
	if equipped then
		equipped.Visible = info.Equipped == true
	end
	if card:FindFirstChild("Line") then
		parts.Line.Level.Text = if info.Note then "" else "Lv " .. (info.Level or 0)
		parts.Line.Condition.Text = if info.Note then "" else math.floor((info.Condition or 0) + 0.5) .. "%"
		parts.Line.Middle.Text = info.Note or (if info.Kept then "🔒" else "")
	end
end

function ItemCard.new(opts: Options): TextButton
	local rarity = Theme.GetRarity(opts.Rarity)
	local variant = Theme.GetVariant(opts.Variant)
	local hasLine = opts.Level ~= nil or opts.Note ~= nil

	local card: TextButton = Ui.make("TextButton", {
		Name = "ItemCard",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = P.Steel700,
		Size = opts.Size or UDim2.fromOffset(132, 150),
		LayoutOrder = opts.LayoutOrder or 0,
	})
	Ui.corner(card, 10)
	local stroke = Ui.stroke(card, rarity.Color, 2.5)
	if opts.Locked then
		stroke.Color = P.Steel600
	else
		Ui.styleWith(stroke, rarity)
	end

	local foot = NAME + RARITY + 6 + (if hasLine then LINE else 0)
	PartIcon.part({
		Name = "Picture",
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(1, -12, 1, -foot - 8),
		Parent = card,
	}, opts.Model or { DefinitionId = (opts.Slot or "Shell") .. "_Mk1", Rarity = opts.Rarity }, { Locked = opts.Locked })

	if hasLine then
		local line = Ui.make("Frame", { Name = "Line", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -NAME - RARITY - 5), Size = UDim2.new(1, -16, 0, LINE), Parent = card })
		local function text(name: string, align: Enum.TextXAlignment, color: Color3)
			Ui.label({ Name = name, Text = "", Font = Theme.Fonts.Heading, TextSize = 13, TextColor3 = color, TextXAlignment = align, TextYAlignment = Enum.TextYAlignment.Center, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.fromScale(1, 1), Parent = line })
		end
		text("Level", Enum.TextXAlignment.Left, P.White)
		text("Middle", Enum.TextXAlignment.Center, P.Gold)
		text("Condition", Enum.TextXAlignment.Right, P.Steel400:Lerp(P.White, 0.5))
	end

	local name = Ui.label({
		Name = "PartName",
		Text = if opts.Locked then "???" else opts.DisplayName,
		Font = Theme.Fonts.Heading,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		AutomaticSize = Enum.AutomaticSize.None,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, -RARITY - 4),
		Size = UDim2.new(1, -12, 0, NAME),
		Parent = card,
	})
	Fluid.fitText(name, 15)
	local rarityLabel = Ui.label({
		Text = string.upper(if opts.Locked then "Not found" else opts.Rarity),
		Font = Theme.Fonts.Display,
		TextSize = 13,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextColor3 = if opts.Locked then P.Steel400 else ItemCard.color(opts.Rarity),
		AutomaticSize = Enum.AutomaticSize.None,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, -4),
		Size = UDim2.new(1, -12, 0, RARITY),
		Parent = card,
	})
	if not opts.Locked and rarity.Gradient and opts.Rarity ~= "Secret" then
		Ui.styleWith(rarityLabel, rarity)
	end

	if opts.Tag and not opts.Locked then
		local from = badge(card, { Name = "From", Text = string.upper(opts.Tag), TextSize = 11, BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.15, Size = UDim2.fromOffset(0, 16), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -foot - 5) })
		Ui.stroke(from, P.Gold, 1, 0.3)
	end
	if variant and not opts.Locked then
		local tag = badge(card, { Name = "Look", Text = variant.Tag, TextColor3 = P.Steel900, BackgroundColor3 = variant.Color, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8) })
		if variant.Gradient then
			tag.BackgroundColor3 = Color3.new(1, 1, 1)
			Ui.gradient(tag, variant.Gradient, variant.Animated)
			if opts.Variant == "Voidtouched" or opts.Variant == "Corrupted" or opts.Variant == "Warlord" then
				tag.TextColor3 = P.White -- their colours start dark
			end
		end
	end
	-- The look needs the room, so "ON" is enough beside it.
	badge(card, { Name = "Equipped", Text = if variant then "ON" else "EQUIPPED", BackgroundColor3 = P.ElectricBlue, Position = UDim2.fromOffset(8, 8), Visible = false })
	ItemCard.update(card, opts)

	Ui.sounds(card)
	card.MouseEnter:Connect(function()
		Ui.tween(card, Theme.TweenFast, { BackgroundColor3 = P.Steel600 })
	end)
	card.MouseLeave:Connect(function()
		Ui.tween(card, Theme.TweenFast, { BackgroundColor3 = P.Steel700 })
	end)
	return card
end

return ItemCard
