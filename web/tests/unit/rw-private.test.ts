import { afterEach, expect, it, vi } from 'vitest';
import type { CallInput } from '@kit';
import fixture from '@shared/fixtures/returns/r02.json';
import type { Part } from '@shared/logic/records';
import { comparePartNotes, readNoteMarks, readPartPicture, writePacket } from '../../src/ai/features';
import { queueKitCompare } from '../../src/ai/jobs';
import { replay } from '../../src/data/journal';
import { createMemoryRemote } from '../../src/data/syncRemote';
import { savePhoto } from '../../src/data/photos';
import { packetFacts } from '../../src/logic/rentalView';
import { answerAsks, boot, openGate, stop, until } from './app/boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => { vi.restoreAllMocks(); return stop(core); });

it('omits renter details, pictures, signatures and counts from synced records', async () => {
  core = await boot('', { seedWorkspace: true });
  await core.saveConsent({ sync_on: false });
  const { app } = core;
  const kit = await app.repo.saveKit({ name: fixture.kit.name, parts: fixture.kit.parts as Part[] });
  const rental = await app.repo.openRental(kit.id, fixture.rental.due_at, { renter_name: 'Private Renter', renter_contact: 'only-here@example.net' });
  const photo = await savePhoto(app.store, new Blob(['local picture'], { type: 'image/jpeg' }));
  await app.repo.capture(rental.id, {
    phase: 'out', part_id: kit.parts[0]!.part_id, view: 'front', photo_local_id: photo,
    confirmed: { note: '', label_text: '', present: true, count: 1 }, proposed: null, side: 'typed', model: null,
  });
  await app.repo.signRental(rental.id, 'out_staff', new Blob(['local signature'], { type: 'image/png' }));
  const remote = createMemoryRemote();
  expect(await replay(app.store, remote, { canSync: () => true })).toMatchObject({ denied: 0, sent: 4 });
  const bodies = JSON.stringify([...remote.docs.values()]);
  expect(bodies).not.toMatch(/Private Renter|only-here@example.net|renter_name|renter_contact|photo_local_id|local picture|local signature|signature_out/);
  expect(bodies).toContain('"counts":null');
});

it('sends exactly one picture only after a yes for that picture', async () => {
  core = await boot('&device=unavailable', { seedWorkspace: true });
  await openGate(core);
  const { app } = core;
  const bodies: CallInput[] = [];
  vi.spyOn(app.demo!, 'model').mockImplementation(() => ({
    async generate(input) {
      bodies.push(input);
      return { source: 'cloud', text: '{"object":"Clamp","label_text":"","marks":[{"text":"Small dent","kind":"dent"}]}' };
    },
    async stream() { throw new Error('Unexpected stream'); },
  }));
  const image = new Blob(['one picture'], { type: 'image/jpeg' });
  const no = answerAsks(core, 'not_now');
  await readPartPicture(image, 'Clamp', true);
  no.stop();
  expect(no.seen).toEqual(['f1_picture']);
  expect(bodies).toEqual([]);
  const yes = answerAsks(core, 'send');
  expect(await readPartPicture(image, 'Clamp', true)).toMatchObject({
    proposal: { marks: [{ text: 'Small dent', kind: 'dent' }] }, answer: { source: 'cloud' },
  });
  yes.stop();
  expect(yes.seen).toEqual(['f1_picture']);
  expect(bodies).toHaveLength(1);
  expect(bodies[0]?.attachments).toHaveLength(1);
  expect(bodies[0]?.attachments?.[0]?.base64).toBe(btoa('one picture'));
  expect(JSON.stringify(bodies)).not.toMatch(/renter_name|renter_contact|signature/i);
  const next = answerAsks(core, 'not_now');
  await readPartPicture(new Blob(['second picture'], { type: 'image/jpeg' }), 'Clamp', true);
  next.stop();
  expect(next.seen).toEqual(['f1_picture']);
  expect(bodies).toHaveLength(1);
});

