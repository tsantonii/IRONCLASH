--!strict
--[[
	CraftMachine: one machine's page on the Craft screen
	Owner: Person 3 (World, UI and Events)

	Left: pictures of everything that can come out right now, and pinned under them Open, Open 5x and Max, each with its
	full price. Right: the exact odds of the next open, always in view, one line per rarity; a tap on a rarity shows the
	exact chance of each of its parts (required for paid random items; SHARED_CONTRACTS.md 6). The buttons work only once
	the odds have loaded.
	Prices, odds and the roll are Person 4 / Person 1's. This page only shows them: the odds come from the server
	(CoreClient.GetOdds), never from client maths, and the reveal plays what the server ACTUALLY awarded.

	  local page = CraftMachine.new(card, root, machine, { Accent, Parts = { definitionId }, Featured, Caption() -> string,
	      Lock() -> CraftMachine.Lock?,     what must be done before this machine opens (nil = nothing, or not known yet)
	      Opened() })                       after parts were opened
	  page.RefreshMoney()     after the balance or the inventory changed
	  page.RefreshOdds()      asks the server again; what is on show stays until the answer is there
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local Ui = require(UI.Lib.Ui)
local GameData = require(UI.Lib.GameData)
local Dialog = require(UI.Lib.Dialog)
local ActionButton = require(UI.Components.ActionButton)
local Fluid = require(UI.Components.Fluid)
local ItemCard = require(UI.Components.ItemCard)
local PartIcon = require(UI.Components.PartIcon)
local Toast = require(UI.Components.Toast)
local Announcer = require(UI.Announcer)
local Reveal = require(UI.Reveal)
local FriendLuck = require(ReplicatedStorage.Config.FriendLuck)
local MachineBatch = require(ReplicatedStorage.Config.MachineBatch)

local Theme = Ui.Theme
local P = Ui.P

local CraftMachine = {}

local BUTTONS = 64
local TRIES = 5 -- to load the odds: quick tab changes can outrun the server's request limit
local FULL = "Inventory full"
local SHORT = "Not enough"
local LOADING = "Loading odds"

local busy = false
local lastOdds: { [string]: GameData.Odds } = {} -- shown while the server is asked again

export type Lock = { Short: string, Long: string } -- on the buttons / when one is pressed
export type Options = { Accent: Color3, Parts: { string }, Featured: boolean, Caption: () -> string, Lock: () -> Lock?, Opened: () -> () }

function CraftMachine.percent(p: number): string
	local text = if p >= 1 then string.format("%.2f", p) elseif p >= 0.01 then string.format("%.3f", p) else string.format("%.4f", p)
	if string.find(text, "%.") then
		text = string.gsub(string.gsub(text, "0+$", ""), "%.$", "")
	end
	return text .. "%"
end

local function luckText(luck: number): string
	local n = (Players.LocalPlayer :: Player):GetAttribute("FriendsHere")
	local friends = if type(n) == "number" then math.min(n, FriendLuck.MaxFriends) else 0
	return string.format("Your luck: x%g%s", math.floor(luck * 100 + 0.5) / 100, if friends > 0 then string.format(" · %d friend%s here", friends, if friends == 1 then "" else "s") else "")
end

----------------------------------------------------------------------
-- Odds
----------------------------------------------------------------------

local function buildOdds(card: Frame): (GameData.Odds?) -> ()
	local panel = Ui.make("Frame", { Name = "Odds", BackgroundColor3 = P.Steel800, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.36, 0, 1, 0), Parent = card })
	Ui.corner(panel, 8)
	Ui.label({ Text = "Exact odds of your next open", Font = Theme.Fonts.Heading, TextSize = 16, TextWrapped = false, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 0), Parent = panel })
	local luck = Ui.label({ Text = "Your luck: ...", Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = P.SuccessGreen, TextWrapped = false, Position = UDim2.fromOffset(12, 29), Size = UDim2.new(1, -24, 0, 0), Parent = panel })
	local list: ScrollingFrame = Ui.make("ScrollingFrame", { Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -56), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, ScrollBarImageColor3 = P.Steel600, Parent = panel })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 4), Parent = list })
	Ui.list(list, Enum.FillDirection.Vertical, 4)
	local open: { [string]: boolean } = {} -- the rarities whose parts are shown
	local shownKey = ""

	local function note(text: string, order: number)
		Ui.label({ Text = text, TextSize = 13, TextColor3 = P.Steel400:Lerp(P.White, 0.25), LayoutOrder = order, Parent = list })
	end

	local function draw(odds: GameData.Odds?)
		local keys = { if odds then luckText(odds.Luck) else "none" }
		for id, on in open do
			table.insert(keys, id .. tostring(on))
		end
		for _, entry in if odds then odds.Items else {} do
			table.insert(keys, string.format("%s%s%.6f", entry.DefinitionId, entry.Rarity, entry.Percent))
		end
		local key = table.concat(keys, "|")
		if key == shownKey then
			return -- nothing changed, so nothing jumps
		end
		shownKey = key
		for _, c in list:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		if not odds then
			note("Loading the odds...", 1)
			return
		end
		luck.Text = luckText(odds.Luck)
		local groups: { [string]: { any } } = {}
		local totals: { [string]: number } = {}
		local order: { string } = {}
		for _, entry in odds.Items do
			if not groups[entry.Rarity] then
				groups[entry.Rarity], totals[entry.Rarity] = {}, 0
				table.insert(order, entry.Rarity)
			end
			table.insert(groups[entry.Rarity], entry)
			totals[entry.Rarity] += entry.Percent
		end
		table.sort(order, function(a, b)
			return Theme.GetRarity(a).Order < Theme.GetRarity(b).Order
		end)
		for i, id in order do
			local color = ItemCard.color(id)
			local group = groups[id]
			local head = Ui.make("TextButton", { Name = id, Text = "", AutoButtonColor = true, BackgroundColor3 = P.Steel700, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = i * 100, Parent = list })
			Ui.corner(head, 6)
			Ui.sounds(head)
			local bar = Ui.make("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.72, BorderSizePixel = 0, Size = UDim2.fromScale(math.clamp(totals[id] / 100, 0.012, 1), 1), Parent = head })
			Ui.corner(bar, 6)
			local function text(props: { [string]: any })
				props.AutomaticSize, props.TextYAlignment, props.TextWrapped, props.Parent = Enum.AutomaticSize.None, Enum.TextYAlignment.Center, false, head
				Ui.label(props)
			end
			text({ Text = (if open[id] then "– " else "+ ") .. id, Font = Theme.Fonts.Display, TextSize = 15, TextColor3 = color, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(0.6, 0, 1, 0) })
			text({ Text = CraftMachine.percent(totals[id]), Font = Theme.Fonts.Display, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.5, -8, 0, 0), Size = UDim2.new(0.5, 0, 1, 0) })
			head.Activated:Connect(function()
				open[id] = not open[id]
				draw(odds)
			end)
			if open[id] then
				table.sort(group, function(a, b)
					return a.DefinitionId < b.DefinitionId
				end)
				for n, entry in group do
					local def = GameData.GetDefinition(entry.DefinitionId)
					local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = i * 100 + n, Parent = list })
					Ui.label({ Text = if def then def.DisplayName else entry.DefinitionId, TextSize = 14, TextColor3 = P.Steel400:Lerp(P.White, 0.4), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(24, 0), Size = UDim2.new(0.72, -24, 0, 0), Parent = row })
					Ui.label({ Text = CraftMachine.percent(entry.Percent), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.7, -8, 0, 0), Size = UDim2.new(0.3, 0, 0, 0), Parent = row })
				end
			end
		end
		for i, pity in odds.Pity or {} do
			note(string.format("%s or better at least once every %d opens.", pity.Rarity, pity.Threshold), 9000 + i)
		end
		note("Tap a rarity for the chance of each part.", 9100)
	end
	return draw
