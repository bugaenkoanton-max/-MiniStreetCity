import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { MeshoptDecoder } from 'meshoptimizer';

const [source, output] = process.argv.slice(2);
const glb = readFileSync(source);
if (glb.toString('ascii', 0, 4) !== 'glTF' || glb.readUInt32LE(4) !== 2) {
    throw new Error('Expected a glTF 2 binary');
}
const jsonLength = glb.readUInt32LE(12);
const document = JSON.parse(glb.toString('utf8', 20, 20 + jsonLength));
const binary = glb.subarray(28 + jsonLength);
const ignored = new Set(['EXT_meshopt_compression', 'KHR_texture_basisu']);
await MeshoptDecoder.ready;
mkdirSync(output, { recursive: true });
const chunks = [];
let offset = 0;

for (const image of document.images) {
    const view = document.bufferViews[image.bufferView];
    if (view.buffer !== 0 || image.mimeType !== 'image/ktx2') {
        throw new Error(`Unexpected image ${image.name}`);
    }
    const input = join(output, `${image.name}.ktx2`);
    const png = `${image.name}.png`;
    writeFileSync(input, binary.subarray(view.byteOffset, view.byteOffset + view.byteLength));
    delete image.bufferView;
    delete image.mimeType;
    image.uri = png;
}
for (const texture of document.textures) {
    texture.source = texture.extensions.KHR_texture_basisu.source;
    delete texture.extensions.KHR_texture_basisu;
    if (Object.keys(texture.extensions).length === 0) delete texture.extensions;
}
for (const view of document.bufferViews) {
    const compressed = view.extensions?.EXT_meshopt_compression;
    let bytes;
    if (compressed) {
        const length = compressed.count * compressed.byteStride;
        bytes = Buffer.alloc(length);
        const sourceBytes = binary.subarray(compressed.byteOffset, compressed.byteOffset + compressed.byteLength);
        MeshoptDecoder.decodeGltfBuffer(bytes, compressed.count, compressed.byteStride, sourceBytes, compressed.mode, compressed.filter || 'NONE');
        delete view.extensions.EXT_meshopt_compression;
        if (Object.keys(view.extensions).length === 0) delete view.extensions;
    } else {
        if (view.buffer !== 0) throw new Error('Unexpected uncompressed buffer');
        bytes = binary.subarray(view.byteOffset, view.byteOffset + view.byteLength);
    }
    if (bytes.length !== view.byteLength) throw new Error('Buffer view length changed');
    view.buffer = 0;
    view.byteOffset = offset;
    chunks.push(bytes, Buffer.alloc((4 - bytes.length % 4) % 4));
    offset += bytes.length + (4 - bytes.length % 4) % 4;
}
const decoded = Buffer.concat(chunks);
document.buffers = [{ uri: 'mesh.bin', byteLength: decoded.length }];
for (const key of ['extensionsUsed', 'extensionsRequired']) {
    document[key] = document[key].filter(extension => !ignored.has(extension));
}
writeFileSync(join(output, 'mesh.bin'), decoded);
writeFileSync(join(output, 'helicopter.gltf'), JSON.stringify(document));
