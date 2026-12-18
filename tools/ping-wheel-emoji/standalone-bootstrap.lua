-- SPDX-License-Identifier: GPL-2.0-or-later
-- Build-time template. The generator supplies embedded.modules, embedded.assets, and cachePath.
local function decodeAsset(encoded)
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local lookup = {}
	for i = 1, #alphabet do
		lookup[alphabet:byte(i)] = i - 1
	end
	encoded = encoded:gsub("%s", "")
	assert(#encoded % 4 == 0, "Invalid embedded asset length")
	local result = {}
	for i = 1, #encoded, 4 do
		local a, b, c, d = encoded:byte(i, i + 3)
		a, b = lookup[a], lookup[b]
		assert(a and b, "Invalid embedded asset encoding")
		result[#result + 1] = string.char(a * 4 + math.floor(b / 16))
		if c ~= 61 then
			c = assert(lookup[c], "Invalid embedded asset encoding")
			result[#result + 1] = string.char((b % 16) * 16 + math.floor(c / 4))
			if d ~= 61 then
				d = assert(lookup[d], "Invalid embedded asset encoding")
				result[#result + 1] = string.char((c % 4) * 64 + d)
			end
		end
	end
	return table.concat(result)
end

local function readCached(path)
	local handle = io.open(path, "rb")
	if not handle then
		return nil
	end
	local data = handle:read("*a")
	handle:close()
	return data
end

function embedded.texturePath(path)
	local name = path:match("^:[nl]:LuaUI/Images/emoji_wheel/([%w_]+%.[%w]+)$")
	assert(name, "Unexpected bundled texture path")
	return ":n:" .. embedded.cachePath .. name
end

function embedded.prepare()
	assert(type(VFS.ZlibDecompress) == "function", "BAR's zlib decoder is unavailable")
	assert(type(VFS.CalculateHash) == "function", "BAR's asset hash support is unavailable")
	Spring.CreateDir(embedded.cachePath)
	for _, asset in ipairs(embedded.assets) do
		embedded.currentAsset = asset.name
		assert(asset.name:match("^[%w_]+%.png$") or asset.name:match("^[%w_]+%.dds$"), "Invalid asset name")
		local path = embedded.cachePath .. asset.name
		local cached = readCached(path)
		if not cached or #cached ~= asset.size or VFS.CalculateHash(cached, 1) ~= asset.sha512 then
			local data = assert(VFS.ZlibDecompress(decodeAsset(asset.data)), "Cannot decode embedded artwork")
			assert(
				#data == asset.size and VFS.CalculateHash(data, 1) == asset.sha512,
				"Embedded artwork integrity check failed"
			)
			local handle, reason = io.open(path, "wb")
			assert(handle, "Cannot create image cache: " .. tostring(reason))
			local written, writeReason = handle:write(data)
			local closed, closeReason = handle:close()
			assert(written and closed, "Cannot save image cache: " .. tostring(writeReason or closeReason))
		end
	end
	embedded.currentAsset = nil
end
