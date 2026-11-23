import type { Signed } from '@shared/logic/records';
import type { OwnerStore } from './ownerStore';

export const PHOTO_MAX_BYTES = 192 * 1024;
export const pictureKey = (id: string) => `picture:${id}`;
export const signatureKey = (rentalId: string, party: keyof Signed) => `signature:${rentalId}:${party}`;

export function isEvidenceKey(key: string) {
  return /^picture:[\w-]{1,64}$|^signature:[\w-]{1,64}:(?:out|back)_(?:staff|renter)$/.test(key);
}

export async function savePhoto(store: OwnerStore, photo: Blob) {
  checkPhoto(photo);
  const id = crypto.randomUUID();
  await store.put('blobs', pictureKey(id), photo);
  return id;
}

export function checkPhoto(photo: Blob) {
  if (!['image/jpeg', 'image/png'].includes(photo.type) || !photo.size || photo.size > PHOTO_MAX_BYTES) {
    throw new Error('Invalid picture');
  }
}

export function photoFor(store: OwnerStore, id: string) {
  return store.get<Blob>('blobs', pictureKey(id));
}

/** Downsize large camera files before storage. Only the resized picture is offered to the reader. */
export async function preparePhoto(file: Blob): Promise<Blob> {
  if (file.size <= PHOTO_MAX_BYTES && ['image/jpeg', 'image/png'].includes(file.type)) return file;
  const bitmap = await createImageBitmap(file);
  try {
    const canvas = document.createElement('canvas');
    for (const edge of [1280, 960, 640, 320]) {
      const scale = Math.min(1, edge / Math.max(bitmap.width, bitmap.height));
      canvas.width = Math.max(1, Math.round(bitmap.width * scale));
      canvas.height = Math.max(1, Math.round(bitmap.height * scale));
      canvas.getContext('2d')!.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
      const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.8));
      if (blob && blob.size <= PHOTO_MAX_BYTES) return blob;
    }
    throw new Error('Picture is too large');
  } finally {
    bitmap.close();
  }
}

export async function blobBase64(blob: Blob) {
  const bytes = new Uint8Array(await blob.arrayBuffer());
  const chunks = [];
  for (let offset = 0; offset < bytes.length; offset += 8192) {
    chunks.push(String.fromCharCode(...bytes.subarray(offset, offset + 8192)));
  }
  return btoa(chunks.join(''));
}
