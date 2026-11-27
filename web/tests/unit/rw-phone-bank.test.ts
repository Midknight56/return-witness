import { expect, it, vi } from 'vitest';
import { createRouter, type GateState, type KitConfig } from '@kit';
import compare from '@shared/fixtures/phone-bank/compare.json';
import notemarks from '@shared/fixtures/phone-bank/notemarks.json';
import picture from '@shared/fixtures/phone-bank/picture.json';
import closing from '@shared/fixtures/phone-bank/closing.json';
import { checkF5 } from '@shared/logic/packetSlots';
import { comparePartNotes, features, readNoteMarks, readPartPicture, writePacket } from '../../src/ai/features';
import { schemaGuard } from '../../src/data/schemas';

const app = vi.hoisted(() => ({
  hybrid: { router: undefined as unknown },
  repo: { snap: () => ({ rentals: [] }) },
}));
vi.mock('../../src/app/core', () => ({ app }));

function useAnswers(raw: readonly string[]) {
  let call = 0;
  const answer = vi.fn(async () => {
    const text = raw[call++];
    if (text === undefined) throw new Error('Unexpected model call');
    return { text, source: 'device' as const };
  });
  const ready = (): GateState => ({ kind: 'available' });
  app.hybrid.router = createRouter({
    backend: { model: () => ({ generate: answer, stream: answer }), initializeDeviceModel: async () => {} },
    config: { cloudEnabled: () => false, modelList: () => ['test'] } as unknown as KitConfig,
    gate: { current: ready, check: async () => ready(), refresh: async () => ready(), get: async () => ready(), subscribe: () => () => {} },
    features,
    guard: schemaGuard,
  });
  return answer;
}

function testRead<T>(rows: readonly { id: string; input: T; raw: string[]; expect: unknown }[],
  replay: (input: T, calls: number) => Promise<unknown>) {
  rows.forEach(({ id, input, raw, expect: expected }, index) => {
    it(`${id} (bank row ${index + 1})`, async () => {
      const answer = useAnswers(raw);
      expect(await replay(input, raw.length)).toEqual(expected);
      expect(answer).toHaveBeenCalledTimes(raw.length);
    });
  });
}

testRead<{ note: string; parts: string[]; current?: string }>(notemarks.cases, async ({ note, parts, current }) => {
  const got = await readNoteMarks(note, parts, current);
  return { marks: got?.marks ?? [], notices: got?.notices ?? [] };
});

testRead(compare.cases, async ({ out, back }) => {
  const got = await comparePartNotes(out, back);
  return { answered: got !== null, changes: got?.changes ?? [], notices: got?.notices ?? [] };
});

testRead(picture.cases, async ({ part_label }) => {
  const got = await readPartPicture(new Blob(['picture'], { type: 'image/png' }), part_label, false);
  return { proposal: got?.proposal ?? null, notices: got?.notices ?? [], blank_label: got?.blankLabel ?? false };
});

testRead(closing.cases, async (_, calls) => {
  const facts = { counts: { expected: 1, out: 0, back: 0 }, missing: [], marks: [] };
  const slots = { SHOP: 'Gear shop', DATE: '2026-11-26' };
  const basic = checkF5(null, facts, slots).body;
  const outcomes = [];
  // The probe asked for three independent attempts at the same closing.
  for (let i = 0; i < calls; i++) {
    const got = await writePacket(facts, slots, false);
    const summary = checkF5(got.answer?.value, facts, slots);
    if (summary.source === 'model') expect(summary.body.startsWith(basic + '\n')).toBe(true);
    else expect(summary.body).toBe(basic);
    outcomes.push({ closing: summary.source === 'model' ? summary.body.slice(basic.length + 1) : null,
      reason: got.reason });
  }
  return outcomes;
});
