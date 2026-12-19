'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const os = require('node:os');
const {importGlb, importDirectory, cloudModel, cloudReference} = require('../tools/import-glb');
const {embedExternalResources} = require('../tools/embed-glb-resources');
const {readGlb, writeGlb, extractFaces} = require('../tools/glb-collision');
const {generateCollision} = require('../tools/generate-collision');

const model = '<roblox version="4"><Item class="Model" referent="M"><Properties><string name="Name">Bridge</string></Properties><Item class="MeshPart" referent="P"><Properties><string name="Name">Deck</string></Properties></Item></Item></roblox>';
const glb = path.resolve(__dirname, '../GLBs/forest/fence.glb');
const silent = () => {};
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/l6sAAAAASUVORK5CYII=', 'base64');

function manyTrianglesGlb(count) {
 const binary = Buffer.alloc(count * 3 * 12);
 for (let triangle = 0; triangle < count; triangle++) {
  const x = triangle * 2;
  const y = triangle % 2 ? 0.01 : 0;
  [[x, y, 0], [x, y, 1], [x + 1, y, 0]].forEach((point, vertex) => {
   point.forEach((value, axis) => binary.writeFloatLE(value, (triangle * 3 + vertex) * 12 + axis * 4));
  });
 }
 const json = {
  asset: {version: '2.0'},
  buffers: [{byteLength: binary.length}],
  bufferViews: [{buffer: 0, byteOffset: 0, byteLength: binary.length}],
  accessors: [{bufferView: 0, type: 'VEC3', componentType: 5126, count: count * 3}],
  meshes: [{primitives: [{attributes: {POSITION: 0}}]}],
  nodes: [{name: 'DenseSurface', mesh: 0}],
  scenes: [{nodes: [0]}],
  scene: 0,
 };
 return writeGlb(json, [{kind: 0x4e4f534a}, {kind: 0x004e4942}], binary);
}

async function externalGlbFixture(t, {externalBuffer = false, helpers = false, missingTexture = false} = {}) {
 const root = await fs.mkdtemp(path.join(os.tmpdir(), 'bw-external-glb-'));
 t.after(() => fs.rm(root, {recursive: true, force: true}));
 const sourceFile = path.join(root, 'models', 'asset.glb');
 const textureFile = path.join(root, 'models', 'Textures', 'colormap.png');
 await fs.mkdir(path.dirname(sourceFile), {recursive: true});
 if (!missingTexture) {
  await fs.mkdir(path.dirname(textureFile), {recursive: true});
  await fs.writeFile(textureFile, png);
 }

 const original = readGlb(await fs.readFile(glb));
 const json = structuredClone(original.json);
 json.images = [{name: 'atlas', uri: 'Textures/colormap.png'}];
 json.textures = [{source: 0}];
 json.materials = [{pbrMetallicRoughness: {baseColorTexture: {index: 0}}}];
 for (const mesh of json.meshes) {
  for (const primitive of mesh.primitives) primitive.material = 0;
 }
 if (helpers) {
  const visual = json.nodes.find(node => node.mesh !== undefined);
  const collision = {...visual, name: 'COLLISION_Authored'};
  const snap = {...visual, name: 'SNAP_Anchor'};
  delete collision.children;
  delete snap.children;
  json.nodes.push(collision, snap);
  json.scenes[json.scene ?? 0].nodes.push(json.nodes.length - 2, json.nodes.length - 1);
 }

 const chunks = externalBuffer ? original.chunks.filter(chunk => chunk.kind !== 0x004e4942) : original.chunks;
 if (externalBuffer) {
  const extra = Buffer.from('second external buffer');
  json.buffers[0].uri = 'mesh.bin';
  json.buffers.push({byteLength: extra.length, uri: 'extra.bin'});
  json.bufferViews.push({
   buffer: 1,
   byteOffset: 0,
   byteLength: extra.length,
   extras: {fixtureBuffer: true},
   extensions: {EXT_meshopt_compression: {buffer: 1, byteOffset: 0, byteLength: extra.length}},
  });
  json.extensionsUsed = [...(json.extensionsUsed || []), 'EXT_meshopt_compression'];
  await fs.writeFile(path.join(path.dirname(sourceFile), 'mesh.bin'), original.bin.subarray(0, json.buffers[0].byteLength));
  await fs.writeFile(path.join(path.dirname(sourceFile), 'extra.bin'), extra);
 }
 const bytes = writeGlb(json, chunks, externalBuffer ? undefined : original.bin);
 await fs.writeFile(sourceFile, bytes);
 return {root, sourceFile, bytes};
}

