'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs/promises'),path=require('node:path'),os=require('node:os');
const {generateCollisions}=require('../tools/bulk-collision');
const {catalogModel,decodeCatalogModel}=require('../tools/catalog-chunks');
const root=path.resolve(__dirname,'..');
test('bulk pass processes fences, buildings and decorations without changing author flags or identities',async t=>{
 const dir=await fs.mkdtemp(path.join(os.tmpdir(),'bw-bulk-collision-'));t.after(()=>fs.rm(dir,{recursive:true,force:true}));
 await fs.mkdir(path.join(dir,'worlds'));await fs.mkdir(path.join(dir,'sources'));
 await fs.copyFile(path.join(root,'GLBs/forest/fence.glb'),path.join(dir,'sources/fence.glb'));
 await fs.copyFile(path.join(root,'GLBs/suburban/building-type-a.glb'),path.join(dir,'sources/house.glb'));
 await fs.writeFile(path.join(dir,'worlds/asset-collision-generation.json'),JSON.stringify({enabled:true,sourceFolders:{Props:'sources'}}));
 const items=[{id:'old_fence',model:'Props/fence',solid:true,destructible:true,hp:125,defaultScale:45,packaged:true,collider:{widthFraction:.2,heightFraction:.2,depthFraction:.2}},{id:'house',model:'Props/house',solid:false,destructible:false,hp:100,packaged:true},{id:'missing',model:'Props/missing',packaged:true}];
 const identities=items.map(({collider,...rest})=>rest);const before=await fs.readFile(path.join(dir,'sources/fence.glb'));
 const report=await generateCollisions(dir,items);
 assert.equal(report.summary.processed,3);assert.equal(report.summary.faces,2);assert.equal(report.summary.sampled,1);
 assert.deepEqual(items.map(({collider,...rest})=>rest),identities);assert.equal(items[0].collider.fit,'faces');assert.equal(items[1].collider.fit,'faces');assert.equal(items[2].collider.fit,'mesh');
 assert.equal(items[0].collider.widthFraction,1,'actual geometry replaces old enclosing/trunk fractions');
 assert.ok(items[0].collider.walls.length);assert.ok(items[0].collider.bases.some(y=>y>-.4),'fence rails preserve underside clearance');
 assert.match(report.assets[2].reason,/ENOENT/);assert.deepEqual(await fs.readFile(path.join(dir,'sources/fence.glb')),before);
});
test('real catalog covers every imported model, preserves builtins and reports unsupported inputs explicitly',async()=>{
 const model=JSON.parse(await fs.readFile(path.join(root,'assets/editor-catalog.model.json'),'utf8'));const items=decodeCatalogModel(model);
 const imported=items.filter(i=>i.packaged&&!i.model.startsWith('Builtin/'));
 assert.ok(imported.length>=60);
 assert.ok(imported.every(i=>i.collider.fit==='faces'||i.collider.fit==='mesh'));
 for(const item of items.filter(i=>i.model.startsWith('Builtin/')))assert.equal(item.collider?.fit,undefined);
 assert.equal(items.find(i=>i.model==='tree-large').id,'asset.tree_large');
 const report=JSON.parse(await fs.readFile(path.join(root,'assets/collision-report.json'),'utf8'));
 assert.equal(report.assets.find(i=>i.asset==='Forest/character-archer').fit,'mesh');assert.match(report.assets.find(i=>i.asset==='Forest/character-archer').reason,/only static geometry/);
 assert.equal(items.find(i=>i.model==='Surburban/building-type-t').collider.fit,'faces');
 assert.ok(!items.some(i=>i.model==='Forest/bridge'),'the deleted bridge stays out of the catalog');
 assert.ok(items.find(i=>i.model==='Forest/rope_bridge').collider.bases.some(y=>y>-.4),'rope bridge deck is not extruded to ground');
 assert.notDeepEqual(items.find(i=>i.model==='Forest/fence').collider.faces,items.find(i=>i.model==='Surburban/fence').collider.faces,'matching is hierarchical, never ambiguous basename guessing');
 assert.equal(report.assets.find(i=>i.asset==='rope-fence').packaged,false,'old missing rope-fence stays explicitly unavailable');
 assert.equal(report.summary.unavailable,report.assets.filter(i=>!i.packaged&&!i.delivery).length);
 for(const node of [model,...model.Children])assert.ok(node.Properties.Value.length<=170000,'every Roblox string is bounded');
});
test('reported reversed Flume assets publish their high snap and collision ends at native negative Z',async()=>{
 const model=JSON.parse(await fs.readFile(path.join(root,'assets/editor-catalog.model.json'),'utf8'));
 const items=decodeCatalogModel(model);
 for(const name of ['straight-hill-end','straight-hill-complete','straight-bend']){
  const item=items.find(i=>i.model===`Coaster/Flume/${name}`);
  assert.equal(item.collider.fit,'faces');
  const points=item.collider.faces.flat();
  const endHeight=sign=>Math.max(...points.filter(point=>sign*point[2]>.45).map(point=>point[1]));
  assert.ok(endHeight(-1)>.4,name);
  assert.ok(endHeight(1)<-.2,name);
 }
});
test('catalog chunk packaging round-trips small and large payloads with stable ordered parts',()=>{
 for(const payload of [[{id:'small'}],[{id:'large',value:'é'.repeat(500000)}],[{id:'emoji',value:'😀'.repeat(300000)}]]){
  const model=catalogModel(payload);assert.deepEqual(decodeCatalogModel(model),payload);
  for(const node of [model,...model.Children||[]])assert.ok(node.Properties.Value.length<=170000&&node.Properties.Value.isWellFormed());
 }
 const broken=catalogModel([{x:'x'.repeat(300000)}]);broken.Children.pop();assert.throws(()=>decodeCatalogModel(broken));
});

