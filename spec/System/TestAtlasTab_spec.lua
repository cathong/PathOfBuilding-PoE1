describe("3.30 Atlas viewer", function()
	local locale = require("Modules.Localization")

	it("opens after Compare, displays the Atlas, and leaves build XML unchanged", function()
		newBuild()
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
		runCallback("OnFrame")
		local saved = build:SaveDB("code")
		local spec, output = build.spec, build.calcsTab.mainOutput.TotalDPS
		local button = build.controls.modeAtlas
		assert(button.anchor.control == build.controls.modeCompare or button:GetPos() > build.controls.modeCompare:GetPos())
		button:Click()
		runCallback("OnFrame")
		assert(not launch.promptMsg, launch.promptMsg)
		local viewer = assert(build.atlasTab)
		assert(build.viewMode == "ATLAS" and viewer.atlas.version == "3.30")
		assert(#viewer.atlas.nodes == 1118 and #viewer.atlas.edges == 1052)
		assert(build.spec == spec and build.calcsTab.mainOutput.TotalDPS == output)
		assert(build:SaveDB("code") == saved)
		build.controls.modeCompare:Click()
		runCallback("OnFrame")
		assert(build.viewMode == "COMPARE" and not launch.promptMsg)
	end)

	it("searches both languages, positions the map and shows localized effects", function()
		local original = locale.language
		locale.SetLanguage("zh-CN")
		newBuild()
		assert(build.controls.modeAtlas:GetProperty("label") == "异界天赋")
		build.controls.modeAtlas:Click()
		runCallback("OnFrame")
		local viewer = assert(build.atlasTab)
		viewer:Search("Thorough Exploration")
		assert(#viewer.matches == 1)
		viewer:Search("全面探险")
		assert(#viewer.matches == 1)
		viewer:FindNext()
		local node = viewer.matches[1]
		assert(node.id == 63753 and viewer.centerX == node.x and viewer.centerY == node.y)
		assert(viewer.zoom > 1)
		local tooltip = viewer:NodeTooltip(node, 730)
		local text = ""
		for _, line in ipairs(tooltip.lines) do text = text .. (line.text or "") end
		assert(text:find("全面探险", 1, true))
		assert(text:find("50", 1, true) and text:find("鬼灵", 1, true))
		viewer:Search("异界异象出现几率")
		assert(#viewer.matches > 0)
		viewer:ResetView()
		assert(viewer.zoom == 1)
		locale.SetLanguage(original)
	end)

	it("has Chinese names, effects, reminders and options for all nodes", function()
		newBuild()
		build.controls.modeAtlas:Click()
		runCallback("OnFrame")
		local atlas = assert(build.atlasTab).atlas
		local function translated(text)
			assert(text == "Atlas Start" or atlas.text.entries[text], text)
		end
		local withOptions = 0
		for _, node in ipairs(atlas.nodes) do
			translated(node.name)
			for _, stat in ipairs(node.stats) do translated(stat) end
			for _, stat in ipairs(node.reminders) do translated(stat) end
			if #node.options > 0 then withOptions = withOptions + 1 end
			for _, option in ipairs(node.options) do
				for _, stat in ipairs(option) do translated(stat) end
			end
		end
		assert(withOptions == 33)
	end)
	it("offers all Atlas categories and combines multi-select highlighting with text search", function()
		newBuild()
		build.controls.modeAtlas:Click()
		runCallback("OnFrame")
		local viewer = assert(build.atlasTab)
		viewer.controls.filters:Click()
		runCallback("OnFrame")
		local popup = main.popups[1]
		local list = popup.controls.list
		local byKey = { }
		for _, value in ipairs(list.list) do byKey[value.key] = value end
		for _, node in ipairs(viewer.atlas.nodes) do
			assert(byKey[node.kind])
			if node.kind == "mastery" then assert(byKey[node.name]) end
		end
		list:OnSelClick(nil, byKey.Breach)
		list:OnSelClick(nil, byKey.Ritual)
		assert(viewer.filterCount == 2)
		assert(viewer.matchIds[19729] and viewer.matchIds[1733] and not viewer.matchIds[63753])
		viewer:Search("Divide and Conquer")
		assert(#viewer.matches == 1 and viewer.matchIds[19729])
		viewer:Search("")
		popup.controls.clear:Click()
		assert(not viewer.highlight and viewer.filterCount == 0)
		popup.controls.close:Click()
	end)

	it("uses one Shift sample for both Atlas panels and renders English verbatim while held", function()
		newBuild()
		build.controls.modeAtlas:Click()
		runCallback("OnFrame")
		local viewer = assert(build.atlasTab)
		viewer.plan = require("Modules.AtlasPlan").new(viewer.atlas)
		local node = viewer.atlas.byId[63753]
		viewer.centerX, viewer.centerY, viewer.zoom = node.x, node.y, 5
		local vp = { x = 312, y = 32, width = 1200, height = 950 }
		viewer:Draw(vp, {})
		local language, readShift, drawRaw = locale.language, locale.shiftHeld, locale.drawRaw
		local cursor, keyDown = GetCursorPos, IsKeyDown
		local pressed, reads, rendered = true, 0, {}
		locale.SetLanguage("zh-CN")
		locale.shiftHeld = function()
			reads = reads + 1
			if reads == 1 then return pressed end
			return not pressed
		end
		locale.drawRaw = function(_, _, _, _, _, text)
			rendered[#rendered + 1] = text
		end
		_G.GetCursorPos = function()
			return vp.x + (vp.width - viewer.summaryWidth) / 2, vp.y + viewer.headerHeight + (vp.height - viewer.headerHeight) / 2
		end
		_G.IsKeyDown = function(key) return key == "SHIFT" and not pressed end
		local ok, err = pcall(function()
			for frame = 1, 13 do
				pressed, reads, rendered = frame < 13, 0, {}
				viewer:Draw(vp, {})
				assert(reads == 1 and viewer.hoverNode == node)
				assert(viewer.tooltip.rawText)
				local text = table.concat(rendered, "\n")
				if pressed then
					assert(text:find("Thorough Exploration", 1, true))
					assert(text:find("Allocate Atlas nodes", 1, true))
					assert(not text:find("全面探险", 1, true))
				else
					assert(text:find("全面探险", 1, true))
					assert(text:find("分配异界天赋后", 1, true))
				end
			end
		end)
		locale.shiftHeld, locale.drawRaw = readShift, drawRaw
		_G.GetCursorPos, _G.IsKeyDown = cursor, keyDown
		locale.SetLanguage(language)
		assert(ok, err)
	end)

end)
