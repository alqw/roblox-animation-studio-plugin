local Timeline = require('../roblox/editor/Timeline')
local function key(id, time)
	return { id = id, time = time, value = { time }, outSlope = { 4 } }
end
local function clip(keys)
	return { duration = 5, fps = 30, tracks = { { keys = keys } } }
end
local checked = 0
local function close(a, b)
	checked += 1
	assert(math.abs(a - b) < 1e-6, tostring(a) .. ' != ' .. tostring(b))
end
local function valid(c)
	for _, track in c.tracks do
		local last = -math.huge
		for _, k in track.keys do
			checked += 1
			assert(k.time >= 0 and k.time <= c.duration and k.time > last, 'Invalid key order or bounds')
			last = k.time
		end
	end
end
local c = clip({ key('a', 0), key('b', 1), key('c', 2) })
Timeline.apply(c, { a = true, b = true }, Timeline.plan(c, { a = true, b = true }, -100, nil, true))
valid(c)
close(c.tracks[1].keys[2].time, 1)
Timeline.apply(c, { a = true, b = true }, Timeline.plan(c, { a = true, b = true }, 100, nil, true))
valid(c)
close(c.tracks[1].keys[2].time, 4)
close(c.tracks[1].keys[3].time, 5)
c = clip({ key('a', 0), key('b', 1), key('c', 2) })
Timeline.apply(c, { b = true }, Timeline.plan(c, { b = true }, 1, nil, true))
valid(c)
assert(
	#c.tracks[1].keys == 2 and c.tracks[1].keys[2].id == 'b',
	'Moved key must replace the occupied destination'
)
c = clip({ key('a', 0.014), key('b', 0.02), key('c', 0.04) })
local selected = { a = true, b = true, c = true }
Timeline.apply(c, selected, Timeline.plan(c, selected, 0.34, nil, true))
valid(c)
close(c.tracks[1].keys[2].time - c.tracks[1].keys[1].time, 0.006)
c = clip({ key('a', 0.1), key('b', 2), key('c', 4) })
selected = { a = true, b = true, c = true }
local plan = Timeline.plan(c, selected, 0, 0.00001, true)
Timeline.apply(c, selected, plan)
valid(c)
assert(#c.tracks[1].keys == 3, 'Compression must preserve every selected key')
close(c.tracks[1].keys[1].outSlope[1], 4 / plan.scale)
local magnetic = clip({ key('marker', 1.017), key('b', 3) })
close(Timeline.snap(magnetic, 1.04, true, 0.08), 1.017)
close(Timeline.snap(magnetic, 1.04, false, 0.08), 1.04)
close(Timeline.snap(magnetic, 1.2, true, 0.01), 1.2)
close(Timeline.snap(magnetic, 1.01, true, 0.08, { marker = true }), 1)
close(Timeline.snap(magnetic, 1.24, true, 0.08, nil, 1.25), 1.25)
math.randomseed(7003)
for _ = 1, 1500 do
	c = clip({ key('a', 0.1), key('b', 0.3), key('c', 1), key('d', 2), key('e', 4.9) })
	selected = {}
	for _, k in c.tracks[1].keys do
		if math.random() > 0.3 then
			selected[k.id] = true
		end
	end
	local scale = if math.random() > 0.5 then 0.0001 + math.random() * 100 else nil
	plan = Timeline.plan(c, selected, math.random() * 30 - 15, scale, math.random() > 0.5)
	Timeline.apply(c, selected, plan)
	valid(c)
	for id in selected do
		local exists = false
		for _, k in c.tracks[1].keys do
			if k.id == id then
				exists = true
			end
		end
		assert(exists, 'Retiming lost a selected key')
	end
end
print(
	'Timeline passed: '
		.. checked
		.. ' checks; occupied times, group limits, sub-frame keys, compression, velocity and magnetic snapping'
)
