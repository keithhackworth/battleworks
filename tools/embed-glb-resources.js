'use strict';

const fs = require('node:fs/promises');
const path = require('node:path');
const {inflateRawSync} = require('node:zlib');
const {fileURLToPath, pathToFileURL} = require('node:url');
const {readGlb, writeGlb} = require('./glb-collision');

const BIN_CHUNK = 0x004e4942;
const COASTER_SOURCE_DIR = path.resolve(__dirname, '../GLBs/coaster');
const COASTER_ARCHIVE = path.resolve(__dirname, '../GLBs/kenney_coaster-kit.zip');
const COASTER_TEXTURE_URI = 'Textures/colormap.png';
const COASTER_ARCHIVE_TEXTURE = 'Models/GLB format/Textures/colormap.png';
let coasterArchiveBytes;

function isExternal(uri) {
 return typeof uri === 'string' && !/^data:/i.test(uri);
}

function dataUriBytes(uri, sourceFile) {
 const match = /^data:([^,]*?),(.*)$/is.exec(uri);
 if (!match) throw new Error(`${sourceFile}: invalid data URI`);
 const [, metadata, payload] = match;
 if (metadata.split(';').includes('base64')) return Buffer.from(payload, 'base64');
 try {
  return Buffer.from(decodeURIComponent(payload));
 } catch (error) {
  throw new Error(`${sourceFile}: invalid data URI encoding`, {cause: error});
 }
}

async function readDependency(uri, sourceFile) {
 if (/^data:/i.test(uri)) return dataUriBytes(uri, sourceFile);

 let url;
 let expectedPath;
 try {
  url = new URL(uri, pathToFileURL(path.resolve(sourceFile)));
  if (url.protocol !== 'file:') throw new Error('only local relative dependencies are supported');
  expectedPath = fileURLToPath(url);
 } catch (error) {
  const resolved = path.resolve(path.dirname(sourceFile), uri);
  throw new Error(`${sourceFile}: cannot resolve dependency '${uri}' (expected ${resolved})`, {cause: error});
 }

 try {
  return await fs.readFile(expectedPath);
 } catch (error) {
  if (error.code === 'ENOENT') {
   const fallback = coasterTextureFallback(uri, sourceFile);
   if (fallback) {
    const coasterTexture = await readCoasterArchiveTexture(fallback);
    if (coasterTexture) return coasterTexture;
   }
   const archiveLocation = fallback ? ` or ${fallback.archivePath}:${fallback.entryPath}` : '';
   throw new Error(`${sourceFile}: missing dependency '${uri}' (expected ${expectedPath}${archiveLocation})`, {cause: error});
  }
  throw error;
 }
}

function coasterTextureFallback(uri, sourceFile) {
 if (uri !== COASTER_TEXTURE_URI || path.dirname(path.resolve(sourceFile)) !== COASTER_SOURCE_DIR) return null;
 return {archivePath: COASTER_ARCHIVE, entryPath: COASTER_ARCHIVE_TEXTURE};
}

function zipEntry(bytes, entryPath, archivePath) {
 const minEndRecordLength = 22;
 const searchStart = Math.max(0, bytes.length - minEndRecordLength - 0xffff);
 let endRecord = -1;
 for (let offset = bytes.length - minEndRecordLength; offset >= searchStart; offset--) {
  if (bytes.readUInt32LE(offset) === 0x06054b50) {
   endRecord = offset;
   break;
  }
 }
 if (endRecord < 0) throw new Error(`${archivePath}: invalid ZIP archive`);

 let offset = bytes.readUInt32LE(endRecord + 16);
 const entries = bytes.readUInt16LE(endRecord + 10);
 for (let index = 0; index < entries; index++) {
  if (bytes.readUInt32LE(offset) !== 0x02014b50) throw new Error(`${archivePath}: invalid ZIP directory`);
  const method = bytes.readUInt16LE(offset + 10);
  const compressedSize = bytes.readUInt32LE(offset + 20);
  const uncompressedSize = bytes.readUInt32LE(offset + 24);
  const nameLength = bytes.readUInt16LE(offset + 28);
  const extraLength = bytes.readUInt16LE(offset + 30);
  const commentLength = bytes.readUInt16LE(offset + 32);
  const localOffset = bytes.readUInt32LE(offset + 42);
  const name = bytes.toString('utf8', offset + 46, offset + 46 + nameLength);
  if (name === entryPath) {
   const flags = bytes.readUInt16LE(offset + 8);
   if (flags & 1) throw new Error(`${archivePath}: encrypted ZIP entries are unsupported`);
   if (bytes.readUInt32LE(localOffset) !== 0x04034b50) throw new Error(`${archivePath}: invalid ZIP entry '${entryPath}'`);
   const localNameLength = bytes.readUInt16LE(localOffset + 26);
   const localExtraLength = bytes.readUInt16LE(localOffset + 28);
   const dataOffset = localOffset + 30 + localNameLength + localExtraLength;
   const compressed = bytes.subarray(dataOffset, dataOffset + compressedSize);
   const data = method === 0 ? compressed : method === 8 ? inflateRawSync(compressed) : null;
   if (!data) throw new Error(`${archivePath}: unsupported compression for '${entryPath}'`);
   if (data.length !== uncompressedSize) throw new Error(`${archivePath}: invalid size for '${entryPath}'`);
   return data;
  }
  offset += 46 + nameLength + extraLength + commentLength;
 }
 return null;
}

