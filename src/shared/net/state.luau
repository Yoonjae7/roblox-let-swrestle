-- A whole match as plain data that can be copied and sent. Inside a match the same table often
-- hangs in several places (a fighter's gun, both ends of a grapple), so copies keep that, and
-- what is sent names the place instead.
local rng = require("../sim/rng")
local rounds = require("../sim/rounds")

local state = {}

local GONE = "\1gone" -- was there, isn't any more
local LINK = "\2" -- "\2player.guns.1": the same table as the one there
local FIRST = { "grapples", "player", "bot" } -- where a table lives when it hangs in several places
local LEAVE = { events = true, emit = true, rng = true, fighters = true }

-- The functions a match needs. Random numbers come from m.seed, so they can be sent and repeated.
function state.attach(m)
	m.seed = m.seed or 1
	m.events = m.events or {}
	m.fighters = { m.player, m.bot }
	m.emit = function(e)
		table.insert(m.events, e)
		rounds.keepScore(m, e)
	end
	m.rng = function()
		m.seed = (m.seed + 1) % 4294967296
		return rng(m.seed * 2654435761 % 4294967296)()
	end
	return m
end

-- A copy to play ahead with.
function state.clone(m)
	local done = {}
	local function copy(t)
		if type(t) ~= "table" then return t end
		local was = done[t]
		if was then return was end
		local new = {}
		done[t] = new
		for k, v in t do new[k] = if type(v) == "table" then copy(v) else v end
		return new
	end
	local new = {}
	for k, v in m do
		if not LEAVE[k] then new[k] = copy(v) end
	end
	return state.attach(new)
end

local function keysOf(t)
	local keys = {}
	for k in t do table.insert(keys, k) end
	table.sort(keys, function(a, b)
		if type(a) == type(b) then return a < b end
		return type(a) == "number"
	end)
	return keys
end

-- Without links in circles: every table once, all other places say where it is.
-- Every key becomes text ("#1" for 1), since a table sent over the network can't mix the two.
function state.pack(m)
	local home = { [m.player] = "player", [m.bot] = "bot" }
	local function put(t, at: string)
		home[t] = at
		local out = {}
		for _, k in keysOf(t) do
			local v = t[k]
			local name = if type(k) == "number" then `#{k}` else k
			if type(v) == "table" then
				out[name] = if home[v] then LINK .. home[v] else put(v, `{at}.{name}`)
			elseif type(v) ~= "function" then
				out[name] = v
			end
		end
		return out
	end
	local out = {}
	for _, k in FIRST do out[k] = put(m[k], k) end
	for _, k in keysOf(m) do
		if LEAVE[k] or out[k] ~= nil then continue end
		local v = m[k]
		if type(v) == "table" then
			out[k] = if home[v] then LINK .. home[v] else put(v, k)
		elseif type(v) ~= "function" then
			out[k] = v
		end
	end
	return out
end

-- Back to a match that can be stepped.
function state.unpack(packed)
	local made, links = {}, {}
	local function take(t, at: string)
		local out = {}
		made[at] = out
		for name, v in t do
			local k = if string.sub(name, 1, 1) == "#" then tonumber(string.sub(name, 2)) else name
			local here = if at == "" then name else `{at}.{name}`
			if type(v) == "table" then
				out[k] = take(v, here)
			elseif type(v) == "string" and string.sub(v, 1, 1) == LINK then
				table.insert(links, { out, k, string.sub(v, 2) })
			else
				out[k] = v
			end
		end
		return out
	end
	local m = take(packed, "")
	for _, l in links do l[1][l[2]] = made[l[3]] end
	return state.attach(m)
end

-- Only what is different. nil when nothing is.
function state.diff(old, new)
	local out = nil
	local function set(k, v)
		out = out or {}
		out[k] = v
	end
	for k, v in new do
		local o = old[k]
		if type(v) == "table" and type(o) == "table" then
			local d = state.diff(o, v)
			if d then set(k, d) end
		elseif type(v) == "table" then
			set(k, { ["\3"] = true, v = v }) -- a whole new table
		elseif v ~= o then
			set(k, v)
		end
	end
	for k in old do
		if new[k] == nil then set(k, GONE) end
	end
	return out
end

-- Puts a difference into an older packed match.
function state.patch(old, d)
	for k, v in d do
		if v == GONE then
			old[k] = nil
		elseif type(v) == "table" then
			if v["\3"] then old[k] = v.v else state.patch(old[k], v) end
		else
			old[k] = v
		end
	end
	return old
end

return state
