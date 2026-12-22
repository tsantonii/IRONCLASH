--!strict
--[[
	Craft screen (was Machines): odds, open 1 / 5 / max, reveal, collection reward pop-up
	Owner: Person 3 (World, UI and Events)

	For each machine (Core's enabled Config.LootPools):
	  * shows the price and EVERY outcome's exact % odds before buying
	    (required for paid random items; SHARED_CONTRACTS.md 6),
	  * opens at once: every button names its own full price. Only MAX, which can spend everything, asks first,
	  * sends the request and plays the reveal for what the server ACTUALLY awarded.
	Prices, odds and the roll are Person 4 / Person 1's. This screen only displays them:
	the odds come from the server (CoreClient.GetOdds), never from client maths.
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local Reveal = require(script.Parent.Parent.Reveal)
local Announcer = require(script.Parent.Parent.Announcer)
local Dialog = require(script.Parent.Parent.Lib.Dialog)
local SoundKit = require(game:GetService("ReplicatedStorage").Shared.SoundKit)
local Currencies = require(game:GetService("ReplicatedStorage").Config.Currencies)
local MachineBatch = require(game:GetService("ReplicatedStorage").Config.MachineBatch)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Craft" }

local root: Frame
local busy = false
local selectedId: string? = nil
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

-- Fills the odds panel from the server. Shows nothing it can't confirm.
local function fillOdds(oddsPanel: ScrollingFrame, machineId: string, ready: { value: boolean })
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
	local rows = table.clone(odds.Items)
	table.sort(rows, function(a, b)
		local ra, rb = Theme.GetRarity(a.Rarity).Order, Theme.GetRarity(b.Rarity).Order
		if ra ~= rb then
			return ra < rb
		end
		return a.DefinitionId < b.DefinitionId
	end)
	local sum = 0
	for i, entry in rows do
		local def = GameData.GetDefinition(entry.DefinitionId)
		sum += entry.Percent
		local rarity = Theme.GetRarity(entry.Rarity)
		local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = i, Parent = oddsPanel })
		Ui.label({
			Text = string.format("%s · %s", if def then def.DisplayName else entry.DefinitionId, entry.Rarity),
			TextColor3 = rarity.Color,
			TextSize = Theme.TextSize.Small,
			Size = UDim2.new(0.72, 0, 0, 0),
			Parent = row,
		})
		local pct = Ui.label({ Text = percentText(entry.Percent), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, Position = UDim2.fromScale(0.72, 0), Size = UDim2.new(0.28, 0, 0, 0), Parent = row })
		pct.TextXAlignment = Enum.TextXAlignment.Right
	end
	local notes = { string.format("Total %s. These are the exact odds of your next open, with your luck (x%g) included.", percentText(sum), math.floor(odds.Luck * 100 + 0.5) / 100) }
	for _, pity in odds.Pity or {} do
		table.insert(notes, string.format("Guaranteed %s or better at least once every %d opens.", pity.Rarity, pity.Threshold))
	end
	Ui.label({
		Text = table.concat(notes, "\n"),
		TextSize = Theme.TextSize.Small - 1,
		TextColor3 = P.Steel400,
		LayoutOrder = 999,
		Parent = oddsPanel,
	})
end

local function render()
	for _, c in root:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local machines = GameData.GetMachines()
	if #machines == 0 then
		Ui.label({ Text = "No machines available yet.", TextColor3 = P.Steel400, Parent = root })
		return
	end
	local machine = machines[1]
	for _, m in machines do
		if m.Id == selectedId then
			machine = m
		end
	end
	selectedId = machine.Id

	local tabs = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), Parent = root })
	Ui.list(tabs, Enum.FillDirection.Horizontal, 8)
	for i, m in machines do
		local t = Ui.button({ Text = m.DisplayName, Size = UDim2.fromOffset(150, 36), LayoutOrder = i, Parent = tabs }, if m.Id == machine.Id then "Primary" else "Ghost")
		t.Activated:Connect(function()
			selectedId = m.Id
			render()
		end)
	end

	local card = Ui.panel({ Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 1, -48), BackgroundColor3 = P.Steel900, Parent = root })
	Ui.padding(card, 16)

	local price = string.format("%s %s", Ui.formatNumber(machine.Price.Amount), currencyName(machine.Price.Currency))
	Ui.label({ Text = machine.DisplayName, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Title, Size = UDim2.new(0.5, 0, 0, 0), Parent = card })
	Ui.label({
		Text = "Price: " .. price,
		Font = Theme.Fonts.Heading,
		TextColor3 = P.NeonOrange,
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(0.5, 0, 0, 0),
		Parent = card,
	})
	Ui.label({
		Text = "Gives one random robot part. Check the odds on the right before you open.",
		TextSize = Theme.TextSize.Small,
		TextColor3 = P.Steel400,
		Position = UDim2.fromOffset(0, 66),
		Size = UDim2.new(0.48, 0, 0, 0),
		Parent = card,
	})

	local ready = { value = false }
	local buttons = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 118), Size = UDim2.new(0.48, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
	Ui.list(buttons, Enum.FillDirection.Vertical, 10)
	local note = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, TextColor3 = P.NeonOrange, LayoutOrder = 9, Parent = buttons })

	local function fail(text: string)
		SoundKit.Play("Error")
		note.Text = text
	end
	local function openNow(count: number)
		if busy or Reveal.IsPlaying() then
			return
		elseif not ready.value then
			return fail("The odds are still loading.")
		end
		busy = true
		note.Text = ""
		local items, reward, err = GameData.RequestOpenMachines(machine.Id, count)
		busy = false
		if #items == 0 then
			return fail(GameData.ErrorText(err, machine.Price.Currency))
		end
		local shown = {}
		for i, item in items do
			shown[i] = { DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look }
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
	local function button(order: number, label: string, count: number, kind: string): TextButton
		local cost = Ui.formatNumber(machine.Price.Amount * count) .. " " .. currencyName(machine.Price.Currency)
		return Ui.button({ Text = label .. "  ·  " .. cost, Font = Theme.Fonts.Display, TextSize = if order == 1 then 22 else 18, Size = UDim2.new(1, 0, 0, if order == 1 then 58 else 48), LayoutOrder = order, Sound = "", Parent = buttons }, kind)
	end
	button(1, "OPEN", 1, "Accent").Activated:Connect(function()
		openNow(1)
	end)
	button(2, "OPEN " .. MachineBatch.Small .. "x", MachineBatch.Small, "Primary").Activated:Connect(function()
		local can = GameData.GetMaxOpens(machine)
		if can < MachineBatch.Small then
			local used, capacity = GameData.GetCapacity()
			return fail(if capacity - used < MachineBatch.Small then "Not enough room in your inventory" else GameData.ErrorText("insufficient", machine.Price.Currency))
		end
		openNow(MachineBatch.Small)
	end)
	local most = GameData.GetMaxOpens(machine)
	local maxButton = button(3, "MAX (" .. most .. ")", most, "Ghost")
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
		maxButton.Text = "MAX (" .. n .. ")  ·  " .. Ui.formatNumber(machine.Price.Amount * n) .. " " .. currencyName(machine.Price.Currency)
	end

	-- Odds table: every outcome, exact %, from the server.
	local oddsPanel = Ui.make("ScrollingFrame", {
		BackgroundColor3 = P.Steel800,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 1, 0),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = card,
	})
	Ui.corner(oddsPanel, 8)
	Ui.padding(oddsPanel, 10)
	Ui.list(oddsPanel, Enum.FillDirection.Vertical, 2)
	Ui.label({ Text = "ODDS", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 0, Parent = oddsPanel })
	task.spawn(fillOdds, oddsPanel, machine.Id, ready)
end

function Screen.Build(container: Frame)
	root = container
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
