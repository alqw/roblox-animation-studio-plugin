local process = require('@lune/process')
for _, command in
	{
		{ 'stylua', { '--check', 'roblox', 'scripts', 'examples', 'tests' } },
		{ 'lune', { 'run', 'tests/core.luau' } },
		{ 'lune', { 'run', 'tests/timeline.luau' } },
		{ 'lune', { 'run', 'tests/editor_input.luau' } },
		{ 'lune', { 'run', 'tests/editor_transaction.luau' } },
		{ 'lune', { 'run', 'tests/editor_graph.luau' } },
		{ 'lune', { 'run', 'scripts/build.luau' } },
		{ 'lune', { 'run', 'scripts/check-wally.luau' } },
	}
do
	local result = process.exec(command[1], command[2])
	if result.stdout ~= '' then
		print(result.stdout)
	end
	if result.stderr ~= '' then
		warn(result.stderr)
	end
	assert(result.ok, command[1] .. ' check failed')
end
print('Formatting, numerical tests, source compilation, model roundtrip and Wally package passed')
