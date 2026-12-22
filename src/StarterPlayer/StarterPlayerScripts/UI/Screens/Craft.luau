--!strict
--[[
	Craft screen: a tab per machine, limited parts, the season's machine and fighting styles
	Owner: Person 3 (World, UI and Events)

	For each machine (Core's enabled Config.LootPools):
	  * shows pictures of what can drop, the price and EVERY outcome's exact % odds before buying
	    (required for paid random items; SHARED_CONTRACTS.md 6),
	  * opens at once: every button names its own full price. Only MAX, which can spend everything, asks first,
	  * sends the request and plays the reveal for what the server ACTUALLY awarded.
	The Limited tab counts down to the next rotation (Config.LimitedParts) and shows what comes after.
	The Styles tab is UI/Screens/CraftStyles, the Cosmetics tab UI/Screens/CraftCosmetics. The "i" button explains how all of it works.
	Prices, odds and the roll are Person 4 / Person 1's. This screen only displays them:
	the odds come from the server (CoreClient.GetOdds), never from client maths.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local InfoPanel = require(script.Parent.Parent.Lib.InfoPanel)
local WorldState = require(script.Parent.Parent.Lib.WorldState)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local Reveal = require(script.Parent.Parent.Reveal)
local Announcer = require(script.Parent.Parent.Announcer)
local Dialog = require(script.Parent.Parent.Lib.Dialog)
local CraftStyles = require(script.Parent.CraftStyles)
local CraftCosmetics = require(script.Parent.CraftCosmetics)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Currencies = require(ReplicatedStorage.Config.Currencies)
local FriendLuck = require(ReplicatedStorage.Config.FriendLuck)
local LimitedParts = require(ReplicatedStorage.Config.LimitedParts) :: any
local MachineBatch = require(ReplicatedStorage.Config.MachineBatch)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Craft" }

local STYLES = "Styles"
local COSMETICS = "Cosmetics"
local ACCENTS: { [string]: Color3 } = {
	ScrapHeap = P.NeonOrange,
	Foundry = P.ElectricBlue,
	CoreVault = P.EnergyPurple,
	LimitedPress = P.Gold,
}

local root: Frame
local content: Frame?
local screens: any = nil -- ScreenManager
local busy = false
local selectedId: string? = nil
local renders = 0 -- which render is on screen, so old timers stop
local refreshMax: (() -> ())? = nil -- the shown MAX button's count follows your money and space

local function percentText(p: number): string
	local text = if p >= 1 then string.format("%.2f", p) elseif p >= 0.01 then string.format("%.3f", p) else string.format("%.4f", p)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text .. "%"
end

local function currencyName(id: string): string
	local c = Currencies.Info[id]
	return if c then c.DisplayName else id
end

local function season(): any?
	local running = WorldState.Get().Season
	return running and running.Def
end

local function accentOf(machine: any): Color3
	local def = if machine.Rotation == "Season" then season() else nil
	return if def then def.Palette.Primary else ACCENTS[machine.Id] or P.ElectricBlue
end

local function friendsHere(): number
	local n = (Players.LocalPlayer :: Player):GetAttribute("FriendsHere")
	return if type(n) == "number" then math.min(n, FriendLuck.MaxFriends) else 0
end

----------------------------------------------------------------------
-- The explanation behind the "i" button
----------------------------------------------------------------------

local function explain()
	local luck = math.floor(FriendLuck.PerFriend * 100 + 0.5)
	local money = math.floor(FriendLuck.CurrencyPerFriend * 100 + 0.5)
	InfoPanel.open(root, "HOW OPENING WORKS", {
		{ Title = "Opening a machine", Text = "Pay the price and the machine gives one random part: first its rarity is rolled, then which part it is. The ODDS list shows the exact chance of every result for your very next open, with your luck already counted." },
		{ Title = "Rarities", Text = "Common, Uncommon, Rare, Epic, Legendary, Exotic, Mythic, Divine, Celestial, Ascendant, Secret and Primordial, from weakest to strongest. Relic parts only drop from bosses, and Seasonal parts only during an event.", Color = P.Gold },
		{ Title = "Luck", Text = "Luck makes the rarer results more likely. It comes from upgrades, boosts, the weather and events, and they all add up." , Color = P.SuccessGreen },
		{ Title = "Friends", Text = string.format("Every friend in your server gives +%d%% luck, +%d%% Scrap from welding and +%d%% Credits from fights, for up to %d friends.", luck, money, money, FriendLuck.MaxFriends), Color = P.SuccessGreen },
		{ Title = "Guaranteed parts", Text = "Some machines promise a Legendary or better at least once every so many opens. If one does, it says so under its odds." },
		{ Title = "Variants and mutations", Text = "Any part can come out with a special finish, like Gold or Chrome, or with a mutation. It looks different on your robot too. Some weathers and events make these more common, and event finishes only appear while their event runs.", Color = P.EnergyPurple },
		{ Title = "Condition", Text = "Every part has a condition from 1 to 100. Low condition shows as scratches, rust and dents, and makes the part weaker. Repair it in the Robots screen." },
		{ Title = "Limited parts", Text = "The Limited Press only drops the parts it is showing, and they change every " .. math.floor(LimitedParts.RotationSeconds / 3600) .. " hours. They come back in a later rotation.", Color = P.Gold },
		{ Title = "Event parts", Text = "While an event runs, the Season Forge takes Event Tokens and only drops that event's parts. They carry its tag, like \"Winter 2026\"." },
		{ Title = "Fighting styles", Text = "In the Styles tab you roll for new ways to fight. A style you already have pays part of the price back. Luck doesn't change these odds." },
		{ Title = "Cosmetics", Text = "Emotes, KO finishers and victory cutscenes come from crates that cost Credits, from the Achievement Book, or from packs in the Store. They are only for show and never help you win. A crate item you already have pays part of the price back.", Color = P.EnergyPurple },
	})
end

----------------------------------------------------------------------
-- Odds
----------------------------------------------------------------------

-- Fills the odds panel from the server. Shows nothing it can't confirm.
local function fillOdds(oddsPanel: ScrollingFrame, luckLabel: TextLabel, machineId: string, ready: { value: boolean })
	local loading = Ui.label({ Text = "Loading odds...", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, LayoutOrder = 1, Parent = oddsPanel })
	local odds = GameData.GetOdds(machineId)
	if not oddsPanel.Parent then
		return
	end
	if not odds then
		loading.Text = "Couldn't load the odds. Opening is disabled until they load."
		return
	end
	loading:Destroy()
	ready.value = true
	luckLabel.Text = string.format("Your luck: x%g", math.floor(odds.Luck * 100 + 0.5) / 100)

	local groups: { [string]: { any } } = {}
	local totals: { [string]: number } = {}
	local order: { string } = {}
	local sum = 0
	for _, entry in odds.Items do
		if not groups[entry.Rarity] then
			groups[entry.Rarity] = {}
			totals[entry.Rarity] = 0
			table.insert(order, entry.Rarity)
		end
		table.insert(groups[entry.Rarity], entry)
		totals[entry.Rarity] += entry.Percent
		sum += entry.Percent
	end
	table.sort(order, function(a, b)
		return Theme.GetRarity(a).Order < Theme.GetRarity(b).Order
	end)
	local n = 1
	for _, id in order do
		local rarity = Theme.GetRarity(id)
		-- A line a dark "Secret" colour can still be read on.
		local color = if rarity.Color.R + rarity.Color.G + rarity.Color.B < 0.6 then P.White else rarity.Color
		n += 1
		local head = Ui.make("Frame", { BackgroundColor3 = P.Steel700, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = n, Parent = oddsPanel })
		Ui.corner(head, 6)
		local bar = Ui.make("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.72, BorderSizePixel = 0, Size = UDim2.fromScale(math.clamp(totals[id] / 100, 0.012, 1), 1), Parent = head })
		Ui.corner(bar, 6)
		Ui.label({ Text = id, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small, TextColor3 = color, Position = UDim2.fromOffset(10, 6), Size = UDim2.new(0.6, 0, 0, 0), Parent = head })
		Ui.label({ Text = percentText(totals[id]), Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.6, -10, 0, 6), Size = UDim2.new(0.4, 0, 0, 0), Parent = head })
		table.sort(groups[id], function(a, b)
			return a.DefinitionId < b.DefinitionId
		end)
		for _, entry in groups[id] do
			n += 1
			local def = GameData.GetDefinition(entry.DefinitionId)
			local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = n, Parent = oddsPanel })
			Ui.label({ Text = if def then def.DisplayName else entry.DefinitionId, TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small - 1, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.7, -10, 0, 0), Parent = row })
			Ui.label({ Text = percentText(entry.Percent), TextSize = Theme.TextSize.Small - 1, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.7, -10, 0, 0), Size = UDim2.new(0.3, 0, 0, 0), Parent = row })
		end
	end
	local notes = { string.format("Total %s. These are the exact odds of your next open, with your luck included.", percentText(sum)) }
	for _, pity in odds.Pity or {} do
		table.insert(notes, string.format("Guaranteed %s or better at least once every %d opens.", pity.Rarity, pity.Threshold))
	end
	Ui.label({ Text = table.concat(notes, "\n"), TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Steel400, LayoutOrder = 9999, Parent = oddsPanel })
