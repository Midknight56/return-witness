import type { OwnerStore } from './ownerStore';
import { workspacePath, type Workspace } from './repo';
import { blobBase64, isEvidenceKey, PHOTO_MAX_BYTES } from './photos';
import { schemaGuard, syncPath, type DomainRecord } from './schemas';

type Row<T> = { key: string; value: T };
type EncodedPhoto = { type: string; base64: string };

export interface RentalCopy {
  records: Row<DomainRecord>[];
  evidence: Row<EncodedPhoto>[];
}

// Two checks of a full 60-part kit with four views each can hold 480 pictures.
// Base64 at the capture limit needs 120 MiB. The rest leaves room for the records and drawings.
export const RENTAL_COPY_MAX_BYTES = 128 * 1024 * 1024;
const maxBase64 = Math.ceil(PHOTO_MAX_BYTES / 3) * 4;

export async function readRentalCopy(store: OwnerStore, workspace: Workspace | null): Promise<RentalCopy | undefined> {
  if (!workspace) return;
  const prefix = workspacePath(workspace.id) + '/';
  const { records, blobs } = await store.tx(['records', 'blobs'], async (tx) => {
    const recordKeys = (await tx.keys('records')).filter((key) => key.startsWith(prefix) && syncPath(key)?.domain);
    const blobKeys = (await tx.keys('blobs')).filter(isEvidenceKey);
    const records = await Promise.all(recordKeys.map(async (key) => ({ key, value: (await tx.get<DomainRecord>('records', key))! })));
    const blobs = await Promise.all(blobKeys.map(async (key) => ({ key, value: (await tx.get<Blob>('blobs', key))! })));
    return { records, blobs };
  });
  if (!records.length && !blobs.length) return;
  const evidence = await Promise.all(blobs.map(async ({ key, value }) => ({
    key, value: { type: value.type, base64: await blobBase64(value) },
  })));
  return { records, evidence };
}

function row(value: unknown): value is Row<unknown> {
  return !!value && typeof value === 'object' && Object.keys(value).length === 2 &&
    'key' in value && typeof value.key === 'string' && 'value' in value;
}

export function isRentalCopy(value: unknown, workspace: Workspace | null): value is RentalCopy {
  if (!workspace || !value || typeof value !== 'object' || Object.keys(value).length !== 2 ||
      !('records' in value) || !('evidence' in value) || !Array.isArray(value.records) || !Array.isArray(value.evidence)) return false;
  const root = workspacePath(workspace.id) + '/';
  const keys = new Set<string>();
  for (const record of value.records) {
    if (!row(record) || !record.key.startsWith(root) || keys.has(record.key)) return false;
    const path = syncPath(record.key);
    const saved = record.value as DomainRecord | null;
    if (!path?.domain || saved?.id !== path.id || !schemaGuard.check(path.domain.schema, saved).ok) return false;
    keys.add(record.key);
  }
  for (const evidence of value.evidence) {
    if (!row(evidence) || !isEvidenceKey(evidence.key) || keys.has(evidence.key)) return false;
    const image = evidence.value as EncodedPhoto | null;
    if (!image || typeof image !== 'object' || Object.keys(image).length !== 2 ||
        !(image.type === 'image/png' || image.type === 'image/jpeg' && evidence.key.startsWith('picture:')) ||
        typeof image.base64 !== 'string' || !image.base64.length || image.base64.length > maxBase64 ||
        image.base64.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(image.base64)) return false;
    keys.add(evidence.key);
  }
  return true;
}

export async function restoreRentalCopy(store: OwnerStore, workspace: Workspace | null, madeOn: string, copy?: RentalCopy) {
  await store.tx(['records', 'blobs', 'meta'], (tx) => {
    if (workspace) tx.put('records', workspacePath(workspace.id), workspace);
    for (const { key, value } of copy?.records ?? []) tx.put('records', key, value);
    for (const { key, value } of copy?.evidence ?? []) {
      const bytes = Uint8Array.from(atob(value.base64), (character) => character.charCodeAt(0));
      if (bytes.length > PHOTO_MAX_BYTES) throw new Error('Invalid copy evidence size');
      tx.put('blobs', key, new Blob([bytes], { type: value.type }));
    }
    tx.put('meta', 'kept_on', madeOn);
  });
}