test('native import packages original GLB, paired collision, native model and catalog without replacing assets', async t => {
 const root = await fs.mkdtemp(path.join(os.tmpdir(), 'bw-glb-import-'));
 t.after(() => fs.rm(root, {recursive: true, force: true}));
 await fs.mkdir(path.join(root, 'assets/roblox'), {recursive: true});
 await fs.mkdir(path.join(root, 'worlds'));
 const registry = path.join(root, 'worlds/roblox-assets.json');
 const native = path.join(root, 'bridge.rbxmx');
 await fs.writeFile(registry, '{}');
 await fs.writeFile(native, model);
 await fs.writeFile(path.join(root, 'worlds/asset-collision-generation.json'), '{"enabled":true,"sourceFolders":{"Forest":"GLBs/forest"}}');
 const item = await importGlb(root, 'Forest/custom_bridge', glb, {native, collision: glb}, silent);
 assert.equal(item.packaged, true);
 assert.equal(item.collider.explicitCollision, true);
 assert.deepEqual(item.resizeAxes,[true,true,true],'explicit collision enables all stretch axes unless overridden');
 const report = JSON.parse(await fs.readFile(path.join(root, 'assets/collision-report.json')));
 assert.equal(report.assets[0].collisionSource, 'GLBs/forest/custom_bridge.collision.glb');
 assert.equal(report.assets[0].faces, item.collider.faces.length);
 assert.equal(await fs.readFile(path.join(root, 'assets/roblox/Forest/custom_bridge.rbxmx'), 'utf8'), model);
 const originalRegistry = await fs.readFile(registry, 'utf8');
 await assert.rejects(importGlb(root, 'Forest/custom_bridge', glb, {native}, silent), /already exists/);
 const combined = await importGlb(root, 'Forest/single_bridge', glb, {native}, silent);
 assert.ok(combined.packaged && !combined.collider.explicitCollision);
 const invalid = path.join(root, 'invalid.rbxmx');
 await fs.writeFile(invalid, '<roblox>broken native model</roblox>');
 const beforeInvalid = await fs.readFile(registry, 'utf8');
 await assert.rejects(importGlb(root, 'Forest/broken', glb, {native: invalid}, silent));
 assert.equal(await fs.readFile(registry, 'utf8'), beforeInvalid);
 assert.ok(beforeInvalid.includes('single_bridge') && !originalRegistry.includes('single_bridge'));
 await assert.rejects(fs.access(path.join(root, 'GLBs/forest/broken.glb')), {code:'ENOENT'});
 const reference={assetId:'456',creatorId:'123',creatorType:'User'};
 const remote = await importGlb(root,'Forest/cloud_bridge',glb,{'asset-id':'456'},silent,async()=>reference);
 assert.deepEqual(remote.cloudModel,reference);
 assert.equal(remote.packaged,false);
 const updatedReport=JSON.parse(await fs.readFile(path.join(root,'assets/collision-report.json')));
 assert.equal(updatedReport.assets.find(item=>item.asset==='Forest/cloud_bridge').delivery,'roblox');
 assert.equal(updatedReport.summary.unavailable,0);
 assert.deepEqual(await fs.readdir(path.join(root,'assets/roblox/Forest')),['custom_bridge.rbxmx','single_bridge.rbxmx']);
});

