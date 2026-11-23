import { expect, it } from 'vitest';
import r02 from '@shared/fixtures/returns/r02.json';
import type { Kit, Observation, Part, Rental } from '@shared/logic/records';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { MissingRows } from '../../src/screens/S09Missing';

const fixtures = import.meta.glob('@shared/fixtures/returns/r0[1-5].json', { eager: true, import: 'default' });

it('shows the five fixture shortages in the missing list', () => {
  expect(Object.keys(fixtures)).toHaveLength(5);
  for (const [path, value] of Object.entries(fixtures)) {
    const { kit, rental, observations, expected } = value as {
      kit: Kit; rental: Rental; observations: Observation[];
      expected: { missing: { label: string; missing: number }[] };
    };
    const screen = MissingRows({ kit, rental, observations });
    const text = JSON.stringify(screen, (key, field) => key.startsWith('__') ? undefined : field);
    for (const item of expected.missing) {
      expect(text, path).toContain(item.label);
      expect(text, path).toContain(`${item.missing} missing`);
    }
    if (path.endsWith('r02.json')) {
      expect(text).toContain('Small clamp');
      expect(text).toContain('1 missing');
    }
  }
});

it('marks one part found late and preserves its earlier confirmed note', async () => {
  const repo = createRepo({ store: createMemoryOwnerStore('local/found-late') });
  await repo.createWorkspace({ name: 'Pine Camera' });
  const part = (r02.kit.parts as Part[]).find((item) => item.label === 'Small clamp')!;
  const kit = await repo.saveKit({ name: r02.kit.name, parts: [part] });
  const rental = await repo.openRental(kit.id, r02.rental.due_at);
  await repo.startReturn(rental.id);
  const observation = await repo.capture(rental.id, {
    phase: 'back', part_id: part.part_id, view: part.views[0]!, side: 'typed', proposed: null, model: null,
    confirmed: { count: part.qty - 1, present: part.qty > 1, note: 'One clamp still out', label_text: '' },
  });
  await expect(repo.foundLate(rental.id, part.part_id, '  ')).resolves.toBeUndefined();
  expect(repo.snap().revisions).toEqual([]);
  const updated = await repo.foundLate(rental.id, part.part_id, 'Found in case');
  expect(updated).toMatchObject({ id: observation.id, confirmed: { count: part.qty, note: 'Found in case' } });
  expect(repo.snap().revisions).toContainEqual(expect.objectContaining({
    target: observation.id, field: 'confirmed.note', old: 'One clamp still out', new: 'Found in case',
  }));
});
