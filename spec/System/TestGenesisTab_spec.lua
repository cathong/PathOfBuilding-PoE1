describe("3.30 Genesis Tree", function()
	local GenesisTree = require("Modules.GenesisTree")
	local locale = require("Modules.Localization")

	it("opens next to Atlas, uses independent plans and leaves build XML unchanged", function()
		local previousLanguage = locale.language
		locale.SetLanguage("zh-CN")
		newBuild()
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
		runCallback("OnFrame")
		local xml = build:SaveDB("code")
		local output = build.calcsTab.mainOutput.TotalDPS
		assert(build.controls.modeGenesis.anchor.other == build.controls.modeAtlas)
		assert(build.controls.modeGenesis:GetProperty("label") == "起源之树")
		build.controls.modeGenesis:Click()
		runCallback("OnFrame")
		local tab = assert(build.genesisTab)
		assert(tab.branch.key == "currency" and tab.plan.used == 7 and not launch.promptMsg, launch.promptMsg)
		assert(build:SaveDB("code") == xml)
		assert(build.calcsTab.mainOutput.TotalDPS == output)
		local preset = tab.controls.preset
		for _, width in ipairs({ 460, 900, 460 }) do
			tab:Draw({ x = 0, y = 0, width = width, height = 550 }, { })
			assert(preset.width == math.min(330, width - 277))
			assert(preset.droppedWidth >= preset.width)
		end
		local node = tab.branch.nodes[tab.branch.nodeIds.CurrencyNode4]
		local tip = tab:NodeTooltip(node, 600)
		assert(tip.lines[1].text:find("突变培育", 1, true), tip.lines[1].text)
		assert(tip.lines[#tip.lines].text:find("6%", 1, true))
		build.controls.modeAtlas:Click()
		runCallback("OnFrame")
		assert(build.viewMode == "ATLAS" and build.atlasTab and not launch.promptMsg, launch.promptMsg)
		locale.SetLanguage(previousLanguage)
	end)

	it("validates all recommended layouts, Chinese effects, and branch limits", function()
		local branches = GenesisTree.Branches()
		local budgets = { 16, 7, 13, 3 }
		local counts = { 67, 12, 41, 9 }
		local expected = { { 13 }, { 7, 2, 6, 7 }, { 13, 4, 8 }, { 2, 2, 3 } }
		for index, branch in ipairs(branches) do
			assert(branch.totalPoints == budgets[index] and #branch.nodes == counts[index])
			assert(#branch.presets == #expected[index])
			for _, node in ipairs(branch.nodes) do assert(#node.stats == #node.zhStats and node.zh ~= "") end
			for i, preset in ipairs(branch.presets) do
				local plan = assert(GenesisTree.NewPlan(branch, preset[3]), preset[1])
				assert(plan.used == expected[index][i] and #GenesisTree.SelectedKeys(plan) == plan.used)
			end
		end
		local branch = branches[2]
		assert(not GenesisTree.NewPlan(branch, { "CurrencyNode4" }))
		local plan = assert(GenesisTree.NewPlan(branch, branch.presets[1][3]))
		local ok, reason = plan:Allocate(branch.nodeIds.CurrencyNode3c)
		assert(not ok and reason == "Atlas point limit reached.")
		assert(not plan:Refund(branch.nodeIds.CurrencyNode1))
		assert(plan.used == 7 and plan:Refund(branch.nodeIds.CurrencyNode3))
		assert(plan.used == 6)
	end)

	it("keeps saved plans from every branch and protects unreadable user data", function()
		local path = os.tmpname()
		os.remove(path)
		local branches = GenesisTree.Branches()
		local currency = assert(GenesisTree.NewPlan(branches[2], branches[2].presets[4][3]))
		assert(GenesisTree.SavePlan(path, "秽生通货", currency))
		local unique = assert(GenesisTree.NewPlan(branches[3], branches[3].presets[1][3]))
		assert(GenesisTree.SavePlan(path, "传奇", unique))
		local entries = assert(GenesisTree.ReadPlans(path))
		assert(#entries == 2 and entries[1].name == "秽生通货" and entries[2].branch == "unique")
		local loaded = assert(GenesisTree.NewPlan(branches[2], entries[1].nodes))
		assert(loaded.used == 7 and loaded.selected[branches[2].nodeIds.CurrencyNode4] ~= nil)
		local file = assert(io.open(path, "wb"))
		file:write("unreadable")
		file:close()
		assert(not GenesisTree.SavePlan(path, "new", unique))
		file = assert(io.open(path, "rb"))
		assert(file:read("*a") == "unreadable")
		file:close()
		os.remove(path)
	end)
end)
