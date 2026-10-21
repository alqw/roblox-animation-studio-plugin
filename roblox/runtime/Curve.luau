-- Cubic temporal curves. Slopes are value units/second, influences are fractions.
local Curve = {}
local EPS = 1e-7
function Curve.cubic(a, b, c, d, u)
	local v = 1 - u
	return a * v * v * v + 3 * b * v * v * u + 3 * c * v * u * u + d * u * u * u
end
function Curve.derivative(a, b, c, d, u)
	local v = 1 - u
	return 3 * ((b - a) * v * v + 2 * (c - b) * v * u + (d - c) * u * u)
end
function Curve.influences(a, b)
	local x = math.clamp(a or 1 / 3, 0.0001, 0.9999)
	local y = math.clamp(b or 1 / 3, 0.0001, 0.9999)
	-- Ordered time handles guarantee a single-valued curve and finite velocity.
	if x + y > 0.9999 then
		local s = 0.9999 / (x + y)
		x *= s
		y *= s
	end
	return x, y
end
function Curve.parameter(x1, x2, x)
	local lo, hi, u = 0, 1, math.clamp(x, 0, 1)
	for _ = 1, 30 do
		local v = Curve.cubic(0, x1, x2, 1, u)
		if math.abs(v - x) < 1e-10 then
			break
		end
		if v < x then
			lo = u
		else
			hi = u
		end
		local slope = Curve.derivative(0, x1, x2, 1, u)
		local nextU = if math.abs(slope) > EPS then u - (v - x) / slope else -1
		u = if nextU > lo and nextU < hi then nextU else (lo + hi) * 0.5
	end
	return u
end
function Curve.segment(t0, v0, t1, v1, time, mode, outSlope, inSlope, outInfluence, inInfluence)
	local dt = t1 - t0
	if dt <= EPS then
		return v1, 0
	end
	local x = math.clamp((time - t0) / dt, 0, 1)
	if mode == 'Constant' then
		return if x >= 1 then v1 else v0, 0
	end
	local secant = (v1 - v0) / dt
	if mode ~= 'Bezier' then
		return v0 + (v1 - v0) * x, secant
	end
	local a, b = Curve.influences(outInfluence, inInfluence)
	local p1 = v0 + (outSlope or secant) * dt * a
	local p2 = v1 - (inSlope or secant) * dt * b
	local u = Curve.parameter(a, 1 - b, x)
	local dx = Curve.derivative(0, a, 1 - b, 1, u) * dt
	return Curve.cubic(v0, p1, p2, v1, u), Curve.derivative(v0, p1, p2, v1, u) / math.max(dx, EPS)
end
function Curve.interval(keys, time)
	if #keys == 0 then
		return nil
	end
	if time < keys[1].time then
		return keys[1], nil, 1
	end
	local lo, hi = 1, #keys
	while lo < hi do
		local m = math.ceil((lo + hi) / 2)
		if keys[m].time <= time then
			lo = m
		else
			hi = m - 1
		end
	end
	return keys[lo], keys[lo + 1], lo
end
function Curve.slope(keys, index, component)
	local a, b = keys[math.max(1, index - 1)], keys[math.min(#keys, index + 1)]
	if a == b then
		return 0
	end
	return (b.value[component] - a.value[component]) / math.max(b.time - a.time, EPS)
end
function Curve.sample(keys, time, component, segmentIndex)
	local a, b, i = Curve.interval(keys, time)
	if segmentIndex then
		i = segmentIndex
		a, b = keys[i], keys[i + 1]
	end
	if not a then
		return nil, 0
	end
	if not b then
		return a.value[component], 0
	end
	local va, vb = a.value[component], b.value[component]
	local sa = if a.handleMode == 'Auto'
		then Curve.slope(keys, i, component)
		else a.outSlope and a.outSlope[component]
	local sb = if b.handleMode == 'Auto'
		then Curve.slope(keys, i + 1, component)
		else b.inSlope and b.inSlope[component]
	return Curve.segment(a.time, va, b.time, vb, time, a.interpolation, sa, sb, a.outInfluence, b.inInfluence)
end
function Curve.ease(key, which, count)
	key.interpolation = 'Bezier'
	key.handleMode = 'Free'
	key.inSlope = key.inSlope or {}
	key.outSlope = key.outSlope or {}
	for c = 1, count do
		if which ~= 'Out' then
			key.inSlope[c] = 0
		end
		if which ~= 'In' then
			key.outSlope[c] = 0
		end
	end
	if which ~= 'Out' then
		key.inInfluence = 1 / 3
	end
	if which ~= 'In' then
		key.outInfluence = 1 / 3
	end
end
function Curve.unwrap(angle, previous)
	return previous + (angle - previous + 180) % 360 - 180
end

-- Spatial cubic + arc-length table. Geometry is independent of temporal easing.
local function distance(a, b)
	local s = 0
	for i = 1, 3 do
		s += (a[i] - b[i]) ^ 2
	end
	return math.sqrt(s)
end
function Curve.point(a, b, c, d, u)
	local p = {}
	for i = 1, 3 do
		p[i] = Curve.cubic(a[i], b[i], c[i], d[i], u)
	end
	return p
end
function Curve.arc(a, b, c, d, tolerance)
	local points = { { u = 0, s = 0, p = a } }
	local function subdivide(u0, p0, u1, p1, depth)
		local um = (u0 + u1) * 0.5
		local pm = Curve.point(a, b, c, d, um)
		local q1 = Curve.point(a, b, c, d, (u0 + um) * 0.5)
		local q3 = Curve.point(a, b, c, d, (um + u1) * 0.5)
		local poly = distance(p0, q1) + distance(q1, pm) + distance(pm, q3) + distance(q3, p1)
		-- Bound both geometric error and parameter spacing, including straight cubics.
		if depth < 15 and (poly - distance(p0, p1) > (tolerance or 0.0001) or u1 - u0 > 1 / 64) then
			subdivide(u0, p0, um, pm, depth + 1)
			subdivide(um, pm, u1, p1, depth + 1)
		else
			table.insert(points, { u = u1, p = p1, s = points[#points].s + distance(points[#points].p, p1) })
		end
	end
	subdivide(0, a, 1, d, 0)
	return { points = points, length = points[#points].s, a = a, b = b, c = c, d = d }
end
function Curve.atDistance(arc, s)
	local points = arc.points
	s = math.clamp(s, 0, arc.length)
	local lo, hi = 1, #points
	while lo < hi do
		local m = math.ceil((lo + hi) / 2)
		if points[m].s <= s then
			lo = m
		else
			hi = m - 1
		end
	end
	local a, b = points[lo], points[math.min(lo + 1, #points)]
	local u = a.u + (b.u - a.u) * (s - a.s) / math.max(b.s - a.s, EPS)
	return Curve.point(arc.a, arc.b, arc.c, arc.d, u), u
end
return Curve
