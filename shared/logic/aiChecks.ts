import Ajv2020 from 'ajv/dist/2020.js';
import domain from '../schemas/domain_enums.json';
import pictureSchema from '../schemas/ai/f1_picture.schema.json';
import typedSchema from '../schemas/ai/f2_note_marks.schema.json';
import partSchema from '../schemas/ai/f3_compare_part.schema.json';
import kitSchema from '../schemas/ai/f4_compare_kit.schema.json';
import rules from '../rules/ai_rules.json';
import type { PartNotes } from './cloudBody';
import {
  contentWords, explicitlyRestates, namesScratch, oneLetterApart, onlyNoDamageClauses, onlyReportsReturn,
  pictureText, restates, saysNoDamage,
} from './aiWords';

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

export function isNoDamageNoteQuote(note: string, quote: string): boolean {
  return exactQuote(note, quote, rules.mark_text_max_length.value) && onlyNoDamageClauses(quote);
}

function checkedKind(kind: MarkKind, quote: string, device: boolean): MarkKind {
  if (!device) return kind;
  if (kind === 'scratch') return namesScratch(quote) ? kind : 'other';
  if (kind !== 'other') return kind;

  const damageKinds = contentWords(quote.normalize()).flatMap((word): MarkKind[] => {
    if (namesScratch(word)) return ['scratch'];
    if (/^(dent|dents|dented)$/u.test(word)) return ['dent'];
    if (/^(crack|cracks|cracked)$/u.test(word)) return ['crack'];
    if (word === 'missing') return ['missing_piece'];
    if (/^(dirt|dirty|stain|stained|sand)$/u.test(word)) return ['dirt'];
    return [];
  });
  return damageKinds.length === 1 ? damageKinds[0] : kind;
}

function checkedQuote(quote: string, device: boolean): string {
  return device ? quote.replace(/^and /iu, '') : quote;
}

export function checkF1(answer: unknown): { proposal: PictureAnswer } | null {
  if (!validPicture(answer)) return null;
  if (!pictureDescriptionFits(answer.object)) return null;
  return { proposal: { ...answer,
    object: pictureText(answer.object, 'description'),
    label_text: pictureText(answer.label_text, 'label'),
  } };
}

export function pictureDescriptionFits(text: string): boolean {
  return (text.match(/\S+/gu) ?? []).length <= rules.object_max_words.value;
}

export function checkF2(answer: unknown, note: string, labels: readonly string[], device = false, onScreenLabel?: string) {
  if (!validTyped(answer)) return null;
  const words = contentWords(note);
  const onlyPart = device && labels.length === 1 ? labels[0] : undefined;
  const cardPart = labels.find(label => label === onScreenLabel);
  const namesPart = (label: string, inWords: string[], allowTypo = false) =>
    contentWords(label).some(part => inWords.some(word => part === word || allowTypo && oneLetterApart(part, word)));
  function assignedPart(label: string, quote: string): string | undefined {
    if (onlyPart !== undefined) return onlyPart;
    const known = labels.includes(label);
    if (cardPart !== undefined && (label === cardPart || device && !known)) {
      const quoteWords = contentWords(quote);
      const namesOtherPart = !namesPart(cardPart, quoteWords) &&
        labels.some(other => other !== cardPart && namesPart(other, quoteWords));
      return namesOtherPart ? undefined : cardPart;
    }
    return known && namesPart(label, words, device) ? label : undefined;
  }
  return {
    marks: answer.marks
      .filter(mark => exactQuote(note, mark.text, rules.mark_text_max_length.value))
      .filter(mark => !device || !isNoDamageNoteQuote(note, mark.text))
      .flatMap(mark => {
        const text = checkedQuote(mark.text, device);
        if (!text.trim()) return [];
        const part = assignedPart(mark.part_label, text);
        return [{ ...mark, text, kind: checkedKind(mark.kind, text, device),
          part_label: part ?? mark.part_label, needs_pick: part === undefined }];
      }),
  };
}

function checkedPart(answer: PartAnswer, out: readonly string[], back: readonly string[], device = false): CheckedPart {
  const repeatsBefore = (quote: string) => out.some(before =>
    restates(before, quote) || device && explicitlyRestates(before, quote));
  const onlyDeviceNoDamage = (quote: string) => device && onlyNoDamageClauses(quote);
  const changes = answer.changes
    .filter(({ quote }) => !saysNoDamage(quote) && !onlyDeviceNoDamage(quote) &&
      !(device && onlyReportsReturn(quote)) &&
      !repeatsBefore(quote) &&
      back.some(note => exactQuote(note, quote, rules.quote_max_length.value) &&
        !onlyDeviceNoDamage(note) && !repeatsBefore(note)))
    .flatMap(change => {
      const quote = checkedQuote(change.quote, device);
      if (!quote.trim()) return [];
      return [{ ...change, quote, kind: checkedKind(change.kind, quote, device), status: 'unsure' as const }];
    });
  // "Same" only when the model said so, or every after note says nothing new. A change dropped for a bad quote
  // does not make the notes the same.
  const unchanged = back.length > 0 &&
    back.every(note => saysNoDamage(note) || onlyDeviceNoDamage(note) || repeatsBefore(note));
  return { same: changes.length === 0 && (answer.same || unchanged), changes };
}

export function checkF3(answer: unknown, back: string, out = '', device = false): CheckedPart | null {
  if (!validPart(answer)) return null;
  return checkedPart(answer, [out], [back], device);
}

export function checkF4(answer: unknown, kit: readonly PartNotes[], fallback: CheckedKit): CheckedKit {
  if (!validKit(answer)) return fallback;
  const modelByPart = new Map(answer.parts.map(part => [part.part_id, part]));
  const fallbackByPart = new Map(fallback.parts.map(part => [part.part_id, part]));
  return {
    parts: kit.flatMap(({ part_id, out, back }) => {
      const modelPart = modelByPart.get(part_id);
      if (modelPart) return [{ part_id, ...checkedPart(modelPart, out, back) }];
      const fallbackPart = fallbackByPart.get(part_id);
      return fallbackPart ? [fallbackPart] : [];
    }),
  };
}
