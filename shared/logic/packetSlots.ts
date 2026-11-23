import Ajv2020 from 'ajv/dist/2020.js';
import packetSchema from '../schemas/ai/f5_packet.schema.json';
import strings from '../tables/strings.domain.en.json';
import { cloudBody, type PacketFacts } from './cloudBody';

type Slot = 'SHOP' | 'DATE';
type Slots = Partial<Record<Slot, string>>;
type Refusal = 'schema' | 'number' | 'slots' | 'wording';

const validPacket = new Ajv2020({ strict: true }).compile<{ body: string }>(packetSchema);
const requiredSlots: readonly Slot[] = ['SHOP', 'DATE'];
const slotPattern = /\{\{([^{}]*)\}\}/g;
const braces = /\{\{|\}\}/;
const numberPattern = /[+\-−]?(?:(?:\p{Nd}+(?:,\p{Nd}\p{Nd}\p{Nd})+|\p{Nd}+)(?:\.\p{Nd}+)?|\.\p{Nd}+)(?:[eE][+\-]?\p{Nd}+)?|\p{N}+/gu;
const amountOrBlame = /\p{Sc}|\b(?:money|fees?|charges?|charged|charging fees?|costs?|paid|pay|payment|prices?|fines?|penalt(?:y|ies)|liable|liability|fault|blame[ds]?|responsib(?:le|ility)|caused|dollars?|euros?|pounds? sterling|usd|eur|gbp)\b/iu;
const numberWords = [
  'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine',
  'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen',
  'eighteen', 'nineteen',
];
const largerNumberWords = [
  'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety',
  'hundred', 'thousand', 'million', 'billion', 'trillion',
];
const wordNumberPattern = new RegExp(
  '\\b(?:' + [...numberWords, ...largerNumberWords].join('|') +
  ')(?:[ -]+(?:' + [...numberWords, ...largerNumberWords].join('|') + '))*\\b',
  'gi',
);

function normalizedNumbers(text: string): number[] {
  // A hyphen between digits separates numbers, as in an asset label.
  return (text.normalize('NFKC').replace(/(?<=\p{Nd})-(?=\p{Nd})/gu, ' ').match(numberPattern) ?? [])
    .map(token => Number(token.replaceAll(',', '').replace('−', '-')));
}

function numbersInFacts(body: string, facts: PacketFacts): boolean {
  const factText = [...facts.missing.map(item => item.label), ...facts.marks.map(mark => mark.text)];
  const allowed = new Set([
    ...Object.values(facts.counts),
    ...facts.missing.map(item => item.missing),
    ...factText.flatMap(normalizedNumbers),
  ]);
  if (!normalizedNumbers(body).every(number => Number.isFinite(number) && allowed.has(number))) {
    return false;
  }
  const copiedWords = new Set(factText.flatMap(text => text.toLowerCase().match(wordNumberPattern) ?? []));
  return (body.toLowerCase().match(wordNumberPattern) ?? []).every(words =>
    copiedWords.has(words) || allowed.has(numberWords.indexOf(words)));
}

function fillSlots(body: string, values: Slots): string | null {
  const slots = new Map(requiredSlots.map(name => [name, values[name]] as const));
  const filledNames = new Set<Slot>();
  const filled = body.replace(slotPattern, (slot, name: Slot) => {
    const value = slots.get(name);
    if (!value?.trim()) return slot;
    filledNames.add(name);
    return value;
  });
  return filledNames.size !== slots.size || braces.test(filled) ? null : filled;
}

function packetLine(template: string, values: Record<string, string | number>): string {
  return template.replace(/\{([a-z]+)\}/g, (slot, name: string) => String(values[name] ?? slot));
}

function builtinPacket(facts: PacketFacts, values: Slots): string {
  const safeValue = (value: string | undefined, fallback: string) =>
    value?.trim() && !braces.test(value) ? value : fallback;
  const titleSlots = {
    SHOP: safeValue(values.SHOP, strings['packet.shop_fallback']),
    DATE: safeValue(values.DATE, strings['packet.date_fallback']),
  };
  const title = strings['packet.template'].replace(slotPattern, (_, name: Slot) => titleSlots[name]);
  return [
    title,
    packetLine(strings['packet.counts'], facts.counts),
    ...facts.missing.map(({ label, missing }) => packetLine(strings['packet.missing'], { label, n: missing })),
    ...facts.marks.map(({ status, text }) => packetLine(strings['packet.mark'], {
      status: strings[`packet.status.${status}`], text,
    })),
  ].join('\n');
}

export function checkF5(answer: unknown, input: PacketFacts, values: Slots) {
  const facts = cloudBody('F5', input);
  const fallback = (reason: Refusal) => ({ body: builtinPacket(facts, values), source: 'builtin', reason }) as const;
  if (!validPacket(answer) || !answer.body.trim()) return fallback('schema');
  const body = fillSlots(answer.body, values);
  if (body === null) return fallback('slots');
  if (!numbersInFacts(answer.body, facts)) return fallback('number');
  if (amountOrBlame.test(answer.body)) return fallback('wording');
  return { body, source: 'model' } as const;
}
