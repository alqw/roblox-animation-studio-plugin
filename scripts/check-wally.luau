local fs = require('@lune/fs')
local process = require('@lune/process')
local serde = require('@lune/serde')
local r = require('@lune/roblox')
local function run(tool, args)
	local command = { 'scripts/run-tool.cjs', tool }
	for _, arg in args do
		table.insert(command, arg)
	end
	local result = process.exec('node', command)
	if result.stdout ~= '' then
		print(result.stdout)
	end
	assert(result.ok, result.stderr)
end
for _, path in { 'dist', '.diagnostics', '.diagnostics/wally' } do
	if not fs.isDir(path) then
		fs.writeDir(path)
	end
end
local manifest = serde.decode('toml', fs.readFile('wally.toml'))
assert(manifest.package.realm == 'shared')
assert(next(manifest.dependencies) == nil, 'Runtime must stay self-contained')
run('lune', { 'run', 'tests/runtime.luau' })
run('rojo', { 'build', 'default.project.json', '--output', '.diagnostics/wally/Runtime.rbxmx' })
run(
	'rojo',
	{ 'build', 'examples/template/data.project.json', '--output', '.diagnostics/wally/TemplateData.rbxlx' }
)
local archive = 'dist/animation-studio-' .. manifest.package.version .. '.zip'
run('wally', { 'package', '--output', archive })
local verified = process.exec('node', { 'scripts/check-package.cjs', archive })
print(verified.stdout)
assert(verified.ok, verified.stderr)
local main = r.deserializeModel(fs.readFile('.diagnostics/wally/Runtime.rbxmx'))[1]
assert(main:IsA('ModuleScript') and main.Source == fs.readFile('roblox/runtime/init.luau'))
assert(#main:GetChildren() == 6, 'Unexpected Rojo runtime hierarchy')
for _, child in main:GetChildren() do
	assert(child.Source == fs.readFile('roblox/runtime/' .. child.Name .. '.luau'))
end
local place = r.deserializePlace(fs.readFile('.diagnostics/wally/TemplateData.rbxlx'))
local library = place:GetService('ReplicatedStorage').AnimationStudioLibrary
assert(library:GetAttribute('FormatVersion') == 1 and library.Clips and library.Bindings)
print(
	'Wally passed from repository root: runtime, Rojo source parity, data roots and 11-file archive. Nothing published.'
)
