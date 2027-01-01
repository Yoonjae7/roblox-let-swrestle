-- What a player wants to do in one step, as 17 bytes.
local Config = require("../Config")
local measure = require("../sim/fighter/measure")

local commands = { SIZE = 17 }

-- Held as long as the key is down.
local HELD = { "sprint", "crouch", "fire", "aim", "block", "kick" }
-- True for one step only: must never get lost.
local PRESSED = { "jump", "reload", "toggleHolster", "inspect", "switchMode", "pickUp", "tackle", "defend" }

local function names(list)
	local out = { "" }
	for name in list do table.insert(out, name) end
	table.sort(out)
	return out
end
local WHEEL = names(Config.throws.list)
local SPECIAL = names(Config.specials.list)

local function clean(x: number): number
	return if x ~= x or math.abs(x) > 1e6 then 0 else x
end

function commands.write(b: buffer, at: number, cmd)
	local bits = 0
	for i, k in HELD do if cmd[k] then bits += 2 ^ (i - 1) end end
	for i, k in PRESSED do if cmd[k] then bits += 2 ^ (i + 7) end end
	buffer.writeu16(b, at, bits)
	buffer.writei8(b, at + 2, math.round(math.clamp(clean(cmd.forward), -1, 1) * 100))
	buffer.writei8(b, at + 3, math.round(math.clamp(clean(cmd.right), -1, 1) * 100))
	buffer.writef32(b, at + 4, clean(cmd.yaw))
	buffer.writef32(b, at + 8, clean(cmd.pitch))
	buffer.writei8(b, at + 12, cmd.pick)
	buffer.writei8(b, at + 13, cmd.slot)
	buffer.writeu8(b, at + 14, table.find(WHEEL, cmd.wheel) or 1)
	buffer.writeu8(b, at + 15, table.find(SPECIAL, cmd.special) or 1)
end

-- Never trusts what came in: anything odd becomes "nothing".
function commands.read(b: buffer, at: number)
	local cmd = measure.emptyCommand() :: any
	local bits = buffer.readu16(b, at)
	for i, k in HELD do cmd[k] = bit32.btest(bits, 2 ^ (i - 1)) end
	for i, k in PRESSED do cmd[k] = bit32.btest(bits, 2 ^ (i + 7)) end
	cmd.forward = math.clamp(buffer.readi8(b, at + 2) / 100, -1, 1)
	cmd.right = math.clamp(buffer.readi8(b, at + 3) / 100, -1, 1)
	cmd.yaw = clean(buffer.readf32(b, at + 4))
	cmd.pitch = math.clamp(clean(buffer.readf32(b, at + 8)), -1.56, 1.56)
	local pick, slot = buffer.readi8(b, at + 12), buffer.readi8(b, at + 13)
	cmd.pick = if pick >= 0 and pick <= 8 then pick else -1
	cmd.slot = if slot == 0 or slot == 1 then slot else -1
	cmd.wheel = WHEEL[buffer.readu8(b, at + 14)] or ""
	cmd.special = SPECIAL[buffer.readu8(b, at + 15)] or ""
	return cmd
end

-- The same command as it travels, so both sides count with exactly the same numbers.
local one = buffer.create(commands.SIZE)
function commands.rounded(cmd)
	commands.write(one, 0, cmd)
	return commands.read(one, 0)
end

-- What someone is probably still doing when nothing new has come: held keys stay, presses don't.
function commands.still(cmd)
	local same = table.clone(cmd)
	for _, k in PRESSED do same[k] = false end
	same.pick, same.slot, same.wheel, same.special = -1, -1, "", ""
	return same
end

-- Two steps in one, without losing a press.
function commands.merge(first, second)
	local both = table.clone(second)
	for _, k in PRESSED do both[k] = first[k] or second[k] end
	for _, k in { "pick", "slot" } do if both[k] == -1 then both[k] = first[k] end end
	for _, k in { "wheel", "special" } do if both[k] == "" then both[k] = first[k] end end
	return both
end

return commands