async function readCoasterArchiveTexture(fallback) {
 if (coasterArchiveBytes === undefined) {
  try {
   coasterArchiveBytes = await fs.readFile(fallback.archivePath);
  } catch (error) {
   if (error.code !== 'ENOENT') throw error;
   coasterArchiveBytes = null;
  }
 }
 if (!coasterArchiveBytes) return null;
 return zipEntry(coasterArchiveBytes, fallback.entryPath, fallback.archivePath);
}

function imageMimeType(image, uri, sourceFile) {
 if (image.mimeType) return image.mimeType;
 const extension = path.extname(new URL(uri, pathToFileURL(path.resolve(sourceFile))).pathname).toLowerCase();
 const types = {
  '.avif': 'image/avif',
  '.jpeg': 'image/jpeg',
  '.jpg': 'image/jpeg',
  '.ktx2': 'image/ktx2',
  '.png': 'image/png',
  '.webp': 'image/webp',
 };
 if (types[extension]) return types[extension];
 throw new Error(`${sourceFile}: cannot infer MIME type for image dependency '${uri}'`);
}

async function embedExternalResources(bytes, sourceFile) {
 const source = readGlb(bytes);
 const json = source.json;
 const buffers = json.buffers || [];
 const images = json.images || [];
 const externalImages = images.filter(image => isExternal(image.uri));
 const externalBuffers = buffers.some(buffer => isExternal(buffer.uri));
 if (!externalImages.length && !externalBuffers) return bytes;

 const contents = [];
 for (let index = 0; index < buffers.length; index++) {
  const buffer = buffers[index];
  let data;
  if (buffer.uri) {
   data = await readDependency(buffer.uri, sourceFile);
  } else if (index === 0 && source.bin) {
   data = source.bin;
  } else {
   throw new Error(`${sourceFile}: GLB buffer ${index} has no embedded or external data`);
  }
  if (!Number.isInteger(buffer.byteLength) || buffer.byteLength < 0 || data.length < buffer.byteLength) {
   throw new Error(`${sourceFile}: GLB buffer ${index} is shorter than its declared byteLength`);
  }
  contents.push(data.subarray(0, buffer.byteLength));
 }

 const parts = [];
 const offsets = [];
 let byteLength = 0;
 const append = data => {
  const padding = (4 - byteLength % 4) % 4;
  if (padding) {
   parts.push(Buffer.alloc(padding));
   byteLength += padding;
  }
  const offset = byteLength;
  parts.push(data);
  byteLength += data.length;
  return offset;
 };

 for (const data of contents) offsets.push(append(data));

 for (const view of json.bufferViews || []) {
  const bufferIndex = view.buffer ?? 0;
  if (!Number.isInteger(bufferIndex) || !contents[bufferIndex]) {
   throw new Error(`${sourceFile}: bufferView references missing GLB buffer ${bufferIndex}`);
  }
  view.byteOffset = offsets[bufferIndex] + (view.byteOffset || 0);
  view.buffer = 0;
  const meshopt = view.extensions?.EXT_meshopt_compression;
  if (meshopt) {
   const meshoptBuffer = meshopt.buffer ?? bufferIndex;
   if (!Number.isInteger(meshoptBuffer) || !contents[meshoptBuffer]) {
    throw new Error(`${sourceFile}: meshopt bufferView references missing GLB buffer ${meshoptBuffer}`);
   }
   meshopt.byteOffset = offsets[meshoptBuffer] + (meshopt.byteOffset || 0);
   meshopt.buffer = 0;
  }
 }

 for (const image of externalImages) {
  const data = await readDependency(image.uri, sourceFile);
  const uri = image.uri;
  image.bufferView = (json.bufferViews ||= []).push({
   buffer: 0,
   byteOffset: append(data),
   byteLength: data.length,
  }) - 1;
  image.mimeType = imageMimeType(image, uri, sourceFile);
  delete image.uri;
 }

 const firstBuffer = buffers[0] || {};
 const embeddedBuffer = {...firstBuffer, byteLength};
 delete embeddedBuffer.uri;
 json.buffers = [embeddedBuffer];

 const padding = (4 - byteLength % 4) % 4;
 if (padding) parts.push(Buffer.alloc(padding));
 const binary = Buffer.concat(parts);
 let hasBinaryChunk = false;
 const chunks = source.chunks.map(chunk => {
  if (chunk.kind !== BIN_CHUNK) return chunk;
  hasBinaryChunk = true;
  return {...chunk, data: binary};
 });
 if (!hasBinaryChunk) chunks.push({kind: BIN_CHUNK, data: binary});
 return writeGlb(json, chunks, binary);
}

module.exports = {embedExternalResources};
