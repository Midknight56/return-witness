import { expect, it } from 'vitest';
import fixture from '@shared/fixtures/returns/r02.json';
import type { Part } from '@shared/logic/records';
import { kitForRental } from '@shared/logic/kitVersion';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';

it('saves v2 and keeps the open rental on its v1 parts', async () => {
  const repo = createRepo({ store: createMemoryOwnerStore('local/kit-test') });
  await repo.createWorkspace({ name: 'Shop' });
  const kit = await repo.saveKit({ name: fixture.kit.name, parts: fixture.kit.parts as Part[] });
  const rental = await repo.openRental(kit.id, fixture.rental.due_at);
  const parts = kit.parts.map((part) => ({ ...part, qty: part.qty + 1 }));
  await expect(repo.saveKit({ name: kit.name, parts }, kit.id)).resolves.toMatchObject({ version: 2 });
  expect(kitForRental(repo.snap().kits, rental)?.parts).toEqual(kit.parts);
});
