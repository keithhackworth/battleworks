'use strict';
const fs = require('node:fs/promises');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { alignProfile } = require('./bulk-collision');

const version = 3;
const artifact = 'worlds/native-collision-verification.json';
const accepted = new Set(['verified', 'corrected', 'symmetric']);
const observed = new Set([...accepted, 'ambiguous', 'low-coverage', 'bounds-mismatch']);
const hash = value => createHash('sha256').update(value).digest('hex');

async function applyVerification(root, items, exports, report) {
 let results = {};
 try {
  const data = JSON.parse(await fs.readFile(path.join(root, artifact), 'utf8'));
  if (data.version === version) results = data.assets;
 } catch (error) {
  if (error.code !== 'ENOENT') throw error;
 }
 const nativeHashes = new Map();
 const rows = new Map(report?.assets.map(row => [row.asset, row]));
 for (const item of items) {
  const row = rows.get(item.model);
  if (!item.checkNativeProfile || !row) {
   if (row) row.verification = row.fit === 'mesh' ? 'native-sampling' :
    row.nativeAxes ? 'configured-axes' : 'source-profile';
   continue;
  }
  const native = exports.find(entry => entry.path === (item.palettePath || item.model));
  if (native && !nativeHashes.has(native.file)) nativeHashes.set(native.file, hash(await fs.readFile(native.file)));
  const nativeIdentity = item.cloudModel || (native && [native.nativePath, nativeHashes.get(native.file)]);
  const sourceRevision = hash(await fs.readFile(path.join(root, row.source)));
  item.collisionFingerprint = hash(JSON.stringify([version, sourceRevision, nativeIdentity, item.collider]));
  row.fingerprint = item.collisionFingerprint;
  const record = Object.hasOwn(results, item.model) ? results[item.model] : undefined;
  const versionId = record?.nativeVersion;
  const validDelivery = item.cloudModel ? typeof versionId === 'string' && /^[1-9]\d*$/.test(versionId)
   && Number.isSafeInteger(Number(versionId)) : native && versionId === undefined;
  if (record?.fingerprint !== item.collisionFingerprint || !validDelivery || !observed.has(record.status) ||
      typeof record.details !== 'string' || record.details.length > 2000) {
   row.verification = record ? 'stale' : 'studio-validation-required';
   continue;
  }
  const axes = accepted.has(record.status) ? record.axes : undefined;
  if (accepted.has(record.status) && !axes) throw new Error(`Missing verified axes for ${item.model}`);
  item.collider = alignProfile(item.collider, axes);
  item.nativeCollision = { version, status: record.status, ...(versionId && { nativeVersion: versionId }),
   ...(axes && { axes }), details: record.details };
  row.verification = record.status;
  row.details = record.details;
  if (axes) row.verifiedAxes = axes;
  if (versionId) row.nativeVersion = versionId;
 }
 if (report) {
  report.version = 2;
  report.summary.verification = {};
  report.summary.verifiedCorrections = report.assets.filter(row => row.verifiedAxes &&
   (row.verifiedAxes[0] !== 1 || row.verifiedAxes[2] !== 3)).length;
  for (const row of report.assets) {
   const name = row.verification;
   report.summary.verification[name] = (report.summary.verification[name] || 0) + 1;
  }
 }
}

module.exports = { applyVerification, artifact, version, observed };
