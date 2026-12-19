#!/usr/bin/env node
'use strict';

const fs=require('node:fs/promises');
const path=require('node:path');
const {parseArgs}=require('node:util');
const {createInterface}=require('node:readline/promises');
const {compileFile}=require('./world/compiler');
const {validatePath}=require('./world/asset-path');
const {findExport}=require('./native-assets');
const {catalogData}=require('./world-builder/catalog');
const {readHiddenAssets,hiddenAssetFile}=require('./world-builder/hidden-assets');
const {buildEditorCatalog}=require('./build-editor-catalog');

async function optional(file){
 try{return await fs.readFile(file);}
 catch(error){if(error.code!=='ENOENT')throw error;return null;}
}
async function worldReferences(root,identities){
 const worlds=new Map();
 const record=id=>{
  if(!worlds.has(id))worlds.set(id,{files:[],used:false});
  return worlds.get(id);
 };
 async function visit(directory){
  let entries;
  try{entries=await fs.readdir(directory,{withFileTypes:true});}
  catch(error){if(error.code==='ENOENT')return;throw error;}
  for(const entry of entries.sort((a,b)=>a.name.localeCompare(b.name))){
   const file=path.join(directory,entry.name);
   if(entry.isDirectory()){await visit(file);continue;}
   if(!entry.isFile()||!entry.name.endsWith('.json')||entry.name.endsWith('.model.json'))continue;
   const doc=JSON.parse(await fs.readFile(file,'utf8'));
   const world=doc.version===1&&Array.isArray(doc.instances)?await compileFile(file):doc;
   if(![world.schemaVersion,world.version].some(version=>version===1||version===2)||
      typeof world.id!=='string'||!Array.isArray(world.objects))continue;
   const info=record(world.id);
   info.files.push(file);
   info.used ||= world.objects.some(object=>[object.asset,object.type,object.source].some(value=>identities.has(value)));
  }
 }
 await visit(path.join(root,'worlds'));
 await visit(path.join(root,'build/worlds'));
 const catalogFile=path.join(root,'worlds/studio-worlds.model.json');
 const catalog=JSON.parse((await optional(catalogFile))||'null');
 const worldId=entry=>entry.Children?.find(child=>child.Name==='WorldId')?.Properties?.Value;
 const usesAsset=node=>(
  ['Template','AssetId','Source'].includes(node.Name)&&identities.has(node.Properties?.Value)
 )||node.Children?.some(usesAsset);
 for(const entry of catalog?.Children||[]){
  const id=worldId(entry);
  if(typeof id==='string'&&usesAsset(entry))record(id).used=true;
 }
 return new Map([...worlds].filter(([,info])=>info.used).sort(([a],[b])=>a.localeCompare(b)));
}

async function confirmHide(count,action='hide'){
 if(!process.stdin.isTTY)throw new Error('Referenced worlds require interactive confirmation. Rerun --apply in a terminal.');
 const prompt=createInterface({input:process.stdin,output:process.stdout});
 const cancelled=new AbortController();
 prompt.once('close',()=>cancelled.abort());
 prompt.once('SIGINT',()=>prompt.close());
 try{
  const message=action==='unregister'
   ? `Unregister this asset? ${count} existing world(s) will retain placements that may no longer resolve. [y/N] `
   : `Hide the asset from the picker? ${count} existing world(s) will keep their placements. [y/N] `;
  const answer=await prompt.question(message,{signal:cancelled.signal});
  return /^(y|yes)$/i.test(answer.trim());
 }catch(error){
  if(error.name==='AbortError')return false;
  throw error;
 }finally{prompt.close();}
}

async function writeAtomic(file,contents){
 const pending=file+'.pending';
 await fs.writeFile(pending,contents);
 await fs.rename(pending,file);
}

async function unregisterAsset(root,item,aliases,hidden){
 const registryFile=path.join(root,'worlds/roblox-assets.json');
 const bindings=JSON.parse(await fs.readFile(registryFile,'utf8'));
 const keys=Object.keys(bindings).filter(key=>(bindings[key].path||bindings[key].model)===item.model);
 if(!keys.length)throw new Error(`No registry binding found for '${item.model}'`);

 const hiddenFile=hiddenAssetFile(root);
 const metadataFiles=[
  registryFile,
  path.join(root,'assets/editor-catalog.model.json'),
  path.join(root,'assets/asset-index.model.json'),
  path.join(root,'assets/collision-report.json'),
  hiddenFile,
 ];
 const snapshots=new Map();
 for(const file of metadataFiles)snapshots.set(file,await optional(file));
 for(const key of keys)delete bindings[key];
 const pendingFiles=[
  registryFile+'.pending',
  hiddenFile+'.pending',
  path.join(root,'assets/editor-catalog.model.json.pending'),
  path.join(root,'assets/asset-index.model.json.pending'),
 ];
 try{
  await writeAtomic(registryFile,JSON.stringify(bindings,null,2)+'\n');
  await buildEditorCatalog(root);
  const hiddenPaths=new Set(aliases.map(candidate=>candidate.model));
  const remaining=hidden.filter(candidate=>!hiddenPaths.has(candidate));
  if(remaining.length!==hidden.length){
   await writeAtomic(hiddenFile,JSON.stringify({ClassName:'StringValue',Properties:{Value:JSON.stringify(remaining)}},null,2)+'\n');
  }
 }catch(error){
  const failures=[error];
  for(const [file,contents] of snapshots){
   try{
    if(contents===null){
     try{await fs.unlink(file);}catch(unlinkError){if(unlinkError.code!=='ENOENT')throw unlinkError;}
    }else await fs.writeFile(file,contents);
   }catch(restoreError){failures.push(restoreError);}
  }
  for(const file of pendingFiles){
   try{await fs.unlink(file);}catch(unlinkError){if(unlinkError.code!=='ENOENT')failures.push(unlinkError);}
  }
  if(failures.length>1)throw new AggregateError(failures,`Could not unregister '${item.model}' cleanly`);
  throw error;
 }
}

