import { expect, it } from 'vitest';
import fixture from '@shared/fixtures/returns/r02.json';
import type { Part } from '@shared/logic/records';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { CloseReason } from '../../src/screens/S11Sign';

it('leaves the rental open until an unsigned close has a reason', async () => {
  const repo = createRepo({ store: createMemoryOwnerStore('local/close-test') });
  await repo.createWorkspace({ name: 'Shop' });
  const kit = await repo.saveKit({ name: fixture.kit.name, parts: fixture.kit.parts as Part[] });
  const rental = await repo.openRental(kit.id, fixture.rental.due_at);
  await repo.startReturn(rental.id);
  const blocked = await repo.closeRental(rental.id, '  ');
  expect(blocked.ok).toBe(false);
  expect(CloseReason({ reason: blocked.reason }).props.children).toBe('Get both signatures at each check or enter a reason.');
  expect(repo.snap().rentals[0]?.state).toBe('back');
  const closed = await repo.closeRental(rental.id, 'Renter declined to sign');
  expect(closed).toEqual({ ok: true, reason: 'reason_provided' });
  expect(CloseReason({ reason: closed.reason }).props.children).toBe('Closed with a reason.');
  expect(repo.snap().rentals[0]).toMatchObject({ state: 'closed', close_reason: 'Renter declined to sign' });
});
