-- Atlas planner. It never uses the character PassiveSpec.
local locale = require("Modules.Localization")
local dkjson = require("dkjson")
local AtlasPlan = require("Modules.AtlasPlan")
local AtlasLibrary = require("Modules.AtlasLibrary")
local min, max, sqrt = math.min, math.max, math.sqrt
local shared
local header = 109
local filterKinds = {
	{ key = "start", label = "Atlas Start" },
	{ key = "normal", label = "Small passives" },
	{ key = "notable", label = "Notables" },
	{ key = "keystone", label = "Keystones" },
	{ key = "mastery", label = "Mastery icons" },
	{ key = "wormhole", label = "Gateways" },
	{ key = "options", label = "Passives with options" },
}

local function loadJSON(path)
	local file = assert(io.open(path, "rb"))
	local raw = file:read("*a")
	file:close()
	return assert(dkjson.decode(raw))
end

local function loadAtlas()
	if not shared then
		local prefix = "Data/Atlas/3_30/"
		local atlas = loadJSON(prefix .. "tree.json")
		atlas.text = loadJSON("Locales/Atlas/3_30.json")
		atlas.categories = { }
		for _, node in ipairs(atlas.nodes) do
			for _, category in ipairs(node.categories or { }) do atlas.categories[category] = true end
		end
		atlas.draft = { }
		for _, entry in ipairs(atlas.text.drafts) do atlas.draft[entry] = true end
		for _, sheet in pairs(atlas.sheets) do
			sheet.handle = NewImageHandle()
			sheet.handle:Load(prefix .. sheet.file, "CLAMP")
		end
		shared = atlas
	end
	return shared
end

local function translated(atlas, english)
	if locale.language == "zh-CN" then
		return atlas.text.entries[english] or locale.Text(english)
	end
	return english
end

local function inside(x, y, w, h)
	return x >= 0 and x < w and y >= 0 and y < h
end

local function line(x1, y1, x2, y2, width)
	local dx, dy = x2 - x1, y2 - y1
	local len = sqrt(dx * dx + dy * dy)
	if len > 0 then
		local nx, ny = -dy * width / len, dx * width / len
		DrawImageQuad(nil, x1 + nx, y1 + ny, x2 + nx, y2 + ny, x2 - nx, y2 - ny, x1 - nx, y1 - ny)
	end
end

local function sprite(atlas, key, x, y, diameter)
	local icon = atlas.icons[key]
	if not icon then return false end
	local sheet = atlas.sheets[icon[1]]
	local u, v, w, h = icon[2], icon[3], icon[4], icon[5]
	local scale = diameter / max(w, h)
	DrawImage(sheet.handle, x - w * scale / 2, y - h * scale / 2, w * scale, h * scale,
		u / sheet.width, v / sheet.height, (u + w) / sheet.width, (v + h) / sheet.height)
	return true
end

local size = { start = 240, normal = 62, notable = 92, keystone = 137, mastery = 134, wormhole = 144 }
local frame = { normal = "frameNormal", notable = "frameNotable", keystone = "frameKeystone", wormhole = "frameWormhole" }
local class = newClass("AtlasTab", "ControlHost", "Control")

