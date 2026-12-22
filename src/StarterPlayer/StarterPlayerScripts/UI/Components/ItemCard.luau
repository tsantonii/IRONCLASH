--!strict
--[[
	ItemCard
	Owner: Person 3 (World, UI and Events)

	One component tile: rarity frame, name, slot, and look tag (mutation or variant). Used by
	inventory, collection, assembly pickers and the reveal.
]]

local Ui = require(script.Parent.Parent.Lib.Ui)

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
	Size: UDim2?,
	LayoutOrder: number?,
}

-- One icon per Core category (Config.Components.Categories).
local SLOT_GLYPH = { Skeleton = "🦴", Systems = "⚙️", Neuroptics = "👁️", Wiring = "🔌", Shell = "🛡️" }

function ItemCard.new(opts: Options): TextButton
	local rarity = Theme.GetRarity(opts.Rarity)
	local variant = Theme.GetVariant(opts.Variant)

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
	if not opts.Locked then
		Ui.styleWith(stroke, rarity)
	else
		stroke.Color = P.Steel600
	end

	-- Rarity glow strip at the top.
	local strip = Ui.make("Frame", {
		Size = UDim2.new(1, 0, 0, 6),
		BorderSizePixel = 0,
		BackgroundColor3 = if opts.Locked then P.Steel600 else rarity.Color,
		Parent = card,
	})
	Ui.corner(strip, 3)
	if not opts.Locked and rarity.Gradient then
		strip.BackgroundColor3 = Color3.new(1, 1, 1)
		Ui.gradient(strip, rarity.Gradient, rarity.Animated)
	end

	-- Icon area (models are rendered here later via ViewportFrame; glyph until then).
	local icon = Ui.make("TextLabel", {
		BackgroundColor3 = P.Steel900,
		Position = UDim2.fromOffset(10, 14),
		Size = UDim2.new(1, -20, 0, 70),
		Text = if opts.Locked then "?" else (SLOT_GLYPH[opts.Slot or ""] or "⚙"),
		Font = Theme.Fonts.Display,
		TextSize = 34,
		TextColor3 = if opts.Locked then P.Steel600 else rarity.Color,
		Parent = card,
	})
	Ui.corner(icon, 8)

	Ui.label({
		Text = if opts.Locked then "???" else opts.DisplayName,
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(6, 88),
		Size = UDim2.new(1, -12, 0, 0),
		Parent = card,
	})
	local rarityLabel = Ui.label({
		Text = string.upper(if opts.Locked then "Undiscovered" else opts.Rarity),
		Font = Theme.Fonts.Display,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = if opts.Locked then P.Steel400 else rarity.Color,
		Position = UDim2.new(0, 6, 1, -20),
		Size = UDim2.new(1, -12, 0, 0),
		Parent = card,
	})
	if not opts.Locked and rarity.Gradient then
		Ui.styleWith(rarityLabel, rarity)
	end

	if variant and not opts.Locked then
		local tag = Ui.make("TextLabel", {
			Text = variant.Tag,
			Font = Theme.Fonts.Display,
			TextSize = 10,
			TextColor3 = P.Steel900,
			BackgroundColor3 = variant.Color,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 16),
			Position = UDim2.new(1, -6, 0, 10),
			AnchorPoint = Vector2.new(1, 0),
			ZIndex = 3,
			Parent = card,
		})
		Ui.corner(tag, 4)
		Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = tag })
		if variant.Gradient then
			tag.BackgroundColor3 = Color3.new(1, 1, 1)
			Ui.gradient(tag, variant.Gradient, variant.Animated)
		end
	end

	if opts.Equipped then
		local eq = Ui.make("TextLabel", {
			Text = "EQUIPPED",
			Font = Theme.Fonts.Display,
			TextSize = 10,
			TextColor3 = P.White,
			BackgroundColor3 = P.ElectricBlue,
			Size = UDim2.fromOffset(64, 16),
			Position = UDim2.fromOffset(6, 10),
			ZIndex = 3,
			Parent = card,
		})
		Ui.corner(eq, 4)
	end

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
