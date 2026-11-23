import { describe, expect, it } from 'vitest';
import sample from '../fixtures/logic/domain_records.json';
import golden from '../fixtures/logic/kit_version_cases.json';
import type { Kit, Rental } from './records';
import { editKit, kitForRental } from './kitVersion';

const kit = sample.kits as Kit;
const rental = sample.rentals as Rental;
const at = rental.due_at;

describe('kit versions', () => {
  it.each(['out', 'back'] as const)('keeps the original kit for an open rental in %s', (state) => {
    const open = { ...rental, state };
    const newer = editKit(kit, { name: golden.new_version.name }, [open], at);
    expect(newer).toEqual({ ...kit, ...golden.new_version });
    expect(kitForRental([newer, kit], open)).toBe(kit);
    expect(kitForRental([newer], open)).toBeUndefined();
    expect(kit.name).toBe(sample.kits.name);
  });

  it('edits the same version when no open rental uses it', () => {
    expect(editKit(kit, { name: golden.same_version.name }, [
      { ...rental, state: 'closed' },
      { ...rental, kit_id: 'another-kit' },
      { ...rental, kit_version: 2 },
    ], at)).toEqual({ ...kit, ...golden.same_version });
  });

  it('rejects part counts and quantities outside the schema limits', () => {
    const tooMany = Array.from({ length: 61 }, (_, index) => ({
      ...kit.parts[0], part_id: `part-${index}`,
    }));
    for (const parts of [[], tooMany, [{ ...kit.parts[0], qty: -1 }], [{ ...kit.parts[0], qty: 100 }]]) {
      expect(() => editKit(kit, { parts }, [], at)).toThrow(RangeError);
    }
  });
});