test('Open Cloud uploads visual bytes, polls, then downloads without forwarding credentials to CDN', async () => {
 const calls = [];
 const fetcher = async (url, options) => {
  calls.push({url: String(url), options});
  if (calls.length === 1) {
   assert.equal(options.body.get('fileContent').type, 'model/gltf-binary');
   assert.equal(JSON.parse(options.body.get('request')).creationContext.creator.groupId, '123');
   return Response.json({path: 'operations/operation-1'});
  }
  if (calls.length === 2) return Response.json({done: false});
  if (calls.length === 3) return Response.json({done: true, response: {assetId: '456'}});
  if (calls.length === 4) return Response.json({location: 'https://c0.rbxcdn.com/model'});
  assert.equal(options.headers, undefined);
  return new Response(model, {headers: {'content-type':'application/octet-stream'}});
 };
 const result = await cloudModel(Buffer.from('visual'), {name:'Bridge'}, silent, {ROBLOX_API_KEY:'test', ROBLOX_GROUP_ID:'123'}, fetcher, async()=>{});
 assert.equal(result.toString(), model);
 assert.match(calls[3].url, /assetId\/456$/);
 assert.equal(calls[3].options.headers['x-api-key'], 'test');
 await assert.rejects(cloudModel(Buffer.alloc(0), {'asset-id':'456'}, silent, {ROBLOX_API_KEY:'test'},
  async()=>Response.json({location:'https://example.com/model'})), /unexpected download host/);
});
test('download permission failure explains how to reuse the asset and redacts the API key', async () => {
 const key = 'example-private-key';
 const fetcher = async (_, options) => {
  assert.equal(options.method, undefined);
  return Response.json({errors:[{message:`Scope not authorized. ${key}`}]}, {status:403});
 };
 await assert.rejects(cloudModel(Buffer.alloc(0), {'asset-id':'456'}, silent, {ROBLOX_API_KEY:key}, fetcher), error => {
  assert.match(error.message, /Scope not authorized/);
  assert.match(error.message, /legacy-asset:manage/);
  assert.match(error.message, /--asset-id 456/);
  assert.ok(!error.message.includes(key));
  return true;
 });
});
test('cloud reference verifies an existing owned Model without upload or Asset Delivery', async () => {
 const env={ROBLOX_API_KEY:'test',ROBLOX_USER_ID:'123'};
 const reference=await cloudReference(Buffer.alloc(0),{'asset-id':'456'},silent,env,async(url,options)=>{
  assert.equal(String(url),'https://apis.roblox.com/assets/v1/assets/456');
  assert.equal(options.method,undefined);
  assert.equal(options.headers['x-api-key'],'test');
  return Response.json({assetId:'456',assetType:'Model',creationContext:{creator:{userId:'123'}}});
 });
 assert.deepEqual(reference,{assetId:'456',creatorId:'123',creatorType:'User'});
 await assert.rejects(cloudReference(Buffer.alloc(0),{'asset-id':'456'},silent,env,async()=>
  Response.json({assetId:'456',assetType:'Model',creationContext:{creator:{userId:'999'}}})),/configured creator/);
});

