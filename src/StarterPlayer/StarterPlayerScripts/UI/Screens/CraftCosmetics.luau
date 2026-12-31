--!strict
--[[
	CraftCosmetics: the Cosmetics tab of the Craft screen
	Owner: Person 3 (World, UI and Events), crates and ownership from Person 4 (Progression.CosmeticService)

	Emotes, KO finishers and victory scenes. Right: which kind, its crate (opened with Credits) and everything there is,
	each with its exact chance in the next crate. Left: your own robot performing the selected one, and the button to
	use it; an emote goes on one of the eight slots of the emote wheel.
	Everything comes from the crates, but for what everybody has and the packs in the Store. Nothing here changes a fight.
	The spinning names before a result are only for show and never stop on anything but the real one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local Ui = require(UI.Lib.Ui)
local GameData = require(UI.Lib.GameData)
local CosmeticData = require(UI.Lib.CosmeticData)
local ActionButton = require(UI.Components.ActionButton)
local CurrencyIcon = require(UI.Components.CurrencyIcon)
local Fluid = require(UI.Components.Fluid)
local ItemCard = require(UI.Components.ItemCard)
local PartIcon = require(UI.Components.PartIcon)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local Cosmetics = require(ReplicatedStorage.Config.Cosmetics) :: any
local Store = require(ReplicatedStorage.Config.Store) :: any

local Theme = Ui.Theme
local P = Ui.P

local CraftCosmetics = {}

local SPIN_STEPS = 14
local KINDS = {
	{ Kind = "Emote", Crate = "EmoteCrate", Text = "Emotes" },
	{ Kind = "KO", Crate = "KnockoutCrate", Text = "KO finishers" },
	{ Kind = "Victory", Crate = "SpotlightCrate", Text = "Victory scenes" },
}
local page = 1
local rolling = false

local function percentText(p: number): string
	local text = string.gsub(string.format("%.2f", p), "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text .. "%"
end

local function clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

function CraftCosmetics.Render(card: Frame, root: Frame, manager: any)
	clear(card)
	local info = KINDS[page]
	local crate = Cosmetics.Crates[info.Crate]
	local ids = Cosmetics.ofKind(info.Kind)
	local selected: string = Cosmetics.Default[info.Kind] or ids[1]
	local message: string? = nil -- what the last opening gave
	local view: any = nil -- the crate as the server sees it for this player
	local isEmote = info.Kind == "Emote"

	-- Left: your robot performing the selected one, and what to do with it.
	local left = Ui.make("Frame", { Name = "Stage", BackgroundTransparency = 1, Size = UDim2.new(0.42, -10, 1, 0), Parent = card })
	local show, _, setShow = PartIcon.robot({ Size = UDim2.fromScale(1, 1), Parent = left }, GameData.GetActiveVisual(), { Turn = false, Angle = 0.3, Show = selected, Color = P.EnergyPurple })
	Ui.stroke(show, P.Steel600, 1.5)
	local foot = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Parent = left })
	local name = Ui.label({ Text = "", Font = Theme.Fonts.Display, TextSize = 21, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, Parent = foot })
	local about = CurrencyIcon.line({ TextSize = 14, TextColor3 = P.Steel400:Lerp(P.White, 0.4), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 26), Parent = foot }, "")
	local actions = Ui.make("Frame", { Name = "Actions", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Parent = foot })
	local wheelColumns = 4

	-- Right: which kind, the crate, then everything there is.
	local right = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.58, -4, 1, 0), Parent = card })
	for i, k in KINDS do
		local b = Ui.button({ Name = k.Kind, Text = k.Text, TextSize = 16, Position = UDim2.new((i - 1) / 3, (i - 1) * 2, 0, 0), Size = UDim2.new(1 / 3, -4, 0, 44), Parent = right }, if i == page then "Primary" else "Ghost")
		b.Activated:Connect(function()
			if page ~= i and not rolling then
				page = i
				CraftCosmetics.Render(card, root, manager)
			end
		end)
	end
	local box = Ui.make("Frame", { Name = "Crate", BackgroundColor3 = P.Steel800:Lerp(P.EnergyPurple, 0.28), BorderSizePixel = 0, Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 0, 72), Parent = right })
	Ui.corner(box, 10)
	Ui.label({ Text = crate.Icon, TextSize = 38, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(4, 0), Size = UDim2.new(0, 58, 1, 0), Parent = box })
	Ui.label({ Text = crate.DisplayName, Font = Theme.Fonts.Display, TextSize = 19, TextWrapped = false, Position = UDim2.fromOffset(66, 8), Size = UDim2.new(1, -256, 0, 0), Parent = box })
	local rules = CurrencyIcon.line({ TextSize = 13, TextColor3 = P.Steel400:Lerp(P.White, 0.5), Position = UDim2.fromOffset(66, 31), Size = UDim2.new(1, -256, 0, 0), Parent = box }, crate.Description)
	local list: ScrollingFrame = Ui.make("ScrollingFrame", { Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 130), Size = UDim2.new(1, 0, 1, -130), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, ScrollBarImageColor3 = P.Steel600, Parent = right })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 3), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 4), Parent = list })
	local grid: UIGridLayout = Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })

	local function act(reply: any)
		if reply.ok then
			CosmeticData.Set(reply.Value)
		elseif show.Parent then
			SoundKit.Play("Error")
			CurrencyIcon.setLine(about, GameData.ErrorText(reply.err))
		end
	end

	local function drawActions(state: any)
		clear(actions)
		local entry = Cosmetics.List[selected]
		local id = selected
		local function big(text: string, kind: string, fn: (() -> ())?)
			local b = ActionButton.new({ Name = "Use", TextSize = 19, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 52), Parent = actions }, kind, nil, fn or function() end)
			b.Set(text, nil, if fn then nil else "")
		end
		if state.Owned[id] ~= true then
			if entry.Source == "Pass" then
				local pass = Store.Passes[entry.Pass]
				if pass and pass.Id ~= 0 then
					big("Get the " .. pass.DisplayName, "Primary", function()
						manager.Open("Store")
					end)
				else
					big("Coming soon", "Ghost")
				end
			else
				big("Win it from the " .. crate.DisplayName, "Ghost")
			end
		elseif not isEmote then
			if state.Equipped[info.Kind] == id then
				big("✓ In use", "Ghost")
			else
				big("Use this one", "Primary", function()
					act(ProgressionClient.EquipCosmetic(id))
				end)
			end
		else
			Ui.label({ Text = "Emote wheel: tap a slot to put it there", Font = Theme.Fonts.Heading, TextSize = 13, TextWrapped = false, TextColor3 = P.Steel400:Lerp(P.White, 0.3), TextXAlignment = Enum.TextXAlignment.Center, Parent = actions })
			for slot = 1, Cosmetics.WheelSlots do
				local on = state.Wheel[slot]
				local mine = on == id
				local column, line = (slot - 1) % wheelColumns, (slot - 1) // wheelColumns
				local b = Ui.button({
					Name = "Slot" .. slot, Text = if on ~= "" then Cosmetics.List[on].Icon else tostring(slot), TextSize = if on ~= "" then 24 else 16,
					Position = UDim2.new(column / wheelColumns, 2, 0, 20 + line * 48), Size = UDim2.new(1 / wheelColumns, -4, 0, 44), Parent = actions,
				}, if mine then "Primary" else "Ghost")
				b.Activated:Connect(function()
					act(ProgressionClient.SetEmoteSlot(slot, if mine then nil else id))
				end)
			end
		end
	end

	local open: ActionButton.ActionButton
	local function refreshOpen()
		if view == nil then
			open.Set("Loading...", nil, "")
		elseif view.Complete then
			open.Set("✓ All found", nil, "")
		else
			open.Set("Open", view.Cost, if (GameData.GetCurrencies()[Cosmetics.Currency] or 0) < view.Cost then "Not enough" else nil)
		end
	end

	local function draw()
		local state = CosmeticData.Get()
		if state == nil or rolling then
			return
		end
		for _, c in state.Crates do
			if c.Id == info.Crate then
				view = c
			end
		end
		local percent: { [string]: number } = {}
		for _, o in view.Odds do
			percent[o.Id] = o.Percent
		end
		CurrencyIcon.setLine(rules, if view.Complete
			then "You have everything in it!"
			elseif view.UntilNew == 0 then "Your next one is new for sure."
			else string.format("Repeats pay {%s:%d}. New for sure after %d.", Cosmetics.Currency, view.Refund, view.UntilNew))
		refreshOpen()

		local at = list.CanvasPosition
		clear(list)
		for i, id in ids do
			local entry = Cosmetics.List[id]
			local owned = state.Owned[id] == true
			local color = ItemCard.color(entry.Rarity)
			local using = state.Equipped[info.Kind] == id or (isEmote and table.find(state.Wheel, id) ~= nil)
			local tile = Ui.make("TextButton", { Name = id, AutoButtonColor = true, Text = "", BackgroundColor3 = P.Steel700:Lerp(color, if owned then 0.3 else 0.06), BorderSizePixel = 0, LayoutOrder = i, Parent = list })
			Ui.corner(tile, 8)
			Ui.stroke(tile, if id == selected then P.White else color, if id == selected then 3 else 2, if owned or id == selected then 0 else 0.6)
			local function text(y: number, height: number, props: { [string]: any }): TextLabel
				props.AutomaticSize, props.TextYAlignment, props.TextXAlignment, props.Parent = Enum.AutomaticSize.None, Enum.TextYAlignment.Center, Enum.TextXAlignment.Center, tile
				props.Position, props.Size = UDim2.new(0, 4, 0, y), UDim2.new(1, -8, 0, height)
				return Ui.label(props)
			end
			text(6, 40, { Text = entry.Icon, TextSize = 34, TextTransparency = if owned then 0 else 0.4 })
			Fluid.fitText(text(47, 32, { Text = entry.DisplayName, Font = Theme.Fonts.Heading, TextColor3 = if owned then P.White else P.Steel400:Lerp(P.White, 0.4) }), 14)
			local chance = percent[id] and percentText(percent[id])
			local status = if using then "In use" elseif owned then "Owned" else nil
			local words = if status and chance then status .. " · " .. chance else status or chance or (if entry.Source == "Pass" then "Store pack" else "")
			Fluid.fitText(text(82, 17, { Text = words, Font = Theme.Fonts.Display, TextColor3 = if using then P.SuccessGreen elseif entry.Source == "Pass" then P.Gold else color:Lerp(P.White, 0.25) }), 13)
			Ui.sounds(tile)
			tile.Activated:Connect(function()
				if not rolling then
					selected = id
					message = nil
					setShow(id)
					draw()
				end
			end)
		end
		list.CanvasPosition = at

		local entry = Cosmetics.List[selected]
		name.Text = entry.DisplayName
		name.TextColor3 = ItemCard.color(entry.Rarity):Lerp(P.White, 0.2)
		CurrencyIcon.setLine(about, message or entry.Description)
		drawActions(state)
	end

	open = ActionButton.new({ Name = "OpenCrate", TextSize = 20, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(176, 56), Parent = box }, "Accent", Cosmetics.Currency, function()
		if rolling or view == nil or view.Complete then
			return
		end
		rolling = true
		local reply = ProgressionClient.OpenCosmeticCrate(info.Crate)
		if reply.ok then
			local won = reply.Value
			CurrencyIcon.setLine(about, "")
			local pool = Cosmetics.odds(info.Crate, {}, false)
			for step = 1, SPIN_STEPS do
				if not show.Parent then
					break
				end
				name.TextColor3 = P.Steel400
				name.Text = Cosmetics.List[pool[(step - 1) % #pool + 1].Id].DisplayName
				task.wait(0.03 + 0.09 * (step / SPIN_STEPS) ^ 2)
			end
			selected = won.Id
			message = if won.New then "New! " .. Cosmetics.List[won.Id].Description else string.format("You already have this one: {%s:%d} back.", Cosmetics.Currency, won.Refund)
			rolling = false
			SoundKit.Play(if won.New then "Announce" else "Click")
			if show.Parent then
				setShow(won.Id)
			end
			CosmeticData.Set(won.State)
		else
			rolling = false
			SoundKit.Play("Error")
			if show.Parent then
				CurrencyIcon.setLine(about, GameData.ErrorText(reply.err, Cosmetics.Currency))
			end
		end
	end, function(reason)
		if reason ~= "" then
			CurrencyIcon.setLine(about, string.format("You need {%s:%d} more", Cosmetics.Currency, math.max(1, view.Cost - (GameData.GetCurrencies()[Cosmetics.Currency] or 0))))
		end
	end)

	Fluid.watch(left, function(size)
		local short = size.Y < 420
		wheelColumns = if short then 8 else 4
		local buttons = if not isEmote then 52 elseif short then 66 else 114
		local height = 46 + 18 + buttons
		foot.Size = UDim2.new(1, 0, 0, height)
		actions.Size = UDim2.new(1, 0, 0, buttons)
		show.Size = UDim2.new(1, 0, 1, -height - 6)
		draw()
	end)
	Fluid.watch(list, function(size)
		grid.CellSize = UDim2.new(1 / math.max(3, math.floor(size.X / 138)), -8, 0, 104)
	end)

	local connections = {
		CosmeticData.Changed:Connect(draw),
		GameData.Changed:Connect(function(what)
			if what == "Currencies" then
				refreshOpen()
			end
		end),
	}
	show.Destroying:Once(function()
		for _, c in connections do
			c:Disconnect()
		end
	end)
	refreshOpen()
	draw()
	task.spawn(function()
		local state, err = CosmeticData.Load()
		if state == nil and show.Parent then
			open.Set("Not available", nil, "")
			CurrencyIcon.setLine(about, GameData.ErrorText(err))
		end
	end)
end

return CraftCosmetics
