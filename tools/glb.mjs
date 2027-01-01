// Writes .glb files (models with bones, a picture and moves) without any library.
import zlib from 'node:zlib';

const CRC = Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
const crc = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };

/** rgba: 4 bytes a pixel, top row first. */
export function png(rgba, width, height) {
  const chunk = (name, data) => {
    const body = Buffer.concat([Buffer.from(name), data]), out = Buffer.alloc(body.length + 8);
    out.writeUInt32BE(data.length, 0); body.copy(out, 4); out.writeUInt32BE(crc(body), body.length + 4);
    return out;
  };
  const head = Buffer.alloc(13); head.writeUInt32BE(width, 0); head.writeUInt32BE(height, 4); head.set([8, 6, 0, 0, 0], 8);
  const rows = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) rows.set(rgba.subarray(y * width * 4, (y + 1) * width * 4), y * (width * 4 + 1) + 1);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

const FLOAT = 5126, USHORT = 5123, UINT = 5125, TYPES = { 1: 'SCALAR', 2: 'VEC2', 3: 'VEC3', 4: 'VEC4', 16: 'MAT4' };

export class Glb {
  constructor() {
    this.parts = []; this.length = 0;
    this.json = { asset: { version: '2.0', generator: "Let's Wrestle export" }, scene: 0, scenes: [{ nodes: [] }], nodes: [], meshes: [], materials: [], accessors: [], bufferViews: [] };
  }

  bytes(data) {
    const b = Buffer.from(data.buffer, data.byteOffset, data.byteLength), gap = (4 - (b.length % 4)) % 4;
    this.json.bufferViews.push({ buffer: 0, byteOffset: this.length, byteLength: b.length });
    this.parts.push(b, Buffer.alloc(gap)); this.length += b.length + gap;
    return this.json.bufferViews.length - 1;
  }

  accessor(array, size, more = {}) {
    const componentType = array instanceof Float32Array ? FLOAT : array instanceof Uint16Array ? USHORT : UINT;
    this.json.accessors.push({ bufferView: this.bytes(array), componentType, count: array.length / size, type: TYPES[size], ...more });
    return this.json.accessors.length - 1;
  }

  picture(name, file) {
    (this.json.images ??= []).push({ name, mimeType: 'image/png', bufferView: this.bytes(file) });
    this.json.samplers ??= [{ magFilter: 9728, minFilter: 9987 }]; // square pixels up close
    (this.json.textures ??= []).push({ source: this.json.images.length - 1, sampler: 0 });
    return this.json.textures.length - 1;
  }

  material(m) { return this.json.materials.push(m) - 1; }

  /** A three.js geometry. */
  mesh(name, g, material) {
    const { position: p, normal, uv, color, skinIndex, skinWeight } = g.attributes, f = (a) => Float32Array.from(a.array);
    const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
    for (let i = 0; i < p.array.length; i++) { lo[i % 3] = Math.min(lo[i % 3], p.array[i]); hi[i % 3] = Math.max(hi[i % 3], p.array[i]); }
    const attributes = { POSITION: this.accessor(f(p), 3, { min: lo.map(Math.fround), max: hi.map(Math.fround) }), NORMAL: this.accessor(f(normal), 3) };
    if (uv) attributes.TEXCOORD_0 = this.accessor(f(uv), 2);
    if (color) attributes.COLOR_0 = this.accessor(f(color), 3);
    if (skinIndex) { attributes.JOINTS_0 = this.accessor(Uint16Array.from(skinIndex.array), 4); attributes.WEIGHTS_0 = this.accessor(f(skinWeight), 4); }
    const indices = this.accessor(g.index ? Uint32Array.from(g.index.array) : Uint32Array.from({ length: p.count }, (_, i) => i), 1);
    return this.json.meshes.push({ name, primitives: [{ attributes, indices, material }] }) - 1;
  }

  node(n, parent = null) {
    const i = this.json.nodes.push(n) - 1;
    if (parent === null) this.json.scenes[0].nodes.push(i); else (this.json.nodes[parent].children ??= []).push(i);
    return i;
  }

  file() {
    this.json.buffers = [{ byteLength: this.length }];
    let text = Buffer.from(JSON.stringify(this.json)); text = Buffer.concat([text, Buffer.alloc((4 - (text.length % 4)) % 4, 32)]);
    const head = Buffer.alloc(20), mid = Buffer.alloc(8);
    head.write('glTF', 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(28 + text.length + this.length, 8); head.writeUInt32LE(text.length, 12); head.write('JSON', 16);
    mid.writeUInt32LE(this.length, 0); mid.write('BIN\0', 4);
    return Buffer.concat([head, text, mid, ...this.parts]);
  }
}
