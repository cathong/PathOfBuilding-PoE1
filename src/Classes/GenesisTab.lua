-- Keepers of the Flame's Genesis Tree is independent of character and Atlas trees.
local locale = require("Modules.Localization")
local GenesisTree = require("Modules.GenesisTree")
local min, max, sqrt = math.min, math.max, math.sqrt
local class = newClass("GenesisTab", "ControlHost", "Control")

local function text(english, chinese)
	return locale.language == "zh-CN" and chinese or english
end

function class:GenesisTab(userPath)
	self:ControlHost()
	self:Control()
	self.branches = GenesisTree.Branches()
	self.planPath = userPath .. "GenesisPlans.json"
	self.tooltip = new("Tooltip"):Tooltip()
	self.marker = NewImageHandle()
	self.marker:Load("Assets/small_ring.png", "CLAMP")

	local labels = { }
	for _, branch in ipairs(self.branches) do labels[#labels + 1] = text(branch.name, branch.zh) end
	self.controls.branch = new("DropDownControl"):DropDownControl({ "TOPLEFT", self, "TOPLEFT" },
		{ 12, 32, 109, 22 }, labels, function(index) self:ShowBranch(index) end)
	self.controls.preset = new("DropDownControl"):DropDownControl({ "LEFT", self.controls.branch, "RIGHT" },
		{ 7, 0, 222, 22 }, { }, function(index) self:ShowPlan(index) end)
	self.controls.fit = new("ButtonControl"):ButtonControl({ "LEFT", self.controls.preset, "RIGHT" },
		{ 7, 0, 57, 22 }, text("Fit", "适应"), function() self:ResetView() end)
	self.controls.save = new("ButtonControl"):ButtonControl({ "LEFT", self.controls.fit, "RIGHT" },
		{ 7, 0, 75, 22 }, text("Save As", "另存方案"), function() self:OpenSave() end)
	self:ShowBranch(2)
	return self
end

function class:RefreshChoices()
	local entries, labels = { }, { }
	local function add(name, keys)
		entries[#entries + 1] = { name = name, keys = keys }
		labels[#labels + 1] = name .. "  ·  " .. #keys .. "/" .. self.branch.totalPoints
	end
	for _, preset in ipairs(self.branch.presets) do add(text(preset[1], preset[2]), preset[3]) end
	local saved = GenesisTree.ReadPlans(self.planPath)
	for _, entry in ipairs(saved or { }) do
		if entry.branch == self.branch.key then add(entry.name, entry.nodes) end
	end
	add(text("Blank tree", "空白方案"), { })
	self.choices = entries
	self.controls.preset:SetList(labels)
	self.readError = not saved and text("Could not read saved plans.", "无法读取已保存方案。") or nil
end

function class:ShowBranch(index)
	self.branch = self.branches[index]
	self.controls.branch:SetSel(index, true)
	self:RefreshChoices()
	self:ShowPlan(1)
	self:ResetView()
end

function class:ShowPlan(index)
	self.plan = assert(GenesisTree.NewPlan(self.branch, self.choices[index].keys))
	self.controls.preset:SetSel(index, true)
	self.dirty, self.status = false, nil
end

function class:ResetView()
	local b = self.branch.bounds
	self.centerX, self.centerY = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
	self.zoom, self.pressed, self.dragging = 1, false, false
end

function class:OpenSave()
	local controls = { }
	local width = 340
	controls.name = new("EditControl"):EditControl({ "TOPLEFT", nil, "TOPLEFT" },
		{ 15, 32, width - 30, 22 }, "", nil, nil, 72)
	controls.name.inactiveText = text("Plan name", "方案名称")
	controls.ok = new("ButtonControl"):ButtonControl(nil, { -80, 65, 74, 22 }, text("Save", "保存"), function()
		local name = StripEscapes(controls.name.buf):match("^%s*(.-)%s*$")
		local saved = GenesisTree.SavePlan(self.planPath, name, self.plan)
		if saved then
			self:RefreshChoices()
			self:ShowPlan(#self.choices - 1)
			self.status = text("Plan saved.", "方案已保存。")
		else
			self.status = text("Could not save the plan. Check user-folder access and saved plans.", "方案保存失败，请检查用户目录权限和方案文件。")
		end
		main:ClosePopup()
	end)
	controls.ok.enabled = function() return controls.name.buf:find("%S") end
	controls.cancel = new("ButtonControl"):ButtonControl(nil, { 7, 65, 74, 22 }, text("Cancel", "取消"), function() main:ClosePopup() end)
	main:OpenPopup(width, 98, text("Save Genesis Plan", "保存起源之树方案"), controls, "ok", "name", "cancel")
end

local errors = {
	["Atlas point limit reached."] = { "Point limit reached.", "该树点数已用完。" },
	["Allocate a connected Atlas node first."] = { "Allocate a connected node first.", "先分配相连的节点。" },
	["Refund dependent Atlas nodes first."] = { "Refund dependent nodes first.", "先退掉依赖这个节点的天赋。" },
}

function class:ClickNode(node, refund)
	if node.kind == "start" then return end
	local revision = self.plan.revision
	local ok, reason
	if refund then ok, reason = self.plan:Refund(node.id) else ok, reason = self.plan:Allocate(node.id) end
	if revision ~= self.plan.revision then self.dirty = true end
	self.status = not ok and errors[reason] and text(unpack(errors[reason])) or nil
end

function class:NodeTooltip(node, width)
	local tip = self.tooltip
	tip:Clear()
	tip.maxWidth = min(410, width - 20)
	local chinese = locale.language == "zh-CN" and not IsKeyDown("SHIFT")
	tip:AddLine(16, "^xF4CD81" .. (chinese and node.zh or node.name))
	if chinese and node.name ~= node.zh then tip:AddLine(12, "^7" .. node.name) end
	for index, stat in ipairs(node.stats) do
		tip:AddLine(14, "^7" .. (chinese and node.zhStats[index] or stat))
	end
	if node.kind == "start" then
		tip:AddLine(13, "^8" .. text("Starting point · Free", "树的起点 · 不消耗点数"))
	elseif node.kind == "choice" then
		tip:AddLine(13, "^8" .. text("Confirm selector behaviour in game.", "词缀选择器的实际限制以客户端为准。"))
	end
	return tip
end

local function line(x1, y1, x2, y2, width)
	local dx, dy = x2 - x1, y2 - y1
	local len = sqrt(dx * dx + dy * dy)
	if len > 0 then
		local nx, ny = -dy * width / len, dx * width / len
		DrawImageQuad(nil, x1 + nx, y1 + ny, x2 + nx, y2 + ny, x2 - nx, y2 - ny, x1 - nx, y1 - ny)
	end
end

function class:MapInput(events, onMap, x, y, scale, offsetX, offsetY)
	local click
	for id, event in pairsSortByKey(events) do
		if onMap and event.type == "KeyDown" and event.key == "LEFTBUTTON" then
			self.pressed, self.dragging, self.lastX, self.lastY = true, false, x, y
			events[id] = nil
		elseif self.pressed and event.type == "KeyUp" and event.key == "LEFTBUTTON" then
			if onMap and not self.dragging and math.abs(x - self.lastX) <= 4 and math.abs(y - self.lastY) <= 4 then
				click = event.key
			end
			self.pressed, self.dragging = false, false
			events[id] = nil
		elseif onMap and event.type == "KeyUp" then
			if event.key == "RIGHTBUTTON" then
				click = event.key
				events[id] = nil
			elseif event.key == "WHEELUP" or event.key == "WHEELDOWN" then
				local zoom = max(1, min(8, self.zoom * (event.key == "WHEELUP" and 1.25 or 0.8)))
				local shift = (1 - self.zoom / zoom) / scale
				self.centerX = self.centerX + offsetX * shift
				self.centerY = self.centerY + offsetY * shift
				self.zoom = zoom
				events[id] = nil
			end
		end
	end
	if not IsKeyDown("LEFTBUTTON") then self.pressed, self.dragging = false, false end
	if self.pressed and (self.dragging or math.abs(x - self.lastX) > 4 or math.abs(y - self.lastY) > 4) then
		self.centerX = self.centerX + (self.lastX - x) / scale
		self.centerY = self.centerY + (self.lastY - y) / scale
		self.lastX, self.lastY, self.dragging = x, y, true
	end
	local b = self.branch.bounds
	self.centerX = max(b[1], min(b[3], self.centerX))
	self.centerY = max(b[2], min(b[4], self.centerY))
	return click
end

function class:DrawMap(vp, header, events)
	local w, h = vp.width, vp.height - header
	local cx, cy = GetCursorPos()
	local mx, my = cx - vp.x, cy - vp.y - header
	local dropdown = self.controls.branch.dropped or self.controls.preset.dropped
	local onMap = not dropdown and mx >= 0 and mx < w and my >= 0 and my < h
	local b = self.branch.bounds
	local fit = min(w / (b[3] - b[1] + 300), h / (b[4] - b[2] + 300))
	local click = self:MapInput(events, onMap, cx, cy, fit * self.zoom, mx - w / 2, my - h / 2)
	local scale = fit * self.zoom
	local ox, oy = w / 2 - self.centerX * scale, h / 2 - self.centerY * scale

	SetViewport(vp.x, vp.y + header, w, h)
	SetDrawColor(0.065, 0.08, 0.11)
	DrawImage(nil, 0, 0, w, h)
	for _, edge in ipairs(self.branch.edgeEnds) do
		local a, b = self.branch.nodes[edge[1]], self.branch.nodes[edge[2]]
		local active = self.plan:Active(a.id) and self.plan:Active(b.id)
		if active then SetDrawColor(0.94, 0.68, 0.31) else SetDrawColor(0.24, 0.28, 0.35) end
		line(ox + a.x * scale, oy + a.y * scale, ox + b.x * scale, oy + b.y * scale, active and 1.35 or 0.6)
	end
	local hover, distance
	for _, node in ipairs(self.branch.nodes) do
		local x, y = ox + node.x * scale, oy + node.y * scale
		if x >= -30 and y >= -30 and x <= w + 30 and y <= h + 30 then
			local start = node.kind == "start"
			local active = self.plan:Active(node.id)
			local r = max(5, min(19, (start and 62 or node.kind == "normal" and 27 or 42) * scale))
			if start then
				SetDrawColor(0.39, 0.78, 0.84)
			elseif active then
				SetDrawColor(1, 0.76, 0.39)
			else
				SetDrawColor(0.39, 0.44, 0.53)
			end
			DrawImage(self.marker, x - r, y - r, 2 * r, 2 * r)
			if active then DrawImage(nil, x - 2, y - 2, 4, 4) end
			local d = (mx - x)^2 + (my - y)^2
			if onMap and not self.dragging and d <= max(8, r + 3)^2 and (not distance or d < distance) then
				hover, distance = node, d
			end
		end
	end
	SetViewport()
	if click and hover then self:ClickNode(hover, click == "RIGHTBUTTON") end
	return hover, cx, cy
end

function class:Draw(vp, events)
	local header = 79
	if vp.width < 70 or vp.height < header + 35 then return end
	self.x, self.y, self.width, self.height = vp.x, vp.y, vp.width, vp.height
	local preset = self.controls.preset
	local presetWidth = max(90, min(330, vp.width - 277))
	if preset.width ~= presetWidth then
		-- The drop-down shares its numeric width with its expanded hitbox.
		preset.width = presetWidth
		preset:CheckDroppedWidth(preset.enableDroppedWidth)
	end
	self:ProcessControlsInput(events, vp)
	local hover, cx, cy = self:DrawMap(vp, header, events)
	SetDrawColor(0.11, 0.13, 0.17)
	DrawImage(nil, vp.x, vp.y, vp.width, header)
	locale.DrawRaw(vp.x + 12, vp.y + 8, "LEFT", 17, "VAR",
		"^xF4CD81" .. text("Genesis Tree", "守护者修道院 · 起源之树") .. "  ^7" .. GenesisTree.version)
	locale.DrawRaw(vp.x + vp.width - 12, vp.y + 9, "RIGHT_X", 14, "VAR",
		"^xF4CD81" .. string.format(text("Points %d / %d", "已用 %d / %d 点"), self.plan.used, self.branch.totalPoints))
	local hint = self.status or self.readError or (self.dirty and text("Modified · Save As to keep this plan", "方案已修改 · 用「另存方案」保存"))
		or text("Left-click to allocate · Right-click to refund · Drag to pan · Scroll to zoom",
			"左键分配 · 右键退点 · 拖动平移 · 滚轮缩放")
	locale.DrawRaw(vp.x + 12, vp.y + 61, "LEFT", 13, "VAR", (self.status and "^xF4CD81" or "^7") .. hint)
	self:DrawControls(vp)
	if hover then self:NodeTooltip(hover, vp.width):Draw(cx, cy, 5, 12, vp) end
end
