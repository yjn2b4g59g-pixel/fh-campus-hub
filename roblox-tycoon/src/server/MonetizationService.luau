--!strict
--[[
	MonetizationService
	Developer Products (Verbrauch) und die Freischaltung der Gamepasses.

	Der heikle Teil ist ProcessReceipt. Roblox stellt einen Kauf so lange
	erneut zu, bis er mit PurchaseGranted bestaetigt wird -- wer zu frueh
	bestaetigt, verschenkt den Kauf; wer doppelt gutschreibt, verschenkt
	Waehrung. Deshalb:

	  1. Ist die PurchaseId im Spielstand vermerkt, war der Kauf schon da.
	  2. Sonst gutschreiben, vermerken, sofort speichern.
	  3. Erst wenn das Speichern geklappt hat, PurchaseGranted melden.

	Bricht der Server zwischen 2 und 3 ab, stellt Roblox erneut zu und der
	Kauf kommt beim naechsten Mal an -- der Spieler verliert nichts.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local Notify = require(script.Parent.Notify)

local MonetizationService = {}

local RECEIPT_KEEP_SECONDS = 30 * 24 * 60 * 60

local function pruneReceipts(profile: DataService.Profile)
	local cutoff = os.time() - RECEIPT_KEEP_SECONDS

	for purchaseId, timestamp in profile.Receipts do
		if timestamp < cutoff then
			profile.Receipts[purchaseId] = nil
		end
	end
end

local function grant(player: Player, product: Config.Product)
	if product.SecondsOfIncome then
		local income = EconomyService.incomePerSecond(player, false)
		local amount = math.max(product.Minimum or 0, math.floor(income * product.SecondsOfIncome))

		EconomyService.addCash(player, amount)
		Notify.send(player, string.format("%s: +%s", product.Name, Format.cash(amount)), "good")
	end

	if product.BoostMultiplier and product.BoostSeconds then
		EconomyService.addBoost(player, product.BoostMultiplier, product.BoostSeconds, product.Name)
		Notify.send(player, string.format(
			"%s aktiv: x%g fuer %s",
			product.Name,
			product.BoostMultiplier,
			Format.duration(product.BoostSeconds)
		), "good")
	end
end

local function processReceipt(receiptInfo: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		-- Spieler ist weg; beim naechsten Beitritt stellt Roblox erneut zu.
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local profile = DataService.get(player)
	if not profile then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local purchaseId = tostring(receiptInfo.PurchaseId)
	if profile.Receipts[purchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local product = Config.productByAssetId(receiptInfo.ProductId)
	if not product then
		-- Unbekannte ID: nicht bestaetigen. Sonst haette jemand bezahlt und
		-- nichts bekommen, ohne dass Roblox es noch einmal versucht.
		warn(string.format("[Monetization] Unbekanntes Produkt %d gekauft von %s", receiptInfo.ProductId, player.Name))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	grant(player, product)

	profile.Receipts[purchaseId] = os.time()
	pruneReceipts(profile)

	if DataService.persistenceAvailable() and not DataService.save(player, false) then
		-- Gutgeschrieben, aber nicht gespeichert. Nicht bestaetigen: der
		-- Vermerk steht bereits im Speicher, ein sofortiger zweiter Versuch
		-- schreibt also nicht doppelt gut.
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function reportMissingIds()
	local missing = {}

	for _, pass in Config.Monetization.GamePasses do
		if pass.Id <= 0 then
			table.insert(missing, "Gamepass " .. pass.Key)
		end
	end
	for _, product in Config.Monetization.Products do
		if product.Id <= 0 then
			table.insert(missing, "Produkt " .. product.Key)
		end
	end

	if #missing > 0 then
		warn(string.format(
			"[Monetization] Ohne Asset-ID und deshalb ausgeblendet: %s. IDs im Creator Dashboard anlegen und in Config.Monetization eintragen.",
			table.concat(missing, ", ")
		))
	end
end

function MonetizationService.start()
	if not Config.Monetization.Enabled then
		return
	end

	reportMissingIds()

	-- Genau einmal setzen. Ein zweiter Zuweiser wuerde den ersten still
	-- ersetzen und alle Kaeufe ins Leere laufen lassen.
	MarketplaceService.ProcessReceipt = processReceipt
end

return MonetizationService
