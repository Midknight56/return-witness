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
const countLabel = /\b(expected|out|back|missing)(?:[ \t]+parts?)?(?:[ \t]*:[ \t]*|[ \t]+)(?![\s\S])/;
const missingAfter = /^[ \t]+(?:parts?[ \t]+)?(?:(?:is|are)[ \t]+)?missing\b/;
const wordCharacter = /^[\p{L}\p{N}_]/u;

function normalizeNumbers(text: string): string {
  // A hyphen between digits separates numbers, as in an asset label.
  return text.normalize('NFKC').replace(/(?<=\p{Nd})-(?=\p{Nd})/gu, ' ').toLowerCase();
}

function numericValue(token: string): number {
  return Number(token.replaceAll(',', '').replace('−', '-'));
}

function numbersInFacts(body: string, facts: PacketFacts): boolean {
  const factText = [...facts.missing.map(item => item.label), ...facts.marks.map(mark => mark.text)]
    .filter(text => text.trim()).map(normalizeNumbers);
  const draft = normalizeNumbers(body);
  const allowed = new Set([
    ...Object.values(facts.counts),
    ...facts.missing.map(item => item.missing),
    ...factText.flatMap(text => (text.match(numberPattern) ?? []).map(numericValue)),
  ]);

  const copiedWords = new Set(factText.flatMap(text => text.match(wordNumberPattern) ?? []));
  const missingTotal = facts.missing.reduce((total, item) => total + item.missing, 0);
  function matchesCount(match: RegExpMatchArray, value: number, matchesFacts: boolean): boolean {
    const start = match.index!;
    const end = start + match[0].length;
    const before = draft.slice(0, start);
    const after = draft.slice(end);
    const prefix = before.match(countLabel);
    const suffix = after.match(missingAfter);
    const field = prefix?.[1];
    const claimStart = prefix?.index ?? start;
    const claimEnd = prefix ? end : end + (suffix?.[0].length ?? 0);
    // A count phrase copied inside a part label or mark is descriptive text.
    if (factText.some(text => {
      const position = draft.indexOf(text, Math.max(0, claimEnd - text.length));
      return position >= 0 && position <= claimStart;
    })) return matchesFacts;

    if (field === 'expected' || field === 'out' || field === 'back') return value === facts.counts[field];
    const rest = after.trimStart();
    const beforeLabel = before.trimEnd();
    // Keep both total and per-part forms, such as “Missing: 1 Cap” and “1 Cap is missing”.
    const part = facts.missing.find(({ label }) => {
      const name = normalizeNumbers(label.trim());
      if (!name) return false;
      if (suffix && beforeLabel.endsWith(`${name}:`)) return true;
      const tail = rest.slice(name.length);
      return rest.startsWith(name) && !wordCharacter.test(tail) &&
        (field === 'missing' || missingAfter.test(tail));
    });
    if (field !== 'missing' && !suffix && !part) return matchesFacts;
    return value === (part?.missing ?? missingTotal);
  }

  return [...draft.matchAll(numberPattern)].every(match => {
    const value = numericValue(match[0]);
    return Number.isFinite(value) && matchesCount(match, value, allowed.has(value));
  }) && [...draft.matchAll(wordNumberPattern)].every(match => {
    const value = numberWords.indexOf(match[0]);
    return matchesCount(match, value, copiedWords.has(match[0]) || allowed.has(value));
  });
}

/** The parts' names, and for each mark the part it is on: kept on the device for the check, never sent to a model. */
type PartNames = { marks: readonly { text: string; part?: string }[]; parts?: readonly string[] };

const sentenceEnd = /[.!?](?=\s|$)|\n/g;
const plainWords = (text: string) => text.normalize('NFKC').toLowerCase();
const holdsName = (text: string, name: string) =>
  new RegExp(`(?<![\\p{L}\\p{N}_])${name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(?![\\p{L}\\p{N}_])`, 'u').test(text);

/** A sentence that repeats a mark may name only the mark's own part: no other part, and nothing "missing". A model
 *  wrote "a small scratch by the grip on the missing Battery charger" (25 Nov 2026). */
function marksStayWithTheirPart(body: string, facts: PacketFacts, names: PartNames): boolean {
  const draft = plainWords(body);
  const ends = [...draft.matchAll(sentenceEnd)].map((end) => end.index!);
  const parts = [...(names.parts ?? []), ...facts.missing.map((item) => item.label)].map((name) => plainWords(name).trim());
  return names.marks.every((mark) => {
    const words = plainWords(mark.text).replace(/[.!?\s]+$/, '').trim();
    if (!words) return true;
    const own = plainWords(mark.part ?? '').trim();
    for (let at = draft.indexOf(words); at >= 0; at = draft.indexOf(words, at + words.length)) {
      const start = (ends.filter((end) => end < at).at(-1) ?? -1) + 1;
      const end = ends.find((x) => x >= at + words.length) ?? draft.length;
      // The sentence without the mark's own words, which may name a part themselves.
      const rest = `${draft.slice(start, at)} ${draft.slice(at + words.length, end)}`;
      if (holdsName(rest, 'missing') || parts.some((name) => name && name !== own && holdsName(rest, name))) return false;
    }
    return true;
  });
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

export type SkippedLine = { label: string; phase: 'out' | 'back' };

export function skippedLine({ label, phase }: SkippedLine): string {
  return `${label} (${strings[`pair.${phase}`]}): ${strings['capture.skipped']}`;
}

function builtinPacket(facts: PacketFacts, values: Slots, skipped: readonly SkippedLine[]): string {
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
    ...skipped.map(skippedLine),
    ...facts.marks.map(({ status, text }) => packetLine(strings['packet.mark'], {
      status: strings[`packet.status.${status}`], text,
    })),
  ].join('\n');
}

/** The model's summary without the heading the code's own summary starts with, so a shared packet says it once. */
export function withoutHeading(model: string, facts: string): string {
  const heading = facts.split('\n', 1)[0]!.trim();
  const body = model.trimStart();
  return heading && body.startsWith(heading) ? body.slice(heading.length).trimStart() : model;
}

export function checkF5(answer: unknown, input: PacketFacts & PartNames & { skipped?: readonly SkippedLine[] }, values: Slots) {
  const facts = cloudBody('F5', input);
  const fallback = (reason: Refusal) => ({ body: builtinPacket(facts, values, input.skipped ?? []), source: 'builtin', reason }) as const;
  if (!validPacket(answer) || !answer.body.trim()) return fallback('schema');
  const body = fillSlots(answer.body, values);
  if (body === null) return fallback('slots');
  if (!numbersInFacts(answer.body, facts)) return fallback('number');
  if (amountOrBlame.test(answer.body)) return fallback('wording');
  if (!marksStayWithTheirPart(answer.body, facts, input)) return fallback('wording');
  return { body, source: 'model' } as const;
}
