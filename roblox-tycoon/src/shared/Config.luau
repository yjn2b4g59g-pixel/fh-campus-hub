--!strict
--[[
	Config
	Zentrale Balance-Datei. Alles was sich "wie viel" oder "wie oft" anfuehlt,
	steht hier -- nicht in den Services. Zahlen hier aendern, Rest laeuft mit.
]]

export type BuyableKind = "Dropper" | "Conveyor" | "Collector"

export type Buyable = {
	Id: string,
	Name: string,
	Kind: BuyableKind,
	Cost: number,
	Requires: string?,
	-- Dropper
	DropRate: number?,
	OreValue: number?,
	OreColor: Color3?,
	-- Conveyor
	SpeedBonus: number?,
	-- Collector
	ValueMultiplier: number?,
}

local Config = {}

Config.Currency = {
	Name = "Cash",
	Symbol = "$",
	StartingAmount = 0,
}

Config.Plot = {
	Count = 6,
	Size = Vector3.new(96, 1, 96),
	Spacing = 130,
	BaseColor = Color3.fromRGB(58, 62, 70),
	ClaimedColor = Color3.fromRGB(0, 92, 68),
}

Config.Ore = {
	Size = Vector3.new(1.6, 1.6, 1.6),
	Lifetime = 45,          -- Sekunden bis ein verlorenes Erz aufgeraeumt wird
	MaxPerPlot = 60,        -- harte Grenze, schuetzt die Physik-Engine
	ConveyorBaseSpeed = 14,
}

--[[ Der Kaufpfad. Streng linear: jedes Pad braucht das vorherige.
     Das haelt die Progression lesbar und macht "was mache ich als naechstes"
     immer eindeutig. ]]
Config.Buyables = {
	{
		Id = "dropper_1", Name = "Kaffeewagen", Kind = "Dropper",
		Cost = 0, Requires = nil,
		DropRate = 2.0, OreValue = 5, OreColor = Color3.fromRGB(140, 94, 60),
	},
	{
		Id = "conveyor_1", Name = "Band-Tuning I", Kind = "Conveyor",
		Cost = 250, Requires = "dropper_1",
		SpeedBonus = 8,
	},
	{
		Id = "dropper_2", Name = "Snackautomat", Kind = "Dropper",
		Cost = 1200, Requires = "conveyor_1",
		DropRate = 1.9, OreValue = 18, OreColor = Color3.fromRGB(220, 88, 72),
	},
	{
		Id = "collector_1", Name = "Kasse II", Kind = "Collector",
		Cost = 4000, Requires = "dropper_2",
		ValueMultiplier = 1.25,
	},
	{
		Id = "dropper_3", Name = "Copyshop", Kind = "Dropper",
		Cost = 12000, Requires = "collector_1",
		DropRate = 1.8, OreValue = 65, OreColor = Color3.fromRGB(236, 224, 200),
	},
	{
		Id = "dropper_4", Name = "Mensa", Kind = "Dropper",
		Cost = 55000, Requires = "dropper_3",
		DropRate = 1.7, OreValue = 240, OreColor = Color3.fromRGB(255, 176, 46),
	},
	{
		Id = "conveyor_2", Name = "Band-Tuning II", Kind = "Conveyor",
		Cost = 140000, Requires = "dropper_4",
		SpeedBonus = 10,
	},
	{
		Id = "collector_2", Name = "Kasse III", Kind = "Collector",
		Cost = 400000, Requires = "conveyor_2",
		ValueMultiplier = 1.35,
	},
	{
		Id = "dropper_5", Name = "Bibliothek", Kind = "Dropper",
		Cost = 900000, Requires = "collector_2",
		DropRate = 1.6, OreValue = 900, OreColor = Color3.fromRGB(96, 148, 220),
	},
	{
		Id = "dropper_6", Name = "Laborfluegel", Kind = "Dropper",
		Cost = 3500000, Requires = "dropper_5",
		DropRate = 1.5, OreValue = 3400, OreColor = Color3.fromRGB(120, 232, 176),
	},
	{
		Id = "collector_3", Name = "Kasse IV", Kind = "Collector",
		Cost = 9000000, Requires = "dropper_6",
		ValueMultiplier = 1.5,
	},
	{
		Id = "dropper_7", Name = "Hoersaalzentrum", Kind = "Dropper",
		Cost = 24000000, Requires = "collector_3",
		DropRate = 1.4, OreValue = 13000, OreColor = Color3.fromRGB(186, 128, 246),
	},
	{
		Id = "dropper_8", Name = "Forschungscampus", Kind = "Dropper",
		Cost = 90000000, Requires = "dropper_7",
		DropRate = 1.3, OreValue = 50000, OreColor = Color3.fromRGB(255, 233, 120),
	},
} :: { Buyable }

