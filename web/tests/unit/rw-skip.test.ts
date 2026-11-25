// Skip saves "not counted": the repo marks the row, and the missing list, pair board and packet say Skipped.
import { expect, it } from 'vitest';
import type { Part } from '@shared/logic/records';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { packetFacts } from '../../src/logic/rentalView';
import { checkF5 } from '@shared/logic/packetSlots';
import { MissingRows } from '../../src/screens/S09Missing';

const part: Part = { part_id: 'p', label: 'Charger', qty: 1, asset_tag: null, views: ['front'] };
const nothing = { count: 0, present: false, note: 'Skipped: Packed', label_text: '' };
const text = (screen: unknown) => JSON.stringify(screen, (key, field) => key.startsWith('__') ? undefined : field);

async function skippedReturn(name: string) {
  const repo = createRepo({ store: createMemoryOwnerStore('local/' + name) });
  await repo.createWorkspace({ name: 'Pine Camera' });
  const kit = await repo.saveKit({ name: 'Set', parts: [part] });
  const rental = await repo.openRental(kit.id, '2026-11-30T00:00:00.000Z');
  await repo.startReturn(rental.id);
  const capture = (confirmed: typeof nothing, skip: string) => repo.capture(rental.id, {
    phase: 'back', part_id: 'p', view: 'front', side: 'typed', proposed: null, model: null, confirmed,
  }, [], undefined, skip);
  const row = await capture(nothing, 'Packed');
  const view = () => {
    const snap = repo.snap();
    return { kit, rental: snap.rentals[0]!, observations: snap.observations, marks: snap.marks, revisions: snap.revisions };
  };
  return { repo, row, view, capture };
}

it('writes the skipped revision, and an empty one once the view is captured', async () => {
  const { repo, row, capture } = await skippedReturn('skip-rev');
  expect(repo.snap().revisions).toContainEqual(expect.objectContaining({ target: row.id, field: 'skipped', old: '', new: 'Packed' }));
  await capture({ count: 1, present: true, note: 'Here', label_text: '' }, '');
  expect(repo.snap().revisions).toContainEqual(expect.objectContaining({ target: row.id, field: 'skipped', old: 'Packed', new: '' }));
});

it('does not list a skipped part as missing, and names it as skipped', async () => {
  const { view } = await skippedReturn('skip-list');
  const screen = text(MissingRows(view()));
  expect(screen).not.toContain('1 missing');
  expect(screen).toContain('Charger (Back): Skipped');
});

it('does not call the part missing in the packet, and names it as skipped', async () => {
  const { view } = await skippedReturn('skip-packet');
  const body = checkF5(undefined, packetFacts(view()), { SHOP: 'Pine Camera', DATE: '30 Nov' }).body;
  expect(body).not.toContain('Charger: 1 missing');
  expect(body).toContain('Charger (Back): Skipped');
});
