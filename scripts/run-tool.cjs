// Runs one local checker with bounded threads, output and execution time.
const { spawnSync } = require('node:child_process');
const path = require('node:path');
const fs = require('node:fs');
const [tool, ...args] = process.argv.slice(2);
if (!['lune', 'stylua', 'wally', 'rojo'].includes(tool)) throw new Error('Usage: node scripts/run-tool.cjs lune|stylua|wally|rojo <arguments>');
const executable = tool + (process.platform === 'win32' ? '.exe' : '');
const pinned = path.join(process.env.USERPROFILE || process.env.HOME, '.rokit', 'bin', executable);
const result = spawnSync(fs.existsSync(pinned) ? pinned : executable, args, {
  encoding: 'utf8', timeout: 30000, maxBuffer: 1024 * 1024, windowsHide: true,
  env: { ...process.env, TOKIO_WORKER_THREADS: '1', RAYON_NUM_THREADS: '1', RUST_MIN_STACK: '1048576' },
});
if (result.stdout) process.stdout.write(result.stdout);
if (result.stderr) process.stderr.write(result.stderr);
if (result.error) process.stderr.write(result.error.message + '\n');
process.exit(result.status ?? 1);