async function deleteAsset(root,requested,options={},log=console.log){
 const asset=validatePath(requested.replace(/^\//,''));
 const lockPath=path.join(root,'assets/roblox/.import-glb.lock');
 const lock=await fs.open(lockPath,'wx');
 try{
  const {items,exports,collisionReport}=await catalogData(root);
  const names=item=>[item.model,item.palettePath,item.model.startsWith('Builtin/')?'Builtin/'+item.name:undefined];
  const exact=items.filter(item=>names(item).includes(asset));
  const matches=exact.length?exact:items.filter(item=>names(item).some(name=>name?.toLowerCase()===asset.toLowerCase()));
  if(matches.length>1)throw new Error(`Ambiguous asset path. Use an exact catalog path: ${matches.map(item=>item.model).join(', ')}`);
  const item=matches[0]||items.find(item=>item.model==='Builtin/BW_water'&&asset.toLowerCase()==='builtin/shallow water');
  if(!item)throw new Error(`No asset found at ${asset}`);
  const native=findExport(exports,item.model);
  const aliases=items.filter(candidate=>candidate===item||(native&&findExport(exports,candidate.model)===native));
  const identities=new Set(aliases.flatMap(candidate=>[candidate.model,candidate.palettePath,candidate.id,candidate.id.replace(/^asset\./,'')].filter(Boolean)));
  if(native)identities.add(native.nativePath);
  const inferredSources=new Map(collisionReport?.assets.map(entry=>[entry.asset,entry.source]));
  const sources=candidate=>[candidate.source,inferredSources.get(candidate.model)];
  const sharedSources=new Set(items.filter(candidate=>!aliases.includes(candidate)).flatMap(sources));
  for(const source of aliases.flatMap(sources)){
   if(source&&!sharedSources.has(source))identities.add(source);
  }
  const worlds=await worldReferences(root,identities);
  const hidden=await readHiddenAssets(root);
  const alreadyHidden=aliases.every(candidate=>hidden.includes(candidate.model));
  log(`Asset: ${item.model}`);
  log(`Repository worlds using this asset: ${worlds.size} (hosted worlds excluded)`);
  for(const [id,{files}] of worlds){
   log(`  ${id} (${files.length?files.map(file=>path.relative(root,file)).join(', '):'Studio world catalog'})`);
  }
  if(options.unregister){
   if(native)throw new Error(`'${item.model}' has a native export; unregistering its binding would not remove it from the editor catalog`);
   const registry=JSON.parse(await fs.readFile(path.join(root,'worlds/roblox-assets.json'),'utf8'));
   if(!Object.values(registry).some(binding=>(binding.path||binding.model)===item.model)){
    throw new Error(`No registry binding found for '${item.model}'`);
   }
   if(!options.apply){log('Preview only. Add --apply to remove this asset from the registry and rebuild the editor catalog.');return;}
   if(worlds.size&&!await (options.confirm||confirmHide)(worlds.size,'unregister')){
    log('Cancelled. Registry and editor catalog are unchanged.');
    return;
   }
   await unregisterAsset(root,item,aliases,hidden);
   log(`Unregistered ${item.model} and rebuilt the editor catalog. The Roblox asset and local source files remain; existing placements are preserved but may no longer resolve.`);
   return;
  }
  if(alreadyHidden){log('Already hidden from the object picker.');return;}
  if(!options.apply){
   log('Preview only. Add --apply to hide this asset from the object picker.');
   return;
  }
  if(worlds.size&&!await (options.confirm||confirmHide)(worlds.size,'hide')){
   log('Cancelled. Asset visibility is unchanged.');
   return;
  }
  const updated=[...new Set([...hidden,...aliases.map(candidate=>candidate.model)])].sort();
  const file=hiddenAssetFile(root),pending=file+'.pending';
  await fs.writeFile(pending,JSON.stringify({ClassName:'StringValue',Properties:{Value:JSON.stringify(updated)}},null,2)+'\n');
  await fs.rename(pending,file);
  log(`Hidden ${item.model}. Existing placements are preserved. Sync Rojo and restart Play to refresh the object picker.`);
 }finally{
  await lock.close();
  await fs.unlink(lockPath);
 }
}

if(require.main===module) (async()=>{
 const {positionals,values}=parseArgs({allowPositionals:true,options:{apply:{type:'boolean'},unregister:{type:'boolean'}}});
 if(positionals.length!==1)throw new Error('Usage: node tools/delete-asset.js /Forest/Bridge [--apply] [--unregister]');
 await deleteAsset(path.resolve(__dirname,'..'),positionals[0],values);
})().catch(error=>{console.error(error.message);process.exitCode=1;});
module.exports={deleteAsset,unregisterAsset};
