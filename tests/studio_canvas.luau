-- UI/graph gesture verification. The app's edit callback changes an in-memory clip only.
local plugin = PluginManager():CreatePlugin()
local app = require(package.App).new(plugin)
local Schema = require(package.AnimationStudio.Schema)
local Curve = require(package.AnimationStudio.Curve)
local Evaluate = require(package.AnimationStudio.Evaluate)
local clip = Schema.clip('Graph gesture fixture', 'graph')
clip.tracks = {
	{
		id = 'curve',
		name = 'Scalar value',
		kind = 'Property',
		property = 'Transparency',
		binding = 'Unbound',
		valueType = 'number',
		context = 'Client',
		armed = true,
		enabled = true,
		keys = {
			{
				id = 'a',
				time = 0,
				value = { 0 },
				interpolation = 'Bezier',
				inSlope = { 0 },
				outSlope = { 0 },
			},
			{ id = 'b', time = 2, value = { 10 }, inSlope = { 0 }, outSlope = { 0 } },
		},
	},
}
app.clips = { clip }
app.clipIndex = 1
app.trackId = 'curve'
app.selected = { a = true }
app.view = 'Speed Graph'
app.component = 1
app.edit = function(self, _, fn)
	fn()
	Evaluate.invalidate()
	self:emit()
	return true
end
package.UI.Source = package.UI.Source:gsub('AnimationStudio_v2', 'AnimationStudioGraphFixture'):gsub(
	'Enum%.InitialDockState%.Bottom%s*,%s*false%s*,%s*false%s*,%s*1400%s*,%s*560%s*,%s*960%s*,%s*400',
	'Enum.InitialDockState.Float,true,true,1200,700,1000,500'
)
local ui = require(package.UI).new(plugin, app)
ui.widget.Enabled = true
local ok, result = xpcall(function()
	task.wait(0.1)
	app:emit()
	local canvas = ui.canvas
	canvas:render()
	local handle
	for _, hit in canvas.hits do
		if hit.data.kind == 'handle' and hit.data.side == 'out' then
			handle = hit
			break
		end
	end
	assert(handle, 'Outgoing velocity handle was not rendered')
	local pointer = Vector2.new(handle.x, handle.y)
	canvas.mouse = function()
		return pointer
	end
	canvas:begin()
	assert(canvas.drag and canvas.drag.kind == 'handle', 'Velocity handle hit test failed')
	local graph = canvas.graph
	local y = graph.bottom - (4 - graph.min) / (graph.max - graph.min) * (graph.bottom - graph.top)
	pointer = Vector2.new(canvas:x(0) + app.zoom, y)
	canvas:finish()
	clip = app:clip()
	local key = clip.tracks[1].keys[1]
	assert(math.abs(key.outSlope[1] - 4) < 0.001, 'Speed graph did not update the curve slope')
	assert(math.abs(key.outInfluence - 0.5) < 0.001, 'Influence did not follow horizontal handle motion')
	local _, speed = Curve.sample(clip.tracks[1].keys, 0, 1)
	assert(math.abs(speed - 4) < 0.001, 'Rendered speed differs from evaluator')
	app.view = 'Value Graph'
	app:emit()
	canvas:render()
	local first
	for _, hit in canvas.hits do
		if hit.data.kind == 'graphKey' and hit.data.key.id == 'a' then
			first = hit
			break
		end
	end
	pointer = Vector2.new(first.x, first.y)
	canvas:begin()
	graph = canvas.graph
	pointer = Vector2.new(
		canvas:x(0.1),
		graph.bottom - (2 - graph.min) / (graph.max - graph.min) * (graph.bottom - graph.top)
	)
	canvas:finish()
	clip = app:clip()
	key = clip.tracks[1].keys[1]
	assert(
		math.abs(key.time - 0.1) < 0.001 and math.abs(key.value[1] - 2) < 0.001,
		'Value graph key gesture failed'
	)
	app.selected = { a = true, b = true }
	app:moveKeys(0, 2)
	assert(math.abs(clip.tracks[1].keys[2].time - 3.9) < 0.001, 'Time scaling lost relative timing')
	assert(math.abs(key.outSlope[1] - 2) < 0.001, 'Retiming must rescale velocity')
	return {
		speedHandle = true,
		influence = true,
		sharedEvaluator = true,
		valueGraphGesture = true,
		retimingVelocity = true,
	}
end, debug.traceback)
app:Destroy()
ui:Destroy()
plugin:Destroy()
assert(ok, result)
return result
