-- The same random numbers as the web game, so both can be compared step by step.
local function imul(a: number, b: number): number
	a, b = bit32.band(a, 0xFFFFFFFF), bit32.band(b, 0xFFFFFFFF)
	local high, low = bit32.rshift(a, 16), bit32.band(a, 0xFFFF)
	return bit32.band(bit32.lshift(bit32.band(high * bit32.band(b, 0xFFFF) + low * bit32.rshift(b, 16), 0xFFFF), 16) + low * bit32.band(b, 0xFFFF), 0xFFFFFFFF)
end

return function(seed: number): () -> number
	local a = bit32.band(seed, 0xFFFFFFFF)
	return function()
		a = bit32.band(a + 0x6d2b79f5, 0xFFFFFFFF)
		local t = imul(bit32.bxor(a, bit32.rshift(a, 15)), bit32.bor(1, a))
		t = bit32.bxor(bit32.band(t + imul(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(61, t)), 0xFFFFFFFF), t)
		return bit32.bxor(t, bit32.rshift(t, 14)) / 4294967296
	end
end
