--!strict
--[[
	Config.Cosmetics
	Owner: Person 4 (Economy and Progression) for how they are earned, Person 3 for looks.

	Emotes, knock-out finishers and victory cutscenes. ONLY FOR SHOW: nothing here may change a fight, a price,
	luck or any stat. The motions are in Shared.Combat.CosmeticAnimations, the effects in Shared.Combat.CutsceneFx.
	Ids are stable save-data identifiers: never rename one.

	  Kind    "Emote" (a dance your character and your robot do in the hub)
	          "KO" (how the robot you knock out goes down)
	          "Victory" (the 5 second cutscene after a fight you win)
	  Source  "Default"      everybody has it
	          "Crate"        from the Credits crates in Craft, Cosmetics
	          "Achievement"  only from the Achievement Book (Config.Achievements)
	          "Pass"         only with that Config.Store pass; never saved, so a refund ends cleanly

	Crates cost Credits, which can't be bought with Robux. They show their exact odds before every opening and
	luck doesn't change them. Robux items are never random: a pass names exactly what it gives.

	  Cosmetics.odds(crateId, owned, onlyNew) -> { { Id, Rarity, Percent } }
	  Cosmetics.ofKind(kind) -> { id }     default first, then by rarity
]]

local Rarities = require(script.Parent.Rarities) :: any

local Cosmetics = {}

Cosmetics.Kinds = { "Emote", "KO", "Victory" }
Cosmetics.KindNames = { Emote = "Emotes", KO = "KO finishers", Victory = "Victory cutscenes" } :: { [string]: string }
-- What is used until the player picks something else.
Cosmetics.Default = { KO = "KO_Classic", Victory = "Win_Champion" } :: { [string]: string }

Cosmetics.WheelSlots = 8 -- emotes on the wheel
Cosmetics.DefaultWheel = { "Emote_Wave", "Emote_Cheer" }
Cosmetics.EmoteCooldown = 1.5 -- seconds between emotes
Cosmetics.EmoteCountSeconds = 10 -- seconds between emotes that count for achievements
Cosmetics.EmoteSeconds = 45 -- a dance ends by itself after this long
Cosmetics.EmoteLeash = 5 -- studs: walking further than this ends it

local function item(kind: string, source: string, rarity: string, name: string, icon: string, description: string, pass: string?)
	return { Kind = kind, Source = source, Rarity = rarity, DisplayName = name, Icon = icon, Description = description, Pass = pass }
end

Cosmetics.List = {
	---------------------------------------------------------------- Emotes
	Emote_Wave = item("Emote", "Default", "Common", "Friendly Wave", "👋", "Say hello. Your robot does too."),
	Emote_Cheer = item("Emote", "Default", "Common", "Fist Pump", "✊", "Yes! Yes! Yes!"),
	Emote_Dab = item("Emote", "Crate", "Uncommon", "The Dab", "😎", "Left. Right. Hold it."),
	Emote_Robot = item("Emote", "Crate", "Uncommon", "Do the Robot", "🤖", "Finally, somebody qualified."),
	Emote_Twist = item("Emote", "Crate", "Uncommon", "The Twist", "🌀", "Knees low, hips loose."),
	Emote_Headbang = item("Emote", "Crate", "Uncommon", "Headbanger", "🎸", "Loose bolts may fly."),
	Emote_Disco = item("Emote", "Crate", "Rare", "Disco Fever", "🕺", "Point at the sky, point at the floor."),
	Emote_WhipNaeNae = item("Emote", "Crate", "Rare", "Whip and Nae Nae", "💪", "Now watch this. And watch this."),
	Emote_Floss = item("Emote", "Crate", "Rare", "The Floss", "🦷", "Recommended by nine in ten mechanics."),
	Emote_RunningMan = item("Emote", "Crate", "Rare", "Running Man", "🏃", "Running very hard, going nowhere."),
	Emote_Macarena = item("Emote", "Crate", "Epic", "Macarena", "💃", "Hands out, hands over, hands on your head."),
	Emote_Griddy = item("Emote", "Crate", "Epic", "The Griddy", "🏈", "Heels, arms, goggles."),
	Emote_AirGuitar = item("Emote", "Crate", "Epic", "Air Guitar", "🎶", "The solo goes on far too long."),
	Emote_Moonwalk = item("Emote", "Crate", "Legendary", "Moonwalk", "🌙", "Forwards, but backwards."),
	Emote_Shadowbox = item("Emote", "Achievement", "Epic", "Shadow Boxing", "🥊", "Winning a fight against nobody."),
	Emote_Bow = item("Emote", "Achievement", "Legendary", "Royal Bow", "🎩", "You may applaud."),
	Emote_Backflip = item("Emote", "Pass", "Exclusive", "Backflip", "🤸", "Clean landing every time.", "DanceFloorPack"),
	Emote_Worm = item("Emote", "Pass", "Exclusive", "The Worm", "🪱", "Several tons of worm.", "DanceFloorPack"),
	Emote_Breakdance = item("Emote", "Pass", "Exclusive", "Windmill", "💿", "The floor is only a suggestion.", "DanceFloorPack"),

	---------------------------------------------------------------- KO finishers
	KO_Classic = item("KO", "Default", "Common", "Classic", "💥", "Down on the canvas."),
	KO_Timber = item("KO", "Crate", "Uncommon", "Timber!", "🌲", "Stiff as a tree, all the way down."),
	KO_FaceFirst = item("KO", "Crate", "Uncommon", "Nap Time", "💤", "Straight on to the visor. Sweet dreams."),
	KO_Corkscrew = item("KO", "Crate", "Rare", "Corkscrew", "🌪️", "Spun around like a loose screw."),
	KO_ShortCircuit = item("KO", "Crate", "Rare", "Short Circuit", "⚡", "Twitch, spark, twitch, off."),
	KO_BlastOff = item("KO", "Crate", "Epic", "Blast Off", "🚀", "Up first. Then very much down."),
	KO_Meltdown = item("KO", "Crate", "Epic", "Meltdown", "🔥", "Overheats and folds into a smoking pile."),
	KO_LastBow = item("KO", "Crate", "Legendary", "Last Bow", "🌹", "To its knees in a rain of petals, then lights out."),
	KO_Confetti = item("KO", "Achievement", "Legendary", "Party Popper", "🎉", "Goes down in a burst of confetti."),
	KO_BlackHole = item("KO", "Pass", "Exclusive", "Black Hole", "🕳️", "Lifted, spun and spat out by a tiny black hole.", "FinisherPack"),
	KO_Meteor = item("KO", "Pass", "Exclusive", "Meteor Strike", "☄️", "Something large falls on them.", "FinisherPack"),
	KO_GoldRush = item("KO", "Pass", "Exclusive", "Gold Rush", "🪙", "Knocked out so hard they pay out.", "FinisherPack"),

	---------------------------------------------------------------- Victory cutscenes
	Win_Champion = item("Victory", "Default", "Common", "Champion", "🏆", "Arms up under the spotlight."),
	Win_FlexShow = item("Victory", "Crate", "Uncommon", "Flex Show", "💪", "A pose for every camera."),
	Win_Fireworks = item("Victory", "Crate", "Rare", "Fireworks Night", "🎆", "The sky joins in."),
	Win_Disco = item("Victory", "Crate", "Rare", "Disco Night", "🕺", "The canvas turns into a dance floor."),
	Win_TitleBelt = item("Victory", "Crate", "Epic", "Title Belt", "🥇", "A golden belt comes down from above."),
	Win_Thunder = item("Victory", "Crate", "Epic", "Thunder Lord", "🌩️", "Lightning strikes on your command."),
	Win_ZeroG = item("Victory", "Crate", "Legendary", "Zero Gravity", "🪐", "So light on its feet it leaves them."),
	Win_Encore = item("Victory", "Achievement", "Legendary", "Encore", "🌹", "Roses, curtains and a bow."),
	Win_Rocket = item("Victory", "Pass", "Exclusive", "Rocket Exit", "🚀", "Jets on, straight up and back for the pose.", "ShowstopperPack"),
	Win_Throne = item("Victory", "Pass", "Exclusive", "Golden Throne", "👑", "A throne rises. Sit. Reign.", "ShowstopperPack"),
	Win_Inferno = item("Victory", "Pass", "Exclusive", "Inferno", "🔥", "Walks out of a ring of fire without looking back.", "ShowstopperPack"),
} :: { [string]: any }

