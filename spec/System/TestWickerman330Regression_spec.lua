describe("Wickerman 3.30 real-slot regressions", function()
	local function equip(slotName, raw)
		local item = new("Item"):Item(raw)
		build.itemsTab:AddItem(item, true)
		assert.is_truthy(build.itemsTab:IsItemValidForSlot(item, slotName))
		build.itemsTab.slots[slotName]:SetSelItemId(item.id)
		build.buildFlag = true
		runCallback("OnFrame")
		return item
	end
	local function custom(text)
		build.configTab.input.customMods = text
		build.configTab:BuildModList()
		build.buildFlag = true
		runCallback("OnFrame")
	end
	local function scholar(glove, boot)
		return equip("Leg", "Rarity: Normal\nGreater Scholar's Leg\nScholar's Leg\nImplicits: 2\n"..boot.."% reduced bonuses gained from Equipped Boots\n"..glove.."% increased bonuses gained from Equipped Gloves")
	end
	before_each(function()
		newBuild()
		if build.spec.treeVersion ~= "3_30" then build.treeTab:ConvertToVersion("3_30", true, false) end
		runCallback("OnFrame")
	end)
	for _, roll in ipairs({20, 30}) do
		it("applies real Scholar's Leg "..roll.."% glove bonuses before and after slot reordering", function()
			equip("Gloves", "Rarity: Rare\nTest Gloves\nIron Gauntlets\nImplicits: 0\n+100 to maximum Life\n+100 to Dexterity\n+100 to Intelligence")
			local baseline = copyTable(build.calcsTab.mainOutput, true)
			scholar(roll, 40)
			for _, first in ipairs({false, true}) do
				local slot = build.itemsTab.slots.Leg
				for i, entry in ipairs(build.itemsTab.orderedSlots) do if entry == slot then table.remove(build.itemsTab.orderedSlots, i) break end end
				table.insert(build.itemsTab.orderedSlots, first and 1 or #build.itemsTab.orderedSlots + 1, slot)
				build.buildFlag = true
				runCallback("OnFrame")
				assert.are.equal(baseline.Dex + roll, build.calcsTab.mainOutput.Dex)
				assert.are.equal(baseline.Int + roll, build.calcsTab.mainOutput.Int)
				assert.are.equal(baseline.Life + roll, build.calcsTab.mainOutput.Life)
			end
		end)
	end
	it("applies real Scholar's Leg glove gain and boot penalty together", function()
		equip("Gloves", "Rarity: Rare\nTest Gloves\nIron Gauntlets\nImplicits: 0\n+100 to Dexterity")
		equip("Boots", "Rarity: Rare\nTest Boots\nIron Greaves\nImplicits: 0\n+100 to Intelligence")
		local baseline = copyTable(build.calcsTab.mainOutput, true)
		scholar(30, 50)
		assert.are.equal(baseline.Dex + 30, build.calcsTab.mainOutput.Dex)
		assert.are.equal(baseline.Int - 50, build.calcsTab.mainOutput.Int)
	end)
	it("disables all four real Viscera slots on a 3.29 tree", function()
		local cases = {
			{"Head", "Severed Rhoa Head", "10% increased Chaos Damage"},
			{"Body", "Elemental Essence", "+14% to Cold Resistance"},
			{"Arm", "Warden's Arm", "+30 to maximum Life"},
			{"Leg", "Galvanic Tentacle", "+14% to Lightning Resistance"},
		}
		for _, c in ipairs(cases) do equip(c[1], "Rarity: Normal\nLesser "..c[2].."\n"..c[2].."\nImplicits: 1\n"..c[3]) end
		build.treeTab:ConvertToVersion("3_29", true, false)
		runCallback("OnFrame")
		local withHidden = copyTable(build.calcsTab.mainOutput, true)
		for _, c in ipairs(cases) do build.itemsTab.slots[c[1]]:SetSelItemId(0) end
		build.buildFlag = true
		runCallback("OnFrame")
		for _, stat in ipairs({"Life", "ColdResist", "LightningResist", "Str", "Dex", "Int"}) do assert.are.equal(build.calcsTab.mainOutput[stat], withHidden[stat]) end
	end)
	it("does not count Viscera as equipped normal, rare or corrupted items", function()
		local before = copyTable(build.calcsTab.mainEnv.itemModDB.multipliers, true)
		equip("Arm", "Rarity: Normal\nLesser Warden's Arm\nWarden's Arm\nImplicits: 1\n+30 to maximum Life\nCorrupted")
		local after = build.calcsTab.mainEnv.itemModDB.multipliers
		for _, key in ipairs({"NormalItem", "RareItem", "UniqueItem", "CorruptedItem", "NonCorruptedItem"}) do assert.are.equal(before[key] or 0, after[key] or 0) end
	end)
	it("caps glove and boot penalties at zero as required by game 3.30.0c", function()
		local naked = copyTable(build.calcsTab.mainOutput, true)
		equip("Gloves", "Rarity: Rare\nTest Gloves\nIron Gauntlets\nImplicits: 0\n+100 to Dexterity")
		equip("Boots", "Rarity: Rare\nTest Boots\nIron Greaves\nImplicits: 0\n+100 to Intelligence")
		scholar(20, 50)
		custom("200% reduced bonuses gained from Equipped Gloves\n200% reduced bonuses gained from Equipped Boots")
		assert.are.equal(naked.Dex, build.calcsTab.mainOutput.Dex)
		assert.are.equal(naked.Int, build.calcsTab.mainOutput.Int)
	end)

	it("scales cast-speed gloves and cooldown-recovery boots for Doom breakpoints", function()
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
		equip("Gloves", "Rarity: Rare\nDoom Gloves\nIron Gauntlets\nImplicits: 0\n20% increased Cast Speed")
		equip("Boots", "Rarity: Rare\nDoom Boots\nIron Greaves\nImplicits: 0\n8% increased Cooldown Recovery Rate")
		local env = build.calcsTab.mainEnv
		assert.are.equal(20, env.player.modDB:Sum("INC", env.player.mainSkill.skillCfg, "Speed"))
		assert.are.equal(8, env.player.modDB:Sum("INC", nil, "CooldownRecovery"))
		scholar(30, 50)
		env = build.calcsTab.mainEnv
		assert.are.equal(26, env.player.modDB:Sum("INC", env.player.mainSkill.skillCfg, "Speed"))
		assert.are.equal(4, env.player.modDB:Sum("INC", nil, "CooldownRecovery"))
	end)
	it("finds both Lesser and Greater Scholar's Leg by Chinese titles in Names mode", function()
		local locale = require("Modules.Localization")
		-- The game dictionaries ship with the macOS app. Use a small fixture in
		-- a bare checkout, and exercise the actual dictionary when present.
		local terms = io.open("Locales/Game/items.json", "rb")
		if terms then
			terms:close()
		else
			local lookup = locale.Term
			local titles = { ["Lesser Scholar's Leg"] = "低阶学者之腿", ["Greater Scholar's Leg"] = "高阶学者之腿" }
			locale.Term = function(category, text, forSearch)
				return category == "items" and titles[text] or lookup(category, text, forSearch)
			end
			finally(function() locale.Term = lookup end)
		end
		local database = build.itemsTab.controls.visceraDB
		database.controls.searchMode:SetSel(2)
		for _, rank in ipairs({"Lesser", "Greater"}) do
			local title = rank.." Scholar's Leg"
			local translated = locale.Term("items", title, true)
			assert(translated ~= title, "Missing Chinese Viscera title: "..title)
			local item = new("Item"):Item("Rarity: Normal\n"..title.."\nScholar's Leg\nImplicits: 2\n40% reduced bonuses gained from Equipped Boots\n30% increased bonuses gained from Equipped Gloves")
			assert.are.equal("Viscera", item.type)
			database.controls.search:SetText(translated)
			assert.is_truthy(database:DoesItemMatchFilters(item))
		end
	end)
end)
