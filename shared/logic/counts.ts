import rules from '../rules/return_rules.json';
import type { ConfirmedObservation, Counts, Kit, Observation, Phase, Rental, Revision } from './records';

export interface MissingPart {
  part_id: string;
  label: string;
  missing: number;
}

export interface NotCountedPart {
  part_id: string;
  label: string;
  phase: Phase;
}

/**
 * A skip with no earlier count means "not counted", never "0 present". Such a row's newest "skipped" revision
 * gives a reason and its count is 0 (a skip that carries an earlier count keeps that count). Readers ignore it.
 */
function isNotCounted(revisions: readonly Revision[]) {
  const newest = new Map<string, Revision>();
  for (const revision of revisions) {
    if (revision.field !== 'skipped') continue;
    const previous = newest.get(revision.target);
    if (!previous || revision.at >= previous.at) newest.set(revision.target, revision);
  }
  return (row: Observation) => row.confirmed?.count === 0 && !!newest.get(row.id)?.new;
}

export function countedRows(observations: readonly Observation[], revisions: readonly Revision[]): Observation[] {
  const skipped = isNotCounted(revisions);
  return observations.filter((row) => !skipped(row));
}

export function notCountedRow(row: Observation, revisions: readonly Revision[]): boolean {
  return isNotCounted(revisions)(row);
}

/** The parts, for each side, that have a skipped row and no counted one: the lines that say Skipped. */
export function notCountedParts(
  kit: Kit, rental: Pick<Rental, 'id'>, observations: readonly Observation[], revisions: readonly Revision[],
): NotCountedPart[] {
  const skipped = isNotCounted(revisions);
  return kit.parts.flatMap(({ part_id, label }) => (['out', 'back'] as const).flatMap((phase) => {
    const rows = observations.filter((row) => row.rental_id === rental.id && row.part_id === part_id && row.phase === phase && row.confirmed);
    return rows.length && rows.every(skipped) ? [{ part_id, label, phase }] : [];
  }));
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
  revisions: readonly Revision[] = [],
): { counts: Counts; missing: MissingPart[] } {
  if (kit.kit_id !== rental.kit_id || kit.version !== rental.kit_version) {
    throw new Error('Kit version does not match rental');
  }

  const parts = new Set(kit.parts.map(({ part_id }) => part_id));
  const newest = { out: new Map<string, Observation>(), back: new Map<string, Observation>() };
  // A part whose return was only skipped was not counted, so it is not called missing.
  const uncounted = new Set(notCountedParts(kit, rental, observations, revisions)
    .filter(({ phase }) => phase === 'back').map(({ part_id }) => part_id));
  for (const observation of countedRows(observations, revisions)) {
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
    if (countedBack < qty && !uncounted.has(part_id)) missing.push({ part_id, label, missing: qty - countedBack });
  }
  return { counts, missing };
}
