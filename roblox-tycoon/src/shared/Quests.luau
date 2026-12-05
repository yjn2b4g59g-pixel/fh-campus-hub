--!strict
--[[
	Quests
	Vorlagen fuer die taeglichen Aufgaben. Der Server zieht daraus drei Stueck
	und rechnet die Zielwerte am Einkommen des Spielers hoch, damit eine Quest
	auf Rebirth 8 nicht in vier Sekunden erledigt ist.

	`Progress` wird vom Server ueber QuestService.report(player, kind, amount)
	hochgezaehlt.
]]

local Format = require(script.Parent.Format)

export type QuestKind = "collect" | "earn" | "build" | "playtime" | "rebirth"

export type Template = {
	Id: string,
	Kind: QuestKind,
	Title: string,
	-- incomePerSecond -> Zielwert
	target: (number) -> number,
	describe: (number) -> string,
}

export type Quest = {
	Id: string,
	Kind: QuestKind,
	Title: string,
	Description: string,
	Target: number,
	Progress: number,
	Claimed: boolean,
	Reward: number,
}

local Quests = {}

Quests.Templates = {
	{
		Id = "collect_ore",
		Kind = "collect",
		Title = "Fliessband",
		target = function(_incomePerSecond: number)
			return 150
		end,
		describe = function(target: number)
			return string.format("Sammle %d Erze ein", target)
		end,
	},
	{
		Id = "earn_cash",
		Kind = "earn",
		Title = "Umsatz",
		target = function(incomePerSecond: number)
			-- rund 8 Minuten Produktion, mit Untergrenze fuer neue Spieler
			return math.max(2500, math.floor(incomePerSecond * 480))
		end,
		describe = function(target: number)
			return string.format("Verdiene %s", Format.cash(target))
		end,
	},
	{
		Id = "build_three",
		Kind = "build",
		Title = "Bauleitung",
		target = function(_incomePerSecond: number)
			return 3
		end,
		describe = function(target: number)
			return string.format("Kaufe %d Gebaeude", target)
		end,
	},
	{
		Id = "build_one",
		Kind = "build",
		Title = "Ausbau",
		target = function(_incomePerSecond: number)
			return 1
		end,
		describe = function(target: number)
			return string.format("Kaufe %d Gebaeude", target)
		end,
	},
	{
		Id = "playtime_20",
		Kind = "playtime",
		Title = "Schicht",
		target = function(_incomePerSecond: number)
			return 20 * 60
		end,
		describe = function(target: number)
			return string.format("Bleibe %d Minuten am Campus", math.floor(target / 60))
		end,
	},
	{
		Id = "playtime_45",
		Kind = "playtime",
		Title = "Lange Schicht",
		target = function(_incomePerSecond: number)
			return 45 * 60
		end,
		describe = function(target: number)
			return string.format("Bleibe %d Minuten am Campus", math.floor(target / 60))
		end,
	},
	{
		Id = "rebirth_once",
		Kind = "rebirth",
		Title = "Neuanfang",
		target = function(_incomePerSecond: number)
			return 1
		end,
		describe = function(_target: number)
			return "Mache einen Rebirth"
		end,
	},
} :: { Template }

function Quests.build(template: Template, incomePerSecond: number, reward: number): Quest
	local target = template.target(incomePerSecond)

	return {
		Id = template.Id,
		Kind = template.Kind,
		Title = template.Title,
		Description = template.describe(target),
		Target = target,
		Progress = 0,
		Claimed = false,
		Reward = reward,
	}
end

-- Drei verschiedene Quests, deterministisch pro Spieler und Tag: wer neu
-- beitritt sieht dieselbe Auswahl wie vor dem Serverwechsel.
function Quests.roll(seed: number, count: number, incomePerSecond: number, reward: number): { Quest }
	local random = Random.new(seed)
	local pool = table.clone(Quests.Templates)
	local picked: { Quest } = {}

	for _ = 1, math.min(count, #pool) do
		local index = random:NextInteger(1, #pool)
		local template = table.remove(pool, index) :: Template
		table.insert(picked, Quests.build(template, incomePerSecond, reward))
	end

	return picked
end

return Quests
