--!strict
--[[
	Passes
	Wer besitzt welchen Gamepass. Bewusst ein eigenes Modul ohne jede
	Abhaengigkeit zur Wirtschaft: EconomyService braucht die Multiplikatoren,
	MonetizationService braucht EconomyService -- laegen beide zusammen, waere
	das ein Ring aus requires.

	UserOwnsGamePassAsync ist ein Web-Call, deshalb wird pro Session einmal
	abgefragt und danach nur noch beim Kauf aktualisiert.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Notify = require(script.Parent.Notify)

local Passes = {}

local owned: { [Player]: { [string]: boolean } } = {}
local changedListeners: { (Player) -> () } = {}

function Passes.onChanged(callback: (Player) -> ())
	table.insert(changedListeners, callback)
end

local function announce(player: Player)
	for _, callback in changedListeners do
		task.spawn(callback, player)
	end
end

function Passes.owns(player: Player, key: string): boolean
	local list = owned[player]
	return list ~= nil and list[key] == true
end

function Passes.list(player: Player): { [string]: boolean }
	return table.clone(owned[player] or {})
end

-- Dauerhafter Multiplikator aus allen besessenen Paessen.
function Passes.incomeMultiplier(player: Player): number
	if not Config.Monetization.Enabled then
		return 1
	end

	local multiplier = 1
	for _, pass in Config.Monetization.GamePasses do
		if pass.IncomeMultiplier and Passes.owns(player, pass.Key) then
			multiplier *= pass.IncomeMultiplier
		end
	end

	return multiplier
end

-- Offline-Regeln: der beste besessene Pass gewinnt, nie schlechter als
-- die Grundeinstellung.
function Passes.offlineSettings(player: Player): (number, number)
	local base = Config.Retention.Offline
	local efficiency = base.Efficiency
	local maxSeconds = base.MaxSeconds

	if not Config.Monetization.Enabled then
		return efficiency, maxSeconds
	end

	for _, pass in Config.Monetization.GamePasses do
		if not Passes.owns(player, pass.Key) then
			continue
		end
		if pass.OfflineEfficiency then
			efficiency = math.max(efficiency, pass.OfflineEfficiency)
		end
		if pass.OfflineMaxSeconds then
			maxSeconds = math.max(maxSeconds, pass.OfflineMaxSeconds)
		end
	end

	return efficiency, maxSeconds
end

local function refresh(player: Player)
	local list = owned[player]
	if not list then
		list = {}
		owned[player] = list
	end

	for _, pass in Config.activeGamePasses() do
		local ok, result = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
		end)

		if ok then
			list[pass.Key] = result == true
		else
			-- Bei einem Fehler nichts annehmen: lieber der letzte bekannte
			-- Stand als faelschlich "besitzt nicht".
			warn(string.format("[Passes] Konnte %s fuer %s nicht pruefen", pass.Key, player.Name))
		end
	end

	announce(player)
end

Passes.refresh = refresh

function Passes.start()
	if not Config.Monetization.Enabled then
		return
	end

	for _, player in Players:GetPlayers() do
		task.spawn(refresh, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(refresh, player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)

	-- Sofort freischalten statt auf die naechste Session zu warten.
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
		if not wasPurchased then
			return
		end

		local pass = Config.gamePassByAssetId(gamePassId)
		if not pass then
			return
		end

		local list = owned[player]
		if not list then
			list = {}
			owned[player] = list
		end

		list[pass.Key] = true
		announce(player)
		Notify.send(player, string.format("%s freigeschaltet: %s", pass.Name, pass.Description), "good")
	end)
end

return Passes
