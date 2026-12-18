-- Formal 3.30 data regression. Sources checked 2026-11-19:
-- https://poedb.tw/us/Fireball_of_Radiation (1: 8.2/s, 20: 3493.6/s; radius 1.0/1.3m + quality)
-- https://poedb.tw/us/Arcane_Link (1:39-59, 1800/min; 20:222-333, 3920/min; 3% mana)
-- https://poedb.tw/us/Atziris_Acuity (3.30 version history, not the legacy top card)
-- https://poedb.tw/us/Doryanis_Invitation / Femurs_of_the_Saints / Doedres_Tongue
-- Skill values use official exported Data/Skills and mechanics, not preview interpolation.
describe("Local 3.30 official release", function()
	local function recalc()
		runCallback("OnFrame")
		build.calcsTab:BuildOutput()
		return build.calcsTab.mainOutput, build.calcsTab.mainEnv
	end

	local function unique(name)
		return new("Item"):Item(assert(main.uniqueDB.byTitle[name:lower()], name).raw)
	end

	local function equip(item)
		build.itemsTab.displayItem = item
		build.itemsTab:AddDisplayItem()
	end

	local function version(item, label)
		for id, name in ipairs(item.versionList or {}) do if name == label then return id end end
		error("Missing item version: " .. label)
	end
	local function variant(item, label)
		for id, name in ipairs(item.variantList or {}) do if name == label then return id end end
		error("Missing item variant: " .. label)
	end

	it("uses the published endpoints for Winter Orb and Flame Link", function()
		local function stats(id, level)
			return calcLib.buildSkillInstanceStats({ level = level, quality = 20 }, data.skills[id])
		end
		local first, last = stats("WinterOrb", 1), stats("WinterOrb", 20)
		assert(first.spell_minimum_base_cold_damage == 40 and first.spell_maximum_base_cold_damage == 59)
		assert(last.spell_minimum_base_cold_damage == 307 and last.spell_maximum_base_cold_damage == 460)
		for level, row in pairs(data.skills.WinterOrb.levels) do
			assert(row.damageEffectiveness == 0.7 and stats("WinterOrb", level).base_number_of_projectiles == 2)
		end
		first, last = stats("FlameLink", 1), stats("FlameLink", 20)
		assert(first.flame_link_minimum_fire_damage == 36 and first.flame_link_maximum_fire_damage == 54)
		assert(last.flame_link_minimum_fire_damage == 219 and last.flame_link_maximum_fire_damage == 329)
		assert(last["flame_link_added_fire_damage_from_life_%"] == 3)
	end)

	it("uses formal Radiation DoT levels and quality without forcing preview 20/20", function()
		newBuild()
		build.skillsTab:PasteSocketGroup("Fireball of Radiation 1/0  1")
		local _, env = recalc()
		local active = env.player.mainSkill
		assert(active.activeEffect.level == 1 and active.activeEffect.quality == 0)
		assert(active.skillData.dotIsSpell) -- Spell modifiers affect the documented DoT; this does not assert no hits.
		assert(math.floor(active.skillData.FireDot * 10 + 0.5) == 82)
		assert(active.skillData.radius == 10)
		loadBuildFromXML(build:SaveDB("code"))
		local gem = build.skillsTab.socketGroupList[1].gemList[1]
		assert(gem.level == 1 and gem.quality == 0 and gem.skillId == "FireballAltX")
		local baseDot = build.calcsTab.mainOutput.TotalDot
		build.configTab.input.customMods = "Adds 100 to 100 Fire Damage to Spells"
		build.configTab:BuildModList()
		local observed
		observed, env = recalc()
		assert(observed.TotalDot == baseDot) -- Added hit damage does not raise the skill's DoT.
		print("OBSERVATION\t"..require("dkjson").encode({skill="FireballAltX",addedFire=100,hitFlag=env.player.mainSkill.skillFlags.hit,hitDps=observed.TotalDPS,dotDps=observed.TotalDot}))
		build.configTab.input.customMods = "+10 to Level of all Fire Spell Skill Gems"
		build.configTab:BuildModList()
		_, env = recalc()
		assert(env.player.mainSkill.activeEffect.level == 11)
		assert(env.player.mainSkill.skillData.FireDot > active.skillData.FireDot)
		build.configTab.input.customMods = ""
		build.configTab:BuildModList()
		gem.level, gem.quality = 20, 20
		build.buildFlag = true
		_, env = recalc()
		active = env.player.mainSkill
		assert(active.activeEffect.level == 20 and active.activeEffect.quality == 20)
		assert(math.floor(active.skillData.FireDot * 10 + 0.5) == 34936)
		assert(active.skillData.radius == 15 and active.skillData.dotIsSpell)
		loadBuildFromXML(build:SaveDB("code"))
		gem = build.skillsTab.socketGroupList[1].gemList[1]
		assert(gem.level == 20 and gem.quality == 20 and gem.reqInt == 155)
	end)

	it("loads formal Arcane Link 1 and 20 as a party link with mana scaling", function()
		for _, case in ipairs({{1,0,1800,39,59},{20,20,3920,222,333}}) do
			newBuild()
			build.skillsTab:PasteSocketGroup("Arcane Link "..case[1].."/"..case[2].."  1")
			build.partyTab.enableExportBuffs = true
			local _, env = recalc()
			local active = env.player.mainSkill
			local effect = active.activeEffect
			assert(effect.level == case[1] and effect.quality == case[2])
			assert(active.skillTypes[SkillType.Link] and not active.skillTypes[SkillType.Totemable])
			assert(effect.grantedEffectLevel.cost.ManaPerMinute == case[3])
			local link = assert(build.partyTab.buffExports.Link["Arcane Link"])
			local found, manaScaled = {}, 0
			for _, mod in ipairs(link.modList) do
				local percent = mod[2]
				if percent and percent.type == "PercentStat" then
					assert(mod.value == 3 and percent.stat == "Mana" and percent.actor == "parent")
					manaScaled = manaScaled + 1
				else found[mod.name] = mod.value end
			end
			assert(found.LightningMin == case[4] and found.LightningMax == case[5] and manaScaled == 2)
			loadBuildFromXML(build:SaveDB("code"))
			local gem = build.skillsTab.socketGroupList[1].gemList[1]
			assert(gem.skillId == "ArcaneLink" and gem.level == case[1] and gem.quality == case[2])
		end
	end)

	it("uses 3.30 Warden Barkskin values at the selected stack count", function()
		newBuild()
		build.spec:SelectClass(2) -- Ranger
		build.spec:SelectAscendClass(1) -- Warden
		build.spec:AllocNode(assert(build.spec.nodes[4849])) -- Mother's Teachings
		build.configTab.input.barkskinStacks = 5
		build.configTab:BuildModList()
		build.buildFlag = true
		local _, env = recalc()
		local cfg = env.player.mainSkill.skillCfg
		assert(env.player.modDB:Sum("BASE", cfg, "PhysicalDamageTakenFromAttacks") == -375)
		assert(math.abs(env.player.modDB:More(cfg, "EvadeChance") - 1.30) < 1e-6)
	end)

	it("applies Acuity's new life recovery restrictions without stopping energy shield recoup", function()
		newBuild()
		build.configTab.input.customMods = "30% of Damage taken Recouped as Life\n20% of Physical Damage taken Recouped as Life\n10% of Damage taken Recouped as Energy Shield\nRegenerate 100 Life per second"
		build.configTab:BuildModList()
		local before = recalc()
		assert(before.LifeRecoup > 0 and before.PhysicalLifeRecoup > 0 and before.LifeRegen > 0)
		equip(unique("Atziri's Acuity"))
		local after, env = recalc()
		assert(after.LifeRecoup == 0 and after.PhysicalLifeRecoup == 0 and after.LifeRegen == 0)
		assert(after.EnergyShieldRecoup == before.EnergyShieldRecoup)
		assert(env.player.modDB:Flag(nil, "CannotRecoupLife"))
	end)

	it("applies the Artillery Quiver implicit only to attack totems", function()
		newBuild()
		build.skillsTab:PasteSocketGroup("Holy Flame Totem 20/0  1")
		equip(new("Item"):Item("Rarity: NORMAL\nShort Bow"))
		local item = new("Item"):Item("Rarity: RARE\nPreview Quiver\nArtillery Quiver\nImplicits: 1\n" .. data.itemBases["Artillery Quiver"].implicit)
		equip(item)
		assert(recalc().ActiveTotemLimit == 1)
		newBuild()
		build.skillsTab:PasteSocketGroup("Siege Ballista 20/0  1")
		equip(new("Item"):Item("Rarity: NORMAL\nShort Bow"))
		local withoutQuiver = recalc().ActiveTotemLimit
		equip(new("Item"):Item(item.raw))
		assert(recalc().ActiveTotemLimit == withoutQuiver + 1)
	end)

	it("restricts each Doedre ailment variant to cursed enemies", function()
		newBuild()
		local amulet = unique("Doedre's Tongue")
		for variant, ailment in ipairs({ "Ignite", "Shock", "Freeze" }) do
			amulet.variantGroupSelections[1] = variant
			amulet:BuildAndParseRaw()
			local parsed
			for _, mod in ipairs(amulet.modList) do
				if mod.name == "PhysicalCan" .. ailment then
					parsed = mod
					break
				end
			end
			assert(parsed and parsed[1].type == "ActorCondition")
			assert(parsed[1].actor == "enemy" and parsed[1].var == "Cursed")
		end
	end)

	it("keeps Doryani's four roll groups and Femurs' distinct optional mods", function()
		newBuild()
		local belt = unique("Doryani's Invitation")
		assert(belt.selectedVersion == version(belt, "Current"))
		for group = 1, 4 do
			assert(#belt:GetVariantGroupOptions(group, false) == 4 and belt.variantGroupSelections[group])
		end
		belt.selectedVersion = version(belt, "Pre 3.30.0")
		belt:BuildAndParseRaw()
		assert(#belt:GetVariantGroupOptions(1, false) == 4 and #belt:GetVariantGroupOptions(4, false) == 0, "legacy Doryani groups="..#belt:GetVariantGroupOptions(1,false)..","..#belt:GetVariantGroupOptions(4,false))
		local staff = unique("Femurs of the Saints")
		assert(staff.selectedVersion == version(staff, "Current"))
		local seen = { }
		for group = 1, 4 do
			local variant = staff.variantGroupSelections[group]
			assert(variant and not seen[variant])
			seen[variant] = true
		end
		staff.selectedVersion = version(staff, "Pre 3.30.0")
		staff:BuildAndParseRaw()
		assert(#staff:GetVariantGroupOptions(1, false) == 0)
	end)

	it("scales only the flask base chosen on Doryani's Invitation", function()
		newBuild()
		local function armour()
			return recalc().Armour
		end
		equip(new("Item"):Item("Rarity: NORMAL\nGranite Flask"))
		local slot = build.itemsTab.slots["Flask 1"]
		slot.active = true
		build.itemsTab.activeItemSet[slot.slotName].active = true
		local baseline = armour()
		assert(baseline == 1500)
		local belt = unique("Doryani's Invitation")
		belt.variantGroupSelections[2] = variant(belt, "Fire Resistance") -- No flat armour
		belt:BuildAndParseRaw()
		equip(belt)
		assert(armour() == 2250)
		belt.variantGroupSelections[4] = variant(belt, "Ruby Flask Effect") -- Ruby instead of Granite
		belt:BuildAndParseRaw()
		build.buildFlag = true
		assert(armour() == baseline)
	end)
end)
