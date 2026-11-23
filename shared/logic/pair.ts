import type { Observation, View } from './records';

export interface ObservationPair {
  part_id: string;
  view: View;
  out: Observation | null;
  back: Observation | null;
}

export function pairObservations(rentalId: string, observations: readonly Observation[]): ObservationPair[] {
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
  return [...pairs.values()];
}
