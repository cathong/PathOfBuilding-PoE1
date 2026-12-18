describe("Chinese editing and search", function()
	local locale = require("Modules.Localization")
	local utf8 = require("lua-utf8")

	it("preserves committed and pasted UTF-8 and edits entire characters", function()
		local control = new("EditControl"):EditControl(nil, { 0, 0, 200, 20 }, "", nil, nil, 6)
		control:OnChar("裂风")
		local paste = Paste
		_G.Paste = function() return "雷球" end
		local isKeyDown = IsKeyDown
		_G.IsKeyDown = function(key) return key == "CTRL" end
		control:OnKeyDown("v")
		_G.Paste, _G.IsKeyDown = paste, isKeyDown
		assert(control.buf == "裂风雷球")
		control:OnKeyDown("LEFT")
		control:OnKeyDown("BACK")
		assert(control.buf == "裂风球")
		control:OnKeyDown("DELETE")
		assert(control.buf == "裂风")
		control:SelectAll()
		control:OnChar("圣宗开荒")
		assert(control.buf == "圣宗开荒" and utf8.len(control.buf) == 4)
	end)

	it("filters dropdown labels and saved build names or classes", function()
		local dropdown = new("DropDownControl"):DropDownControl(nil, { 0, 0, 200, 20 }, { "Hierophant", "Templar", "自订方案" })
		dropdown:OnSearchChar("圣宗")
		assert(dropdown:GetMatchCount() == 1 and dropdown.searchInfos[1].matches)
		dropdown:OnSearchKeyDown("BACK")
		assert(dropdown.searchTerm == "圣")
		dropdown:ResetSearch()
		dropdown:OnSearchChar("自订")
		assert(dropdown:GetMatchCount() == 1 and dropdown.searchInfos[3].matches)
		local list = require("Modules.BuildListHelpers")
		local entry = { buildName = "裂风开荒", className = "Templar", ascendClassName = "Hierophant" }
		assert(#list.FilterList({ entry }, "", "职业：圣宗 裂风") == 1)
		assert(#list.FilterList({ entry }, "", "class:hierophant 裂风") == 1)
	end)

	it("uses translated skill, passive and item text when the Chinese dictionaries are bundled", function()
		if locale.Term("gems", "Storm Burst", true) == "Storm Burst" then return end
		newBuild()
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
		build.viewMode = "SKILLS"
		runCallback("OnFrame")
		local gem = build.skillsTab.socketGroupList[1].gemList[1]
		assert(gem.gemData.name == "Fireball")
		local control = build.skillsTab.gemSlots[1].nameSpec
		control:BuildList("裂风雷球：闪电")
		assert(control.gems[control.list[1]].name == "Storm Burst")
		control:BuildList("Storm Burst:lightning")
		assert(control.gems[control.list[1]].name == "Storm Burst")
		local node
		for _, passive in pairs(build.spec.nodes) do
			if passive.dn == "Ancestral Bond" then node = passive break end
		end
		assert(node)
		local viewer = build.treeTab.viewer
		viewer.searchParams = { "先祖魂约" }
		assert(viewer:DoesNodeMatchSearchParams(node))
		viewer.searchParams = { "召唤图腾数量上限" }
		assert(viewer:DoesNodeMatchSearchParams(node))
		local db = build.itemsTab.controls.uniqueDB
		local item = new("Item"):Item(main.uniqueDB.byTitle["lightning coil"].raw)
		db.controls.search:SetText("雷语")
		assert(db:DoesItemMatchFilters(item))
	end)
end)
