import { readFileSync } from 'node:fs';
import { expect, it } from 'vitest';
import picture from './schemas/ai/f1_picture.schema.json';
import rules from './rules/ai_rules.json';

const read = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8');

function checkRuleSources(rows: Record<string, { value: unknown; source?: string }>) {
  if (!Object.keys(rows).length) throw new Error('AI rules table is empty');
  for (const [name, row] of Object.entries(rows)) {
    if (!Object.hasOwn(row, 'value') || !row.source?.trim()) {
      throw new Error(`AI rule ${name} needs a value and source`);
    }
  }
}

it('requires a source on every AI rule', () => {
  expect(() => checkRuleSources({ unsourced: { value: 3 } })).toThrow('source');
  checkRuleSources(rules);
});

it('keeps the schema limits equal to the sourced rules', () => {
  for (const { value, source } of Object.values(rules)) {
    if (!source.startsWith('shared/schemas/')) continue;
    const [path, pointer] = source.slice('shared/'.length).split('#/');
    const field = pointer.split('/').reduce((schema, key) => schema[key], JSON.parse(read(path)));
    expect(value, source).toBe(field);
  }
  expect(picture.properties.marks.maxItems).toBe(rules.marks_max.value);
  expect(picture.properties.object.maxLength).toBe(rules.object_max_length.value);
  expect(picture.properties.label_text.maxLength).toBe(rules.label_text_max_length.value);
});

it('keeps bare numbers beyond zero and one out of AI logic', () => {
  for (const file of ['aiChecks.ts', 'packetSlots.ts', 'cloudBody.ts']) {
    const source = read(`./logic/${file}`);
    const code = source.replace(/"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\/\*[\s\S]*?\*\/|\/\/[^\r\n]*/g, '');
    const numbers = code.match(/(?<![\w$])(?:\d[\w.]*|\.\d[\w.]*)/g) ?? [];
    expect(numbers.filter(value => value !== '0' && value !== '1'), file).toEqual([]);
  }
});

it('keeps charge and blame words out of every prompt the What goes up sheet can show (F1, F4, F5 go to the cloud)', () => {
  const banned = /\b(?:money|costs?|charges?|charged|fees?|fines?|prices?|payments?|pay|paid|liable|liability|faults?|blam(?:e[ds]?|ing)|responsib(?:le|ility)|caused)\b/iu;
  for (const name of ['f1_picture', 'f4_compare_kit', 'f5_packet', 'f5_closing']) {
    const text = readFileSync(new URL(`prompts/${name}.txt`, import.meta.url), 'utf8');
    expect(text.match(banned)?.[0] ?? null, name).toBeNull();
  }
});

it('asks only for the closing sentence', () => {
  const text = read('./prompts/f5_closing.txt');
  expect(text).toContain('Thank you for renting with us.');
  expect(text).toContain('"body" set to the sentence only');
  expect(text).not.toMatch(/[{}0-9]|Facts:/);
});