end

----------------------------------------------------------------------
-- One machine
----------------------------------------------------------------------

-- The parts a machine can drop right now, best looking first.
local function partsOf(machine: any): { string }
	if machine.Rotation == "Limited" then
		return LimitedParts.at(Ui.serverNow()).Parts
	end
	local ids = {}
	local running = WorldState.Get().Season
	for _, entry in machine.Entries do
		local def = GameData.GetDefinition(entry.DefinitionId)
		if def and (machine.Rotation ~= "Season" or (running and def.Season == running.Id)) then
			table.insert(ids, entry.DefinitionId)
		end
	end
	return ids
end

local render: () -> ()

local function renderMachine(machine: any, card: Frame, id: number)
	local accent = accentOf(machine)
	local price = string.format("%s %s", Ui.formatNumber(machine.Price.Amount), currencyName(machine.Price.Currency))

	local left = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(0.56, -8, 1, 0), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, Parent = card })
	Ui.make("UIPadding", { PaddingRight = UDim.new(0, 10), PaddingLeft = UDim.new(0, 2), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 4), Parent = left })
	Ui.list(left, Enum.FillDirection.Vertical, 10)

	local hero = Ui.make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = left })
	Ui.corner(hero, 10)
	Ui.stroke(hero, accent, 1.5, 0.35)
	Ui.gradient(hero, { P.Steel800:Lerp(accent, 0.34), P.Steel800 }, false, 20)
	Ui.padding(hero, 12)
	Ui.list(hero, Enum.FillDirection.Vertical, 4)
	Ui.label({ Text = machine.DisplayName, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Title, LayoutOrder = 1, Parent = hero })
	local line = Ui.label({ Text = "One random robot part for " .. price, Font = Theme.Fonts.Heading, TextColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.25), LayoutOrder = 2, Parent = hero })
	local luckLabel = Ui.label({ Text = "Your luck: ...", Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextColor3 = P.SuccessGreen, LayoutOrder = 4, Parent = hero })
	local friends = friendsHere()
	Ui.label({
		Text = if friends > 0
			then string.format("%d friend%s here: +%d%% luck, Scrap and Credits", friends, if friends == 1 then "" else "s", math.floor(friends * FriendLuck.PerFriend * 100 + 0.5))
			else string.format("Play with friends: +%d%% luck, Scrap and Credits for each one here", math.floor(FriendLuck.PerFriend * 100 + 0.5)),
		TextSize = Theme.TextSize.Small,
		TextColor3 = if friends > 0 then P.SuccessGreen else P.Steel400,
		LayoutOrder = 5,
		Parent = hero,
	})

	-- What can come out, as pictures.
	local parts = partsOf(machine)
	local featured = machine.Rotation ~= nil
	local grid = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Parent = left })
	Ui.make("UIGridLayout", { CellSize = if featured then UDim2.fromOffset(112, 128) else UDim2.fromOffset(62, 62), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	for i, definitionId in parts do
		local def = GameData.GetDefinition(definitionId) :: GameData.Definition
		local shown = if featured then "Legendary" else def.MinRarity
		local tile = Ui.make("Frame", { BackgroundTransparency = 1, LayoutOrder = i, Parent = grid })
		local picture = PartIcon.part({ Size = if featured then UDim2.new(1, 0, 1, -34) else UDim2.fromScale(1, 1), Parent = tile }, { DefinitionId = definitionId, Rarity = shown, Seed = i })
		Ui.stroke(picture, if featured then accent else P.Steel600, if featured then 2 else 1.5)
		if featured then
			Ui.label({ Text = def.DisplayName, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small - 1, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -32), Parent = tile })
		end
	end
	if machine.Rotation == "Limited" then
		local now = Ui.serverNow()
		local current, after = LimitedParts.at(now), LimitedParts.next(now)
		line.Text = string.format("%s  ·  %s per part", current.Title, price)
		local timer = Ui.label({ Text = "", Font = Theme.Fonts.Display, TextColor3 = P.Gold, LayoutOrder = 3, Parent = hero })
		local names = {}
		for _, definitionId in after.Parts do
			local def = GameData.GetDefinition(definitionId)
			table.insert(names, if def then def.DisplayName else definitionId)
		end
		Ui.label({ Text = "Up next: " .. after.Title .. " (" .. table.concat(names, ", ") .. ")", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 4, Parent = left })
		task.spawn(function()
			while renders == id and timer.Parent do
				local remaining = current.EndsAt - Ui.serverNow()
				if remaining <= 0 then
					render()
					return
				end
				timer.Text = "New parts in " .. Ui.formatDuration(remaining)
				task.wait(1)
			end
		end)
	elseif machine.Rotation == "Season" then
		local def = season()
		if def then
			line.Text = string.format("%s only  ·  %s per part", def.DisplayName, price)
		end
	end

	local ready = { value = false }
	local buttons = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = left })
	Ui.list(buttons, Enum.FillDirection.Vertical, 8)
	local note = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, TextColor3 = P.NeonOrange, LayoutOrder = 9, Visible = false, Parent = buttons })

	local function say(text: string)
		note.Text = text
		note.Visible = text ~= ""
	end
	local function fail(text: string)
		SoundKit.Play("Error")
		say(text)
	end
	local function openNow(count: number)
		if busy or Reveal.IsPlaying() then
			return
		elseif not ready.value then
			return fail("The odds are still loading.")
		end
		busy = true
		say("")
		local items, reward, err = GameData.RequestOpenMachines(machine.Id, count)
		busy = false
		if #items == 0 then
			return fail(GameData.ErrorText(err, machine.Price.Currency))
		end
		local shown = {}
		for i, item in items do
			shown[i] = { DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag }
		end
		Reveal.PlayMany(shown)
		if reward > 0 then
			-- First finds at a new rarity pay Credits once (Core's discovery reward).
			Announcer.Show({ Title = "Collection reward!", Subtitle = string.format("New finds: +%s Credits", Ui.formatNumber(reward)), Accent = P.Gold, Icon = "★" })
		end
		render() -- odds can change (pity, luck)
		if #items < count and err then
			Announcer.Show({ Title = "Opened " .. #items .. " of " .. count, Subtitle = GameData.ErrorText(err, machine.Price.Currency), Accent = P.NeonOrange })
		end
	end
	local function button(parent: Instance, props: any, label: string, count: number, kind: string): TextButton
		props.Text = label .. "\n" .. Ui.formatNumber(machine.Price.Amount * count) .. " " .. currencyName(machine.Price.Currency)
		props.Font = Theme.Fonts.Display
		props.Sound = ""
		props.Parent = parent
		return Ui.button(props, kind)
	end
	button(buttons, { TextSize = 20, Size = UDim2.new(1, 0, 0, 60), LayoutOrder = 1 }, "OPEN", 1, "Accent").Activated:Connect(function()
		openNow(1)
	end)
	local pair = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 2, Parent = buttons })
	button(pair, { TextSize = 16, Size = UDim2.new(0.5, -4, 1, 0) }, "OPEN " .. MachineBatch.Small .. "x", MachineBatch.Small, "Primary").Activated:Connect(function()
		local can = GameData.GetMaxOpens(machine)
		if can < MachineBatch.Small then
			local used, capacity = GameData.GetCapacity()
			return fail(if capacity - used < MachineBatch.Small then "Not enough room in your inventory" else GameData.ErrorText("insufficient", machine.Price.Currency))
		end
		openNow(MachineBatch.Small)
	end)
	local maxButton = button(pair, { TextSize = 16, Position = UDim2.new(0.5, 4, 0, 0), Size = UDim2.new(0.5, -4, 1, 0) }, "MAX", 0, "Ghost")
	maxButton.Activated:Connect(function()
		-- Counted again: Scrap keeps coming in while this screen is open.
		local count = GameData.GetMaxOpens(machine)
		if count == 0 then
			return fail(GameData.ErrorText("insufficient", machine.Price.Currency))
		end
		Dialog.Confirm(root, {
			Title = "Open " .. count .. " at once?",
			Text = string.format("This spends %s %s on %d %s.", Ui.formatNumber(machine.Price.Amount * count), currencyName(machine.Price.Currency), count, machine.DisplayName),
			Yes = "Open " .. count,
		}, function()
			openNow(count)
		end)
	end)
	refreshMax = function()
		local n = GameData.GetMaxOpens(machine)
		maxButton.Text = "MAX (" .. n .. ")\n" .. Ui.formatNumber(machine.Price.Amount * n) .. " " .. currencyName(machine.Price.Currency)
	end
	;(refreshMax :: () -> ())()

	-- Odds table: every outcome, exact %, from the server.
	local oddsPanel = Ui.make("ScrollingFrame", {
		BackgroundColor3 = P.Steel800,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.44, 0, 1, 0),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = card,
	})
	Ui.corner(oddsPanel, 8)
	Ui.padding(oddsPanel, 10)
	Ui.list(oddsPanel, Enum.FillDirection.Vertical, 4)
	Ui.label({ Text = "ODDS", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 0, Parent = oddsPanel })
	task.spawn(fillOdds, oddsPanel, luckLabel, machine.Id, ready)