Config.Rebirth = {
	BaseCost = 150000000,
	CostScale = 6,               -- Kosten fuer Rebirth n = BaseCost * CostScale^n
	MultiplierPerRebirth = 0.25, -- +25 % Einkommen, additiv
	MaxRebirths = 30,
}

--[[ Retention-Schleifen.
     Alle Zeitwerte in Sekunden, alle Multiplikatoren sind Faktoren.
     Bewusst an einer Stelle gebuendelt, damit man sie auch wieder
     entschaerfen kann ohne durch die Services zu suchen. ]]
Config.Retention = {
	Offline = {
		Enabled = true,
		Efficiency = 0.4,   -- 40 % des Online-Einkommens
		MaxSeconds = 2 * 60 * 60,
		MinSeconds = 60,    -- unter einer Minute kein Popup
	},

	DailyStreak = {
		Enabled = true,
		ResetAfterSeconds = 48 * 60 * 60,  -- 2 Tage Pause -> Streak faellt auf 1
		-- Belohnung = Einkommen/s * SecondsOfIncome * Multiplier[Tag]
		SecondsOfIncome = 420,
		Multipliers = { 1.0, 1.4, 1.8, 2.3, 2.9, 3.6, 5.0 },
		BoostFromDay = 3,
		BoostMultiplier = 2,
		BoostSeconds = 30 * 60,
		MinimumReward = 500,
	},

	Playtime = {
		Enabled = true,
		-- Session-Belohnungen. Beim Verlassen zurueckgesetzt.
		Rewards = {
			{ Minutes = 5,  SecondsOfIncome = 120,  Label = "5 Minuten" },
			{ Minutes = 15, SecondsOfIncome = 300,  Label = "15 Minuten" },
			{ Minutes = 30, SecondsOfIncome = 720,  Label = "30 Minuten" },
			{ Minutes = 60, SecondsOfIncome = 1800, Label = "1 Stunde" },
		},
		MinimumReward = 250,
	},

	RushHour = {
		Enabled = true,
		IntervalSeconds = 15 * 60,
		DurationSeconds = 120,
		Multiplier = 3,
	},

	Quests = {
		Enabled = true,
		RerollAfterSeconds = 24 * 60 * 60,
		Count = 3,
		SecondsOfIncomeReward = 600,
		MinimumReward = 750,
	},
}

Config.Data = {
	StoreName = "CampusTycoon_v1",
	AutosaveSeconds = 90,
	MaxRetries = 4,
	LeaderboardStore = "CampusTycoon_Networth_v1",
	LeaderboardSize = 25,
	LeaderboardRefreshSeconds = 120,
}

-- Kaufpfad als Map, damit Services nicht jedes Mal suchen muessen.
local byId: { [string]: Buyable } = {}
for _, buyable in Config.Buyables do
	byId[buyable.Id] = buyable
end

function Config.getBuyable(id: string): Buyable?
	return byId[id]
end

function Config.rebirthCost(currentRebirths: number): number
	return math.floor(Config.Rebirth.BaseCost * Config.Rebirth.CostScale ^ currentRebirths)
end

return Config