test('external image and buffer imports keep a self-contained collision asset and upload preserved visuals', async t => {
 const {root, sourceFile, bytes} = await externalGlbFixture(t, {externalBuffer: true, helpers: true});
 const source = readGlb(bytes);
 const embedded = await embedExternalResources(bytes, sourceFile);
 const normalized = readGlb(embedded);
 assert.equal(normalized.json.buffers.length, 1);
 assert.equal(normalized.json.buffers[0].uri, undefined);
 const mergedView = normalized.json.bufferViews.find(view => view.extras?.fixtureBuffer);
 assert.equal(mergedView.buffer, 0);
 assert.equal(mergedView.extensions.EXT_meshopt_compression.buffer, 0);
 assert.equal(mergedView.extensions.EXT_meshopt_compression.byteOffset, mergedView.byteOffset);
 assert.deepEqual(normalized.bin.subarray(mergedView.byteOffset, mergedView.byteOffset + mergedView.byteLength), Buffer.from('second external buffer'));
 assert.equal(normalized.json.images[0].uri, undefined);
 assert.equal(normalized.json.images[0].mimeType, 'image/png');
 assert.deepEqual(normalized.json.accessors, source.json.accessors);
 assert.deepEqual(normalized.json.meshes, source.json.meshes);
 assert.ok(source.json.meshes.some(mesh => mesh.primitives.some(primitive => primitive.attributes.TEXCOORD_0 !== undefined)));
 assert.deepEqual(normalized.json.nodes, source.json.nodes);
 assert.deepEqual(normalized.json.materials, source.json.materials);
 assert.deepEqual(normalized.json.textures, source.json.textures);
 assert.equal(normalized.json.nodes.some(node => node.name === 'COLLISION_Authored'), true);
 assert.equal(normalized.json.nodes.some(node => node.name === 'SNAP_Anchor'), true);
 assert.deepEqual(
  normalized.bin.subarray(normalized.json.bufferViews.at(-1).byteOffset, normalized.json.bufferViews.at(-1).byteOffset + png.length),
  png,
 );
 assert.equal(await embedExternalResources(embedded, sourceFile), embedded, 'self-contained GLBs are returned unchanged');

 const expected = generateCollision(embedded).profile;
 const registry = path.join(root, 'worlds/roblox-assets.json');
 await fs.mkdir(path.join(root, 'assets/roblox'), {recursive: true});
 await fs.mkdir(path.dirname(registry), {recursive: true});
 await fs.writeFile(registry, '{}');
 await fs.writeFile(path.join(root, 'worlds/asset-collision-generation.json'), '{"enabled":true,"sourceFolders":{"Kit":"GLBs/kit"}}');

 const env = {ROBLOX_API_KEY: 'test-key', ROBLOX_GROUP_ID: '123'};
 const calls = [];
 let uploaded;
 const fetcher = async (url, options) => {
  calls.push(String(url));
  if (String(url).endsWith('/assets/v1/assets')) {
   uploaded = Buffer.from(await options.body.get('fileContent').arrayBuffer());
   return Response.json({path: 'operations/import-1'});
  }
  if (String(url).endsWith('/operations/import-1')) {
   return Response.json({done: true, response: {assetId: '456'}});
  }
  return Response.json({
   assetId: '456',
   assetType: 'Model',
   creationContext: {creator: {groupId: '123'}},
  });
 };
 const resolveReference = (visual, options, log) => cloudReference(visual, options, log, env, fetcher, async () => {});
 const item = await importGlb(root, 'Kit/asset', sourceFile, {'auto-collision': true}, silent, resolveReference);
 const uploadedGlb = readGlb(uploaded);
 assert.equal(uploadedGlb.json.images[0].uri, undefined);
 assert.equal(uploadedGlb.json.buffers[0].uri, undefined);
 assert.ok(uploadedGlb.json.meshes.some(mesh => mesh.primitives.some(primitive => primitive.attributes.TEXCOORD_0 !== undefined)));
 assert.deepEqual(uploadedGlb.json.materials, normalized.json.materials);
 assert.deepEqual(uploadedGlb.json.textures, normalized.json.textures);
 const uploadedImageView = uploadedGlb.json.bufferViews[uploadedGlb.json.images[0].bufferView];
 assert.deepEqual(uploadedGlb.bin.subarray(uploadedImageView.byteOffset, uploadedImageView.byteOffset + uploadedImageView.byteLength), png);
 assert.equal(uploadedGlb.json.nodes.some(node => node.name === 'COLLISION_Authored'), false);
 assert.equal(item.collider.faces.length, expected.faces.length);
 assert.deepEqual(await fs.readFile(sourceFile), bytes, 'the original GLB is never modified');

 const persisted = readGlb(await fs.readFile(path.join(root, 'GLBs/kit/asset.with-collision.glb')));
 assert.equal(persisted.json.images[0].uri, undefined);
 assert.equal(persisted.json.buffers[0].uri, undefined);
 assert.equal(persisted.json.nodes.some(node => node.name === 'COLLISION_Authored'), true);
 assert.equal(persisted.json.nodes.some(node => node.name === 'SNAP_Anchor'), true);
 assert.deepEqual(extractFaces(await fs.readFile(path.join(root, 'GLBs/kit/asset.with-collision.glb'))), expected);
 assert.equal(calls.length, 3, 'upload, operation poll, and creator verification use mocked Roblox requests');
});

