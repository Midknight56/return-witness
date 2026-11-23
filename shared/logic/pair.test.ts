import { describe, expect, it } from 'vitest';
import sample from '../fixtures/logic/domain_records.json';
import golden from '../fixtures/logic/pair_cases.json';
import { pairObservations } from './pair';
import type { Observation } from './records';

const out = sample.observations as Observation;
const later: Observation = { ...out, id: 'out-later', at: '2026-11-20T15:01:00.000Z' };
const back: Observation = { ...out, id: 'back-front', phase: 'back', at: '2026-11-22T16:30:00.000Z' };
const ids = (pairs: ReturnType<typeof pairObservations>) => pairs.map(({ part_id, view, out, back }) =>
  ({ part_id, view, out: out?.id ?? null, back: back?.id ?? null }));

describe('paired observations', () => {
  it('keeps a view seen only on either side', () => {
    expect(ids(pairObservations(out.rental_id, [
      out, { ...back, id: 'back-label', view: 'label' },
    ]))).toEqual(golden.one_sided);
  });

  it('uses the newest confirmation of each phase in the same rental, part and view', () => {
    const olderBack = { ...back, id: 'back-earlier', at: '2026-11-22T16:00:00.000Z' };
    expect(ids(pairObservations(out.rental_id, [
      later, out, back, olderBack,
      { ...back, part_id: 'charger', id: 'back-charger' },
      { ...later, rental_id: 'different-rental', at: back.at },
    ]))).toEqual(golden.newest);
  });
});
