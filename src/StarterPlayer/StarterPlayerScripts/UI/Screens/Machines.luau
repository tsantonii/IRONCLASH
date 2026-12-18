--!strict
--[[
	Machines screen: odds, purchase confirmation, reveal
	Owner: Person 3 (World, UI and Events)

	For each machine:
	  * shows the price and EVERY outcome's exact % odds before buying
	    (required for paid random items; SHARED_CONTRACTS.md 6),
	  * asks for a clear confirmation naming the price,
	  * sends the request and plays the reveal for what the server ACTUALLY awarded.
	Prices, odds and the roll are Person 4 / Person 1's. This screen only displays them.
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local Reveal = require(script.Parent.Parent.Reveal)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Machines" }

local root: Frame
local busy = false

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

	for mi, machine in machines do
		local card = Ui.panel({ Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = P.Steel900, LayoutOrder = mi, Parent = root })
		Ui.padding(card, 16)

		Ui.label({ Text = machine.DisplayName, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Title, Size = UDim2.new(0.5, 0, 0, 0), Parent = card })
		Ui.label({
			Text = string.format("Price: %s %s", Ui.formatNumber(machine.Price.Amount), machine.Price.Currency),
			Font = Theme.Fonts.Heading,
			TextColor3 = P.NeonOrange,
			Position = UDim2.fromOffset(0, 40),
			Size = UDim2.new(0.5, 0, 0, 0),
			Parent = card,
		})

		local open = Ui.button({
			Text = "OPEN",
			Font = Theme.Fonts.Display,
			TextSize = 24,
			Size = UDim2.fromOffset(200, 60),
			Position = UDim2.fromOffset(0, 84),
			Parent = card,
		}, "Accent")
		open.Activated:Connect(function()
			if busy or Reveal.IsPlaying() then
				return
			end
			confirmDialog(root, string.format("Open %s for %s %s?", machine.DisplayName, Ui.formatNumber(machine.Price.Amount), machine.Price.Currency), function()
				busy = true
				local ok, result = GameData.RequestOpenMachine(machine.Id)
				busy = false
				if ok and result then
					local def = GameData.GetDefinition(result.DefinitionId)
					if def then
						Reveal.Play({ DisplayName = def.DisplayName, Rarity = def.Rarity, Slot = def.Slot, Variant = result.Variant })
					end
				else
					open.Text = "Not enough " .. machine.Price.Currency
					task.delay(1.5, function()
						open.Text = "OPEN"
					end)
				end
			end)
		end)

		-- Odds table: every outcome, exact %, rarest last.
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
		Ui.list(oddsPanel, Enum.FillDirection.Vertical, 4)
		Ui.label({ Text = "ODDS", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 0, Parent = oddsPanel })
		local sum = 0
		for i, entry in machine.Odds do
			local def = GameData.GetDefinition(entry.DefinitionId)
			if def then
				sum += entry.Percent
				local rarity = Theme.GetRarity(def.Rarity)
				local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = i, Parent = oddsPanel })
				Ui.label({ Text = def.DisplayName, TextColor3 = rarity.Color, TextSize = Theme.TextSize.Small, Size = UDim2.new(0.7, 0, 0, 0), Parent = row })
				local pct = Ui.label({ Text = string.format("%g%%", entry.Percent), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, Position = UDim2.fromScale(0.7, 0), Size = UDim2.new(0.3, 0, 0, 0), Parent = row })
				pct.TextXAlignment = Enum.TextXAlignment.Right
			end
		end
		Ui.label({
			Text = string.format("Total %g%%. These are the exact odds for every outcome.", math.floor(sum * 100 + 0.5) / 100),
			TextSize = Theme.TextSize.Small - 1,
			TextColor3 = P.Steel400,
			LayoutOrder = 999,
			Parent = oddsPanel,
		})
	end
end

function Screen.Build(container: Frame)
	root = container
	render()
end

function Screen.Refresh()
	render()
end

return Screen
