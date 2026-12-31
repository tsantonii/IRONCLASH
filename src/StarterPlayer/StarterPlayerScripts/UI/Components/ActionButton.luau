--!strict
--[[
	ActionButton
	Owner: Person 3 (World, UI and Events)

	A button for one action, with its price or pay-out and, when it can't be done, a short reason under it. It never
	disappears or moves: what isn't possible right now is greyed out.

	  local b = ActionButton.new({ Name = "Sell", ... }, "Ghost", "Credits", onPress, onBlocked)
	  b.Set("Sell", 120)                      "Sell (coin) 120"
	  b.Set("Sell", 120, "Locked")            greyed out, with the reason; pressing it calls onBlocked("Locked")
	  b.Set("Equip")                          no price
	  b.Button                                the TextButton
	onPress may yield; presses in the meantime are ignored. Leave the currency out for a button that never has a price.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local CurrencyIcon = require(script.Parent.CurrencyIcon)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)

local Theme = Ui.Theme
local P = Ui.P

local ActionButton = {}

export type ActionButton = { Button: TextButton, Set: (verb: string, amount: number?, blocked: string?) -> () }

function ActionButton.new(props: { [string]: any }, kind: string, currency: string?, onPress: () -> (), onBlocked: ((string) -> ())?): ActionButton
	local merged = { Text = "", Sound = "", TextSize = 17 } :: { [string]: any }
	for key, value in props do
		merged[key] = value
	end
	local button = Ui.button(merged, kind)
	local handle = CurrencyIcon.price(button, currency or "Scrap")
	local row = (button :: any).Price :: Frame
	local why = Ui.label({
		Name = "Why", Text = "", TextSize = 13, TextColor3 = P.NeonOrange:Lerp(P.White, 0.35), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 3),
		Size = UDim2.new(1, -8, 0, 15), ZIndex = button.ZIndex, Visible = false, Parent = button,
	})
	local reason: string? = nil
	local busy = false
	button.Activated:Connect(function()
		if busy then
			return
		elseif reason then
			SoundKit.Play("Error")
			if onBlocked then
				onBlocked(reason)
			end
			return
		end
		busy = true
		local ok, problem = pcall(onPress)
		busy = false
		if not ok then
			warn("[ActionButton] " .. button.Name .. ": " .. tostring(problem))
		end
	end)
	return {
		Button = button,
		Set = function(verb: string, amount: number?, blocked: string?)
			reason = blocked
			handle.Set(verb, amount)
			handle.Enable(blocked == nil)
			why.Text = blocked or ""
			why.Visible = blocked ~= nil and blocked ~= ""
			row.Position = if why.Visible then UDim2.new(0.5, 0, 0.5, -8) else UDim2.fromScale(0.5, 0.5)
		end,
	}
end

return ActionButton
