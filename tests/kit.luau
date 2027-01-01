-- Compares the Luau rules with what the web game did, and counts tests.
local kit = { failed = 0, passed = 0 }

function kit.test(name: string, run: () -> ())
	local ok, why = xpcall(run, function(e) return `{e}\n{debug.traceback(nil, 2)}` end)
	if ok then kit.passed += 1 else kit.failed += 1 end
	print(if ok then `ok    {name}` else `FAIL  {name}\n      {why}`)
end

-- Every value in `want` must be in `got`. Numbers may differ by `slack`. Returns the first difference, or nil.
function kit.difference(got: any, want: any, slack: number?, path: string?): string?
	local at = path or "value"
	if type(want) == "table" then
		if type(got) ~= "table" then return `{at}: {got}, wanted a table` end
		for k, v in want do
			local d = kit.difference(got[k], v, slack, `{at}.{k}`)
			if d then return d end
		end
		return nil
	end
	if type(want) == "number" and type(got) == "number" then
		return if got == want or math.abs(got - want) <= (slack or 1e-6) then nil else `{at}: {got}, wanted {want}`
	end
	return if got == want then nil else `{at}: {got}, wanted {want}`
end

function kit.same(got: any, want: any, slack: number?, what: string?)
	local d = kit.difference(got, want, slack, what)
	if d then error(d, 2) end
end

function kit.finish()
	print(`{kit.passed} passed, {kit.failed} failed`)
	if kit.failed > 0 then error("tests failed", 0) end
end

return kit
