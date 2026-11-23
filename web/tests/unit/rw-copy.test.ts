import { afterEach, expect, it } from 'vitest';
import fixture from '@shared/fixtures/returns/r02.json';
import type { Kit, Mark, Observation, Rental } from '@shared/logic/records';
import { buildCopy, restoreFromFile, openOlderWorkspace } from '../../src/app/workspaces';
import { workspacePath } from '../../src/data/repo';
import { savePhoto, signatureKey } from '../../src/data/photos';
import { boot, stop } from './app/boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

it('opens a saved copy with all records and local evidence in a new store', async () => {
  core = await boot('', { seedWorkspace: true });
  await core.saveConsent({ sync_on: false });
  const { app } = core;
  const root = workspacePath(app.repo.snap().workspace!.id);
  const kit = fixture.kit as Kit;
  const rental = fixture.rental as Rental;
  const observation = fixture.observations[0]! as Observation;
  const mark = fixture.marks[0]! as Mark;
  const picture = new Blob([new Uint8Array([1, 2, 3])], { type: 'image/jpeg' });
  const pictureId = await savePhoto(app.store, picture);
  const rentalPath = `${root}/rentals/${rental.id}`;
  await app.repo.putDomainRecord(`${root}/settings/shop`, { id: 'shop', shop_name: 'Shop', created_at: kit.created_at, updated_at: kit.updated_at, revision: 1 });
  await app.repo.putDomainRecord(`${root}/kits/${kit.id}`, { ...kit });
  await app.repo.putDomainRecord(rentalPath, { ...rental, renter_name: 'Device name only' });
  await app.repo.putDomainRecord(`${rentalPath}/observations/${observation.id}`, { ...observation, photo_local_id: pictureId });
  await app.repo.putDomainRecord(`${rentalPath}/marks/${mark.id}`, { ...mark });
  await app.repo.putDomainRecord(`${rentalPath}/revisions/edit-note`, {
    id: 'edit-note', rental_id: rental.id, target: observation.id, field: 'confirmed.note', old: '', new: 'Clear', by: 'staff', at: observation.at,
  });
  await app.store.put('blobs', signatureKey(rental.id, 'back_renter'), new Blob(['signature'], { type: 'image/png' }));
  const records = await app.store.all('records');
  const blobs = await app.store.all<Blob>('blobs');
  const copy = await buildCopy();
  const opened = await restoreFromFile(new Blob([JSON.stringify(copy)]));
  expect(opened.ok).toBe(true);
  if (!opened.ok) throw new Error('Copy could not be opened');
  expect(await openOlderWorkspace(opened.key)).toBe(true);
  const sorted = <T extends { key: string }>(rows: T[]) => rows.sort((a, b) => a.key.localeCompare(b.key));
  expect(sorted(await app.store.all('records'))).toEqual(sorted(records));
  const restored = sorted(await app.store.all<Blob>('blobs'));
  expect(restored.map((row) => row.key)).toEqual(sorted(blobs).map((row) => row.key));
  for (const [i, entry] of restored.entries()) {
    expect(entry.value.type).toBe(blobs[i]!.value.type);
    expect(await entry.value.bytes()).toEqual(await blobs[i]!.value.bytes());
  }
});
