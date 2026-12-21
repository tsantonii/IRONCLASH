--!strict
--[[
	Craft screen (was Machines): odds, purchase confirmation, reveal, collection reward pop-up
	Owner: Person 3 (World, UI and Events)

	For each machine (Core's enabled Config.LootPools):
	  * shows the price and EVERY outcome's exact % odds before buying
	    (required for paid random items; SHARED_CONTRACTS.md 6),
	  * asks for a clear confirmation naming the price,
	  * sends the request and plays the reveal for what the server ACTUALLY awarded.
	Prices, odds and the roll are Person 4 / Person 1's. This screen only displays them:
	the odds come from the server (CoreClient.GetOdds), never from client maths.
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local Reveal = require(script.Parent.Parent.Reveal)
local Announcer = require(script.Parent.Parent.Announcer)
local Currencies = require(game:GetService("ReplicatedStorage").Config.Currencies)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Craft" }

local root: Frame
local busy = false
local selectedId: string? = nil

local function confirmDialog(parent: Frame, text: string, onYes: () -> ())
	local overlay = Ui.make("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, Size = UDim2.fromScale(1, 1), ZIndex = 50, Active = true, Parent = parent })
	local box = Ui.panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(380, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 51, Parent = overlay })
	Ui.padding(box, 18)
	Ui.list(box, Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Center)
	local l = Ui.label({ Text = text, TextSize = Theme.TextSize.Heading - 2, Font = Theme.Fonts.Heading, ZIndex = 52, LayoutOrder = 1, Parent = box })
	l.TextXAlignment = Enum.TextXAlignment.Center
	local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(340, 44), LayoutOrder = 2, ZIndex = 52, Parent = box })
	Ui.list(row, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
	local no = Ui.button({ Text = "Cancel", ZIndex = 53, LayoutOrder = 1, Parent = row }, "Ghost")
	local yes = Ui.button({ Text = "Confirm", ZIndex = 53, LayoutOrder = 2, Parent = row }, "Accent")
	no.Activated:Connect(function()
		overlay:Destroy()
	end)
	yes.Activated:Connect(function()
		overlay:Destroy()
		onYes()
	end)
end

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

	local open = Ui.button({
		Text = "OPEN",
		Font = Theme.Fonts.Display,
		TextSize = 24,
		Size = UDim2.fromOffset(200, 60),
		Position = UDim2.fromOffset(0, 120),
		Parent = card,
	}, "Accent")
	local ready = { value = false }
	open.Activated:Connect(function()
		if busy or Reveal.IsPlaying() or not ready.value then
			return
		end
		confirmDialog(root, string.format("Open %s for %s?", machine.DisplayName, price), function()
			busy = true
			open.Text = "..."
			local ok, item, err, _isNew, reward = GameData.RequestOpenMachine(machine.Id)
			busy = false
			open.Text = "OPEN"
			if ok and item then
				Reveal.Play({ DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look })
				if reward and reward > 0 then
					-- A first find at a new rarity pays Credits once (Core's discovery reward).
					local found = item
					task.delay(2.5, function()
						Announcer.Show({ Title = "Collection reward!", Subtitle = string.format("First %s %s: +%s Credits", found.Rarity, found.DisplayName, Ui.formatNumber(reward)), Accent = P.Gold, Icon = "★" })
					end)
				end
				render() -- odds can change (pity, luck)
			else
				open.Text = GameData.ErrorText(err, machine.Price.Currency)
				task.delay(1.8, function()
					if open.Parent then
						open.Text = "OPEN"
					end
				end)
			end
		end)
	end)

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
end

function Screen.Refresh()
	render()
end

return Screen
