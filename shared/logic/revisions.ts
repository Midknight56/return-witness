import rules from '../rules/return_rules.json';
import { validateConfirmedCount } from './counts';
import type { ConfirmedObservation, Observation, Revision } from './records';

export function editConfirmedField<Field extends keyof ConfirmedObservation>(
  observation: Observation,
  history: readonly Revision[],
  field: Field,
  value: ConfirmedObservation[NoInfer<Field>],
  { id, at }: Pick<Revision, 'id' | 'at'>,
): { record: Observation; revisions: readonly Revision[] } {
  const previous = observation.confirmed[field];
  if (previous === value) return { record: observation, revisions: history };
  const textLimit = field === 'note' ? rules.confirmed_note_max.value : rules.confirmed_label_max.value;
  if (typeof value === 'string' && [...value].length > textLimit) {
    throw new RangeError('Confirmed text is too long');
  }
  if (observation.revision >= rules.observation_revision_max.value) {
    throw new RangeError('Observation revision is out of range');
  }

  const confirmed = { ...observation.confirmed, [field]: value };
  validateConfirmedCount(confirmed);
  const record = {
    ...observation,
    confirmed,
    updated_at: at,
    revision: observation.revision + 1,
  };
  const change: Revision = {
    id, rental_id: observation.rental_id, target: observation.id, field: `confirmed.${field}`,
    old: String(previous), new: String(value), by: 'staff', at,
  };
  return { record, revisions: [...history, change] };
}