it('keeps note checks on the device and sends approved comparison notes and a closing request without facts', async () => {
  core = await boot('&device=available', { seedWorkspace: true });
  await core.saveConsent({ sync_on: false });
  await openGate(core);
  const { app } = core;
  const kit = await app.repo.saveKit({ name: fixture.kit.name, parts: fixture.kit.parts as Part[] });
  const rental = await app.repo.openRental(kit.id, fixture.rental.due_at, {
    renter_name: 'Private Renter', renter_contact: 'only-here@example.net',
  });
  await app.repo.signRental(rental.id, 'out_staff', new Blob(['private ink'], { type: 'image/png' }));
  const returning = await app.repo.startReturn(rental.id);
  const { part_id, label } = kit.parts[0]!;
  const note = 'Faint scratch at the hinge';
  await app.repo.capture(rental.id, {
    phase: 'back', part_id, view: 'front', proposed: null, side: 'typed', model: null,
    confirmed: { note, label_text: '', present: true, count: 1 },
  }, [], new Blob(['private picture'], { type: 'image/jpeg' }));
  const view = { kit, rental: returning, observations: app.repo.snap().observations, marks: [], revisions: [] };
  const facts = packetFacts(view);
  const requests: { mode: string; input: CallInput }[] = [];
  vi.spyOn(app.demo!, 'model').mockImplementation(({ mode }) => ({
    async generate(input) {
      requests.push({ mode, input });
      const change = { quote: note, kind: 'scratch' };
      const comparison = { same: false, changes: [change] };
      const value = input.prompt.includes('closing sentence') ? { body: 'Thank you for renting with us.' }
        : input.prompt.includes('Parts: ') ? { parts: [{ part_id, ...comparison }] }
        : input.prompt.includes('AFTER:') ? comparison
        : { marks: [{ part_label: label, text: note, kind: 'scratch' }] };
      return { source: mode === 'ONLY_ON_DEVICE' ? 'device' : 'cloud', text: JSON.stringify(value) };
    },
    // A device JSON read is streamed: the same reply, as one chunk.
    async stream(input, onChunk) {
      const reply = await this.generate(input);
      onChunk(reply.text, reply.source);
      return reply;
    },
  }));
  const refused = answerAsks(core, 'not_now');
  expect(await readNoteMarks(note, [label])).toMatchObject({ marks: [{ text: note }] });
  expect(await comparePartNotes('', note)).toMatchObject({ changes: [{ quote: note, status: 'unsure' }] });
  refused.stop();
  expect(refused.seen).toEqual([]);
  expect(requests.map(({ mode }) => mode)).toEqual(['ONLY_ON_DEVICE', 'ONLY_ON_DEVICE']);
  requests.length = 0;

  const signal = app.signal as typeof app.signal & { set(online: boolean): void };
  signal.set(false);
  const approved = answerAsks(core, 'send');
  expect(await queueKitCompare(view)).toBe('queued');
  expect(await app.hybrid.jobs.list()).toMatchObject([{ status: 'waiting', approved: true, payload: null }]);
  expect(requests).toEqual([]);
  signal.set(true);
  await until(() => app.repo.snap().marks.some((mark) => mark.text === note && mark.status === 'unsure'));
  expect(await writePacket(facts, { SHOP: 'Pine Camera', DATE: 'Monday' }, true)).toMatchObject({
    answer: { value: { body: 'Thank you for renting with us.' }, source: 'cloud' }, reason: null,
  });
  approved.stop();
  expect(approved.seen).toEqual(['f4_compare_kit', 'f5_packet']);
  expect(requests.map(({ mode }) => mode)).toEqual(['ONLY_IN_CLOUD', 'ONLY_IN_CLOUD']);
  expect(requests.every(({ input }) => !input.attachments?.length)).toBe(true);
  expect(JSON.stringify(requests)).not.toMatch(/Private Renter|only-here@example.net|renter_name|renter_contact|photo_local_id|private picture|private ink/);
  expect(JSON.parse(requests[0]!.input.prompt.split('Parts: ')[1]!)).toEqual(
    kit.parts.map((part) => ({ part_id: part.part_id, out: [], back: part.part_id === part_id ? [note] : [] })),
  );
  expect(requests[1]!.input.prompt).toContain('Thank you for renting with us.');
  expect(requests[1]!.input.prompt).not.toMatch(/Facts:|Pine Camera|Monday|Faint scratch/);
});