test('persisted alignment transforms profiles and invalidates source, native and algorithm changes', async t => {
 const {applyVerification,artifact,version}=require('../tools/collision-verification');
 const dir=await fs.mkdtemp(path.join(os.tmpdir(),'bw-collision-verification-'));
 t.after(()=>fs.rm(dir,{recursive:true,force:true}));
 await fs.mkdir(path.join(dir,'worlds'));
 const source=path.join(dir,'source.glb'),native=path.join(dir,'native.rbxm');
 await fs.writeFile(source,'source geometry');
 await fs.writeFile(native,'native model');
 const model='Forest/example';
 const collider={fit:'faces',sourceSize:[1,2,1],faces:[[[.1,0,.1],[.2,0,.1],[.1,0,.2]]],bases:[-.5]};
 const run=async()=>{
  const item={model,checkNativeProfile:true,collider};
  const report={summary:{},assets:[{asset:model,fit:'faces',source:'source.glb'}]};
  await applyVerification(dir,[item],[{path:model,nativePath:model,file:native}],report);
  return {item,row:report.assets[0]};
 };
 const initial=await run();
 assert.equal(initial.row.verification,'studio-validation-required');
 const record={status:'corrected',axes:[-1,2,-3],fingerprint:initial.item.collisionFingerprint,details:'fixture'};
 const persist=algorithm=>fs.writeFile(path.join(dir,artifact),JSON.stringify({version:algorithm,assets:{[model]:record}}));
 await persist(version);
 const prepared=await run();
 assert.equal(prepared.row.verification,'corrected');
 assert.deepEqual(prepared.item.collider.faces[0][0],[-.1,0,-.1]);
 assert.deepEqual(decodeCatalogModel(catalogModel([prepared.item])),[prepared.item]);
 await fs.writeFile(native,'different native model');
 assert.equal((await run()).row.verification,'stale');
 await fs.writeFile(native,'native model');
 await fs.writeFile(source,'different source geometry');
 assert.equal((await run()).row.verification,'stale');
 await fs.writeFile(source,'source geometry');
 await persist(version-1);
 assert.equal((await run()).row.verification,'studio-validation-required');
});
