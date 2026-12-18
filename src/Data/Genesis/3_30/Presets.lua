-- Suggested plans for the 3.30 Keepers of the Flame mechanic.
local starterCurrency = { "CurrencyNode1", "CurrencyNode2" }
local alchs = { "CurrencyNode3d", "CurrencyNode10", "CurrencyNode3a", "CurrencyNode5" }
local starterUnique = { "UniqueItemsNode4", "UniqueItemsNode3", "UniqueItemsNode6", "UniqueItemsNode14" }
local midUnique = { "UniqueItemsNode3g", "UniqueItemsNode3d", "UniqueItemsNode3b", "UniqueItemsNode5" }

local function extend(...)
	local list = { }
	for i = 1, select("#", ...) do
		for _, key in ipairs((select(i, ...))) do list[#list + 1] = key end
	end
	return list
end

return {
	equipment = {
		{ "Boot bases and modifier tiers", "鞋底与词阶", {
			"EquipmentNode3", "EquipmentNode22", "EquipmentNode32", "EquipmentNode20a", "EquipmentNode1a",
			"EquipmentNode3c", "EquipmentNode21", "EquipmentNode20c", "EquipmentNode20", "EquipmentNode1b",
			"EquipmentNode2", "EquipmentNode2c", "EquipmentNode2a" } },
	},
	currency = {
		{ "Daily currency", "日常通货 · 挥霍＋丰饶", extend(starterCurrency, alchs, { "CurrencyNode3" }) },
		{ "Starter currency", "通货起步", starterCurrency },
		{ "Daily currency at six points", "日常通货 · 六点过渡", extend(starterCurrency, alchs) },
		{ "Foulborn currency", "秽生通货 · 等级 75＋种子", extend(starterCurrency, {
			"CurrencyNode3d", "CurrencyNode3", "CurrencyNode3c", "CurrencyNode4", "CurrencyNode10" }) },
	},
	unique = {
		{ "Foulborn Doedre helmet (full tree)", "秽生德瑞头 · 满点", extend(starterUnique, midUnique, {
			"UniqueItemsNode3c", "UniqueItemsNode25", "UniqueItemsNode27", "UniqueItemsNode26_", "UniqueItemsNode3a" }) },
		{ "Doedre helmet (starter)", "德瑞头 · 定向起步", starterUnique },
		{ "Foulborn Doedre helmet (midgame)", "秽生德瑞头 · 核心", extend(starterUnique, midUnique) },
	},
	misc = {
		{ "Favour currency", "优先出通货种子", { "MiscItemsNode4", "MiscItemsNode7" } },
		{ "Favour uniques", "优先出传奇种子", { "MiscItemsNode4", "MiscItemsNode8" } },
		{ "Artificial Selection and extra items", "人工选择与额外产物", { "MiscItemsNode1", "MiscItemsNode3", "MiscItemsNode2" } },
	},
}
