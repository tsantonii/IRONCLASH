--!strict
-- BattleEngine
-- Owner: Person 2 (Combat). Server-only, pure logic.
--
-- Simulates a whole fight at once, deterministically: the same fighters, options and seed always give
-- the same result. Clients never run it; they get the event log and play it back
-- (ReplicatedStorage.Shared.Combat.MatchPlayback).
--
--   BattleEngine.Simulate(fighterA, fighterB, options) -> BattleResult   (errors on invalid input)
--     fighter = { Name, Stats = CombatStats (RobotAssembler), Style, Abilities = { id }, Passive = id?, Mechanics = { id }? }
--     options = { Seed: integer, MaxDuration: number?, World: { CritChanceBonus?, CombatThemeBoost? }?,
--                 Boosts: { { T, Side, Kind } }? }   timing circles a player hit (CombatConfig.Circles)
-- The same fight with an extra boost is identical up to that boost's T, so a running fight can be worked out again.
--
-- It steps at CombatConfig.Battle.TickRate (20/s), so a 30 s fight is at most 600 cheap steps.
-- Nothing here runs per frame and nothing yields.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local Abilities = require(script.Parent.Abilities)
local Mechanics = require(script.Parent.Mechanics)
local Passives = require(script.Parent.Passives)

local F = CombatConfig.Formulas
local BATTLE = CombatConfig.Battle

export type Side = "A" | "B"

local BattleEngine = {}

local STAT_KEYS = {
	"MaxHealth", "Damage", "AttackInterval", "ArmorReduction", "Resistance", "HitBonus", "Evasion",
	"CritChance", "CritMultiplier", "MaxEnergy", "EnergyRegen", "CostMultiplier", "CooldownMultiplier",
	"StaggerResist", "Weight",
}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function round2(n: number): number
	return math.floor(n * 100 + 0.5) / 100
end

