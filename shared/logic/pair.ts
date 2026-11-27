import type { Kit, Observation, View } from './records';

export interface ObservationPair {
  part_id: string;
  view: View;
  out: Observation | null;
  back: Observation | null;
}

export function pairObservations(rentalId: string, observations: readonly Observation[], kit?: Kit): ObservationPair[] {
  const pairs = new Map<string, ObservationPair>();
  for (const observation of observations) {
    if (observation.rental_id !== rentalId || !observation.confirmed) continue;
    const { part_id, view, phase, at } = observation;
    const key = JSON.stringify([part_id, view]);
    let pair = pairs.get(key);
    if (!pair) {
      pair = { part_id, view, out: null, back: null };
      pairs.set(key, pair);
    }

    const previous = pair[phase];
    if (!previous || at > previous.at) pair[phase] = observation;
  }
  const result = [...pairs.values()];
  if (!kit) return result;

  const partOrder = new Map(kit.parts.map(({ part_id }, index) => [part_id, index]));
  return result.sort((a, b) => {
    const aPart = partOrder.get(a.part_id) ?? kit.parts.length;
    const bPart = partOrder.get(b.part_id) ?? kit.parts.length;
    if (aPart !== bPart) return aPart - bPart;

    const views = kit.parts[aPart]?.views;
    if (!views) return 0;
    const aView = views.indexOf(a.view);
    const bView = views.indexOf(b.view);
    return (aView < 0 ? views.length : aView) - (bView < 0 ? views.length : bView);
  });
}
