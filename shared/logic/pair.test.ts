import { describe, expect, it } from 'vitest';
import sample from '../fixtures/logic/domain_records.json';
import golden from '../fixtures/logic/pair_cases.json';
import { pairObservations } from './pair';
import type { Kit, Observation } from './records';

const out = sample.observations as Observation;
const later: Observation = { ...out, id: 'out-later', at: '2026-11-20T15:01:00.000Z' };
const back: Observation = { ...out, id: 'back-front', phase: 'back', at: '2026-11-22T16:30:00.000Z' };
const ids = (pairs: ReturnType<typeof pairObservations>) => pairs.map(({ part_id, view, out, back }) =>
  ({ part_id, view, out: out?.id ?? null, back: back?.id ?? null }));

describe('paired observations', () => {
  it('follows kit part and view order, keeping unknown parts last in storage order', () => {
    const kit = sample.kits as Kit;
    const [body, charger] = kit.parts;
    const observations: Observation[] = [
      { ...out, part_id: 'unknown-z' },
      { ...out, part_id: charger.part_id },
      { ...out, part_id: body.part_id, view: 'label' },
      { ...out, part_id: 'unknown-a' },
      { ...out, part_id: body.part_id, view: 'other' },
      out,
    ];
    const pairs = pairObservations(out.rental_id, observations, kit);
    expect(pairs.map(({ part_id, view }) => [part_id, view])).toEqual([
      [body.part_id, 'front'], [body.part_id, 'label'], [body.part_id, 'other'],
      [charger.part_id, 'front'], ['unknown-z', 'front'], ['unknown-a', 'front'],
    ]);
  });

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
