import { plainAnswer, type CallInput, type FeatureSpec } from '@kit';
import { checkF1, checkF2, checkF3 } from '@shared/logic/aiChecks';
import { cloudBody, type PacketFacts, type PartNotes } from '@shared/logic/cloudBody';
import { checkF5 } from '@shared/logic/packetSlots';
import { personalHit } from '@shared/logic/personalScan';
import picturePrompt from '@shared/prompts/f1_picture.txt?raw';
import marksPrompt from '@shared/prompts/f2_note_marks.txt?raw';
import partPrompt from '@shared/prompts/f3_compare.txt?raw';
import kitPrompt from '@shared/prompts/f4_compare_kit.txt?raw';
import packetPrompt from '@shared/prompts/f5_packet.txt?raw';
import { app, askUp, cloudOpen } from '../app/core';
import { blobBase64 } from '../data/photos';

export type { FeatureSpec };
export const features: FeatureSpec[] = [
  { id: 'f1_picture', mode: 'PREFER_ON_DEVICE', expectedInputs: ['text', 'image'], payloadKind: 'photo', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f1_picture.schema.json' },
  { id: 'f2_note_marks', mode: 'PREFER_ON_DEVICE', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f2_note_marks.schema.json' },
  { id: 'f3_compare_part', mode: 'PREFER_ON_DEVICE', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f3_compare_part.schema.json' },
  { id: 'f4_compare_kit', mode: 'ONLY_IN_CLOUD', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f4_compare_kit.schema.json' },
  { id: 'f5_packet', mode: 'PREFER_IN_CLOUD', modelListKey: 'cloud_models_heavy', output: 'json', schemaId: 'ai/f5_packet.schema.json' },
];

export const modelTest: FeatureSpec = {
  id: 'model_test',
  mode: 'ONLY_ON_DEVICE',
  modelListKey: 'cloud_models_light',
  output: 'text',
};

function fill(prompt: string, values: Record<string, string>) {
  return prompt.trim().replace(/(?<!\{)\{([a-z_]+)\}(?!\})/g, (slot, key: string) => values[key] ?? slot);
}

/** The model's words for a picture, as plain text: no markdown marks reach the form. */
function plainProposal<T extends NonNullable<ReturnType<typeof checkF1>>>(checked: T): T {
  const { object, label_text, marks } = checked.proposal;
  return { ...checked, proposal: {
    object: plainAnswer(object), label_text: plainAnswer(label_text),
    marks: marks.map((mark) => ({ ...mark, text: plainAnswer(mark.text) })),
  } };
}

export function containsPersonal(text: string) {
  const values = app.repo.snap().rentals.flatMap(({ renter_name, renter_contact }) => [renter_name ?? '', renter_contact ?? '']);
  return personalHit(text, values);
}

export async function readPartPicture(photo: Blob, label: string, allowCloud: boolean, signal?: AbortSignal) {
  const { router, preview } = app.hybrid;
  const owner = app.store;
  if (containsPersonal(label)) return null;
  const base64 = await blobBase64(photo);
  const input: CallInput = {
    prompt: picturePrompt.trim() + '\n\n' + JSON.stringify({ part_label: label }),
    attachments: [{ mimeType: photo.type, base64, bytes: photo.size, label }],
  };
  const local = await router.runChecked('f1_picture', input, { opts: { mode: 'ONLY_ON_DEVICE', signal } });
  const checked = local.ok ? checkF1(local.value) : null;
  if (checked?.proposal.object.trim()) return { ...plainProposal(checked), answer: local };
  if (!allowCloud || !app.signal.online() || owner !== app.store || signal?.aborted) return null;
  if (!app.hybrid.config.cloudEnabled()) return null;

  preview.assertClean?.(input.prompt);
  const desc = router.describe('f1_picture', input, { mode: 'ONLY_IN_CLOUD' });
  const url = URL.createObjectURL(photo);
  try {
    let dimensions = { width: 0, height: 0 };
    if (typeof createImageBitmap === 'function') {
      const bitmap = await createImageBitmap(photo);
      dimensions = { width: bitmap.width, height: bitmap.height };
      bitmap.close();
    }
    if (await askUp(desc, { url, ...dimensions }) !== 'send' || owner !== app.store || !cloudOpen() || signal?.aborted) return null;
    const body = cloudBody('F1', { part_label: label, image: base64, consent: true });
    const answer = await router.run('f1_picture', {
      ...input,
      attachments: [{ mimeType: photo.type, base64: body.image, bytes: photo.size, label: body.part_label }],
    }, { mode: 'ONLY_IN_CLOUD', consentGiven: true, signal });
    const result = checkF1(answer.value);
    return result?.proposal.object.trim() ? { ...plainProposal(result), answer } : null;
  } catch {
    return null;
  } finally {
    URL.revokeObjectURL(url);
  }
}

export async function readNoteMarks(note: string, labels: string[]) {
  if (!note.trim() || containsPersonal(note) || labels.some(containsPersonal)) return null;
  const { router } = app.hybrid;
  const answer = await router.runChecked('f2_note_marks', { prompt: fill(marksPrompt, { note, part_labels: JSON.stringify(labels) }) },
    { opts: { mode: 'ONLY_ON_DEVICE' } });
  const result = answer.ok ? checkF2(answer.value, note, labels) : null;
  return result ? { ...result, answer } : null;
}

export async function comparePartNotes(out: string, back: string) {
  if (!back.trim() || [out, back].some(containsPersonal)) return null;
  const { router } = app.hybrid;
  const answer = await router.runChecked('f3_compare_part', { prompt: fill(partPrompt, { out, back }) },
    { opts: { mode: 'ONLY_ON_DEVICE' } });
  const result = answer.ok ? checkF3(answer.value, back) : null;
  return result ? { ...result, answer } : null;
}

export function kitCompareInput(parts: readonly PartNotes[]): CallInput {
  return { prompt: fill(kitPrompt, { parts: JSON.stringify(cloudBody('F4', { parts }).parts) }) };
}

export async function writePacket(facts: PacketFacts, slots: { SHOP: string; DATE: string }, cloud: boolean) {
  const { router, preview } = app.hybrid;
  const owner = app.store;
  const body = JSON.stringify(cloudBody('F5', facts));
  if (containsPersonal(body)) return null;
  const input = { prompt: fill(packetPrompt, { facts: body }) };
  if (cloud && app.signal.online() && app.hybrid.config.cloudEnabled()) {
    preview.assertClean?.(input.prompt);
    const desc = router.describe('f5_packet', input);
    const approved = await askUp(desc) === 'send';
    if (owner !== app.store) return null;
    if (approved && cloudOpen()) {
      const answer = await router.runChecked('f5_packet', input, { opts: { consentGiven: true } });
      if (answer.ok && checkF5(answer.value, facts, slots).source === 'model') return answer;
      return null;
    }
  }
  const answer = await router.runChecked('f5_packet', input, { opts: { mode: 'ONLY_ON_DEVICE' } });
  return answer.ok && checkF5(answer.value, facts, slots).source === 'model' ? answer : null;
}
