local fs = require('@lune/fs')
local roblox = require('@lune/roblox')
local luau = require('@lune/luau')
local function source(class, name, path, parent)
	local text = fs.readFile(path)
	luau.compile(text)
	local instance = roblox.Instance.new(class)
	instance.Name = name
	instance.Source = text
	instance.Parent = parent
	return instance
end
local function runtime(parent)
	local main = source('ModuleScript', 'AnimationStudio', 'roblox/runtime/init.luau', parent)
	for _, name in { 'Curve', 'Value', 'Signal', 'Schema', 'Evaluate', 'Targets' } do
		source('ModuleScript', name, 'roblox/runtime/' .. name .. '.luau', main)
	end
	return main
end
local plugin = source('Script', 'AnimationStudioPlugin', 'roblox/AnimationStudio.plugin.luau')
runtime(plugin)
for _, name in
	{
		'Storage',
		'CameraEditor',
		'Timeline',
		'Keyframes',
		'Commands',
		'App',
		'UI',
		'Controls',
		'Canvas',
		'Demo',
		'RunDemo',
	}
do
	source('ModuleScript', name, 'roblox/editor/' .. name .. '.luau', plugin)
end
if not fs.isDir('dist') then
	fs.writeDir('dist')
end
local function write(name, instance)
	local data = roblox.serializeModel({ instance }, true)
	local restored = roblox.deserializeModel(data)[1]
	local function check(a, b)
		assert(a.Name == b.Name and a.ClassName == b.ClassName)
		if a:IsA('LuaSourceContainer') then
			assert(a.Source == b.Source, 'Source mismatch: ' .. a.Name)
		end
		for _, child in a:GetChildren() do
			check(child, assert(b:FindFirstChild(child.Name)))
		end
	end
	check(instance, restored)
	fs.writeFile('dist/' .. name, data)
	print('Built and round-trip verified dist/' .. name)
end
write('AnimationStudio.rbxmx', plugin)
write('AnimationStudioRuntime.rbxmx', runtime(nil))
for _, path in fs.readDir('examples') do
	if path:match('%.luau$') then
		luau.compile(fs.readFile('examples/' .. path))
	end
end
for _, path in fs.readDir('tests') do
	if path:match('%.luau$') then
		luau.compile(fs.readFile('tests/' .. path))
	end
end
