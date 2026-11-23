import { readdirSync, readFileSync } from 'node:fs';
import Ajv2020 from 'ajv/dist/2020.js';
import { describe, expect, it } from 'vitest';
import { closeGuard } from './closeGuard';
import { countReturn } from './counts';
import { createMark } from './marks';
import type { Kit, Mark, Observation, Rental } from './records';

type ReturnFixture = {
  kit: Kit;
  rental: Rental;
  observations: Observation[];
  marks: Mark[];
  expected: ReturnType<typeof countReturn> & { unsure_mark_ids: string[] };
};

const folder = new URL('../fixtures/returns/', import.meta.url);
const fileNames = Array.from({ length: 30 }, (_, index) => `r${String(index + 1).padStart(2, '0')}.json`);
const ajv = new Ajv2020({ strict: true, allErrors: true });
for (const name of ['domain_enums.json', 'kit.schema.json', 'rental.schema.json', 'observation.schema.json', 'mark.schema.json']) {
  ajv.addSchema(JSON.parse(readFileSync(new URL(`../schemas/${name}`, import.meta.url), 'utf8')));
}
function validate(name: string, record: unknown) {
  const valid = ajv.validate(`${name}.schema.json`, record);
  expect(valid, ajv.errorsText()).toBe(true);
}

function readReturn(file: string): ReturnFixture {
  return JSON.parse(readFileSync(new URL(file, folder), 'utf8'));
}

describe('labelled returns', () => {
  it('has all 30 returns and at least 12 cases with missing accessories', () => {
    expect(readdirSync(folder).filter((file) => file.endsWith('.json')).sort()).toEqual(fileNames);
    expect(fileNames.map(readReturn).filter(({ expected }) => expected.missing.length > 0).length)
      .toBeGreaterThanOrEqual(12);
  });

  it.each(fileNames)('%s matches the counts, missing list and unsure marks', (file) => {
    const { kit, rental, observations, marks, expected } = readReturn(file);
    validate('kit', kit);
    validate('rental', rental);
    expect(rental.kit_id).toBe(kit.kit_id);
    expect(rental.kit_version).toBe(kit.version);
    for (const observation of observations) {
      validate('observation', observation);
      expect(observation.rental_id).toBe(rental.id);
      expect(kit.parts.find(({ part_id }) => part_id === observation.part_id)?.views).toContain(observation.view);
    }
    const actualMarks = marks.map(({ status: _status, ...fields }) => createMark(fields));
    expect(actualMarks).toEqual(marks);
    for (const mark of marks) {
      validate('mark', mark);
      expect(observations.find(({ id }) => id === mark.quote_from)).toMatchObject({
        rental_id: mark.rental_id, part_id: mark.part_id, phase: mark.first_seen,
      });
    }
    expect(countReturn(kit, rental, observations)).toEqual({ counts: expected.counts, missing: expected.missing });
    expect(actualMarks.filter(({ status }) => status === 'unsure').map(({ id }) => id))
      .toEqual(expected.unsure_mark_ids);
  });

  it('rejects an observation without a confirmed count', () => {
    const [observation] = readReturn('r02.json').observations;
    const { count: _count, ...confirmed } = observation.confirmed;
    expect(() => validate('observation', { ...observation, confirmed })).toThrow(/required property 'count'/);
  });

  it('covers the happy journey with eight parts, one missing charger, an unsure mark and all signatures', () => {
    const { kit, rental, expected } = readReturn('r01.json');
    expect(kit.parts).toHaveLength(8);
    expect(expected.missing).toEqual([{ part_id: 'charger', label: 'Battery charger', missing: 1 }]);
    expect(expected.unsure_mark_ids).toHaveLength(1);
    expect(closeGuard(rental).ok).toBe(true);
  });
});