test('coaster GLB imports resolve the shared colormap from the source archive', async () => {
 const sourceFile = path.resolve(__dirname, '../GLBs/coaster/coaster-flume-straight-hill-end.glb');
 const embedded = readGlb(await embedExternalResources(await fs.readFile(sourceFile), sourceFile));
 const image = embedded.json.images[0];
 assert.equal(image.uri, undefined);
 const view = embedded.json.bufferViews[image.bufferView];
 assert.equal(embedded.bin.subarray(view.byteOffset, view.byteOffset + 8).toString('hex'), '89504e470d0a1a0a');
});

test('directory import preflights every dependency before starting any upload', async t => {
 const root = await fs.mkdtemp(path.join(os.tmpdir(), 'bw-glb-preflight-'));
 t.after(() => fs.rm(root, {recursive: true, force: true}));
 const directory = path.join(root, 'input');
 await fs.mkdir(directory);
 const fixture = await externalGlbFixture(t, {missingTexture: true});
 await fs.copyFile(fixture.sourceFile, path.join(directory, 'missing.glb'));
 const selfContained = await embedExternalResources(await fs.readFile(glb), glb);
 await fs.writeFile(path.join(directory, 'valid.glb'), selfContained);
 let imports = 0;
 await assert.rejects(
  importDirectory(root, directory, {'auto-collision': true, 'asset-prefix': 'Kit'}, silent, async () => { imports++; }),
  error => {
   assert.match(error.message, /asset\.glb|missing\.glb/);
   assert.match(error.message, /missing dependency 'Textures\/colormap\.png'/);
   assert.match(error.message, /expected .*Textures.*colormap\.png/);
   return true;
  },
 );
 assert.equal(imports, 0);
});

test('directory imports skip registered assets unless replacement is explicit', async t => {
 const root = await fs.mkdtemp(path.join(os.tmpdir(), 'bw-glb-batch-skip-'));
 t.after(() => fs.rm(root, {recursive: true, force: true}));
 const directory = path.join(root, 'input');
 await fs.mkdir(directory);
 const selfContained = await embedExternalResources(await fs.readFile(glb), glb);
 await fs.writeFile(path.join(directory, 'ready.glb'), selfContained);
 await fs.writeFile(path.join(directory, 'new.glb'), selfContained);
 await fs.mkdir(path.join(root, 'worlds'));
 await fs.writeFile(path.join(root, 'worlds/roblox-assets.json'), JSON.stringify({
  existing: {model: 'Kit/ready', cloudModel: {assetId: '456'}},
 }));
 const seen = [];
 const importer = async (_root, asset) => {
  seen.push(asset);
  return asset;
 };

 assert.deepEqual(await importDirectory(root, directory, {'auto-collision': true, 'asset-prefix': 'Kit'}, silent, importer), ['Kit/new']);
 assert.deepEqual(seen, ['Kit/new']);
 seen.length = 0;
 assert.deepEqual(await importDirectory(root, directory, {'auto-collision': true, 'asset-prefix': 'Kit', replace: true}, silent, importer), ['Kit/new', 'Kit/ready']);
 assert.deepEqual(seen, ['Kit/new', 'Kit/ready']);
});