function class:AtlasTab()
	self:ControlHost()
	self:Control()
	self.atlas = loadAtlas()
	if not main.atlasLibrary or main.atlasLibrary.userPath ~= main.userPath then
		main.atlasLibrary = AtlasLibrary.Open(self.atlas, main.userPath)
	end
	self.library = main.atlasLibrary
	self.plans, self.activePlan = self.library.plans, self.library.active
	self.plan = self.plans[self.activePlan]
	self.filters, self.filterCount = { }, 0
	self.headerHeight = header
	self.showTotals = true
	self.tooltip = new("Tooltip"):Tooltip()
	self.marker = NewImageHandle()
	self.marker:Load("Assets/small_ring.png", "CLAMP")
	self:ResetView()
	self:Search("")
	self.controls.search = new("EditControl"):EditControl({"TOPLEFT", self, "TOPLEFT"},
		{ 12, 32, 200, 21 }, "", nil, nil, 128, function(text) self:Search(text) end, 14, false, true)
	self.controls.search.inactiveText = locale.Label("Search Atlas")
	self.controls.search.width = function() return max(85, min(200, (self.width or 720) - 375)) end
	self.controls.find = new("ButtonControl"):ButtonControl({"LEFT", self.controls.search, "RIGHT"},
		{ 5, 0, 83, 21 }, locale.Label("Find Next"), function() self:FindNext() end)
	self.controls.find.enabled = function() return #self.matches > 0 end
	self.controls.minus = new("ButtonControl"):ButtonControl({"LEFT", self.controls.find, "RIGHT"},
		{ 10, 0, 25, 21 }, "-", function() self:Zoom(1 / 1.35) end)
	self.controls.plus = new("ButtonControl"):ButtonControl({"LEFT", self.controls.minus, "RIGHT"},
		{ 4, 0, 25, 21 }, "+", function() self:Zoom(1.35) end)
	self.controls.reset = new("ButtonControl"):ButtonControl({"LEFT", self.controls.plus, "RIGHT"},
		{ 7, 0, 84, 21 }, locale.Label("Fit Atlas"), function() self:ResetView() end)
	self.controls.totals = new("ButtonControl"):ButtonControl({"TOPRIGHT", self, "TOPRIGHT"},
		{ -12, 32, 105, 21 }, locale.Label("Atlas Totals"), function() self.showTotals = not self.showTotals end)
	self.controls.totals.locked = function() return self.showTotals end
	self.controls.totals.shown = function() return self.width and self.width >= 470 end
	self.controls.planSelect = new("DropDownControl"):DropDownControl({"TOPLEFT", self, "TOPLEFT"},
		{ 12, 58, 195, 21 }, { }, function(index) self:SelectPlan(index, true) end)
	self.controls.manage = new("ButtonControl"):ButtonControl({"LEFT", self.controls.planSelect, "RIGHT"},
		{ 5, 0, 86, 21 }, locale.Label("Manage"), function() self:OpenPlans() end)
	self.controls.filters = new("ButtonControl"):ButtonControl({"LEFT", self.controls.manage, "RIGHT"},
		{ 6, 0, 119, 21 }, function()
			local label = locale.Text("Atlas Filters")
			return self.filterCount > 0 and label .. " (" .. self.filterCount .. ")" or label
		end, function() self:OpenFilters() end)
	self.controls.undo = new("ButtonControl"):ButtonControl({"LEFT", self.controls.filters, "RIGHT"},
		{ 8, 0, 55, 21 }, locale.Label("Undo"), function() self:Restore(false) end)
	self.controls.redo = new("ButtonControl"):ButtonControl({"LEFT", self.controls.undo, "RIGHT"},
		{ 4, 0, 55, 21 }, locale.Label("Redo"), function() self:Restore(true) end)
	self.controls.undo.enabled = function() return #self.plan.undo > 0 end
	self.controls.redo.enabled = function() return #self.plan.redo > 0 end
	self.controls.undo.shown = function() return self.width and self.width >= 560 end
	self.controls.redo.shown = self.controls.undo.shown
	self:RefreshPlans()
	self.controls.summaryScroll = new("ScrollBarControl"):ScrollBarControl({"TOPRIGHT", self, "TOPRIGHT"},
		{ -5, header + 33, 14, 0 }, 72, "VERTICAL", true)
	self.controls.summaryScroll.height = function() return max(1, (self.height or 150) - header - 38) end
	self.controls.summaryScroll.shown = function() return (self.summaryWidth or 0) > 0 and self.controls.summaryScroll.enabled end
	if self.library.loadError then self:ShowSaveError(self.library.loadError) end
	return self
end

function class:PlanName(index)
	return self.plans[index].title or string.format(locale.Text("Atlas plan %d"), index)
end

function class:RefreshPlans()
	local labels = { }
	for index in ipairs(self.plans) do labels[index] = self:PlanName(index) end
	self.controls.planSelect:SetList(labels)
	self.controls.planSelect.selIndex = self.activePlan
end

