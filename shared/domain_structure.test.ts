import { readFileSync } from 'node:fs';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';
import { describe, expect, it } from 'vitest';
import { checkCollectionsTable } from './logic/collections';
import collections from './tables/collections.domain.json';
import deviceOnly from './tables/device_only.json';
import records from './fixtures/logic/domain_records.json';

const names = ['settings', 'kit', 'rental', 'observation', 'mark', 'revision'];
const read = (path: string) => JSON.parse(readFileSync(new URL(`schemas/${path}`, import.meta.url), 'utf8'));
const ajv = new Ajv2020({ strict: true, allErrors: true });
addFormats(ajv);
for (const path of ['domain_enums.json', ...names.map((n) => `${n}.schema.json`)]) ajv.addSchema(read(path));
const valid = (schema: string, value: unknown) => ({ ok: ajv.validate(schema, value), errors: ajv.errorsText() });
const r = records as Record<string, Record<string, unknown>>;

describe('Return Witness records', () => {
  it('keeps settings and kits, rentals with their observations, marks and revisions', () => {
    const table = checkCollectionsTable(collections, deviceOnly);
    expect(Object.keys(table)).toEqual(['settings', 'kits', 'rentals', 'observations', 'marks', 'revisions']);
    for (const child of ['observations', 'marks', 'revisions']) expect(table[child].parent).toEqual(['rentals']);
    expect(table.rentals.derived).toEqual(['counts']);
  });

  it('accepts the cloud copy of each record', () => {
    for (const [i, key] of ['settings', 'kits', 'rentals', 'observations', 'marks', 'revisions'].entries()) {
      const { ok, errors } = valid(`${names[i]}.schema.json`, r[key]);
      expect(ok, `${key}: ${errors}`).toBe(true);
    }
  });

  it('lists every device only field in a schema that may hold it, and none in the cloud samples', () => {
    const props = ['rental.schema.json', 'observation.schema.json'].flatMap((n) => Object.keys(read(n).properties));
    for (const field of deviceOnly) expect(props).toContain(field);
    const cloud = JSON.stringify(records);
    for (const field of deviceOnly) expect(cloud).not.toContain(`"${field}"`);
  });

  it('refuses a fourth proposed mark, an unknown view and a revision by anyone but staff', () => {
    const obs = r.observations as { proposed: { marks: unknown[] } };
    const four = { ...obs, proposed: { ...obs.proposed, marks: [0, 1, 2, 3].map(() => obs.proposed.marks[0]) } };
    expect(valid('observation.schema.json', four).ok).toBe(false);
    expect(valid('observation.schema.json', { ...obs, view: 'top' }).ok).toBe(false);
    expect(valid('revision.schema.json', { ...r.revisions, by: 'model' }).ok).toBe(false);
  });

  it('needs a whole count from 0 to 99, and 0 when the part is not there', () => {
    const obs = r.observations as { confirmed: Record<string, unknown> };
    const withC = (c: Record<string, unknown>) => ({ ...obs, confirmed: { ...obs.confirmed, ...c } });
    expect(valid('observation.schema.json', withC({ present: true, count: 2 })).ok).toBe(true);
    expect(valid('observation.schema.json', withC({ present: false, count: 2 })).ok).toBe(false);
    expect(valid('observation.schema.json', withC({ count: 100 })).ok).toBe(false);
    const { count: _c, ...noCount } = obs.confirmed;
    expect(valid('observation.schema.json', { ...obs, confirmed: noCount }).ok).toBe(false);
  });

  it('checks every kit part here, since the rules check only the part count', () => {
    const kit = r.kits as { parts: Record<string, unknown>[] };
    const part = kit.parts[1];
    const sixty = Array.from({ length: 60 }, (_, i) => ({ ...part, part_id: `p${i}` }));
    expect(valid('kit.schema.json', { ...kit, parts: sixty }).ok).toBe(true);
    expect(valid('kit.schema.json', { ...kit, parts: [...sixty.slice(0, 59), { ...part, part_id: 'p59', views: ['top'] }] }).ok).toBe(false);
    expect(valid('kit.schema.json', { ...kit, parts: [{ ...part, qty: 100 }] }).ok).toBe(false);
    expect(valid('kit.schema.json', { ...kit, parts: [{ ...part, renter_name: 'A' }] }).ok).toBe(false);
  });
});