it('drops recorded device picture marks before returning the proposal or answer', async () => {
  core = await boot('&device=available', { seedWorkspace: true });
  const image = new Blob(['one picture'], { type: 'image/jpeg' });
  const recorded = await import('@shared/fixtures/ai/recorded_device_answers.json');
  let index = 0;
  vi.spyOn(core.app.demo!, 'model').mockImplementation(() => ({
    async generate() { return { source: 'device', text: JSON.stringify(recorded.pictures[index]) }; },
    // A device JSON read is streamed: the same reply, as one chunk.
    async stream(input: unknown, onChunk: (chunk: string, source?: 'device' | 'cloud') => void) {
      const reply = await this.generate(input as never);
      onChunk(reply.text, reply.source);
      return reply;
    },
  }));
  const proposals = [];
  const answers = [];
  for (const picture of recorded.pictures) {
    const result = await readPartPicture(image, picture.object, false);
    proposals.push(result?.proposal);
    answers.push(result?.answer.value);
    index++;
  }
  const expected = recorded.pictures.map(picture => ({ ...picture, marks: [] }));
  expect({ proposals, answers }).toEqual({ proposals: expected, answers: expected });
});

it('reports a failed write when the device times out or sends a recorded count claim', async () => {
  core = await boot('&device=available', { seedWorkspace: true });
  const { HybridError } = await import('@kit');
  const recorded = await import('@shared/fixtures/ai/recorded_device_answers.json');
  const facts = recorded.facts as Parameters<typeof writePacket>[0];
  const generate = vi.fn()
    .mockRejectedValueOnce(new HybridError('timeout', 'The device did not finish.'))
    .mockResolvedValue({ source: 'device', text: JSON.stringify({ body: recorded.bodies[3] }) });
  vi.spyOn(core.app.demo!, 'model').mockImplementation(() => ({
    generate,
    // A device JSON read is streamed: the same reply, as one chunk.
    async stream(input: unknown, onChunk: (chunk: string, source?: 'device' | 'cloud') => void) {
      const reply = await this.generate(input as never);
      onChunk(reply.text, reply.source);
      return reply;
    },
  }));
  expect(await writePacket(facts, recorded.slots, false)).toEqual({ answer: null, reason: 'schema' });
  expect(await writePacket(facts, recorded.slots, false)).toEqual({ answer: null, reason: 'wording' });
});

it('rejects a blank device picture and removes placeholder words from the cloud answer', async () => {
  core = await boot('&device=available', { seedWorkspace: true });
  await openGate(core);
  vi.spyOn(core.app.demo!, 'model').mockImplementation(({ mode }) => ({
    async generate() {
      return mode === 'ONLY_ON_DEVICE'
        ? { source: 'device', text: '{"object":"white background","label_text":"none","marks":[]}' }
        : { source: 'cloud', text: '{"object":"Clamp","label_text":"n/a","marks":[]}' };
    },
    async stream(_input, onChunk) {
      const answer = await this.generate(_input);
      onChunk(answer.text, answer.source);
      return answer;
    },
  }));
  const image = new Blob(['a picture'], { type: 'image/jpeg' });
  expect(await readPartPicture(image, 'Clamp', false)).toBeNull();
  const yes = answerAsks(core, 'send');
  try {
    expect(await readPartPicture(image, 'Clamp', true)).toMatchObject({
      proposal: { object: 'Clamp', label_text: '' },
      answer: { source: 'cloud', value: { label_text: '' } },
    });
  } finally {
    yes.stop();
  }
});
