const fs = require('node:fs');
const zlib = require('node:zlib');
// Wally 0.3.2 writes ZIP archives (its CLI help still calls these tarballs).
const archive = fs.readFileSync(process.argv[2]);
const expected = new Set(['roblox/runtime/init.luau','roblox/runtime/Curve.luau','roblox/runtime/Value.luau','roblox/runtime/Signal.luau','roblox/runtime/Schema.luau','roblox/runtime/Evaluate.luau','roblox/runtime/Targets.luau','wally.toml','default.project.json','README.md','LICENSE']);
let files = 0;
for (let pos = 0; pos + 30 <= archive.length;) {
  const magic = archive.readUInt32LE(pos);
  if (magic === 0x02014b50 || magic === 0x06054b50) break;
  if (magic !== 0x04034b50) throw Error('Invalid Wally ZIP header');
  const flags = archive.readUInt16LE(pos + 6), method = archive.readUInt16LE(pos + 8);
  const size = archive.readUInt32LE(pos + 18), rawSize = archive.readUInt32LE(pos + 22);
  const nameLength = archive.readUInt16LE(pos + 26), extraLength = archive.readUInt16LE(pos + 28);
  if (flags & 9) throw Error('Unexpected encrypted/streamed ZIP entry');
  const name = archive.subarray(pos + 30, pos + 30 + nameLength).toString('utf8');
  const start = pos + 30 + nameLength + extraLength;
  const normalized = name.replace(/^\.\//, '');
  if (!name.endsWith('/')) {
    if (!expected.delete(normalized)) throw Error('Unexpected/duplicate published file: ' + normalized);
    const compressed = archive.subarray(start, start + size);
    const content = method === 8 ? zlib.inflateRawSync(compressed) : method === 0 ? compressed : null;
    if (!content || content.length !== rawSize) throw Error('Invalid ZIP compression/size: ' + name);
    const source = fs.readFileSync(normalized);
    if (normalized === 'default.project.json') {
      // Wally renames the Rojo project to the unscoped package name.
      const expectedProject = JSON.parse(source), actualProject = JSON.parse(content);
      const manifest = fs.readFileSync('wally.toml', 'utf8');
      expectedProject.name = manifest.match(/^name\s*=\s*"[^/]+\/([^"\n]+)"/m)[1];
      if (JSON.stringify(actualProject) !== JSON.stringify(expectedProject)) throw Error('Unexpected Rojo metadata rewrite');
    } else if (!content.equals(source)) throw Error('Archive source mismatch: ' + normalized);
    files++;
  }
  pos = start + size;
}
if(expected.size)throw Error('Missing package files: '+[...expected].join(', '));
console.log('Wally archive verified: ' + files + ' files; exact sources; no editor, tools, tests or game data.');
