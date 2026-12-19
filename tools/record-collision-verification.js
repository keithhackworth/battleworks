#!/usr/bin/env node
'use strict';
const fs = require('node:fs/promises');
const path = require('node:path');
const { artifact, version, observed } = require('./collision-verification');

async function record(logFile) {
 const root = path.resolve(__dirname, '..');
 const target = path.join(root, artifact);
 let assets = {};
 try {
  const previous = JSON.parse(await fs.readFile(target, 'utf8'));
  if (previous.version === version) assets = previous.assets;
 } catch (error) {
  if (error.code !== 'ENOENT') throw error;
 }
 const report = JSON.parse(await fs.readFile(path.join(root, 'assets/collision-report.json'), 'utf8'));
 const expected = new Map(report.assets.map(row => [row.asset, row.fingerprint]));
 const captured = new Map();
 const log = await fs.readFile(logFile, 'utf8');
 for (const line of log.split(/\r?\n/)) {
  const match = line.match(/\[BattleWorks collision audit\] (\{.*\})/);
  if (!match) continue;
  const { asset, version: algorithm, ...result } = JSON.parse(match[1]);
  if (algorithm !== version || !expected.get(asset) || expected.get(asset) !== result.fingerprint) {
   throw new Error(`Stale or unknown collision audit row for ${asset}. Sync the current catalog and rerun the audit.`);
  }
  if (observed.has(result.status)) captured.set(asset, result);
  else console.log(`${asset}: ${result.details}`);
 }
 if (!captured.size) throw new Error('No reusable observations in the Studio log.');
 assets = Object.fromEntries([...Object.entries(assets), ...captured]);
 await fs.writeFile(target + '.pending', JSON.stringify({version, assets}, null, 2) + '\n');
 await fs.rename(target + '.pending', target);
 console.log(`Recorded ${captured.size} observations. Run node tools/build-editor-catalog.js.`);
}
if (require.main === module) record(process.argv[2]).catch(error => { console.error(error.message); process.exitCode = 1; });
