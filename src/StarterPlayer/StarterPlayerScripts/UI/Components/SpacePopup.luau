--!strict
--[[
	SpacePopup
	Owner: Person 3 (World, UI and Events), for Person 4's store (Config.Store.Products.InventorySpace)

	The pop-up behind the "+" next to the part count: more inventory space for Robux.
	  SpacePopup.Show(parent, capacity) -> close()

	The price is Roblox's live one (the planned price until it answers), and Buy only opens Roblox's own purchase
	window. While the product isn't on sale the button says "Coming soon". Closes by itself once it is bought.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient) :: any
local StoreConfig = require(ReplicatedStorage.Config.Store) :: any

local Theme = Ui.Theme
local P = Ui.P

local SpacePopup = {}

local KEY = "InventorySpace"
local ROBUX = utf8.char(0xE002) -- Roblox's Robux icon in its own fonts

local PROBLEMS = {
	space_full = "You already have the most space there is.",
	not_for_sale = "This isn't on sale yet.",
	not_loaded = "Still loading, try again in a moment.",
}

function SpacePopup.Show(parent: GuiObject, capacity: number): () -> ()
	local product = StoreConfig.Products[KEY]
	local amount = product.Rewards[1].Amount

	local shade = Ui.make("TextButton", {
		Name = "SpacePopup", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = parent,
	})
	local box = Ui.panel({
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(400, 292),
		BackgroundColor3 = P.Steel900, Active = true, ZIndex = 51, Parent = shade,
	})
	Ui.stroke(box, P.ElectricBlue, 2)
	local scale = Ui.make("UIScale", { Scale = 0.9, Parent = box })
	local function text(props: { [string]: any }): TextLabel
		props.TextXAlignment = Enum.TextXAlignment.Center
		props.AutomaticSize = Enum.AutomaticSize.None
		props.ZIndex = 52
		props.Parent = box
		return Ui.label(props)
	end
	text({ Text = "More inventory space", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, Position = UDim2.fromOffset(58, 17), Size = UDim2.new(1, -116, 0, 30) })
	text({ Text = "+" .. amount, Font = Theme.Fonts.Display, TextSize = 58, TextColor3 = P.ElectricBlue, Position = UDim2.fromOffset(16, 56), Size = UDim2.new(1, -32, 0, 60) })
	text({ Text = string.format("%s  →  %s parts", Ui.formatNumber(capacity), Ui.formatNumber(capacity + amount)), Font = Theme.Fonts.Heading, TextSize = 20, Position = UDim2.fromOffset(16, 120), Size = UDim2.new(1, -32, 0, 26) })
	local note = text({ Text = "Yours forever. Buy it again for even more.", TextSize = 16, TextColor3 = P.Steel400:Lerp(P.White, 0.4), Position = UDim2.fromOffset(16, 152), Size = UDim2.new(1, -32, 0, 40) })
	local buy = Ui.button({
		Name = "Buy", Text = ROBUX .. " " .. product.PlannedPrice, Font = Theme.Fonts.Display, TextSize = 24, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20), Size = UDim2.new(1, -40, 0, 56), ZIndex = 52, Parent = box,
	}, "Primary")
	local x = Ui.button({ Name = "Close", Text = "X", Sound = "Cancel", Font = Theme.Fonts.Display, TextSize = 16, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(44, 44), ZIndex = 53, Parent = box }, "Ghost")

	Ui.tween(shade, Theme.TweenFast, { BackgroundTransparency = 0.45 })
	Ui.tween(scale, Theme.TweenNormal, { Scale = 1 }, Enum.EasingStyle.Back)

	local closed = false
	local notices: any
	local function close()
		if closed then
			return
		end
		closed = true
		notices:Disconnect()
		Ui.tween(shade, Theme.TweenFast, { BackgroundTransparency = 1 })
		Ui.tween(scale, Theme.TweenFast, { Scale = 0.9 }).Completed:Once(function()
			shade:Destroy()
		end)
	end
	notices = ProgressionClient.OnNotice(function(notice)
		if type(notice) == "table" and notice.Type == "Purchase" and notice.Key == KEY then
			close()
		end
	end)
	x.Activated:Connect(close)
	shade.Activated:Connect(close)

	local ready = false -- on sale, and this player can have more
	local function off(label: string, why: string)
		ready = false
		buy.Text = label
		buy.TextTransparency = 0.4
		note.Text = why
	end
	buy.Activated:Connect(function()
		if not ready then
			return
		end
		local reply = ProgressionClient.BuyStoreItem("Product", KEY)
		if not reply.ok and not closed then
			note.Text = PROBLEMS[reply.err] or "Couldn't open the purchase, try again."
		end
	end)
	task.spawn(function()
		local reply = ProgressionClient.GetStore()
		if closed then
			return
		end
		if not reply.ok or type(reply.Value) ~= "table" then
			off("Try again later", "Couldn't reach the store.")
			return
		end
		for _, item in reply.Value.Products or {} do
			if item.Key == KEY then
				if item.Blocked then
					off("Full", PROBLEMS[item.Blocked] or "Not available right now.")
					return
				end
				ready = true
				local price = ProgressionClient.GetPrice("Product", item.Id)
				if price and not closed then
					buy.Text = ROBUX .. " " .. Ui.formatNumber(price)
				end
				return
			end
		end
		off("Coming soon · " .. ROBUX .. " " .. product.PlannedPrice, "It isn't on sale yet.")
	end)
	return close
end

return SpacePopup
