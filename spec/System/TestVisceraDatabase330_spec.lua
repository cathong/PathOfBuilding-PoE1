describe("Viscera 3.30 canonical database templates", function()
	local engineMain
	before_each(function()
		newBuild()
		engineMain = __mainObject__.main
		while engineMain.visceraDB.loading do runCallback("OnFrame") end
	end)
	local cases = {
		{"Warden's Arm", "+(60-80) to maximum Life", "(5-7)% more Maximum Life"},
		{"Totemic Visage", "(20-30)% chance to Shock", "(10-12)% more Maximum Lightning Damage"},
		{"Crustacean's Claw", "Adds (8-12) to (15-18) Physical Damage to Attacks", "(10-12)% more Maximum Physical Attack Damage"},
	}
	for _, c in ipairs(cases) do
		it("keeps normal and Greater "..c[1].." separate", function()
			local normal = engineMain.visceraDB.list[c[1]]
			local greater = engineMain.visceraDB.list["Greater "..c[1]]
			assert.is_truthy(normal)
			assert.is_truthy(greater)
			assert.are.equal(c[2], normal.implicitModLines[1].line)
			assert.are.equal(c[3], greater.implicitModLines[1].line)
		end)
	end
	it("has 437 noncolliding canonical templates and preserves the ordinary Noble's Head", function()
		local source = data.viscera
		assert.are.equal(437, #source)
		local keys = {}
		for _, raw in ipairs(source) do
			local item = new("Item"):Item(raw, "NORMAL", true)
			item:BuildAndParseRaw()
			assert.is_truthy(engineMain.visceraDB.list[item.name])
			assert.is_nil(keys[item.name], "duplicate database name: "..item.name)
			keys[item.name] = true
		end
		local item = engineMain.visceraDB.list["Noble's Head"]
		assert.are.equal("(12-15)% more Damage against Undead Monsters", item.implicitModLines[1].line)
	end)
end)
