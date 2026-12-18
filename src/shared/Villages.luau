-- Village reputation, barter trades and bulk orders.
--
-- Every island village has a level (1-5) per player, earned with village XP:
--   * selling crates to the island's trader (XP = price / 5)
--   * trading with the Village Elder (each trade has its own XP)
--   * completing bulk orders: sell N crates of one good in a single visit
-- Higher levels unlock more trades, pay more per crate, ask for bigger
-- orders (which need bigger ships) and raise the player's max stamina.
-- Trades take materials the player gathered and give village-only materials.

local Villages = {}

Villages.LEVELS = { 0, 100, 350, 900, 2000 } -- XP needed for each level
Villages.MAX_LEVEL = #Villages.LEVELS
Villages.SELL_BONUS_PER_LEVEL = 0.05 -- +5% crate price per level above 1
Villages.STAMINA_PER_LEVEL = 10 -- max stamina per village level gained (all villages)
Villages.MAX_STAMINA_BONUS = 120

-- Bulk orders: crates of one wanted good, all sold during a single visit
Villages.ORDER_SIZES = { 2, 4, 8, 12, 16 }
Villages.ORDER_XP_PER_CRATE = 25
Villages.ORDER_GOLD_FACTOR = 0.75 -- bonus gold = base price x crates x this

export type Trade = { Level: number, Give: { [string]: number }, Gold: number?, Get: { [string]: number }, XP: number }

local STEW = { Level = 1, Give = { Fiber = 3, Wood = 2 }, Gold = 5, Get = { HeartyStew = 1 }, XP = 8 }

Villages.Trades = {
	PortHaven = {
		STEW,
		{ Level = 2, Give = { Wood = 6, Fiber = 4 }, Gold = 20, Get = { Pitch = 1 }, XP = 12 },
		{ Level = 3, Give = { Wood = 10, Fiber = 6 }, Get = { Pitch = 3 }, XP = 20 },
		{ Level = 4, Give = { Cloth = 6 }, Gold = 80, Get = { Canvas = 1 }, XP = 15 },
		{ Level = 5, Give = { IronIngot = 4 }, Gold = 120, Get = { SteelIngot = 1 }, XP = 20 },
	},
	PalmCove = {
		{ Level = 1, Give = { Wood = 8 }, Get = { Fiber = 6 }, XP = 6 },
		{ Level = 1, Give = { Fiber = 2 }, Gold = 10, Get = { HeartyStew = 1 }, XP = 6 },
		{ Level = 2, Give = { Cloth = 4, Rope = 2 }, Gold = 20, Get = { Canvas = 1 }, XP = 12 },
		{ Level = 3, Give = { Cloth = 6, Rope = 2 }, Get = { Canvas = 3 }, XP = 20 },
		{ Level = 4, Give = { Wood = 6 }, Gold = 10, Get = { Pitch = 2 }, XP = 12 },
	},
	Ironrock = {
		{ Level = 1, Give = { Wood = 10 }, Get = { IronOre = 4 }, XP = 6 },
		{ Level = 2, Give = { IronOre = 5, Wood = 2 }, Get = { IronIngot = 3 }, XP = 10 },
		{ Level = 3, Give = { IronIngot = 3, Wood = 4 }, Gold = 40, Get = { SteelIngot = 1 }, XP = 15 },
		{ Level = 4, Give = { IronIngot = 5, Wood = 4 }, Get = { SteelIngot = 2 }, XP = 25 },
		{ Level = 5, Give = { IronIngot = 3 }, Get = { SteelIngot = 1 }, XP = 15 },
	},
	SpiceAtoll = {
		STEW,
		{ Level = 1, Give = { IronIngot = 2 }, Gold = 40, Get = { BrassFittings = 1 }, XP = 10 },
		{ Level = 3, Give = { IronIngot = 3 }, Get = { BrassFittings = 2 }, XP = 18 },
		{ Level = 4, Give = { Fiber = 12 }, Get = { Canvas = 1 }, XP = 12 },
	},
	Frostpeak = {
		{ Level = 1, Give = { Fiber = 2, Wood = 2 }, Get = { HeartyStew = 2 }, XP = 6 },
		{ Level = 2, Give = { Wood = 4 }, Get = { Pitch = 1 }, XP = 10 },
		{ Level = 3, Give = { IronOre = 6, Wood = 6 }, Gold = 30, Get = { SteelIngot = 1 }, XP = 15 },
	},
	CinderIsle = {
		{ Level = 1, Give = { IronIngot = 2 }, Gold = 20, Get = { BrassFittings = 1 }, XP = 10 },
		{ Level = 3, Give = { SteelIngot = 2, BrassFittings = 2 }, Gold = 60, Get = { EngineParts = 1 }, XP = 25 },
		{ Level = 4, Give = { SteelIngot = 2, BrassFittings = 1 }, Get = { EngineParts = 1 }, XP = 25 },
	},
	PearlReach = {
		STEW,
		{ Level = 2, Give = { IronIngot = 3 }, Gold = 20, Get = { SteelIngot = 1 }, XP = 15 },
		{ Level = 3, Give = { SteelIngot = 1, BrassFittings = 2 }, Gold = 40, Get = { EngineParts = 1 }, XP = 25 },
	},
}

function Villages.LevelFor(xp: number): number
	local level = 1
	for i, need in Villages.LEVELS do
		if xp >= need then
			level = i
		end
	end
	return level
end

-- XP still needed for the next level (nil at max)
function Villages.NextLevelXP(xp: number): number?
	local level = Villages.LevelFor(xp)
	return Villages.LEVELS[level + 1]
end

function Villages.OrderSize(level: number): number
	return Villages.ORDER_SIZES[math.clamp(level, 1, Villages.MAX_LEVEL)]
end

-- Total levels gained across all villages -> bonus max stamina
function Villages.StaminaBonus(villageXP: { [string]: number }): number
	local gained = 0
	for _, xp in villageXP do
		gained += Villages.LevelFor(xp) - 1
	end
	return math.min(Villages.MAX_STAMINA_BONUS, gained * Villages.STAMINA_PER_LEVEL)
end

return Villages
