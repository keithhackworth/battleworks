// Prepare a test-only Luau Web 1.4.0 copy that can grow its WASM memory.
// The fixed-size package aborts in isolated world/server test groups.
import { cp, readFile, writeFile, mkdir } from 'node:fs/promises';
import { resolve, join, dirname } from 'node:path';

const [source, destination] = process.argv.slice(2).map(path => resolve(path));
if (!source || !destination || source === destination || destination.startsWith(source + '/')) {
  throw new Error('Usage: node scripts/prepare-luau-web.mjs <luau-web package directory> <new runtime directory>');
}
const metadata = JSON.parse(await readFile(join(source, 'package.json'), 'utf8'));
if (metadata.name !== 'luau-web' || metadata.version !== '1.4.0') {
  throw new Error('This test adapter requires luau-web 1.4.0');
}
const asset = 'src/lib/Luau.Web.Asyncify.js';
let runtime = await readFile(join(source, asset), 'utf8');
const embedded = runtime.match(/base64Decode\("(AGFzbQ[^"]+)"\)/);
if (!embedded) throw new Error('Expected an embedded Luau WebAssembly module');
const binary = Buffer.from(embedded[1], 'base64');
const fixed = Buffer.from('0506010192029202', 'hex'); // One memory, initial and maximum both 274 pages.
const growable = Buffer.from('0506010192028020', 'hex'); // Same initial allocation, maximum 4096 pages.
const position = binary.indexOf(fixed);
if (position === -1 || position !== binary.lastIndexOf(fixed)) throw new Error('Unexpected Luau WASM memory section');
growable.copy(binary, position);
runtime = runtime.replace(embedded[1], binary.toString('base64'));
const resize = 'var _emscripten_resize_heap=requestedSize=>{var oldSize=HEAPU8.length;requestedSize>>>=0;abortOnCannotGrowMemory(requestedSize)}';
if (!runtime.includes(resize)) throw new Error('Unexpected Luau WASM memory resize handler');
runtime = runtime.replace(resize, 'var _emscripten_resize_heap=requestedSize=>{requestedSize>>>=0;var pages=Math.ceil((requestedSize-HEAPU8.length)/65536);if(pages>0){wasmMemory.grow(pages);updateMemoryViews()}return true}');
await mkdir(dirname(destination), {recursive: true});
await cp(source, destination, {recursive: true, force: false, errorOnExist: true});
await writeFile(join(destination,asset),runtime);
// Use the patched Asyncify backend even on hosts with native JSPI support.
const entry = join(destination, 'src/index.js');
const loader = await readFile(entry, 'utf8');
const backend = "'Suspending' in WebAssembly && 'promising' in WebAssembly";
if (!loader.includes(backend)) throw new Error('Unexpected Luau Web backend selection');
await writeFile(entry, loader.replace(backend, 'false'));
console.log(entry);
