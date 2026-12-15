// Fichiers ZIP « sans compression », construits et lus SANS charger les documents en mémoire :
// les fichiers sont assemblés par référence (Blob) et lus par tranches.
// Indispensable sur iPhone, où Safari ferme l'application si la mémoire déborde.

const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[n] = c >>> 0;
  }
  return t;
})();

const CHUNK = 4 * 1024 * 1024;

/** CRC-32 d'un Blob, calculé par tranches de 4 Mo. */
export async function crc32Blob(blob: Blob): Promise<number> {
  let crc = 0xffffffff;
  for (let off = 0; off < blob.size; off += CHUNK) {
    const buf = new Uint8Array(await blob.slice(off, off + CHUNK).arrayBuffer());
    for (let i = 0; i < buf.length; i++) crc = CRC_TABLE[(crc ^ buf[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

const enc = new TextEncoder();

function dosDateTime(d = new Date()) {
  const time = (d.getHours() << 11) | (d.getMinutes() << 5) | Math.floor(d.getSeconds() / 2);
  const date = ((Math.max(1980, d.getFullYear()) - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate();
  return { time, date };
}

export interface ZipEntry { name: string; data: Blob }

/** Construit un ZIP (méthode « stockée ») à partir de Blobs, sans les copier en mémoire. */
export async function buildZip(entries: ZipEntry[], onProgress?: (done: number, total: number) => void): Promise<Blob> {
  const parts: BlobPart[] = [];
  const central: Uint8Array[] = [];
  const { time, date } = dosDateTime();
  let offset = 0;

  for (let i = 0; i < entries.length; i++) {
    const { name, data } = entries[i];
    const nameBytes = enc.encode(name);
    const crc = await crc32Blob(data);
    const size = data.size;
    if (offset + size > 0xfffffff0) throw new Error('Sauvegarde trop volumineuse pour un seul fichier');

    const local = new DataView(new ArrayBuffer(30));
    local.setUint32(0, 0x04034b50, true);
    local.setUint16(4, 20, true);          // version nécessaire
    local.setUint16(6, 0x0800, true);      // noms en UTF-8
    local.setUint16(8, 0, true);           // méthode : stockée
    local.setUint16(10, time, true);
    local.setUint16(12, date, true);
    local.setUint32(14, crc, true);
    local.setUint32(18, size, true);
    local.setUint32(22, size, true);
    local.setUint16(26, nameBytes.length, true);
    local.setUint16(28, 0, true);
    parts.push(local.buffer, nameBytes as BlobPart, data);

    const cd = new DataView(new ArrayBuffer(46));
    cd.setUint32(0, 0x02014b50, true);
    cd.setUint16(4, 20, true);
    cd.setUint16(6, 20, true);
    cd.setUint16(8, 0x0800, true);
    cd.setUint16(10, 0, true);
    cd.setUint16(12, time, true);
    cd.setUint16(14, date, true);
    cd.setUint32(16, crc, true);
    cd.setUint32(20, size, true);
    cd.setUint32(24, size, true);
    cd.setUint16(28, nameBytes.length, true);
    cd.setUint32(42, offset, true);
    const cdEntry = new Uint8Array(46 + nameBytes.length);
    cdEntry.set(new Uint8Array(cd.buffer), 0);
    cdEntry.set(nameBytes, 46);
    central.push(cdEntry);

    offset += 30 + nameBytes.length + size;
    onProgress?.(i + 1, entries.length);
    // Laisse respirer l'interface.
    if (i % 5 === 4) await new Promise((r) => setTimeout(r, 0));
  }

  const cdSize = central.reduce((a, c) => a + c.length, 0);
  const end = new DataView(new ArrayBuffer(22));
  end.setUint32(0, 0x06054b50, true);
  end.setUint16(8, entries.length, true);
  end.setUint16(10, entries.length, true);
  end.setUint32(12, cdSize, true);
  end.setUint32(16, offset, true);
  return new Blob([...parts, ...(central as BlobPart[]), end.buffer], { type: 'application/zip' });
}

const dec = new TextDecoder();

/** Lit le sommaire d'un ZIP et renvoie chaque fichier sous forme de Blob (tranche du ZIP, sans copie). */
export async function readZip(file: Blob): Promise<Map<string, Blob>> {
  const tailSize = Math.min(file.size, 66_000);
  const tail = new DataView(await file.slice(file.size - tailSize).arrayBuffer());
  let eocd = -1;
  for (let i = tail.byteLength - 22; i >= 0; i--) {
    if (tail.getUint32(i, true) === 0x06054b50) { eocd = i; break; }
  }
  if (eocd < 0) throw new Error('Archive ZIP invalide');
  const count = tail.getUint16(eocd + 10, true);
  const cdSize = tail.getUint32(eocd + 12, true);
  const cdOffset = tail.getUint32(eocd + 16, true);
  if (cdOffset === 0xffffffff) throw new Error('Archive ZIP64 non prise en charge');
  const cd = new DataView(await file.slice(cdOffset, cdOffset + cdSize).arrayBuffer());

  const out = new Map<string, Blob>();
  let p = 0;
  for (let n = 0; n < count && p + 46 <= cd.byteLength; n++) {
    if (cd.getUint32(p, true) !== 0x02014b50) break;
    const method = cd.getUint16(p + 10, true);
    const compSize = cd.getUint32(p + 20, true);
    const nameLen = cd.getUint16(p + 28, true);
    const extraLen = cd.getUint16(p + 30, true);
    const commentLen = cd.getUint16(p + 32, true);
    const localOffset = cd.getUint32(p + 42, true);
    const name = dec.decode(new Uint8Array(cd.buffer, cd.byteOffset + p + 46, nameLen));
    p += 46 + nameLen + extraLen + commentLen;
    if (name.endsWith('/')) continue;

    const lh = new DataView(await file.slice(localOffset, localOffset + 30).arrayBuffer());
    const start = localOffset + 30 + lh.getUint16(26, true) + lh.getUint16(28, true);
    const raw = file.slice(start, start + compSize);
    if (method === 0) {
      out.set(name, raw);
    } else if (method === 8) {
      // Fichier compressé (archive créée par un autre outil) : décompression de ce seul fichier.
      const { inflateSync } = await import('fflate');
      out.set(name, new Blob([inflateSync(new Uint8Array(await raw.arrayBuffer())) as BlobPart]));
    } else {
      throw new Error(`Méthode de compression non prise en charge (${method})`);
    }
  }
  return out;
}