test('directory asset paths drop the GLB format packaging directory', async t => {
 const root = await fs.mkdtemp(path.join(os.tmpdir(), 'bw-glb-format-path-'));
 t.after(() => fs.rm(root, {recursive: true, force: true}));
 const directory = path.join(root, 'winter');
 const models = path.join(directory, 'Models', 'GLB format');
 await fs.mkdir(path.join(models, 'Structures'), {recursive: true});
 const selfContained = await embedExternalResources(await fs.readFile(glb), glb);
 await fs.writeFile(path.join(models, 'wreath.glb'), selfContained);
 await fs.writeFile(path.join(models, 'Structures', 'pine.glb'), selfContained);
 const seen = [];
 const importer = async (_root, asset) => {
  seen.push(asset);
  return asset;
 };

 assert.deepEqual(await importDirectory(root, directory, {
  'auto-collision': true,
  recursive: true,
  'asset-prefix': 'Winter',
 }, silent, importer), ['Winter/Structures/pine', 'Winter/wreath']);
 assert.deepEqual(seen, ['Winter/Structures/pine', 'Winter/wreath']);
});

test('cloud imports verify native orientation for both implicit and automatic collision', async t => {
 const root = await fs.mkdtemp(path.join(os.tmpdir(), 'bw-glb-native-orientation-'));
 t.after(() => fs.rm(root, {recursive: true, force: true}));
 await fs.mkdir(path.join(root, 'assets/roblox'), {recursive: true});
 await fs.mkdir(path.join(root, 'worlds'));
 await fs.writeFile(path.join(root, 'worlds/roblox-assets.json'), '{}');
 await fs.writeFile(path.join(root, 'worlds/asset-collision-generation.json'), '{"enabled":true}');
 const resolveReference = async () => ({assetId: '456', creatorId: '123', creatorType: 'User'});

 for (const automatic of [false, true]) {
  const asset = automatic ? 'Kit/automatic' : 'Kit/implicit';
  const item = await importGlb(root, asset, glb, {'auto-collision': automatic}, silent, resolveReference);
  assert.equal(item.collider.fit, 'faces');
  assert.equal(item.checkNativeProfile, true);
  assert.ok(item.collisionFingerprint);
 }
});

test('auto-collision profile-limit failures fall back to native sampling', async t => {
 const root = await fs.mkdtemp(path.join(os.tmpdir(), 'bw-glb-profile-fallback-'));
 t.after(() => fs.rm(root, {recursive: true, force: true}));
 const sourceFile = path.join(root, 'input', 'dense.glb');
 await fs.mkdir(path.dirname(sourceFile), {recursive: true});
 await fs.writeFile(sourceFile, manyTrianglesGlb(513));
 await fs.mkdir(path.join(root, 'assets/roblox'), {recursive: true});
 await fs.mkdir(path.join(root, 'worlds'));
 await fs.writeFile(path.join(root, 'worlds/roblox-assets.json'), '{}');
 await fs.writeFile(path.join(root, 'worlds/asset-collision-generation.json'), '{"enabled":true,"sourceFolders":{"Kit":"GLBs/kit"}}');
 const logs = [];
 const item = await importGlb(root, 'Kit/dense', sourceFile, {'auto-collision': true}, message => logs.push(message),
  async () => ({assetId: '456', creatorId: '123', creatorType: 'User'}));

 assert.equal(item.collider.fit, 'mesh');
 assert.equal(item.source, 'GLBs/kit/dense.glb');
 assert.ok(logs.some(message => message.includes('Automatic collision exceeds the face profile limit')));
 const persisted = readGlb(await fs.readFile(path.join(root, item.source)));
 assert.equal(persisted.json.nodes.some(node => node.name?.startsWith('COLLISION_Auto_')), false);
});