function class:SelectPlan(index, changed)
	if not self.plans[index] then return end
	self.activePlan, self.plan = index, self.plans[index]
	self.controls.planSelect.selIndex = index
	self.summaryKey, self.status = nil, nil
	self.controls.summaryScroll.offset = 0
	if changed then
		self.library.active = index
		self:SaveLibrary()
	end
end

function class:ShowSaveError(reason)
	self.status = locale.Text("Could not save shared Atlas plans.") .. " " .. tostring(reason)
end

function class:SaveLibrary()
	local ok, reason = self.library:Save()
	if not ok then self:ShowSaveError(reason) end
end

function class:ImportLegacyPlans(xml)
	local ok, reason = self.library:ImportLegacy(xml)
	if ok then self:RefreshPlans() else self:ShowSaveError(reason) end
	return ok
end

function class:AddPlan(duplicate)
	local plan = AtlasPlan.new(self.atlas)
	if duplicate then
		plan:Load(self.plan:Save())
		plan.title = string.format(locale.Text("%s (copy)"), self:PlanName(self.activePlan))
	end
	self.plans[#self.plans + 1] = plan
	self:SelectPlan(#self.plans, true)
	self:RefreshPlans()
end

function class:RenamePlan(title)
	title = title:match("^%s*(.-)%s*$"):gsub("%^", "")
	self.plan.title = title ~= "" and title or nil
	self:SaveLibrary()
	self:RefreshPlans()
end

function class:DeletePlan()
	if #self.plans <= 1 then return end
	table.remove(self.plans, self.activePlan)
	self:SelectPlan(min(self.activePlan, #self.plans), true)
	self:RefreshPlans()
end

function class:OpenPlans()
	local controls = { }
	local width = 474
	controls.name = new("EditControl"):EditControl({"TOPLEFT", nil, "TOPLEFT"},
		{ 12, 29, width - 24, 22 }, self:PlanName(self.activePlan), nil, nil, 64)
	local function button(x, y, text, callback)
		return new("ButtonControl"):ButtonControl({"TOPLEFT", nil, "TOPLEFT"},
			{ x, y, 106, 22 }, locale.Label(text), callback)
	end
	controls.rename = button(12, 61, "Rename", function()
		self:RenamePlan(controls.name.buf)
		main:ClosePopup()
	end)
	controls.newPlan = button(126, 61, "New Atlas plan", function()
		self:AddPlan(false)
		main:ClosePopup()
	end)
	controls.duplicate = button(240, 61, "Duplicate", function()
		self:AddPlan(true)
		main:ClosePopup()
	end)
	controls.delete = button(354, 61, "Delete", function()
		main:ClosePopup()
		main:OpenConfirmPopup("Delete Atlas plan", locale.Text("Delete the current Atlas plan?"), locale.Text("Delete"),
			function() self:DeletePlan() end)
	end)
	controls.delete.enabled = function() return #self.plans > 1 end
	controls.reset = button(12, 92, "Reset allocations", function()
		if self.plan.used > 0 then
			self.plan:Change({ }, 0)
			self.status = nil
			self:SaveLibrary()
		end
		main:ClosePopup()
	end)
	controls.reset.enabled = function() return self.plan.used > 0 end
	controls.cancel = button(354, 92, "Close", function() main:ClosePopup() end)
	main:OpenPopup(width, 125, "Manage shared Atlas plans", controls, "rename", "name", "cancel")
end

function class:Restore(redo)
	local from, to = self.plan.undo, self.plan.redo
	if redo then from, to = to, from end
	if self.plan:Restore(from, to) then
		self.status = nil
		self:SaveLibrary()
	end
end

function class:ToggleFilter(key)
	self.filters[key] = not self.filters[key] or nil
	self.filterCount = self.filterCount + (self.filters[key] and 1 or -1)
	self:UpdateMatches()
end

function class:ClearFilters()
	self.filters, self.filterCount = { }, 0
	self:UpdateMatches()
end

function class:OpenFilters()
	local controls, choices = { }, { }
	for _, kind in ipairs(filterKinds) do choices[#choices + 1] = kind end
	choices[#choices + 1] = { key = "uncategorized", label = "General and travel" }
	local mechanics = { }
	for name in pairs(self.atlas.categories) do
		mechanics[#mechanics + 1] = { key = name, label = translated(self.atlas, name) }
	end
	table.sort(mechanics, function(a, b) return a.label < b.label end)
	for _, category in ipairs(mechanics) do choices[#choices + 1] = category end
	local width, height = min(main.screenW - 24, 420), min(main.screenH - 35, 530)
	local list = new("ListControl"):ListControl({"TOPLEFT", nil, "TOPLEFT"}, { 12, 43, width - 24, height - 85 }, 23,
		"VERTICAL", false, choices)
	controls.list = list
	list.GetRowValue = function(_, _, _, value)
		return (self.filters[value.key] and "^xA8D687[x]  " or "^7[  ]  ") .. locale.Text(value.label)
	end
	list.OnSelClick = function(_, _, value) self:ToggleFilter(value.key) end
	list.OnSelKeyDown = function(_, _, value, key)
		if key == "SPACE" then self:ToggleFilter(value.key) end
	end
	controls.hint = new("LabelControl"):LabelControl({"TOPLEFT", nil, "TOPLEFT"}, { 13, 22, 0, 14 },
		locale.Label("Click to toggle · Matches any selected type"))
	controls.clear = new("ButtonControl"):ButtonControl({"TOPLEFT", nil, "TOPLEFT"}, { 12, height - 32, 95, 21 },
		locale.Label("Clear All"), function() self:ClearFilters() end)
	controls.close = new("ButtonControl"):ButtonControl({"TOPRIGHT", nil, "TOPRIGHT"}, { -12, height - 32, 85, 21 },
		locale.Label("Done"), function() main:ClosePopup() end)
	main:OpenPopup(width, height, "Atlas Filters", controls, "close", nil, "close")
end

function class:ResetView()
	local b = self.atlas.bounds
	self.centerX, self.centerY = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
	self.zoom, self.dragging, self.pressed = 1, false, false
end

function class:Search(text)
	self.query = text:match("^%s*(.-)%s*$"):lower()
	self:UpdateMatches()
end

function class:MatchesFilter(node)
	if self.filterCount == 0 or self.filters[node.kind] then return true end
	if self.filters.options and #node.options > 0 then return true end
	if self.filters.uncategorized and not node.categories and node.kind ~= "start" then return true end
	for _, category in ipairs(node.categories or { }) do
		if self.filters[category] then return true end
	end
	return false
end

function class:UpdateMatches()
	self.matches, self.matchIds, self.matchIndex = { }, { }, 0
	self.highlight = self.query ~= "" or self.filterCount > 0
	if not self.highlight then return end
	local function matches(value)
		return value:lower():find(self.query, 1, true)
			or (self.atlas.text.entries[value] or ""):lower():find(self.query, 1, true)
	end
	for _, node in ipairs(self.atlas.nodes) do
		local match = self.query == "" or matches(node.name)
		for _, list in ipairs({ node.stats, node.reminders }) do
			for _, value in ipairs(list) do match = match or matches(value) end
		end
		for _, option in ipairs(node.options) do
			for _, value in ipairs(option) do match = match or matches(value) end
		end
		if match and self:MatchesFilter(node) then
			self.matches[#self.matches + 1] = node
			self.matchIds[node.id] = true
		end
	end
end

function class:FindNext()
	if #self.matches == 0 then return end
	self.matchIndex = self.matchIndex % #self.matches + 1
	local node = self.matches[self.matchIndex]
	self.centerX, self.centerY = node.x, node.y
	self.zoom = max(self.zoom, 3.25)
end

function class:Zoom(multiplier, x, y)
	local nextZoom = max(1, min(14, self.zoom * multiplier))
	if x and self.baseScale then
		local offset = (1 / self.zoom - 1 / nextZoom) / self.baseScale
		self.centerX = self.centerX + x * offset
		self.centerY = self.centerY + y * offset
	end
	self.zoom = nextZoom
end

function class:SetNode(id, option, choices)
	local before = self.plan.revision
	local ok, reason = self.plan:AllocatePath(id, choices or { [id] = option })
	self.status = not ok and reason or nil
	if self.plan.revision ~= before then self:SaveLibrary() end
	return ok
end

function class:ClickNode(node, button)
	self.status = nil
	if button == "RIGHTBUTTON" then
		local ok, reason = self.plan:Refund(node.id)
		if ok then self:SaveLibrary() else self.status = reason end
		return
	end
	if self.plan.selected[node.id] ~= nil and #node.options == 0 then return end
	local path, reason = self.plan:PathTo(node.id)
	if not path then self.status = reason return end
	local options, choices = { }, { }
	for i = #path, 1, -1 do
		local step = self.atlas.byId[path[i]]
		if #step.options > 0 then options[#options + 1] = step end
	end
	if #path == 0 then options[1] = node end
	local function ask(index)
		if not options[index] then
			self:SetNode(node.id, nil, choices)
			return
		end
		self:OpenNodeOptions(options[index], function(option)
			choices[options[index].id] = option
			ask(index + 1)
		end)
	end
	ask(1)
end

function class:OpenNodeOptions(node, onApply)
	local labels, controls = { }, { }
	local index = 1
	for i, list in ipairs(node.options) do
		local translatedList = { }
		for _, stat in ipairs(list) do translatedList[#translatedList + 1] = translated(self.atlas, stat) end
		labels[i] = i .. ". " .. table.concat(translatedList, " / ")
		if self.plan.selected[node.id] == node.optionIds[i] then index = i end
	end
	local width = min(645, main.screenW - 40)
	controls.options = new("DropDownControl"):DropDownControl({"TOPLEFT", nil, "TOPLEFT"}, { 12, 35, width - 24, 23 }, labels)
	controls.options:SetSel(index, true)
	controls.options.tooltipFunc = function(tip, _, _, value)
		tip:Clear()
		tip.maxWidth = min(520, width - 20)
		if value then tip:AddLine(15, value) end
	end
	controls.apply = new("ButtonControl"):ButtonControl(nil, { -100, 79, 90, 22 }, locale.Label("Apply"), function()
		local option = node.optionIds[controls.options.selIndex]
		main:ClosePopup()
		onApply(option)
	end)
	controls.cancel = new("ButtonControl"):ButtonControl(nil, { 10, 79, 90, 22 }, locale.Label("Cancel"), function() main:ClosePopup() end)
	main:OpenPopup(width, 110, translated(self.atlas, node.name), controls, "apply", "options", "cancel")
end

local function amount(value)
	return string.format("%.8f", math.abs(value)):gsub("0+$", ""):gsub("%.$", "")
end

local function withTotal(text, number, value, kind)
	if not number then return end
	local matches = 0
	local result = text:gsub(kind == "percent" and "(%d+%.?%d*)(%%)" or "(%d+%.?%d*)()", function(n, suffix)
		if tonumber(n) == tonumber(number) then
			matches = matches + 1
			return value .. (type(suffix) == "string" and suffix or "")
		end
		return n .. (type(suffix) == "string" and suffix or "")
	end)
	if matches == 1 then return result end
end

function class:SummaryLines(width, original)
	if original == nil then original = locale.ShowOriginal() end
	local key = table.concat({ self.plan.revision, width, locale.language, tostring(original) }, ":")
	if self.summaryKey == key then return self.summaryLines end
	local lines = { }
	local function add(text, color)
		for _, lineText in ipairs(locale.WrapCjk(color .. text, width, function(value)
			return locale.WidthRaw(14, "VAR", value)
		end)) do
			lines[#lines + 1] = lineText
		end
	end
	local function display(text) return original and text or translated(self.atlas, text) end
	local function qualifier(chosen)
		if not chosen then return "" end
		local list = { }
		for _, value in ipairs(chosen) do list[#list + 1] = display(value) end
		return " — " .. table.concat(list, " / ")
	end
	local totals, details = self.plan:Summary()
	if self.plan.used == 0 then
		add(display("Allocate Atlas nodes to see their modifiers."), "^8")
	end
	if #totals > 0 then
		add(display("Combined numeric modifiers"), "^xEAC37A")
		for _, row in ipairs(totals) do
			local example = (row.value < 0 and row.negative or row.positive) or row.negative
			local text = display(example.text)
			local suffix = row.sources > 1 and ("  ^8×" .. row.sources) or ""
			if row.sources > 1 then
				local total = amount(row.value)
				local updated = withTotal(text, example.number, total, row.kind)
				if updated then
					text = updated
				else
					local n = (row.value < 0 and "-" or "+") .. total .. (row.kind == "percent" and "%" or "")
					text = string.format(display("Atlas total %s · Example: %s"), n, text)
				end
			end
			add(text .. qualifier(row.chosen) .. suffix, "^7")
		end
	end
	if #details > 0 then
		if #totals > 0 then lines[#lines + 1] = "" end
		add(display("Separate effects"), "^xEAC37A")
		for _, row in ipairs(details) do
			add(display(row.node) .. " · " .. display(row.text) .. qualifier(row.chosen), "^7")
		end
	end
	self.summaryKey, self.summaryLines = key, lines
	return lines
end

function class:DrawSummary(x, y, w, h, original)
	if w <= 0 then return end
	SetDrawColor(0.11, 0.12, 0.15)
	DrawImage(nil, x, y, w, h)
	SetDrawColor(0.29, 0.28, 0.27)
	DrawImage(nil, x, y, 1, h)
	locale.DrawRaw(x + 12, y + 8, "LEFT", 16, "VAR", "^xEAC37A" .. (original and "Atlas Totals" or locale.Text("Atlas Totals")))
	local lines = self:SummaryLines(w - 36, original)
	local scroll = self.controls.summaryScroll
	local rowHeight = 18
	local height = h - 38
	scroll:SetContentDimension(#lines * rowHeight, height)
	SetViewport(x + 12, y + 33, w - 34, height)
	local start = math.floor(scroll.offset / rowHeight) + 1
	for i = start, min(#lines, start + math.ceil(height / rowHeight)) do
		locale.DrawRaw(0, (i - 1) * rowHeight - scroll.offset, "LEFT", 14, "VAR", lines[i])
	end
	SetViewport()
end

function class:NodeTooltip(node, width, showOriginal)
	if showOriginal == nil then showOriginal = locale.ShowOriginal() end
	local tip = self.tooltip
	tip:Clear()
	tip.rawText = true
	tip.maxWidth = min(510, width - 12)
	local draft = false
	local function display(text)
		draft = draft or self.atlas.draft[text]
		return showOriginal and text or translated(self.atlas, text)
	end
	tip:AddLine(18, "^xEAC37A" .. display(node.name))
	if not showOriginal and locale.language == "zh-CN" and translated(self.atlas, node.name) ~= node.name then
		tip:AddLine(12, "^8" .. node.name)
	end
	for _, stat in ipairs(node.stats) do tip:AddLine(15, "^7" .. display(stat)) end
	for index, option in ipairs(node.options) do
		tip:AddSeparator(4)
		local selected = self.plan.selected[node.id] == node.optionIds[index]
		tip:AddLine(13, (selected and "^xA8D687" or "^xEAC37A") .. (showOriginal and "Atlas option" or locale.Text("Atlas option")) .. " " .. index
			.. (selected and (" · " .. (showOriginal and "Selected" or locale.Text("Selected"))) or ""))
		for _, stat in ipairs(option) do tip:AddLine(15, "^7" .. display(stat)) end
	end
	for _, reminder in ipairs(node.reminders) do tip:AddLine(13, "^8" .. display(reminder)) end
	if draft and not showOriginal and locale.language == "zh-CN" then
		tip:AddLine(12, "^xD1A85F" .. locale.Text("Preview translation · Hold Shift for English"))
	end
	return tip
end

function class:Draw(vp, events)
	local h = vp.height - header
	if vp.width < 90 or h < 90 then return end
	-- The summary and hovered node must use the same modifier sample.
	local original = locale.ShowOriginal()
	self.x, self.y, self.width, self.height = vp.x, vp.y, vp.width, vp.height
	self.summaryWidth = self.showTotals and vp.width >= 470 and min(430, max(218, math.floor(vp.width * 0.35))) or 0
	local w = vp.width - self.summaryWidth
	self:ProcessControlsInput(events, vp)
	local b = self.atlas.bounds
	self.baseScale = min(w / (b[3] - b[1] + 550), h / (b[4] - b[2] + 550))
	local cx, cy = GetCursorPos()
	local mx, my = cx - vp.x, cy - vp.y - header
	local overMap = inside(mx, my, w, h)
	local overSummary = self.summaryWidth > 0 and inside(mx - w, my, self.summaryWidth, h)
	local click
	for id, event in pairsSortByKey(events) do
		if event.type == "KeyDown" and IsKeyDown("CTRL") and (event.key == "z" or event.key == "y") then
			self:Restore(event.key == "y" or IsKeyDown("SHIFT"))
			events[id] = nil
		elseif event.type == "KeyDown" and IsKeyDown("CTRL") and event.key == "f" then
			self:SelectControl(self.controls.search)
			events[id] = nil
		elseif overMap and event.type == "KeyDown" and event.key == "LEFTBUTTON" then
			self.pressed, self.dragging, self.lastX, self.lastY = true, false, cx, cy
			events[id] = nil
		elseif event.type == "KeyUp" and event.key == "LEFTBUTTON" and self.pressed then
			if overMap and not self.dragging and math.abs(self.lastX - cx) <= 4 and math.abs(self.lastY - cy) <= 4 then
				click = event.key
			end
			self.pressed, self.dragging = false, false
			events[id] = nil
		elseif overMap and event.type == "KeyUp" and event.key == "RIGHTBUTTON" then
			click = event.key
			events[id] = nil
		elseif event.type == "KeyUp" and (event.key == "WHEELUP" or event.key == "WHEELDOWN") then
			local up = event.key == "WHEELUP"
			if overMap then
				self:Zoom(up and 1.25 or 0.8, mx - w / 2, my - h / 2)
				events[id] = nil
			elseif overSummary then
				self.controls.summaryScroll:Scroll(up and -1 or 1)
				events[id] = nil
			end
		end
	end
	local scale = self.baseScale * self.zoom
	if not IsKeyDown("LEFTBUTTON") then self.pressed, self.dragging = false, false end
	if self.pressed and (self.dragging or math.abs(self.lastX - cx) > 4 or math.abs(self.lastY - cy) > 4) then
		self.dragging = true
		self.centerX = self.centerX + (self.lastX - cx) / scale
		self.centerY = self.centerY + (self.lastY - cy) / scale
		self.lastX, self.lastY = cx, cy
	end
	self.centerX = max(b[1], min(b[3], self.centerX))
	self.centerY = max(b[2], min(b[4], self.centerY))
	local ox, oy = w / 2 - self.centerX * scale, h / 2 - self.centerY * scale

	local hover, hoverDist
	if overMap and not self.dragging and not self.controls.planSelect.dropped and #main.popups == 0 then
		for _, node in ipairs(self.atlas.nodes) do
			local x, y = node.x * scale + ox, node.y * scale + oy
			local d = max(3, size[node.kind] * scale)
			local dist = (mx - x) ^ 2 + (my - y) ^ 2
			if dist <= max(5, d / 2 + 2) ^ 2 and (not hoverDist or dist < hoverDist) then
				hover, hoverDist = node, dist
			end
		end
	end

	local route, cost, blocked = { }
	if hover and not self.plan:Active(hover.id) and hover.kind ~= "mastery" then
		local path, reason, points, from = self.plan:PathTo(hover.id)
		if path then
			for i, id in ipairs(path) do route[id] = path[i + 1] or from end
		end
		cost, blocked = points, reason
	end

	SetViewport(vp.x, vp.y + header, w, h)
	SetDrawColor(0.07, 0.083, 0.10)
	DrawImage(nil, 0, 0, w, h)
	for edgeIndex, points in ipairs(self.atlas.edges) do
		local ends = self.atlas.edgeEnds[edgeIndex]
		local thickness = max(0.36, min(0.9, 3 * scale))
		if route[ends[1]] == ends[2] or route[ends[2]] == ends[1] then
			SetDrawColor(0.45, 0.88, 1)
			thickness = max(0.64, min(1.35, 4 * scale))
		elseif self.plan:Active(ends[1]) and self.plan:Active(ends[2]) then
			SetDrawColor(1, 0.75, 0.34)
			thickness = max(0.88, min(1.65, 5 * scale))
		else
			SetDrawColor(0.20, 0.22, 0.25)
		end
		for i = 1, #points - 2, 2 do
			local x1, y1 = points[i] * scale + ox, points[i + 1] * scale + oy
			local x2, y2 = points[i + 2] * scale + ox, points[i + 3] * scale + oy
			if max(x1, x2) >= 0 and min(x1, x2) <= w and max(y1, y2) >= 0 and min(y1, y2) <= h then
				line(x1, y1, x2, y2, thickness)
			end
		end
	end
	for _, node in ipairs(self.atlas.nodes) do
		local x, y = node.x * scale + ox, node.y * scale + oy
		if x >= -28 and x <= w + 28 and y >= -28 and y <= h + 28 then
			local d = max(3, size[node.kind] * scale)
			local match, active = self.matchIds[node.id], self.plan:Active(node.id)
			local onRoute = route[node.id] ~= nil
			if match then
				if self.filterCount > 0 then SetDrawColor(0.65, 0.93, 0.40, 0.85) else SetDrawColor(0.62, 0.67, 1, 0.85) end
				local ring = max(6, d * 1.18)
				DrawImage(self.marker, x - ring, y - ring, ring * 2, ring * 2)
			end
			-- Tint both the icon and its frame. Searching only adds an outer marker.
			local shade = active and 1 or onRoute and 0.74 or 0.49
			local opacity = (not self.highlight or active or match or onRoute) and 1 or 0.54
			SetDrawColor(shade, shade, shade, opacity)
			if not sprite(self.atlas, node.icon, x, y, d) then
				DrawImage(self.marker, x - d / 2, y - d / 2, d, d)
			end
			if frame[node.kind] and d >= 5 then sprite(self.atlas, frame[node.kind], x, y, d * 1.42) end
			if onRoute or (active and node.kind ~= "start") then
				if active then SetDrawColor(1, 0.79, 0.38, 1) else SetDrawColor(0.45, 0.88, 1, 0.86) end
				local ring = max(4, d * 0.88)
				DrawImage(self.marker, x - ring, y - ring, ring * 2, ring * 2)
			end
		end
	end
	SetViewport()

	SetDrawColor(0.11, 0.12, 0.15)
	DrawImage(nil, vp.x, vp.y, vp.width, header)
	SetDrawColor(0.27, 0.27, 0.29)
	DrawImage(nil, vp.x, vp.y + header - 1, vp.width, 1)
	locale.DrawRaw(vp.x + 12, vp.y + 7, "LEFT", 18, "VAR", "^xEAC37A" .. locale.Text("Atlas Passive Tree") .. "  ^7" .. self.atlas.version)
	if click and hover then self:ClickNode(hover, click) end
	local points = string.format(locale.Text("Atlas points: %d / %d used · %d left"),
		self.plan.used, self.atlas.totalPoints, self.atlas.totalPoints - self.plan.used)
	locale.DrawRaw(vp.x + vp.width - 12, vp.y + 10, "RIGHT", 14, "VAR", "^xEAC37A" .. points)
	local hint = self.status and locale.Text(self.status) or
		(not self.highlight and locale.Text("Click to allocate shortest path · Right-click to refund · Ctrl+Z to undo") or
			string.format(locale.Text("Atlas matches: %d"), #self.matches))
	locale.DrawRaw(vp.x + 12, vp.y + 86, "LEFT", 13, "VAR", (self.status and "^xEAC37A" or "^8") .. hint)
	self:DrawSummary(vp.x + w, vp.y + header, self.summaryWidth, h, original)
	self:DrawControls(vp)
	self.hoverNode = hover
	if hover and not click then
		local tip = self:NodeTooltip(hover, vp.width, original)
		if cost then tip:AddLine(13, "^x8DE0FF" .. string.format(original and "Path costs %d Atlas points" or locale.Text("Path costs %d Atlas points"), cost)) end
		if blocked then tip:AddLine(13, "^xEAC37A" .. (original and blocked or locale.Text(blocked))) end
		tip:Draw(cx, cy, 5, 12, vp)
	end
end
