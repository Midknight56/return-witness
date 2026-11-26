import { readFileSync } from 'node:fs';
import { expect, it } from 'vitest';
import { checkF3 } from './logic/aiChecks';
import enums from './schemas/domain_enums.json';

const read = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8');

it('teaches only allowed comparison kinds and shows complete answers', () => {
  const prompt = read('./prompts/f3_compare.txt');
  const android = read('../android/app/src/main/java/com/midknightltd/returnwitness/data/Features.kt')
    .split('F3 to """')[1]!.split('"""')[0]!;
  const choices = prompt.match(/kind to one of (.+?)\./)?.[1];
  expect(JSON.parse(`[${choices}]`)).toEqual(enums.$defs.mark_kind.enum);
  expect(android).not.toContain('dirt or other');
  const unchanged = prompt.match(/answer (\{[^\n]*?\})/)?.[1];
  const changed = android.match(/Example answer: (.+)/)?.[1];
  expect(checkF3(JSON.parse(unchanged!), 'clean', 'clean')).toEqual({ same: true, changes: [] });
  expect(checkF3(JSON.parse(changed!), 'a new dent on the lid.', 'clean, no marks.')).toEqual({
    same: false, changes: [{ quote: 'a new dent on the lid', kind: 'dent', status: 'unsure' }],
  });
});
