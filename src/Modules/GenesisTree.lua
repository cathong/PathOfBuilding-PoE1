-- Genesis Tree data and plans. The four branches have separate point budgets.
local dkjson = require("dkjson")
local AtlasPlan = require("Modules.AtlasPlan")
local GenesisTree = { version = "3.30" }
local dataPath = "Data/Genesis/3_30/"
local branches, byKey
local replaceFile = os.rename

if jit.os == "Windows" then
	local ffi = require("ffi")
	ffi.cdef[[
		int __stdcall MoveFileExA(const char *, const char *, unsigned long);
		unsigned long __stdcall GetLastError(void);
	]]
	local kernel = ffi.load("kernel32")
	local replaceExisting = 1
	replaceFile = function(source, destination)
		if kernel.MoveFileExA(source, destination, replaceExisting) ~= 0 then return true end
		return nil, "MoveFileEx failed (" .. tonumber(kernel.GetLastError()) .. ")"
	end
end

local function isArray(value)
	local shape = getmetatable(value)
	return shape and shape.__jsontype == "array"
end

function GenesisTree.Branches()
	if branches then return branches, byKey end
	local file = assert(io.open(dataPath .. "tree.json", "rb"))
	local raw = file:read("*a")
	file:close()
	local catalog = assert(dkjson.decode(raw))
	local presets = LoadModule(dataPath .. "Presets")
	branches, byKey = { }, { }
	for _, entry in ipairs(catalog) do
		local branch = {
			key = entry.key, name = entry.name, zh = entry.zh, totalPoints = entry.points,
			nodes = { }, nodeIds = { }, edgeEnds = { }, presets = assert(presets[entry.key]),
			bounds = { math.huge, math.huge, -math.huge, -math.huge },
		}
		for id, row in ipairs(entry.nodes) do
			local key, name, zh, x, y, kind, stats, zhStats = unpack(row)
			branch.nodes[id] = {
				id = id, key = key, name = name, zh = zh, x = x, y = y, kind = kind,
				stats = stats, zhStats = zhStats, optionIds = { },
			}
			branch.nodeIds[key] = id
			local bounds = branch.bounds
			bounds[1], bounds[2] = math.min(bounds[1], x), math.min(bounds[2], y)
			bounds[3], bounds[4] = math.max(bounds[3], x), math.max(bounds[4], y)
		end
		for _, edge in ipairs(entry.edges) do
			branch.edgeEnds[#branch.edgeEnds + 1] = { assert(branch.nodeIds[edge[1]]), assert(branch.nodeIds[edge[2]]) }
		end
		branches[#branches + 1], byKey[branch.key] = branch, branch
	end
	return branches, byKey
end

function GenesisTree.NewPlan(branch, keys)
	local plan = AtlasPlan.new(branch)
	if type(keys) ~= "table" then return nil end
	for _, key in ipairs(keys) do
		local id = branch.nodeIds[key]
		if not id or plan.selected[id] ~= nil or not plan:Allocate(id) then return nil end
	end
	return plan
end

function GenesisTree.SelectedKeys(plan)
	-- Walk the allocated paths from the root so saved nodes can be allocated in order.
	local keys, queue, seen = { }, { unpack(plan.atlas.starts) }, { }
	for _, id in ipairs(queue) do seen[id] = true end
	local index = 1
	while index <= #queue do
		for _, id in ipairs(plan.atlas.links[queue[index]]) do
			if not seen[id] and plan.selected[id] ~= nil then
				seen[id] = true
				queue[#queue + 1] = id
				keys[#keys + 1] = plan.atlas.byId[id].key
			end
		end
		index = index + 1
	end
	return keys
end

function GenesisTree.ReadPlans(path)
	local file, err, code = io.open(path, "rb")
	if not file then
		if code == 2 then return { } end
		return nil, err
	end
	local raw = file:read("*a")
	file:close()
	local data = raw and dkjson.decode(raw)
	if type(data) ~= "table" or data.version ~= GenesisTree.version or not isArray(data.plans) then
		return nil, "Invalid Genesis plan file"
	end
	local _, catalog = GenesisTree.Branches()
	for _, entry in ipairs(data.plans) do
		local branch = type(entry) == "table" and catalog[entry.branch]
		if not branch or type(entry.name) ~= "string" or not isArray(entry.nodes) or not GenesisTree.NewPlan(branch, entry.nodes) then
			return nil, "Invalid Genesis plan"
		end
	end
	return data.plans
end

function GenesisTree.SavePlan(path, name, plan)
	-- Reread the file as other open build tabs can save plans too.
	local plans, err = GenesisTree.ReadPlans(path)
	if not plans then return nil, err end
	plans[#plans + 1] = { name = name, branch = plan.atlas.key, nodes = GenesisTree.SelectedKeys(plan) }
	local temp = path .. ".tmp"
	local file
	file, err = io.open(temp, "wb")
	if not file then return nil, err end
	local written, writeErr = file:write(dkjson.encode({ version = GenesisTree.version, plans = plans }, { indent = true }))
	local closed, closeErr = file:close()
	if not written or not closed then
		os.remove(temp)
		return nil, writeErr or closeErr
	end
	local renamed, renameErr = replaceFile(temp, path)
	if not renamed then
		os.remove(temp)
		return nil, renameErr
	end
	return plans
end

return GenesisTree
