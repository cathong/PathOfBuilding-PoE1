local AtlasPlan = require("Modules.AtlasPlan")
local presets = require("Data.Atlas.3_30.Presets")
local library = { }
library.__index = library

local replaceFile = os.rename
if jit.os == "Windows" then
	local ffi = require("ffi")
	ffi.cdef[[
		int __stdcall MoveFileExA(const char *source, const char *destination, unsigned long flags);
		unsigned long __stdcall GetLastError(void);
	]]
	local kernel = ffi.load("kernel32")
	local MOVEFILE_REPLACE_EXISTING = 1
	replaceFile = function(source, destination)
		if kernel.MoveFileExA(source, destination, MOVEFILE_REPLACE_EXISTING) ~= 0 then return true end
		return nil, "MoveFileEx failed (" .. tonumber(kernel.GetLastError()) .. ")"
	end
end

local function defaultPlans(atlas)
	local plans = { }
	for _, recipe in ipairs(presets) do
		local working = AtlasPlan.new(atlas)
		local stage = 1
		for _, target in ipairs(recipe.targets) do
			assert(working:AllocatePath(target, recipe.choices))
			local checkpoint = recipe.stages[stage]
			if checkpoint and working.used == checkpoint[1] then
				local plan = AtlasPlan.new(atlas)
				plan:Load(working:Save())
				plan.title = string.format("%s（%d点）", checkpoint[2], plan.used)
				plans[#plans + 1] = plan
				stage = stage + 1
			end
		end
		assert(stage == #recipe.stages + 1, "Atlas preset route points have changed")
	end
	return plans
end

function library.Open(atlas, userPath)
	local self = setmetatable({
		atlas = atlas, userPath = userPath, path = userPath .. "AtlasPlans.xml",
		plans = { }, imported = { }, active = 1,
	}, library)
	local xml, err = common.xml.LoadXMLFile(self.path)
	local root = xml and xml[1]
	if not root then
		if xml or (err and not err:find("No such file or directory", 1, true)) then
			self.loadError = err or "Empty Atlas plan library"
		end
	elseif root.elem ~= "AtlasPlans" or root.attrib.version ~= atlas.version then
		self.loadError = "Unrecognised Atlas plan library version"
	else
		for _, entry in ipairs(root) do
			if type(entry) == "table" and entry.elem == "AtlasPlan" and entry.attrib.version == atlas.version then
				local plan = AtlasPlan.new(atlas)
				plan:Load(entry)
				self.plans[#self.plans + 1] = plan
			elseif type(entry) == "table" and entry.elem == "Imported" and entry.attrib.key then
				self.imported[entry.attrib.key] = true
			else
				self.loadError = "Unrecognised entry in Atlas plan library"
			end
		end
		self.active = math.max(1, math.min(#self.plans, math.floor(tonumber(root.attrib.activePlan) or 1)))
	end
	if #self.plans == 0 then self.plans = defaultPlans(atlas) end
	return self
end

function library:Save()
	if self.loadError then return nil, self.loadError end
	local xml = { elem = "AtlasPlans", attrib = { version = self.atlas.version, activePlan = tostring(self.active) } }
	for _, plan in ipairs(self.plans) do xml[#xml + 1] = plan:Save() end
	for key in pairsSortByKey(self.imported) do
		xml[#xml + 1] = { elem = "Imported", attrib = { key = key } }
	end
	local contents, err = common.xml.ComposeXML(xml)
	if not contents then return nil, err end
	local temporary = self.path .. ".tmp"
	local file, openError = io.open(temporary, "wb")
	if not file then return nil, openError end
	local written, writeError = file:write(contents)
	local closed, closeError = file:close()
	if not written or not closed then
		os.remove(temporary)
		return nil, writeError or closeError
	end
	local renamed, renameError = replaceFile(temporary, self.path)
	if not renamed then os.remove(temporary) end
	return renamed, renameError
end

-- Record the original plan content so reopening an old build cannot restore
-- a plan the user has since renamed, edited, or deleted in the library.
local function keyFor(plan)
	local title = plan.title or ""
	local key = { tostring(#title) .. ":" .. title }
	for id, option in pairsSortByKey(plan.selected) do key[#key + 1] = id .. "=" .. option end
	return common.sha1(table.concat(key, ";"))
end

function library:ImportLegacy(xml)
	local pending = { }
	for _, entry in ipairs(xml.elem == "AtlasPlan" and { xml } or xml) do
		if type(entry) ~= "table" or entry.elem ~= "AtlasPlan" or entry.attrib.version ~= self.atlas.version then
			return false, "Unrecognised legacy Atlas plan"
		end
		local plan = AtlasPlan.new(self.atlas)
		plan:Load(entry)
		if plan.used ~= #entry then return false, "Invalid legacy Atlas plan nodes" end
		if plan.used > 0 or plan.title then
			local key = keyFor(plan)
			if not self.imported[key] then pending[key] = plan end
		end
	end
	if not next(pending) then return true end
	local existing, count = { }, #self.plans
	for _, plan in ipairs(self.plans) do existing[keyFor(plan)] = true end
	for key, plan in pairsSortByKey(pending) do
		self.imported[key] = true
		if not existing[key] then self.plans[#self.plans + 1] = plan end
	end
	local ok, err = self:Save()
	if not ok then
		for key in pairs(pending) do self.imported[key] = nil end
		for index = #self.plans, count + 1, -1 do self.plans[index] = nil end
	end
	return ok, err
end

return library
