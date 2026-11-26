import { expect, it, vi } from 'vitest';
import { createRouter, type GateState, type KitConfig } from '@kit';
import sweep from '@shared/fixtures/ai/device_sweep.json';
import recount from '@shared/fixtures/ai/note_mark_recount.json';
import { features, comparePartNotes, readNoteMarks, readPartPicture } from '../../src/ai/features';
import { schemaGuard } from '../../src/data/schemas';
import { ReadNotices } from '../../src/ui/ReadNotices';

const app = vi.hoisted(() => ({
  hybrid: { router: undefined as unknown },
  repo: { snap: () => ({ rentals: [] }) },
}));
vi.mock('../../src/app/core', () => ({ app }));

const featureId = { picture: 'f1_picture', notemarks: 'f2_note_marks', compare: 'f3_compare_part' };
const labels: Record<string, string> = {
  'rw-picture-02': 'Manfrotto MT055XPRO3',
  'rw-picture-03': 'SONY FE 24-70mm F2.8 GM',
  'rw-picture-06': 'Bosch GLM 50 C',
  'rw-picture-08': 'KAYAK 07',
  'rw-picture-09': 'NO. 12 TENTE 4 PLACES',
};

function useAnswer(raw: string, source: 'device' | 'cloud') {
  const answer = async () => ({ text: raw, source });
  const ready = (): GateState => ({ kind: 'available' });
  const router = createRouter({
    backend: { model: () => ({ generate: answer, stream: answer }), initializeDeviceModel: async () => {} },
    config: { cloudEnabled: () => true, modelList: () => ['test'] } as unknown as KitConfig,
    gate: { current: ready, check: async () => ready(), refresh: async () => ready(), get: async () => ready(), subscribe: () => () => {} },
    features,
    guard: schemaGuard,
  });
  app.hybrid.router = router;
  return router;
}

const [cleanNote, dentNote] = recount.cases as [typeof recount.cases[number], typeof recount.cases[number]];

it.each(['before', 'after'] as const)('treats the recorded %s clean answer like no marks', async (build) => {
  useAnswer(cleanNote[build], 'device');
  const result = await readNoteMarks(cleanNote.note, cleanNote.parts);
  expect(result).toMatchObject({ marks: [], notices: [] });
});

it('drops a clean quote and keeps a dent and a missing cap', async () => {
  const recordedMarks = (raw: string) => JSON.parse(raw.split('\n').slice(1, -1).join('\n')).marks;
  useAnswer(JSON.stringify({ marks: [
    ...recordedMarks(cleanNote.after),
    ...recordedMarks(dentNote.after),
    { part_label: 'Lens', text: 'no lens cap', kind: 'missing_piece' },
  ] }), 'device');
  const result = await readNoteMarks(`${cleanNote.note}. ${dentNote.note} Also no lens cap.`, dentNote.parts);
  expect(result).toMatchObject({
    marks: [
      { part_label: 'Camera body', text: 'small dent', kind: 'dent', needs_pick: false },
      { part_label: 'Lens', text: 'no lens cap', kind: 'missing_piece', needs_pick: false },
    ],
    notices: [],
  });
});

it.each(sweep.cases)('keeps the usable phone answer from $id', async ({ id, raw, read, args }) => {
  useAnswer(raw, 'device');
  if (read === 'picture') {
    const result = await readPartPicture(new Blob(['picture'], { type: 'image/png' }), 'Part', false);
    expect(result?.proposal).toMatchObject({ label_text: labels[id], marks: [] });
  } else if (read === 'notemarks') {
    const result = await readNoteMarks(args.note!, args.parts!);
    expect(result?.marks).toEqual([
      { part_label: 'Lens', text: 'lens cap missing', kind: 'missing_piece', needs_pick: false },
    ]);
  } else {
    const result = await comparePartNotes(args.out!, args.back!);
    expect(result).toMatchObject({ same: false, changes: [] });
  }
});

function displayed(notices: string[]) {
  const status = ReadNotices({ notices });
  if (!status) throw new Error('The screen has no notice');
  expect(status.props.role).toBe('status');
  return status.props.children.map((row: { props: { children: string } }) => row.props.children);
}

it('shows the missing picture field and keeps the description', async () => {
  const row = sweep.cases.find(item => item.id === 'rw-picture-02')!;
  useAnswer(JSON.stringify({ ...JSON.parse(row.raw), label_text: 5 }), 'device');
  const result = await readPartPicture(new Blob(['picture'], { type: 'image/png' }), 'Part', false);
  expect(result?.proposal).toMatchObject({ object: 'text on white background', label_text: '' });
  expect(displayed(result!.notices)).toEqual(['Check the required fields.']);
});

it('shows the dropped note mark by name', async () => {
  const row = sweep.cases.find(item => item.id === 'rw-notemarks-03')!;
  useAnswer(row.raw, 'device');
  const result = await readNoteMarks(row.args.note!, row.args.parts!);
  expect(displayed(result!.notices)).toEqual(['Left out: zipper broken']);
});

it('shows each dropped comparison by name even when no change can be saved', async () => {
  const row = sweep.cases.find(item => item.id === 'rw-compare-10')!;
  useAnswer(row.raw, 'device');
  const result = await comparePartNotes(row.args.out!, row.args.back!);
  expect(displayed(result!.notices)).toEqual(['Left out: smells of smoke', 'Left out: has sticky buttons']);
});

it('keeps the note quote check after repair', async () => {
  const row = sweep.cases.find(item => item.id === 'rw-notemarks-03')!;
  useAnswer(row.raw, 'device');
  const result = await readNoteMarks('bag zipper broken', row.args.parts!);
  expect(result?.marks).toEqual([]);
  expect(displayed(result!.notices)).toEqual(['Left out: zipper broken', 'Left out: lens cap missing']);
});

it('keeps an exact comparison quote when the same field is blank', async () => {
  useAnswer('{"same":"unsure","changes":[{"quote":"new dent","kind":"dent"},{"quote":"made up","kind":"dirt"}]}', 'device');
  const result = await comparePartNotes('clean', 'a new dent');
  expect(result).toMatchObject({ same: null, changes: [{ quote: 'new dent', kind: 'dent', status: 'unsure' }] });
  expect(displayed(result!.notices)).toEqual(['Check the required fields.', 'Left out: made up']);
});

it.each(sweep.cases)('still refuses the same cloud answer from $id', async ({ read, raw }) => {
  const router = useAnswer(raw, 'cloud');
  expect(await router.runChecked(featureId[read as keyof typeof featureId], { prompt: 'Read this' },
    { opts: { mode: 'ONLY_IN_CLOUD', consentGiven: true } })).toMatchObject({ ok: false, reason: 'schema' });
});

it('says nothing about a row the app drops from a normal answer', async () => {
  useAnswer('{"same":false,"changes":[{"quote":"lid has a small scratch","kind":"scratch"}]}', 'device');
  const result = await comparePartNotes('small scratch on lid', 'lid has a small scratch');
  expect(result).toMatchObject({ changes: [], notices: [] });
});
