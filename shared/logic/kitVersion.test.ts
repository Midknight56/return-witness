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

  it('makes a new version for any parts change, even with no open rental, so closed rentals keep their parts', () => {
    const closed = { ...rental, state: 'closed' as const };
    const parts = [{ ...kit.parts[0], asset_tag: 'TAG-NEW' }, ...kit.parts.slice(1)];
    for (const rentals of [[], [closed]]) {
      const newer = editKit(kit, { parts }, rentals, at);
      expect(newer.version).toBe(kit.version + 1);
      expect(newer.id).toBe(`${kit.kit_id}-v${kit.version + 1}`);
      expect(newer.parts[0].asset_tag).toBe('TAG-NEW');
      expect(kit.parts[0].asset_tag).toBe(sample.kits.parts[0].asset_tag);
    }
    expect(kitForRental([editKit(kit, { parts }, [closed], at), kit], closed)).toBe(kit);
  });

  it('keeps the same version when the parts are passed again unchanged', () => {
    const copy = kit.parts.map((part) => ({ ...part, views: [...part.views] }));
    expect(editKit(kit, { name: golden.same_version.name, parts: copy }, [], at).version).toBe(kit.version);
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
