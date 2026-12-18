-- Path of Building
--
-- Class: Search Host
-- Search host
--

---@class SearchHost
local utf8 = require("lua-utf8")
local locale = require("Modules.Localization")
local SearchHostClass = newClass("SearchHost")

function SearchHostClass:SearchHost(listAccessor, valueAccessor, ignoreOrder)
	self.searchListAccessor = listAccessor
	self.valueAccessor = valueAccessor
	self.searchTerm = ""
	self.searchInfos = {}
	self.ignoreOrder = ignoreOrder or false
	return self
end

local function splitWords(s)
	local words = {}
	for word in s:gmatch("%S+") do
		table.insert(words, word)
	end
	return words
end

local function matchWords(searchWords, label, ignoreOrder)
	local value = label:lower()
	local searchInfo = { ranges = {}, matches = true, label = label }
	local lastMatchEnd = 0
	for _, word in ipairs(searchWords) do
		local from, to = string.find(value, word, lastMatchEnd + 1, true)
		if (from) then
			local range = { from = from, to = to }
			table.insert(searchInfo.ranges, range)
			if not ignoreOrder then
				lastMatchEnd = to
			end
		else
			-- at least one search word did not match at least once (respecting order)
			searchInfo.matches = false
		end
	end
	if ignoreOrder then
		-- sort to be in left to right order
		table.sort(searchInfo.ranges, function(a, b)
			return a.from < b.from
		end)
		-- merge overlapping ranges
		local i = 1
		while searchInfo.ranges[i] do
			local this = searchInfo.ranges[i]
			local next = searchInfo.ranges[i + 1]
			if next and next.from <= this.to then
				this.to = math.max(this.to, next.to)
				table.remove(searchInfo.ranges, i + 1)
				-- Check this range again because another range may overlap it.
			else
				i = i + 1
			end
		end
	end
	return searchInfo
end

local function matchTerm(searchTerm, list, valueAccessor, ignoreOrder)
	if not searchTerm or searchTerm == "" or not list then
		return {}
	end

	local searchInfos = {}
	local searchPatterns = splitWords(searchTerm:lower())
	local chinese = searchTerm:find("[\128-\255]")
	for idx, entry in ipairs(list) do
		local label, alias
		if valueAccessor then label, alias = valueAccessor(entry) else label = entry end
		local translated = StripEscapes(locale.Display(alias or label, chinese))
		local result = matchWords(searchPatterns, translated, ignoreOrder)
		if not result.matches and translated ~= label then
			result = matchWords(searchPatterns, label, ignoreOrder)
		end
		searchInfos[idx] = result
	end
	return searchInfos
end

function SearchHostClass:IsSearchActive()
	return self.searchTerm and self.searchTerm ~= ""
end

function SearchHostClass:OnSearchChar(char)
	if char:match("%s") then
		-- don't allow space char if search is empty or last character is already a space char
		if self.searchTerm == "" or self.searchTerm:sub(-1):match("%s") then
			return self
		end
	end
	if not char:match("%c") then
		self.searchTerm = self.searchTerm .. char
		self:UpdateSearch()
	end
	return self
end

function SearchHostClass:OnSearchKeyDown(key)
	if key == "v" and IsKeyDown("CTRL") then
		local text = Paste()
		if text then self:OnSearchChar(text:gsub("%c", "")) end
		return self
	end
	if self:IsSearchActive() and key == "ESCAPE" then
		self:ResetSearch()
		return self
	elseif self:IsSearchActive() and key == "BACK" then
		local last = utf8.next(self.searchTerm, #self.searchTerm + 1, -1)
		self.searchTerm = last and self.searchTerm:sub(1, last - 1) or ""
		self:UpdateSearch()
		return self
	end
end

function SearchHostClass:UpdateMatchCount()
		local matchCount = 0
		for _, info in ipairs(self.searchInfos) do
			if (info and info.matches) then
				matchCount = matchCount + 1
			end
		end
		self.matchCount = matchCount
end

function SearchHostClass:GetMatchCount()
	return self.matchCount
end

function SearchHostClass:UpdateSearch()
	if self.searchListAccessor then
		self.searchInfos = matchTerm(self.searchTerm, self.searchListAccessor(), self.valueAccessor, self.ignoreOrder)
		self:UpdateMatchCount()
	end
end

function SearchHostClass:ResetSearch()
	self.searchTerm = ""
	self.matchCount = 0
	self.searchInfos = {}
end

function SearchHostClass:GetSearchTermPretty()
	local color = self:IsSearchActive() and self.matchCount > 0 and "^xFFFFFF" or "^xFF0000"
	return color .. self.searchTerm
end
