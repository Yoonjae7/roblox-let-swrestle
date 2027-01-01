--!strict
-- The little marks under the cross of a scope: how far a bullet has dropped after that many metres.
local marks = {}

-- Metres a level bullet has fallen after this distance, slowing down included.
function marks.fall(spec: any, metres: number, speedScale: number, dropScale: number): number
	local h = 1 / 120
	local x, y, vx, vy = 0, 0, spec.bulletSpeed * speedScale, 0
	local slow, drop = math.exp(-spec.bulletDrag * h), spec.bulletDrop * dropScale
	while x < metres do
		local part = math.min(1, (metres - x) / (vx * h))
		x += vx * h * part
		y += (vy * h + 0.5 * drop * h * h) * part
		vy = (vy + drop * h) * slow
		vx *= slow
	end
	return y
end

-- For each of spec.scope.marks: how far under the middle it is, as a part of half the screen's height.
function marks.list(spec: any, fov: number, bullets: any): { number }
	local half, list = math.tan(math.rad(fov) / 2) / spec.aimZoom, {}
	for i, metres in spec.scope.marks or {} do list[i] = marks.fall(spec, metres, bullets.speedScale, bullets.dropScale) / metres / half end
	return list
end

return marks
