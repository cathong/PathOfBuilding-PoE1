describe("3.30 Atlas allocation and totals", function()
	local AtlasPlan = require("Modules.AtlasPlan")
	local locale = require("Modules.Localization")
	local oldUserPath, oldLibrary

	before_each(function()
		oldUserPath, oldLibrary = main.userPath, main.atlasLibrary
		local path = os.tmpname()
		os.remove(path)
		main.userPath, main.atlasLibrary = path .. "-", nil
	end)

	after_each(function()
		os.remove(main.userPath .. "AtlasPlans.xml")
		main.userPath, main.atlasLibrary = oldUserPath, oldLibrary
	end)

	local function atlasTab(withPresets)
		build.abortSave = true
		newBuild()
		build.controls.modeAtlas:Click()
		runCallback("OnFrame")
		assert(not launch.promptMsg, launch.promptMsg)
		local tab = assert(build.atlasTab)
		if not withPresets then tab:AddPlan(false) end
		return tab
	end

	local function allocatePath(plan, goal)
		local queue, back, i = { plan.atlas.starts[1] }, { }, 1
		back[queue[1]] = 0
		while queue[i] and not back[goal] do
			local id = queue[i]
			for _, nextId in ipairs(plan.atlas.links[id]) do
				if back[nextId] == nil then
					back[nextId] = id
					queue[#queue + 1] = nextId
				end
			end
			i = i + 1
		end
		local path, id = { }, goal
		while assert(back[id]) ~= 0 do
			path[#path + 1] = id
			id = back[id]
		end
		for i = #path, 1, -1 do
			id = path[i]
			assert(plan:Allocate(id, plan.atlas.byId[id].optionIds[1]))
		end
	end

	it("uses 150 official points, disallows disconnected nodes and preserves legal refunds", function()
		local planner = atlasTab().plan
		assert(planner.atlas.totalPoints == 150)
		assert(not planner:Allocate(29045))
		assert(not planner:Allocate(2461))
		assert(planner:Allocate(55117))
		assert(planner:Allocate(2461))
		assert(not planner:Refund(55117))
		assert(planner:Refund(2461))
		assert(planner:Refund(55117) and planner.used == 0)
		local atLimit
		repeat
			for _, node in ipairs(planner.atlas.nodes) do
				if planner.selected[node.id] == nil and planner:CanAllocate(node.id) then
					assert(planner:Allocate(node.id, node.optionIds[1]))
				end
			end
			atLimit = planner.used == planner.atlas.totalPoints
		until atLimit
		assert(planner.used == 150)
		for _, node in ipairs(planner.atlas.nodes) do
			if planner.selected[node.id] == nil and node.kind ~= "mastery" and node.kind ~= "start" then
				local ok, reason = planner:Allocate(node.id, node.optionIds[1])
				assert(not ok and reason == "Atlas point limit reached." and planner.used == 150)
				break
			end
		end
		local restored = AtlasPlan.new(planner.atlas)
		restored:Load(planner:Save())
		assert(restored.used == 150)
		for id, option in pairs(planner.selected) do assert(restored.selected[id] == option) end
	end)

	it("merges compatible values and keeps conditions, relative chance and special effects apart", function()
		local atlas = {
			version = "3.30", totalPoints = 150, edgeEnds = { {1, 2}, {1, 3}, {1, 4} },
			nodes = {
				{ id = 1, kind = "start", optionIds = { } },
				{ id = 2, kind = "normal", optionIds = { }, stats = {
					"2% increased Maps found in your Maps",
					"Your Maps have +25% Surpassing Chance to contain a Rogue Exile",
					"10% more Pack Size in your Maps",
					"Expeditions in your Maps have +1 Remnants",
				} },
				{ id = 3, kind = "normal", optionIds = { }, stats = {
					"3% increased Maps found in your Maps",
					"Your Maps have +50% Surpassing Chance to contain a Rogue Exile",
					"Your Maps have 50% increased chance to contain a Rogue Exile",
					"Expeditions in your Maps have +2 Remnants",
				} },
				{ id = 4, kind = "normal", optionIds = { }, stats = {
					"5% increased Maps found in your Maps per Explicit Modifier",
					"10% less Pack Size in your Maps",
					"Your Maps have 4% chance to contain a Rogue Exile",
				} },
			},
		}
		local planner = AtlasPlan.new(atlas)
		assert(planner:Allocate(2) and planner:Allocate(3) and planner:Allocate(4))
		local totals, details = planner:Summary()
		local values = { }
		for _, row in ipairs(totals) do values[row.key] = row.value end
		assert(values["percent:% increased/reduced maps found in your maps"] == 5)
		assert(values["percent:your maps have % surpassing chance to contain a rogue exile"] == 75)
		assert(values["percent:your maps have % increased/reduced chance to contain a rogue exile"] == 50)
		assert(values["percent:your maps have % chance to contain a rogue exile"] == 4)
		assert(values["percent:% increased/reduced maps found in your maps per explicit modifier"] == 5)
		assert(values["flat:expeditions in your maps have +# remnants"] == 3)
		assert(#totals == 6 and #details == 2)
	end)

	it("counts exactly one option, shows it in Chinese, and saves it independently of the build", function()
		local tab = atlasTab()
		local planner = tab.plan
		local playerDps = build.calcsTab.mainOutput.TotalDPS
		local node = planner.atlas.byId[19729]
		allocatePath(planner, node.id)
		local points = planner.used
		assert(not planner:Allocate(node.id, 999999))
		assert(tab:SetNode(node.id, node.optionIds[2]))
		assert(planner.used == points and not build.modFlag)
		local totals, details = planner:Summary()
		local found
		for _, row in ipairs(details) do
			if row.node == node.name then found = row end
		end
		assert(found and #found.chosen == 1 and found.chosen[1] == "Unstable Breaches")
		local prior = locale.language
		locale.SetLanguage("zh-CN")
		local summary = table.concat(tab:SummaryLines(390), "\n")
		assert(summary:find("独立效果", 1, true) and summary:find("不稳定裂隙", 1, true))
		locale.SetLanguage(prior)
		local saved = build:SaveDB("code")
		assert(not saved:find("<AtlasPlan", 1, true))
		assert(build.calcsTab.mainOutput.TotalDPS == playerDps)
		build.abortSave = true
		loadBuildFromXML(saved)
		build.controls.modeAtlas:Click()
		runCallback("OnFrame")
		assert(build.atlasTab.plan.selected[node.id] == node.optionIds[2])
		assert(build.atlasTab.plan.used == points)
		assert(build.calcsTab.mainOutput.TotalDPS == playerDps)
	end)

	it("previews and allocates a distant route from mouse input without panning", function()
		local tab = atlasTab()
		local node = tab.atlas.byId[63753]
		tab.centerX, tab.centerY, tab.zoom = node.x, node.y, 5
		local vp = { x = 312, y = 32, width = 1200, height = 950 }
		tab:Draw(vp, { })
		local cursor = GetCursorPos
		_G.GetCursorPos = function()
			return vp.x + (vp.width - tab.summaryWidth) / 2, vp.y + tab.headerHeight + (vp.height - tab.headerHeight) / 2
		end
		local ok, err = pcall(function()
			tab:Draw(vp, { })
			assert(tab.hoverNode == node and tab.tooltip.lines[#tab.tooltip.lines].text:find("12", 1, true))
			tab:Draw(vp, { { type = "KeyDown", key = "LEFTBUTTON" }, { type = "KeyUp", key = "LEFTBUTTON" } })
			assert(tab.plan.selected[node.id] == 0 and tab.plan.used == 12)
			tab:Draw(vp, { { type = "KeyUp", key = "RIGHTBUTTON" } })
			assert(tab.plan.selected[node.id] == nil and tab.plan.used == 11)
		end)
		_G.GetCursorPos = cursor
		assert(ok, err)
	end)

	it("adds a shortest route atomically and undo/redo restores the complete allocation", function()
		local tab = atlasTab()
		local node = tab.atlas.byId[2461]
		tab:ClickNode(node, "LEFTBUTTON")
		assert(tab.plan.used == 2 and tab.plan.selected[55117] == 0 and tab.plan.selected[2461] == 0)
		tab:Restore(false)
		assert(tab.plan.used == 0)
		tab:Restore(true)
		assert(tab.plan.used == 2)
		tab:Restore(false)
		local chosen = tab.atlas.byId[19729]
		tab:ClickNode(chosen, "LEFTBUTTON")
		assert(tab.plan.used == 0)
		main.popups[1].controls.cancel:Click()
		assert(tab.plan.used == 0)
		tab:ClickNode(chosen, "LEFTBUTTON")
		while main.popups[1] do
			main.popups[1].controls.options:SetSel(2, true)
			main.popups[1].controls.apply:Click()
		end
		assert(tab.plan.used > 1 and tab.plan.selected[chosen.id] == chosen.optionIds[2])
		tab:Restore(false)
		assert(tab.plan.used == 0)
	end)

	it("routes from any allocated node, validates intermediate choices and rejects an over-budget path", function()
		local atlas = { version = "3.30", totalPoints = 3,
			edgeEnds = { {1, 2}, {1, 3}, {2, 4}, {3, 5}, {5, 4}, {4, 6} },
			nodes = {
				{ id = 1, kind = "start", optionIds = { } },
				{ id = 2, kind = "normal", optionIds = { 9 } },
				{ id = 3, kind = "normal", optionIds = { } },
				{ id = 4, kind = "notable", optionIds = { } },
				{ id = 5, kind = "normal", optionIds = { } },
				{ id = 6, kind = "keystone", optionIds = { } },
			} }
		local plan = AtlasPlan.new(atlas)
		assert(not plan:AllocatePath(4) and plan.used == 0)
		assert(plan:AllocatePath(5) and plan.used == 2)
		local path = plan:PathTo(4)
		assert(#path == 1 and path[1] == 4)
		assert(not plan:AllocatePath(6) and plan.used == 2)
		assert(plan:AllocatePath(4) and plan.used == 3 and not plan.selected[2])
	end)

	it("shares all 31 stages and keeps the saved selection and custom plans across builds and reloads", function()
		local tab = atlasTab(true)
		local expected = { 26, 40, 68, 80, 20, 41, 55, 69, 73, 25, 42, 75, 82, 86, 24, 46,
			70, 86, 93, 107, 24, 56, 63, 73, 47, 62, 59, 67, 82, 87, 96 }
		assert(#tab.plans == #expected)
		for i, points in ipairs(expected) do assert(tab.plans[i].used == points) end
		assert(tab.plans[31].selected[12887] == 51599 and tab.plans[31].selected[44063] == 20208)
		tab:SelectPlan(31, true)
		tab:AddPlan(true)
		tab:RenamePlan("Maps & Bosses")
		tab:AddPlan(false)
		tab:RenamePlan("Empty")
		local saved = build:SaveDB("code")
		assert(not saved:find("<AtlasPlan", 1, true))
		main.atlasLibrary = nil
		tab = atlasTab(true)
		assert(#tab.plans == 33 and tab.activePlan == 33)
		assert(tab.plans[32].title == "Maps & Bosses" and tab.plans[32].used == 96)
		assert(tab.plan.title == "Empty" and tab.plan.used == 0)
		tab.controls.planSelect:SetSel(31)
		assert(tab.activePlan == 31 and tab.plan.used == 96 and not build.modFlag)
	end)

	it("migrates a legacy build's plans once and omits them from build XML", function()
		local tab = atlasTab(true)
		local oldPlan = AtlasPlan.new(tab.atlas)
		assert(oldPlan:AllocatePath(2461))
		oldPlan.title = "Legacy Atlas"
		local root = assert(common.xml.ParseXML(build:SaveDB("code")))[1]
		root[#root + 1] = oldPlan:Save()
		local legacy = assert(common.xml.ComposeXML(root))
		build.abortSave = true
		loadBuildFromXML(legacy)
		tab = build.atlasTab
		assert(#tab.plans == 32 and tab.plans[32].used == 2)
		assert(not build:SaveDB("code"):find("<AtlasPlan", 1, true))
		tab:SelectPlan(32, true)
		tab.controls.manage:Click()
		runCallback("OnFrame")
		local controls = main.popups[1].controls
		controls.name:SetText("Renamed legacy")
		controls.rename:Click()
		main.atlasLibrary = nil
		build.abortSave = true
		loadBuildFromXML(legacy)
		tab = build.atlasTab
		assert(#tab.plans == 32 and tab.plan.title == "Renamed legacy")
		tab:DeletePlan()
		build.abortSave = true
		loadBuildFromXML(legacy)
		assert(#build.atlasTab.plans == 31)
	end)

end)
