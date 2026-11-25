// A skip with no earlier count means "not counted", never "0 present".
import { describe, expect, it } from 'vitest';
import sample from '../fixtures/logic/domain_records.json';
import { countReturn, countedRows, notCountedParts } from './counts';
import type { Kit, Observation, Rental, Revision } from './records';

const base = sample.observations as Observation;
const rental = sample.rentals as Rental;
const kit: Kit = { ...(sample.kits as Kit), parts: [{ ...(sample.kits as Kit).parts[0]!, part_id: 'p', label: 'Charger', qty: 1, views: ['front', 'label'] }] };

const row = (id: string, phase: 'out' | 'back', count: number, view: Observation['view'] = 'front', at = rental.out_at): Observation =>
  ({ ...base, id, rental_id: rental.id, part_id: 'p', phase, view, at, confirmed: { label_text: '', note: '', present: count > 0, count } });
const skip = (target: string, reason: string, at = rental.out_at): Revision =>
  ({ id: 'rev-' + target + at, rental_id: rental.id, target, field: 'skipped', old: '', new: reason, by: 'staff', at });

describe('a skipped view', () => {
  it('with no earlier count does not make the part missing at return', () => {
    const rows = [row('b', 'back', 0)];
    const result = countReturn(kit, rental, rows, [skip('b', 'Packed')]);
    expect(result.missing).toEqual([]);
    expect(result.counts.back).toBe(0);
    expect(notCountedParts(kit, rental, rows, [skip('b', 'Packed')])).toEqual([{ part_id: 'p', label: 'Charger', phase: 'back' }]);
  });

  it('with no earlier count is named at check out and leaves the return count alone', () => {
    const rows = [row('o', 'out', 0), row('b', 'back', 1)];
    expect(countReturn(kit, rental, rows, [skip('o', 'Packed')]).missing).toEqual([]);
    expect(notCountedParts(kit, rental, rows, [skip('o', 'Packed')])).toEqual([{ part_id: 'p', label: 'Charger', phase: 'out' }]);
  });

  it('is not a counted row', () => {
    expect(countedRows([row('o', 'out', 0), row('b', 'back', 1)], [skip('o', 'Packed')]).map((item) => item.id)).toEqual(['b']);
  });

  it('with an earlier count keeps that count', () => {
    const rows = [row('b1', 'back', 1), row('b2', 'back', 1, 'label', rental.due_at)];
    const history = [skip('b2', 'Dark')];
    expect(countReturn(kit, rental, rows, history).counts.back).toBe(1);
    expect(notCountedParts(kit, rental, rows, history)).toEqual([]);
  });

  it('after a real zero leaves the part missing', () => {
    const rows = [row('b1', 'back', 0), row('b2', 'back', 0, 'label', rental.due_at)];
    const history = [skip('b2', 'Dark')];
    expect(countReturn(kit, rental, rows, history).missing).toEqual([{ part_id: 'p', label: 'Charger', missing: 1 }]);
    expect(notCountedParts(kit, rental, rows, history)).toEqual([]);
  });

  it('counts again once it is captured', () => {
    const history = [skip('b', 'Packed'), skip('b', '', rental.due_at)];
    expect(countReturn(kit, rental, [row('b', 'back', 0)], history).missing).toEqual([{ part_id: 'p', label: 'Charger', missing: 1 }]);
  });

  it('a part with no return row at all is still missing', () => {
    expect(countReturn(kit, rental, [row('o', 'out', 1)], []).missing).toEqual([{ part_id: 'p', label: 'Charger', missing: 1 }]);
  });
});
