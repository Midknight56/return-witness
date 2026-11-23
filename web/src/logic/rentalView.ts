import type { Kit, Mark, Observation, Rental } from '@shared/logic/records';
import { countReturn } from '@shared/logic/counts';
import { pairObservations } from '@shared/logic/pair';

export interface RentalView {
  rental: Rental;
  kit: Kit;
  observations: Observation[];
  marks: Mark[];
}

export function packetFacts({ kit, rental, observations, marks }: RentalView) {
  const { counts, missing } = countReturn(kit, rental, observations);
  return { counts, missing, marks: marks.map(({ status, text }) => ({ status, text })) };
}

export function kitNotes({ kit, rental, observations }: RentalView) {
  const pairs = pairObservations(rental.id, observations);
  return kit.parts.map(({ part_id }) => {
    const views = pairs.filter((pair) => pair.part_id === part_id);
    return {
      part_id,
      out: views.flatMap(({ out }) => out?.confirmed.note ? [out.confirmed.note] : []),
      back: views.flatMap(({ back }) => back?.confirmed.note ? [back.confirmed.note] : []),
    };
  });
}

