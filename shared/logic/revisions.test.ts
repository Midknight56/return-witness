import { describe, expect, it } from 'vitest';
import sample from '../fixtures/logic/domain_records.json';
import golden from '../fixtures/logic/revision_cases.json';
import type { Observation, Revision } from './records';
import { editConfirmedField } from './revisions';

const observation = sample.observations as Observation;
const history = Object.freeze([Object.freeze(sample.revisions as Revision)]);

describe('confirmed field revisions', () => {
  it('appends a revision and keeps the prior observation and history', () => {
    const { id, at, new: note } = golden.note;
    const result = editConfirmedField(observation, history, 'note', note, { id, at });
    expect(result.record).toEqual({
      ...observation, confirmed: { ...observation.confirmed, note }, updated_at: at, revision: 2,
    });
    expect(result.revisions).toEqual([...history, golden.note]);
    expect(history).toHaveLength(1);
    expect(observation.confirmed.note).toBe(golden.note.old);
  });

  it('records flag changes as strings and skips unchanged values', () => {
    const { id, at } = golden.present;
    const zero = { ...observation, confirmed: { ...observation.confirmed, count: 0 } };
    const result = editConfirmedField(zero, history, 'present', false, { id, at });
    expect(result.record.confirmed.present).toBe(false);
    expect(result.revisions).toEqual([...history, golden.present]);
    expect(editConfirmedField(observation, history, 'present', true, { id, at }))
      .toEqual({ record: observation, revisions: history });
  });

  it('records count changes as strings', () => {
    const { id, at } = golden.count;
    const result = editConfirmedField(observation, history, 'count', 0, { id, at });
    expect(result.record.confirmed.count).toBe(0);
    expect(result.revisions).toEqual([...history, golden.count]);
  });

  it('rejects edits that would leave an invalid confirmed count', () => {
    const { id, at } = golden.count;
    expect(() => editConfirmedField(observation, history, 'count', 100, { id, at })).toThrow(RangeError);
    expect(() => editConfirmedField(observation, history, 'present', false, { id, at })).toThrow(RangeError);
  });
});
