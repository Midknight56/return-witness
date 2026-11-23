import rules from '../rules/return_rules.json';
import type { ConfirmedObservation, Counts, Kit, Observation, Rental } from './records';

export interface MissingPart {
  part_id: string;
  label: string;
  missing: number;
}

export function validateConfirmedCount({ count, present }: ConfirmedObservation): void {
  if (!Number.isInteger(count) || count < rules.confirmed_count_min.value || count > rules.confirmed_count_max.value) {
    throw new RangeError('Confirmed count is out of range');
  }
  if (!present && count !== 0) {
    throw new RangeError('An absent part must have a zero count');
  }
}

export function countReturn(
  kit: Kit,
  rental: Pick<Rental, 'id' | 'kit_id' | 'kit_version'>,
  observations: readonly Observation[],
): { counts: Counts; missing: MissingPart[] } {
  if (kit.kit_id !== rental.kit_id || kit.version !== rental.kit_version) {
    throw new Error('Kit version does not match rental');
  }

  const parts = new Set(kit.parts.map(({ part_id }) => part_id));
  const newest = { out: new Map<string, Observation>(), back: new Map<string, Observation>() };
  for (const observation of observations) {
    const { rental_id, part_id, phase, at, confirmed } = observation;
    if (rental_id !== rental.id || !parts.has(part_id) || !confirmed) continue;
    validateConfirmedCount(confirmed);
    const previous = newest[phase].get(part_id);
    if (!previous || at > previous.at) newest[phase].set(part_id, observation);
  }

  const counts: Counts = { expected: 0, out: 0, back: 0 };
  const missing: MissingPart[] = [];
  for (const { part_id, label, qty } of kit.parts) {
    const countedBack = newest.back.get(part_id)?.confirmed.count ?? 0;
    counts.expected += qty;
    counts.out += newest.out.get(part_id)?.confirmed.count ?? 0;
    counts.back += countedBack;
    if (countedBack < qty) missing.push({ part_id, label, missing: qty - countedBack });
  }
  return { counts, missing };
}
