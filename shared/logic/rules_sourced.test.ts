import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import rules from '../rules/return_rules.json';

const logicFiles = ['records', 'counts', 'pair', 'marks', 'revisions', 'kitVersion', 'closeGuard'];
const read = (name: string) => readFileSync(new URL(`${name}.ts`, import.meta.url), 'utf8');

function checkSources(rows: Record<string, { value: number; source?: string }>) {
  for (const [key, row] of Object.entries(rows)) {
    if (!row.source?.trim()) throw new Error(`Missing source for ${key}`);
  }
}

// Skip comments and quoted text. Keep template substitutions in the scan.
const lexemes = /\/\*[\s\S]*?\*\/|\/\/[^\r\n]*|"(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*'|`(?:\\[\s\S]|[^\\`$]|\$(?!\{))*|`|(?:\d[\w.]*(?:[eE][+-]\d[\d_]*)?|\.\d[\w.]*)|[\w$]+/g;
function bareNumbers(source: string): string[] {
  return [...source.matchAll(lexemes)]
    .map(([token]) => token)
    .filter((token) => /^\.?\d/.test(token) && token !== '0' && token !== '1');
}

describe('sourced return rules', () => {
  it('rejects a row with no source or a blank source', () => {
    expect(() => checkSources({ unsourced: { value: 3 } })).toThrow('Missing source for unsourced');
    expect(() => checkSources({ blank: { value: 3, source: ' ' } })).toThrow('Missing source for blank');
  });

  it('gives each rule a source', () => {
    expect(Object.keys(rules).length).toBeGreaterThan(0);
    expect(() => checkSources(rules)).not.toThrow();
  });

  it('matches every limit to the cited schema field', () => {
    for (const { value, source } of Object.values(rules)) {
      const match = /^(\S+) (\S+): "([^"]+)": (\d+)$/.exec(source);
      expect(match, source).not.toBeNull();
      const [, file, path, field, quoted] = match!;
      const schema = JSON.parse(readFileSync(new URL(`../schemas/${file}`, import.meta.url), 'utf8'));
      const property = path.replace(/\[(\d+)\]/g, '.$1').split('.')
        .reduce((node, key) => node[key], schema);
      expect(property[field], source).toBe(value);
      expect(Number(quoted), source).toBe(value);
    }
  });

  it('catches numeric literals while skipping comments, strings and identifiers', () => {
    expect(bareNumbers("/* 60 */ const step2 = '60'; // 200\n const size = 0x3c + .5 + 1 + 0;"))
      .toEqual(['0x3c', '.5']);
    expect(bareNumbers('const key = `kit-v${2}`;')).toEqual(['2']);
  });

  it.each(logicFiles)('%s has no bare numeric limit', (name) => {
    expect(bareNumbers(read(name))).toEqual([]);
  });
});
