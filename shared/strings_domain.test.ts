import { readFileSync } from 'node:fs';
import { expect, it, vi } from 'vitest';
import domain from './schemas/domain_enums.json';
import domainStrings from './tables/strings.domain.en.json';
import shellStrings from './tables/strings.en.json';

const words: Record<string, string> = domainStrings;
const slotsByKey: Record<string, readonly string[]> = {
  'missing.line': ['{n}'],
  'packet.template': ['{{SHOP}}', '{{DATE}}'],
  'packet.counts': ['{expected}', '{out}', '{back}'],
  'packet.missing': ['{label}', '{n}'],
  'packet.mark': ['{status}', '{text}'],
};

it('has separate domain keys with plain words and only supported slots', () => {
  const dash = /[\u2012-\u2015\u2e3a\u2e3b]|\p{L}\s*\p{Pd}\s*\p{L}/u;
  const toolName = /\b(?:AI|Gemini|Nano Banana|AICore|Prompt API|Foundation Models|Apple Intelligence|Firebase|Vertex AI|ML Kit)\b/iu;
  const bannedWords = /\p{Sc}|\b(?:money|costs?|charges?|charged|charging|fees?|fines?|fined|prices?|pricing|payments?|pay|paid|refunds?|penalt(?:y|ies)|liable|liability|faults?|blam(?:e[ds]?|ing)|responsib(?:le|ility)|caused|dollars?|euros?|usd|eur|gbp)\b/iu;

  for (const [key, value] of Object.entries(words)) {
    expect(key.trim()).not.toBe('');
    expect(value.trim(), key).not.toBe('');
    expect(Object.hasOwn(shellStrings, key), key).toBe(false);
    const prose = value.replace(/\{\{[A-Z]+\}\}|\{[a-z]+\}/g, slot => {
      expect(slotsByKey[key], key).toContain(slot);
      return '';
    });
    expect(prose, key).not.toMatch(/[{}\p{N}]/u);
    expect(prose, key).not.toMatch(dash);
    expect(prose, key).not.toMatch(toolName);
    expect(prose, key).not.toMatch(bannedWords);
  }

  for (const [key, slots] of Object.entries(slotsByKey)) {
    expect(words, key).toHaveProperty([key]);
    for (const slot of slots) expect(words[key], key).toContain(slot);
  }
});

it('names all views, mark kinds, mark statuses and features', () => {
  for (const [prefix, values] of [
    ['view.', domain.$defs.view.enum],
    ['mark.kind.', domain.$defs.mark_kind.enum],
    ['mark.status.', domain.$defs.mark_status.enum],
    ['up.feature_', ['f1_picture', 'f2_note_marks', 'f3_compare_part', 'f4_compare_kit', 'f5_packet']],
  ] as const) {
    for (const value of values) expect(words).toHaveProperty([`${prefix}${value}`]);
  }
});

it('has words for close reasons and the ways a draft can be refused', () => {
  for (const file of ['closeGuard.ts', 'aiChecks.ts']) {
    const source = readFileSync(new URL(`./logic/${file}`, import.meta.url), 'utf8');
    for (const [, choices] of source.matchAll(/\breason:\s*((?:'\w+'(?:\s*\|\s*)?)+)/g)) {
      for (const [, code] of choices.matchAll(/'(\w+)'/g)) {
        expect(words, file).toHaveProperty([`reason.${code}`]);
      }
    }
  }

  // The picture, note and compare checks signal these cases with null, a filter or a fallback.
  for (const code of [
    'picture_refused', 'note_refused', 'part_compare_refused', 'kit_compare_refused',
    'needs_pick', 'quote_refused', 'schema', 'slots', 'number', 'wording',
  ]) {
    expect(words).toHaveProperty([`reason.${code}`]);
  }
});

it('uses a changed string from a copy of the packet table', async () => {
  const table = { ...words, 'packet.counts': 'Kit check {back} back, {out} out, {expected} due.' };
  vi.doMock('./tables/strings.domain.en.json', () => ({ default: table }));
  try {
    const { checkF5 } = await import('./logic/packetSlots');
    const result = checkF5(null, {
      counts: { expected: 4, out: 3, back: 2 },
      missing: [],
      marks: [],
    }, { SHOP: 'Kit desk', DATE: 'Monday' });
    expect(result).toMatchObject({ source: 'builtin', reason: 'schema' });
    expect(result.body).toContain('Kit check 2 back, 3 out, 4 due.');
  } finally {
    vi.doUnmock('./tables/strings.domain.en.json');
  }
});
