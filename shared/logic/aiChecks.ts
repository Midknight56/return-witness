import Ajv2020 from 'ajv/dist/2020.js';
import domain from '../schemas/domain_enums.json';
import pictureSchema from '../schemas/ai/f1_picture.schema.json';
import typedSchema from '../schemas/ai/f2_note_marks.schema.json';
import partSchema from '../schemas/ai/f3_compare_part.schema.json';
import kitSchema from '../schemas/ai/f4_compare_kit.schema.json';
import rules from '../rules/ai_rules.json';
import type { PartNotes } from './cloudBody';

type MarkKind = 'scratch' | 'dent' | 'crack' | 'missing_piece' | 'dirt' | 'other';
type Mark = { text: string; kind: MarkKind };
type PictureAnswer = { object: string; label_text: string; marks: Mark[] };
type TypedMark = Mark & { part_label: string };
type Change = { quote: string; kind: MarkKind };
type PartAnswer = { same: boolean; changes: Change[] };
type KitAnswer = { parts: (PartAnswer & { part_id: string })[] };
type CheckedPart = { same: boolean; changes: (Change & { status: 'unsure' })[] };
type CheckedKit = { parts: (CheckedPart & { part_id: string })[] };

const proposedMark = domain.$defs.proposed_mark;
const ajv = new Ajv2020({ strict: true }).addSchema({
  ...domain,
  $defs: {
    ...domain.$defs,
    proposed_mark: {
      ...proposedMark,
      properties: {
        ...proposedMark.properties,
        text: { ...proposedMark.properties.text, maxLength: rules.proposed_mark_text_max_length.value },
      },
    },
  },
});
const picture = pictureSchema.properties;
const validPicture = ajv.compile<PictureAnswer>({
  ...pictureSchema,
  properties: {
    object: { ...picture.object, maxLength: rules.object_max_length.value },
    label_text: { ...picture.label_text, maxLength: rules.label_text_max_length.value },
    marks: { ...picture.marks, maxItems: rules.marks_max.value },
  },
});
const validTyped = ajv.compile<{ marks: TypedMark[] }>(typedSchema);
const validPart = ajv.compile<PartAnswer>(partSchema);
const validKit = ajv.compile<KitAnswer>(kitSchema);

function exactQuote(note: string, quote: string, limit: number): boolean {
  return quote.trim() !== '' && note.includes(quote) && Array.from(quote).length <= limit;
}

export function checkF1(answer: unknown): { proposal: PictureAnswer } | null {
  if (!validPicture(answer)) return null;
  const words = answer.object.match(/\S+/gu) ?? [];
  if (words.length > rules.object_max_words.value) return null;
  return { proposal: answer };
}

export function checkF2(answer: unknown, note: string, labels: readonly string[]) {
  if (!validTyped(answer)) return null;
  return {
    marks: answer.marks
      .filter(mark => exactQuote(note, mark.text, rules.mark_text_max_length.value))
      .map(mark => ({ ...mark, needs_pick: !labels.includes(mark.part_label) })),
  };
}

function checkedPart(answer: PartAnswer, back: readonly string[]): CheckedPart {
  const changes = answer.changes
    .filter(change => back.some(note => exactQuote(note, change.quote, rules.quote_max_length.value)))
    .map(change => ({ ...change, status: 'unsure' as const }));
  return { same: answer.same && changes.length === 0, changes };
}

export function checkF3(answer: unknown, back: string): CheckedPart | null {
  return validPart(answer) ? checkedPart(answer, [back]) : null;
}

export function checkF4(answer: unknown, kit: readonly PartNotes[], fallback: CheckedKit): CheckedKit {
  if (!validKit(answer)) return fallback;
  const modelByPart = new Map(answer.parts.map(part => [part.part_id, part]));
  const fallbackByPart = new Map(fallback.parts.map(part => [part.part_id, part]));
  return {
    parts: kit.flatMap(({ part_id, back }) => {
      const modelPart = modelByPart.get(part_id);
      if (modelPart) return [{ part_id, ...checkedPart(modelPart, back) }];
      const fallbackPart = fallbackByPart.get(part_id);
      return fallbackPart ? [fallbackPart] : [];
    }),
  };
}
