import type { Kit, Mark, Observation, Rental, Revision } from '@shared/logic/records';
import { countReturn, countedRows, notCountedParts } from '@shared/logic/counts';
import { pairObservations } from '@shared/logic/pair';

export interface RentalView {
  rental: Rental;
  kit: Kit;
  observations: Observation[];
  marks: Mark[];
  revisions: Revision[];
}

export function packetFacts({ kit, rental, observations, marks, revisions }: RentalView) {
  const { counts, missing } = countReturn(kit, rental, observations, revisions);
  const skipped = notCountedParts(kit, rental, observations, revisions);
  // The parts' names stay on the device: the summary check keeps each mark with its own part (the cloud body drops them).
  const partName = (id: string) => kit.parts.find((part) => part.part_id === id)?.label;
  return {
    counts, missing, skipped, parts: kit.parts.map((part) => part.label),
    marks: marks.map(({ status, text, part_id }) => ({ status, text, part: partName(part_id) })),
  };
}

export function kitNotes({ kit, rental, observations, revisions }: RentalView) {
  const pairs = pairObservations(rental.id, countedRows(observations, revisions));
  return kit.parts.map(({ part_id }) => {
    const views = pairs.filter((pair) => pair.part_id === part_id);
    return {
      part_id,
      out: views.flatMap(({ out }) => out?.confirmed.note ? [out.confirmed.note] : []),
      back: views.flatMap(({ back }) => back?.confirmed.note ? [back.confirmed.note] : []),
    };
  });
}