local function validateFighter(f: any, label: string)
	assert(type(f) == "table" and type(f.Stats) == "table", label .. ": fighter needs Stats")
	for _, key in STAT_KEYS do
		assert(finite(f.Stats[key]), label .. ": invalid stat " .. key)
	end
	assert(f.Stats.MaxHealth > 0 and f.Stats.Damage >= 0 and f.Stats.AttackInterval > 0, label .. ": invalid core stats")
	assert(CombatConfig.Styles[f.Style], label .. ": unknown style " .. tostring(f.Style))
	local abilities = f.Abilities or {}
	assert(type(abilities) == "table" and #abilities <= CombatConfig.MaxEquippedAbilities, label .. ": too many abilities")
	local seen = {}
	for _, id in abilities do
		assert(Abilities.Exists(id) and not seen[id], label .. ": bad ability " .. tostring(id))
		seen[id] = true
	end
	assert(f.Passive == nil or Passives.Exists(f.Passive), label .. ": bad passive " .. tostring(f.Passive))
	for _, id in f.Mechanics or {} do
		assert(Mechanics.Exists(id), label .. ": bad mechanic " .. tostring(id))
	end
end

-- Fighter state during a fight.
local Fighter = {}
Fighter.__index = Fighter

function Fighter.HasBuff(self: any, id: string): boolean
	return self.Buffs[id] ~= nil
end

-- Product (keys ending "Mult") or sum (keys ending "Add") of a modifier across active buffs.
function Fighter.Mod(self: any, key: string): number
	local isAdd = string.sub(key, -3) == "Add"
	local value = if isAdd then 0 else 1
	for _, buff in self.Buffs do
		local v = buff.Mods[key]
		if v then
			value = if isAdd then value + v else value * v
		end
	end
	return value
end

local Battle = {}
Battle.__index = Battle

function Battle.Record(self: any, event: any)
	event.T = round2(self.Now)
	event.Health = { A = round2(self.F.A.Health), B = round2(self.F.B.Health) }
	event.Energy = { A = math.floor(self.F.A.Energy + 0.5), B = math.floor(self.F.B.Energy + 0.5) }
	table.insert(self.Events, event)
end

function Battle.RecordMechanic(self: any, f: any, id: string, phase: string)
	self:Record({ Type = "Mechanic", Actor = f.Side, Mechanic = id, Phase = phase })
end

function Battle.AddBuff(self: any, f: any, id: string, duration: number, mods: any)
	f.Buffs[id] = { Until = self.Now + duration, Mods = mods }
end

function Battle.RemoveBuff(_self: any, f: any, id: string)
	f.Buffs[id] = nil
end

function Battle.Heal(_self: any, f: any, amount: number)
	f.Health = math.min(f.Stats.MaxHealth, f.Health + amount)
end

function Battle.AddBurn(self: any, target: any, source: any, total: number, seconds: number, ability: string)
	local pulses = math.max(1, math.floor(seconds / 0.5))
	table.insert(target.Burns, { Next = self.Now + 0.5, Left = pulses, PerPulse = total / pulses, Source = source.Side, Ability = ability })
end

-- True if one of f's abilities comes off cooldown within `within` seconds.
function Battle.AbilityReadySoon(self: any, f: any, within: number): boolean
	for _, id in f.Abilities do
		if (f.Cooldowns[id] or 0) <= self.Now + within and not (Abilities.Get(id).OncePerBattle and f.Used[id]) then
			return true
		end
	end
	return false
end

local function healthFraction(f: any): number
	return f.Health / f.Stats.MaxHealth
end

local function berserk(f: any): (number, number)
	local style = f.Style
	if not style.LowHealthDamage then
		return 1, 1
	end
	local missing = 1 - healthFraction(f)
	return 1 + style.LowHealthDamage * missing, 1 - style.LowHealthSpeed * missing
end

local function interval(f: any): number
	local _, speed = berserk(f)
	return math.max(0.3, f.Stats.AttackInterval * (f.Style.IntervalMult or 1) * f:Mod("IntervalMult") * speed)
end

local function applyDamage(self: any, target: any, amount: number)
	target.Health = math.max(0, target.Health - amount)
	if target.Health <= 0 and not self.KO then
		self.KO = target.Side
	end
end

-- Damage from a passive (sparks back at an attacker, a chained jolt): no roll, never triggers anything else.
function Battle.Jolt(self: any, from: any, to: any, amount: number, passive: string)
	if self.KO or from.Health <= 0 or amount <= 0 then
		return
	end
	local damage = round2(math.max(F.MinDamage, amount))
	applyDamage(self, to, damage)
	from.Totals.Damage += damage
	self:Record({ Type = "Burn", Actor = from.Side, Target = to.Side, Damage = damage, Ability = passive })
end

-- Runs one of a fighter's passive hooks, if it has it.
function Battle._passive(self: any, f: any, enemy: any, hook: string, damage: number?)
	local passive = Passives.Get(f.Passive)
	if passive and passive[hook] and not self.KO then
		passive[hook](self, f, enemy, CombatConfig.Passives[f.Passive], damage)
	end
end

--[[
	Resolves one strike from attacker to defender and records it. Options:
	  Kind ("Normal", "Combo", "Counter", "Titan", "Inferno"), DamageMult, HitBonus, AlwaysStagger,
	  AlwaysCrit, Unavoidable (can't miss or be dodged), Unblockable, AbilityDamage (Resistance instead of Armor),
	  Theme (world theme boost), Ability (id, for the log), Heavy (presentation hint)
	Returns { Result = "Hit" | "Miss" | "Dodge" | "Block", Damage }.
]]
function Battle.Strike(self: any, att: any, def: any, o: any): any
	o = o or {}
	local rng = self.Rng
	local sa, sd = att.Style, def.Style
	local evasion = def.Stats.Evasion + (sd.EvasionBonus or 0) + def:Mod("EvasionAdd")
	local hitChance = math.clamp(
		F.BaseHitChance + att.Stats.HitBonus + (sa.HitBonus or 0) + (o.HitBonus or 0) + att:Mod("HitAdd") - evasion,
		F.MinHitChance,
		F.MaxHitChance
	)
	local result = "Hit"
	if not o.Unavoidable and rng:NextNumber() >= hitChance then
		-- Split misses into dodges (the defender's evasion) and plain misses.
		result = if rng:NextNumber() < evasion / math.max(1 - hitChance, 1e-6) then "Dodge" else "Miss"
	elseif not o.Unblockable and rng:NextNumber() < (sd.BlockChance or 0) + def:Mod("BlockAdd") then
		result = "Block"
	end

	local damage, crit, stagger = 0, false, false
	if result == "Hit" or result == "Block" then
		local critChance = att.Stats.CritChance + (sa.CritBonus or 0) + att:Mod("CritAdd") + self.WorldCrit
		crit = rng:NextNumber() < critChance or o.AlwaysCrit == true
		local berserkDamage = berserk(att)
		damage = att.Stats.Damage * (sa.DamageMult or 1) * att:Mod("DamageMult") * berserkDamage * (o.DamageMult or 1)
		damage *= 1 + rng:NextNumber(-F.DamageVariance, F.DamageVariance)
		if crit then
			damage *= att.Stats.CritMultiplier + att:Mod("CritMultAdd")
		end
		if o.AbilityDamage then
			damage *= (1 - def.Stats.Resistance) * (self.ThemeBoost[o.Theme or ""] or 1)
		else
			damage *= 1 - def.Stats.ArmorReduction
		end
		damage *= (sd.IncomingMult or 1) * def:Mod("IncomingMult")
		if result == "Block" then
			damage *= 1 - (sd.BlockReduction or 0)
		end
		damage = round2(math.max(F.MinDamage, damage))
		applyDamage(self, def, damage)
		if result == "Hit" and def.Health > 0 then
			local chance = (F.BaseStaggerChance + (sa.StaggerBonus or 0) + (if o.AlwaysStagger then 1 else 0)) * (1 - def.Stats.StaggerResist)
			if o.AlwaysStagger or rng:NextNumber() < chance then
				stagger = true
				def.NextAttack += F.StaggerDelay
			end
		end
	end

	local t = att.Totals
	if result == "Hit" then t.Hits += 1 elseif result == "Block" then def.Totals.Blocks += 1 elseif result == "Dodge" then def.Totals.Dodges += 1 else t.Misses += 1 end
	if crit then t.Crits += 1 end
	t.Damage += damage

	self:Record({
		Type = "Attack", Actor = att.Side, Target = def.Side, Kind = o.Kind or "Normal",
		Result = result, Damage = damage, Crit = crit, Stagger = stagger,
		Heavy = o.Heavy or sa.Heavy or nil, Ability = o.Ability,
	})

	if damage > 0 then
		self:_passive(att, def, "OnLanded", damage)
		self:_passive(def, att, "OnHurt", damage)
	end
	if (result == "Dodge" or result == "Block") and def.Health > 0 and att.Health > 0 and not self.KO then
		self:_defended(def, att, result)
	end
	return { Result = result, Damage = damage }
end

-- After a successful defence: the style's counter chance, then reactive abilities.
function Battle._defended(self: any, def: any, att: any, how: string)
	local style = def.Style
	local chance = if how == "Dodge" then style.CounterOnDodge else style.CounterOnBlock
	if chance and self.Rng:NextNumber() < chance then
		self:Strike(def, att, { Kind = "Counter", DamageMult = style.CounterDamage, Unavoidable = true })
	end
	if self.KO then
		return
	end
	for _, id in def.Abilities do
		local ability = Abilities.Get(id)
		if ability.Reactive and self:_canUse(def, id) then
			self:_use(def, att, id, ability)
			break
		end
	end
end

function Battle._canUse(self: any, f: any, id: string): boolean
	local cfg = CombatConfig.Abilities[id]
	local ability = Abilities.Get(id)
	if self.Now < f.DisabledUntil or self.Now < (f.Cooldowns[id] or 0) then
		return false
	end
	if ability.OncePerBattle and f.Used[id] then
		return false
	end
	return f.Energy >= cfg.EnergyCost * f.Stats.CostMultiplier
end

function Battle._use(self: any, f: any, enemy: any, id: string, ability: any)
	local cfg = CombatConfig.Abilities[id]
	f.Energy -= cfg.EnergyCost * f.Stats.CostMultiplier
	f.Cooldowns[id] = self.Now + cfg.Cooldown * f.Stats.CooldownMultiplier
	f.Used[id] = true
	f.Totals.Abilities += 1
	self:Record({ Type = "Ability", Actor = f.Side, Target = enemy.Side, Ability = id })
	if ability.Reactive then
		ability.OnDefended(self, f, enemy, cfg)
	else
		ability.Activate(self, f, enemy, cfg)
	end
	self:_passive(f, enemy, "OnAbility")
end

function Battle._step(self: any, f: any, enemy: any)
	local dt = self.Dt
	if self.Now < f.HasteUntil then -- a speed circle: the punch clock runs faster
		f.NextAttack -= dt * (CombatConfig.Circles.Kinds.Speed.SpeedMult - 1)
	end
	-- energy and buffs
	f.Energy = math.min(f.Stats.MaxEnergy, f.Energy + f.Stats.EnergyRegen * f:Mod("RegenMult") * dt)
	for id, buff in f.Buffs do
		if buff.Until <= self.Now then
			f.Buffs[id] = nil
		end
	end
	-- burns on this fighter
	for i = #f.Burns, 1, -1 do
		local burn = f.Burns[i]
		if self.Now >= burn.Next then
			burn.Next += 0.5
			burn.Left -= 1
			local damage = round2(math.max(F.MinDamage, burn.PerPulse))
			applyDamage(self, f, damage)
			self.F[burn.Source].Totals.Damage += damage
			self:Record({ Type = "Burn", Actor = burn.Source, Target = f.Side, Damage = damage, Ability = burn.Ability })
			if burn.Left <= 0 then
				table.remove(f.Burns, i)
			end
			if self.KO then
				return
			end
		end
	end
	-- mechanics
	for _, id in f.Mechanics do
		local m = Mechanics.Get(id)
		if m.Tick then
			m.Tick(self, f, CombatConfig.Mechanics[id])
		end
	end
	self:_passive(f, enemy, "Tick")
	-- one active ability per step
	if self.Now >= CombatConfig.AbilityInitialDelay then
		for _, id in f.Abilities do
			local ability = Abilities.Get(id)
			if not ability.Reactive and self:_canUse(f, id) and ability.Check(self, f, enemy, CombatConfig.Abilities[id]) then
				self:_use(f, enemy, id, ability)
				break
			end
		end
	end
	if self.KO then
		return
	end
	-- punch
	if self.Now >= f.NextAttack then
		local pending = f.Pending
		f.Pending = nil
		local hit = self:Strike(f, enemy, pending or { Kind = "Normal" })
		local style = f.Style
		if not self.KO and hit.Result == "Hit" and pending == nil and style.ComboChance and self.Rng:NextNumber() < style.ComboChance then
			self:Strike(f, enemy, { Kind = "Combo", DamageMult = style.ComboDamage })
		end
		f.NextAttack = math.max(f.NextAttack, self.Now) + interval(f)
	end
end

-- A timing circle a player hit starts to work.
function Battle._boost(self: any, boost: any)
	local f = self.F[boost.Side]
	local cfg = CombatConfig.Circles.Kinds[boost.Kind]
	if cfg.Energy then
		f.Energy = math.min(f.Stats.MaxEnergy, f.Energy + cfg.Energy)
	end
	if cfg.SpeedMult then
		f.HasteUntil = math.max(f.HasteUntil, self.Now + cfg.Seconds)
	end
	self:Record({ Type = "Boost", Actor = boost.Side, Kind = boost.Kind })
end

function BattleEngine.Simulate(fighterA: any, fighterB: any, options: any): any
	validateFighter(fighterA, "A")
	validateFighter(fighterB, "B")
	assert(type(options) == "table" and type(options.Seed) == "number" and options.Seed % 1 == 0, "Simulate needs an integer options.Seed")
	local maxDuration = options.MaxDuration or BATTLE.MaxDuration.Standard
	assert(finite(maxDuration) and maxDuration > 0 and maxDuration <= 300, "invalid MaxDuration")

	local world = options.World or {}
	local themeBoost = {}
	for theme, value in (world.CombatThemeBoost or {}) do
		if type(theme) == "string" and finite(value) then
			themeBoost[theme] = math.clamp(value, 0.5, 5)
		end
	end

	local boosts = {}
	for _, boost in options.Boosts or {} do
		assert(finite(boost.T) and (boost.Side == "A" or boost.Side == "B") and CombatConfig.Circles.Kinds[boost.Kind], "invalid boost")
		table.insert(boosts, boost)
	end
	table.sort(boosts, function(a, b)
		if a.T ~= b.T then
			return a.T < b.T
		end
		return a.Side .. a.Kind < b.Side .. b.Kind
	end)
	local nextBoost = 1

	local rng = Random.new(options.Seed)
	local self = setmetatable({
		Rng = rng,
		Now = 0,
		Dt = 1 / BATTLE.TickRate,
		Events = {},
		KO = nil,
		WorldCrit = if finite(world.CritChanceBonus) then math.clamp(world.CritChanceBonus, 0, 0.25) else 0,
		ThemeBoost = themeBoost,
		F = {},
	}, Battle)

	for side, input in { A = fighterA, B = fighterB } do
		local stats = table.clone(input.Stats)
		self.F[side] = setmetatable({
			Side = side,
			Name = input.Name,
			Stats = stats,
			Style = CombatConfig.Styles[input.Style],
			StyleId = input.Style,
			Abilities = table.clone(input.Abilities or {}),
			Passive = input.Passive,
			Mechanics = table.clone(input.Mechanics or {}),
			Health = stats.MaxHealth,
			Energy = stats.MaxEnergy * F.StartEnergyFraction,
			NextAttack = 0,
			Cooldowns = {},
			Buffs = {},
			Burns = {},
			Used = {},
			DisabledUntil = 0,
			HasteUntil = 0,
			Pending = nil,
			Totals = { Damage = 0, Hits = 0, Misses = 0, Crits = 0, Dodges = 0, Blocks = 0, Abilities = 0 },
		}, Fighter)
	end
	for _, side in { "A", "B" } do
		local f = self.F[side]
		f.NextAttack = interval(f) * rng:NextNumber(BATTLE.StartDelay[1], BATTLE.StartDelay[2])
		for _, id in f.Mechanics do
			local m = Mechanics.Get(id)
			if m.Init then
				m.Init(self, f, CombatConfig.Mechanics[id])
			end
		end
	end

	local A, B = self.F.A, self.F.B
	self:_passive(A, B, "Init")
	self:_passive(B, A, "Init")
	local steps = math.ceil(maxDuration * BATTLE.TickRate)
	for step = 1, steps do
		self.Now = step * self.Dt
		while boosts[nextBoost] and boosts[nextBoost].T <= self.Now + 1e-6 do
			self:_boost(boosts[nextBoost])
			nextBoost += 1
		end
		-- Random order each step so neither side always acts first.
		local first, second = A, B
		if rng:NextNumber() < 0.5 then
			first, second = B, A
		end
		self:_step(first, second)
		if not self.KO then
			self:_step(second, first)
		end
		if self.KO then
			break
		end
	end

	local winner, reason
	if self.KO then
		winner = if self.KO == "A" then "B" else "A"
		reason = "KO"
		self:Record({ Type = "KO", Actor = winner, Target = self.KO })
	else
		local fa, fb = healthFraction(A), healthFraction(B)
		if math.abs(fa - fb) > BATTLE.DrawMargin then
			winner = if fa > fb then "A" else "B"
			reason = "Decision"
		elseif math.abs(A.Totals.Damage - B.Totals.Damage) > 0.01 then
			winner = if A.Totals.Damage > B.Totals.Damage then "A" else "B"
			reason = "Decision"
		else
			winner = "Draw"
			reason = "Draw"
		end
	end

	return {
		Winner = winner,
		EndReason = reason,
		Duration = round2(self.Now),
		Seed = options.Seed,
		Events = self.Events,
		StartHealth = { A = round2(A.Stats.MaxHealth), B = round2(B.Stats.MaxHealth) },
		FinalHealth = { A = round2(A.Health), B = round2(B.Health) },
		MaxEnergy = { A = math.floor(A.Stats.MaxEnergy + 0.5), B = math.floor(B.Stats.MaxEnergy + 0.5) },
		Totals = { A = A.Totals, B = B.Totals },
	}
end

return BattleEngine
