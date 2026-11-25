// A due day kept by an older Android build is the chosen day at 00:00:00.000Z. In UTC-5 that instant is the evening
// before, so the web showed the day before the one chosen (Pixel walk, 24 Nov 2026).
process.env.TZ = 'America/Toronto';
import { describe, expect, it } from 'vitest';
import { savedText } from '../../src/app/format';

const local = (y: number, m: number, d: number) => new Date(y, m - 1, d).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' });

describe('savedText', () => {
  it('shows the chosen day for a due day kept at midnight UTC', () => {
    expect(savedText('2026-11-24T00:00:00.000Z')).toBe(local(2026, 11, 24));
  });
  it('shows the local day of an evening stamp', () => {
    expect(savedText('2026-11-25T00:20:00.000Z')).toBe(new Date('2026-11-25T00:20:00.000Z').toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }));
  });
});