for id, entry in Cosmetics.List do
	entry.Id = id
end

---------------------------------------------------------------- Crates

Cosmetics.Currency = "Credits"
Cosmetics.CrateOrder = { "EmoteCrate", "KnockoutCrate", "SpotlightCrate" }
Cosmetics.Crates = {
	EmoteCrate = { Kind = "Emote", DisplayName = "Dance Crate", Description = "One random emote.", Icon = "💃", Cost = 60, Refund = 25, GuaranteedNew = 3 },
	KnockoutCrate = { Kind = "KO", DisplayName = "Knockout Crate", Description = "One random KO finisher.", Icon = "🥊", Cost = 90, Refund = 40, GuaranteedNew = 3 },
	SpotlightCrate = { Kind = "Victory", DisplayName = "Spotlight Crate", Description = "One random victory cutscene.", Icon = "🎬", Cost = 120, Refund = 50, GuaranteedNew = 3 },
} :: { [string]: any }
-- How likely a rarity is, before rarities the crate has nothing left of are taken out.
Cosmetics.Weights = { Uncommon = 50, Rare = 30, Epic = 15, Legendary = 5 } :: { [string]: number }

function Cosmetics.ofKind(kind: string): { string }
	local ids = {}
	for id, entry in Cosmetics.List do
		if entry.Kind == kind then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		local ra, rb = Rarities.Tiers[Cosmetics.List[a].Rarity].Order, Rarities.Tiers[Cosmetics.List[b].Rarity].Order
		return if ra ~= rb then ra < rb else a < b
	end)
	return ids
end

function Cosmetics.odds(crateId: string, owned: { [string]: boolean }, onlyNew: boolean): { any }
	local crate = Cosmetics.Crates[crateId]
	local groups: { [string]: { string } } = {}
	local order = {}
	for _, id in Cosmetics.ofKind(crate.Kind) do
		local entry = Cosmetics.List[id]
		if entry.Source == "Crate" and not (onlyNew and owned[id]) then
			groups[entry.Rarity] = groups[entry.Rarity] or {}
			table.insert(groups[entry.Rarity], id)
			table.insert(order, id)
		end
	end
	local total = 0
	for rarity in groups do
		total += Cosmetics.Weights[rarity]
	end
	local odds = {}
	for _, id in order do
		local rarity = Cosmetics.List[id].Rarity
		table.insert(odds, { Id = id, Rarity = rarity, Percent = Cosmetics.Weights[rarity] / total / #groups[rarity] * 100 })
	end
	return odds
end

return Cosmetics