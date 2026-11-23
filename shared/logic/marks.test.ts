import { readdirSync, readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import sample from '../fixtures/logic/domain_records.json';
import { createMark, setMarkStatus } from './marks';
import type { Mark } from './records';

const logicFolder = new URL('./', import.meta.url);
const logicFiles = readdirSync(logicFolder).filter((name) => name.endsWith('.ts') && !name.endsWith('.test.ts'));

// Include literals passed through variables, and ignore comments and type declarations.
const tokens = /\/\*[\s\S]*?\*\/|\/\/[^\r\n]*|"(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*'|`(?:\\[\s\S]|[^\\`$]|\$(?!\{))*`?|[{}]/g;

function checkStatusWiring(source: string) {
  const code = source.replace(/^export type MarkStatus = [^;]+;/m, '');
  const setter = /^(?:export )?function setMarkStatus\([^)]*\)[^{]*\{/m.exec(code);
  const setterBody = setter && setter.index + setter[0].length - 1;
  let setterDepth = 0;
  for (const { 0: token, index } of code.matchAll(tokens)) {
    if (token === '{' && (index === setterBody || setterDepth > 0)) setterDepth += 1;
    if (token === '}' && setterDepth > 0) setterDepth -= 1;
    if (setterDepth === 0 && /^(['"])(?:new|known)\1$|^`(?:new|known)`?$/.test(token)) {
      throw new Error('Mark status outside setMarkStatus');
    }
  }
}

describe('mark status', () => {
  const { status, ...seed } = sample.marks as Mark;
  const makeMark = () => createMark({ ...seed, first_seen: 'back' });

  it('starts a return mark as unsure even when the input carries another status', () => {
    const input = { ...seed, first_seen: 'back' as const, status };
    expect(createMark(input)).toEqual({ ...input, status: 'unsure' });
  });

  it.each(['new', 'known', 'unsure'] as const)('accepts a person setting %s', (status) => {
    const mark = makeMark();
    expect(setMarkStatus(mark, status, 'person')).toEqual({ ...mark, status });
    expect(mark.status).toBe('unsure');
  });

  it.each(['model', 'staff', 'device', 'cloud', ''])('throws for a status change by %j', (actor) => {
    const mark = makeMark();
    expect(() => setMarkStatus(mark, 'new', actor)).toThrow();
    expect(mark.status).toBe('unsure');
  });

  it('rejects a status assigned outside setMarkStatus', () => {
    const setter = "function setMarkStatus() { return { status: 'known' }; }";
    expect(() => checkStatusWiring(setter)).not.toThrow();
    expect(() => checkStatusWiring(setter + "\nconst mark = { status: 'new' };"))
      .toThrow('Mark status outside setMarkStatus');
  });

  it.each(logicFiles)('%s keeps status changes inside setMarkStatus', (name) => {
    expect(() => checkStatusWiring(readFileSync(new URL(name, logicFolder), 'utf8'))).not.toThrow();
  });
});
