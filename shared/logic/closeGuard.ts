import rules from '../rules/return_rules.json';
import type { Rental } from './records';

type CloseResult =
  | { ok: true; reason: 'signed' | 'reason_provided' }
  | { ok: false; reason: 'signatures_or_reason_required' };

export function closeGuard({ signed, close_reason }: Pick<Rental, 'signed' | 'close_reason'>): CloseResult {
  const { out_staff, out_renter, back_staff, back_renter } = signed;
  if (out_staff && out_renter && back_staff && back_renter) {
    return { ok: true, reason: 'signed' };
  }

  if (close_reason?.trim()) {
    const length = [...close_reason].length;
    if (length >= rules.close_reason_min.value && length <= rules.close_reason_max.value) {
      return { ok: true, reason: 'reason_provided' };
    }
  }
  return { ok: false, reason: 'signatures_or_reason_required' };
}