end

----------------------------------------------------------------------

render = function()
	renders += 1
	local id = renders
	refreshMax = nil
	if content == nil then
		return
	end
	content:ClearAllChildren()

	local machines = GameData.GetMachines()
	local machine: any = nil
	local tabs = {}
	for _, m in machines do
		-- The season's machine is only there while a season runs.
		if m.Rotation ~= "Season" or season() then
			table.insert(tabs, m)
			if m.Id == selectedId then
				machine = m
			end
		end
	end
	if machine == nil and selectedId ~= STYLES and selectedId ~= COSMETICS then
		machine = tabs[1]
		selectedId = machine and machine.Id
	end

	local row = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, -48, 0, 44), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = 3, Parent = content })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 2), Parent = row })
	Ui.list(row, Enum.FillDirection.Horizontal, 8)
	local function tab(order: number, tabId: string, text: string, accent: Color3)
		local on = selectedId == tabId
		local b = Ui.button({ Text = text, TextSize = Theme.TextSize.Small + 2, Size = UDim2.fromOffset(133, 36), LayoutOrder = order, Parent = row }, "Ghost")
		if on then
			b.TextColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.3)
			local stroke = b:FindFirstChildOfClass("UIStroke") :: UIStroke
			stroke.Color, stroke.Thickness = accent, 2.5
		end
		b.Activated:Connect(function()
			selectedId = tabId
			render()
		end)
	end
	for i, m in tabs do
		tab(i, m.Id, if m.Rotation == "Limited" then "Limited" else m.DisplayName, accentOf(m))
	end
	tab(#tabs + 1, STYLES, "Styles", P.WarningRed)
	tab(#tabs + 2, COSMETICS, "Cosmetics", P.EnergyPurple)
	InfoPanel.button(content, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 2) }, explain)

	local card = Ui.panel({ Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -50), BackgroundColor3 = P.Steel900, Parent = content })
	Ui.padding(card, 12)
	if selectedId == STYLES then
		CraftStyles.Render(card, root)
	elseif selectedId == COSMETICS then
		CraftCosmetics.Render(card, root, screens)
	elseif machine then
		renderMachine(machine, card, id)
	else
		Ui.label({ Text = "No machines available yet.", TextColor3 = P.Steel400, Parent = card })
	end
end

-- Shows this tab the next time the screen opens ("Styles", "Cosmetics" or a machine's id).
function Screen.Select(tabId: string)
	selectedId = tabId
end

function Screen.Build(container: Frame, manager: any)
	root = container
	screens = manager
	content = Ui.make("Frame", { Name = "Content", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	render()
	GameData.Changed:Connect(function(what)
		if refreshMax and (what == "Currencies" or what == "Inventory") then
			refreshMax()
		end
	end)
end

function Screen.Refresh()
	render()
end

return Screen
