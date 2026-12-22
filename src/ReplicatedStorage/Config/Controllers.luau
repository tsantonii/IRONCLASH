--!strict
--[[
	Controllers
	Owner: Person 2 (Combat) for the buffs, Person 4 (Economy and Progression) for prices and chances.
	Core.ControllerService sells, keeps and equips them; RobotService:GetFighter applies the buff.

	The gamepad a player drives their robot with. Each is a one-time unlock from the parts shop's own section, one
	is equipped at a time, and its buff raises every stat of the robot except its weight. Small steps on purpose:
	the best one is only 10 points above the first, about what three part upgrades give, so parts, styles and
	abilities still decide fights. Tournaments and Fair Fight challenges pull robots together afterwards like any other power.

	  Controllers.List[id] = { Name, Rarity, Buff, Price (Credits), Weight (chance in the shop), Look }
	    Look = { Body, Dark, Accent, Accent2 }     colours of its picture (UI/Components/ControllerIcon)
	  Controllers.Order = ids, weakest first
	  Controllers.buff(area) -> number             0 without one; area = the saved `Controllers` area
]]

local rgb = Color3.fromRGB

local Controllers = {}

Controllers.Currency = "Credits"
Controllers.Offers = 3 -- in the shop at a time; new ones with every restock

Controllers.Order = { "ScrapPad", "ArcadeStick", "TwinGrip", "PulsePad", "GoldStandard", "CrimsonCommand", "HaloLink", "StarlightConsole" }

Controllers.List = {
	ScrapPad = { Name = "Scrap Pad", Rarity = "Common", Buff = 0.15, Price = 250, Weight = 34, Look = { Body = rgb(150, 138, 124), Dark = rgb(74, 66, 60), Accent = rgb(214, 128, 66), Accent2 = rgb(200, 200, 196) } },
	ArcadeStick = { Name = "Arcade Pad", Rarity = "Uncommon", Buff = 0.16, Price = 700, Weight = 26, Look = { Body = rgb(52, 120, 84), Dark = rgb(20, 48, 38), Accent = rgb(255, 214, 70), Accent2 = rgb(120, 255, 170) } },
	TwinGrip = { Name = "Twin-Grip", Rarity = "Rare", Buff = 0.17, Price = 1800, Weight = 18, Look = { Body = rgb(44, 92, 176), Dark = rgb(18, 34, 72), Accent = rgb(110, 200, 255), Accent2 = rgb(236, 244, 255) } },
	PulsePad = { Name = "Pulse Pad", Rarity = "Epic", Buff = 0.18, Price = 5000, Weight = 11, Look = { Body = rgb(92, 48, 160), Dark = rgb(34, 18, 66), Accent = rgb(210, 120, 255), Accent2 = rgb(120, 240, 255) } },
	GoldStandard = { Name = "Gold Standard", Rarity = "Legendary", Buff = 0.2, Price = 15000, Weight = 6, Look = { Body = rgb(236, 178, 58), Dark = rgb(110, 70, 18), Accent = rgb(255, 244, 190), Accent2 = rgb(255, 120, 40) } },
	CrimsonCommand = { Name = "Crimson Command", Rarity = "Mythic", Buff = 0.22, Price = 50000, Weight = 3, Look = { Body = rgb(150, 24, 40), Dark = rgb(38, 8, 16), Accent = rgb(255, 86, 86), Accent2 = rgb(255, 210, 120) } },
	HaloLink = { Name = "Halo Link", Rarity = "Divine", Buff = 0.23, Price = 140000, Weight = 1.4, Look = { Body = rgb(250, 246, 232), Dark = rgb(176, 150, 92), Accent = rgb(255, 214, 110), Accent2 = rgb(150, 224, 255) } },
	StarlightConsole = { Name = "Starlight Console", Rarity = "Celestial", Buff = 0.25, Price = 380000, Weight = 0.6, Look = { Body = rgb(28, 30, 78), Dark = rgb(10, 10, 32), Accent = rgb(130, 220, 255), Accent2 = rgb(255, 150, 240) } },
} :: { [string]: { Name: string, Rarity: string, Buff: number, Price: number, Weight: number, Look: { [string]: Color3 } } }

function Controllers.buff(area: any): number
	local id = type(area) == "table" and area.Equipped
	local owned = type(area) == "table" and type(area.Owned) == "table" and area.Owned[id]
	local controller = owned and Controllers.List[id]
	return if controller then controller.Buff else 0
end

return Controllers
