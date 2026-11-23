import { describe, expect, it } from 'vitest';
import sample from '../fixtures/logic/domain_records.json';
import golden from '../fixtures/logic/close_cases.json';
import { closeGuard } from './closeGuard';

const { signed, due_at } = sample.rentals;
const signedAll = { ...signed, back_staff: due_at, back_renter: due_at };

describe('close guard', () => {
  it('accepts all four signatures without a reason', () => {
    expect(closeGuard({ signed: signedAll, close_reason: null })).toEqual(golden.signed);
  });

  it.each(Object.keys(signedAll) as Array<keyof typeof signedAll>)('requires a reason without %s', (key) => {
    expect(closeGuard({ signed: { ...signedAll, [key]: null }, close_reason: null })).toEqual(golden.missing);
  });

  it.each(['x', 'x'.repeat(200), '📝'.repeat(200)])('accepts a typed reason inside the allowed length', (close_reason) => {
    expect(closeGuard({ signed, close_reason })).toEqual(golden.reason);
  });

  it.each(['', '  ', 'x'.repeat(201)])('rejects a blank or overlong reason', (close_reason) => {
    expect(closeGuard({ signed, close_reason })).toEqual(golden.missing);
  });
});