end

----------------------------------------------------------------------
-- The page
----------------------------------------------------------------------

function CraftMachine.new(card: Frame, root: Frame, machine: GameData.Machine, options: Options): any
	local currency = machine.Price.Currency
	local ready = false -- the server's odds are on show
	local left = Ui.make("Frame", { Name = "Machine", BackgroundTransparency = 1, Size = UDim2.new(0.64, -12, 1, 0), Parent = card })

	-- What can come out, as pictures.
	local caption = Ui.label({ Text = options.Caption(), Font = Theme.Fonts.Heading, TextSize = 17, TextColor3 = options.Accent:Lerp(P.White, 0.3), TextWrapped = false, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(2, 0), Size = UDim2.new(1, -4, 0, 24), Parent = left })
	local drops: ScrollingFrame = Ui.make("ScrollingFrame", { Name = "Drops", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 1, -28 - BUTTONS - 10), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, ScrollBarImageColor3 = P.Steel600, Parent = left })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3), Parent = drops })
	local grid: UIGridLayout = Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = drops })
	for i, definitionId in options.Parts do
		local def = GameData.GetDefinition(definitionId)
		if def then
			local tile = Ui.make("Frame", { BackgroundColor3 = P.Steel700, BorderSizePixel = 0, LayoutOrder = i, Parent = drops })
			Ui.corner(tile, 8)
			Ui.stroke(tile, if options.Featured then options.Accent else P.Steel600, if options.Featured then 2 else 1.5)
			PartIcon.part({ Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -38), Parent = tile }, { DefinitionId = definitionId, Rarity = if options.Featured then "Legendary" else def.MinRarity, Seed = i })
			local name = Ui.label({ Text = def.DisplayName, Font = Theme.Fonts.Heading, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 4, 1, -2), Size = UDim2.new(1, -8, 0, 31), Parent = tile })
			Fluid.fitText(name, 14)
		end
	end
	Fluid.watch(drops, function(size)
		-- A few featured parts get big pictures; the others as many as fit well.
		local room = size.X - 16
		local rows = if size.Y > 380 then 2 else 1
		local columns = if options.Featured then math.max(2, math.ceil(#options.Parts / rows)) else math.max(4, math.floor((room + 8) / 138))
		local width = math.floor((room - (columns - 1) * 8) / columns) - 1
		local height = if options.Featured then math.min(width * 1.1, (size.Y - rows * 8) / rows) else width * 1.02
		grid.CellSize = UDim2.fromOffset(width, math.floor(height))
	end)

	local say = Toast.new(left, { Bottom = BUTTONS + 14 })
	local page = {}

	local function openNow(count: number)
		if busy or Reveal.IsPlaying() then
			return
		elseif not ready then
			return say("The odds are still loading")
		end
		busy = true
		local items, reward, err = GameData.RequestOpenMachines(machine.Id, count)
		busy = false
		if #items == 0 then
			return say(GameData.ErrorText(err, currency))
		end
		local shown = {}
		for i, item in items do
			shown[i] = { DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag }
		end
		task.spawn(page.RefreshOdds) -- they can change with every open (guaranteed parts, luck)
		options.Opened()
		Reveal.PlayMany(shown)
		if reward > 0 then
			-- First finds at a new rarity pay Credits once (Core's discovery reward).
			Announcer.Show({ Title = "Collection reward!", Subtitle = string.format("New finds: {Credits:%d}", reward), Accent = P.Gold, Icon = "★" })
		end
		if #items < count and err then
			say(string.format("Opened %d of %d: %s", #items, count, GameData.ErrorText(err, currency)))
		end
	end

	-- Why this many can't be opened now, or nil.
	local function problem(count: number): string?
		local used, capacity = GameData.GetCapacity()
		local lock = options.Lock()
		return if lock then lock.Short
			elseif not ready then LOADING
			elseif capacity - used < count then FULL
			elseif (GameData.GetCurrencies()[currency] or 0) < machine.Price.Amount * count then SHORT
			else nil
	end
	local function blockedAt(count: number): (string) -> ()
		return function(reason)
			local lock = options.Lock()
			if lock and reason == lock.Short then
				say(lock.Long)
			elseif reason == FULL then
				say("Not enough room. Sell some parts first.")
			elseif reason == SHORT then
				say(string.format("You need {%s:%d} more", currency, math.max(1, machine.Price.Amount * count - (GameData.GetCurrencies()[currency] or 0))))
			else
				say("The odds are still loading")
			end
		end
	end

	local bar = Ui.make("Frame", { Name = "Actions", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, BUTTONS), Parent = left })
	local one = ActionButton.new({ Name = "OpenButton", TextSize = 23, Size = UDim2.new(0.42, -8, 1, 0), Parent = bar }, "Accent", currency, function()
		openNow(1)
	end, blockedAt(1))
	local few = ActionButton.new({ Name = "OpenSmall", Position = UDim2.fromScale(0.42, 0), Size = UDim2.new(0.29, -8, 1, 0), Parent = bar }, "Primary", currency, function()
		openNow(MachineBatch.Small)
	end, blockedAt(MachineBatch.Small))
	local max = ActionButton.new({ Name = "OpenMax", Position = UDim2.fromScale(0.71, 0), Size = UDim2.new(0.29, 0, 1, 0), Parent = bar }, "Ghost", currency, function()
		-- Counted again: Scrap keeps coming in while this screen is open.
		local count = GameData.GetMaxOpens(machine)
		if count == 0 then
			return
		end
		Dialog.Confirm(root, {
			Title = "Open " .. count .. " at once?",
			Text = string.format("This spends {%s:%d} on %d parts.", currency, machine.Price.Amount * count, count),
			Yes = "Open " .. count,
		}, function()
			openNow(count)
		end)
	end, blockedAt(1))

	function page.RefreshMoney()
		one.Set("Open", machine.Price.Amount, problem(1))
		few.Set("Open " .. MachineBatch.Small .. "x", machine.Price.Amount * MachineBatch.Small, problem(MachineBatch.Small))
		local n = GameData.GetMaxOpens(machine)
		max.Set(if n > 0 then "Max " .. n .. "x" else "Max", if n > 0 then machine.Price.Amount * n else nil, problem(math.max(1, n)))
	end

	local drawOdds = buildOdds(card)
	local asked = 0
	function page.RefreshOdds()
		asked += 1
		local mine = asked
		-- Nothing is sold on odds that are not confirmed. The buttons only show it when that takes a while.
		ready = false
		task.delay(0.4, function()
			if mine == asked and not ready and left.Parent then
				page.RefreshMoney()
			end
		end)
		for try = 1, TRIES do
			local odds = GameData.GetOdds(machine.Id)
			if mine ~= asked or not card.Parent or not left.Parent then
				return
			end
			if odds then
				lastOdds[machine.Id] = odds
				ready = true
				drawOdds(odds)
				page.RefreshMoney()
				return
			end
			task.wait(0.4 * try)
		end
	end

	function page.RefreshCaption()
		caption.Text = options.Caption()
	end

	drawOdds(lastOdds[machine.Id])
	page.RefreshMoney()
	task.spawn(page.RefreshOdds)
	return page
end

return CraftMachine
