import { describe, expect, it } from 'vitest';
import sample from '../fixtures/logic/domain_records.json';
import golden from '../fixtures/logic/counts_cases.json';
import { countReturn } from './counts';
import type { Kit, Observation, Rental } from './records';

const kit = sample.kits as Kit;
const rental = sample.rentals as Rental;
const out = sample.observations as Observation;
const back: Observation = { ...out, phase: 'back', at: rental.due_at };

describe('return counts', () => {
  it('counts each part once per phase and ignores observations outside the rental and kit', () => {
    const observations: Observation[] = [
      out, { ...out, view: 'label' }, back, { ...back, view: 'label' },
      { ...back, rental_id: 'another-rental', part_id: 'charger' },
      { ...back, part_id: 'spare' },
    ];
    expect(countReturn(kit, rental, observations)).toEqual(golden.multiple_views);
  });

  it('uses the newest confirmation across views regardless of input order', () => {
    const correction: Observation = {
      ...back, view: 'label', at: '2026-11-22T17:00:00.000Z',
      confirmed: { ...back.confirmed, present: false, count: 0 },
    };
    expect(countReturn(kit, rental, [correction, out, back])).toEqual(golden.corrected_return);
  });

  it('counts extra items without reporting negative missing quantities', () => {
    const extra = { ...back, confirmed: { ...back.confirmed, count: 2 } };
    expect(countReturn(kit, rental, [out, extra])).toEqual(golden.extra_return);
  });

  it.each([-1, 100, 1.5])('rejects an invalid count of %s', (count) => {
    const invalid = { ...back, confirmed: { ...back.confirmed, count } };
    expect(() => countReturn(kit, rental, [out, invalid])).toThrow(RangeError);
  });

  it('accepts the maximum count', () => {
    const max = { ...back, confirmed: { ...back.confirmed, count: 99 } };
    expect(countReturn(kit, rental, [out, max]).counts.back).toBe(99);
  });
});
