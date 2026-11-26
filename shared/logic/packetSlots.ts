import Ajv2020 from 'ajv/dist/2020.js';
import packetSchema from '../schemas/ai/f5_packet.schema.json';
import writing from '../rules/writing-words.json';
import strings from '../tables/strings.domain.en.json';
import { cloudBody, type PacketFacts } from './cloudBody';

type Slot = 'SHOP' | 'DATE';
type Slots = Partial<Record<Slot, string>>;
type Refusal = 'schema' | 'wording';

const validPacket = new Ajv2020({ strict: true }).compile<{ body: string }>(packetSchema);
const slotPattern = /\{\{([^{}]*)\}\}/g;
const braces = /\{\{|\}\}/;
const closingPattern = /^Thank you(?: [A-Za-z]+)*\.$/u;
const closingWords = new Set(writing.words);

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

export function checkF5(answer: unknown, input: PacketFacts & { skipped?: readonly SkippedLine[] }, values: Slots) {
  const basic = builtinPacket(cloudBody('F5', input), values, input.skipped ?? []);
  const fallback = (reason: Refusal) => ({ body: basic, source: 'builtin', reason }) as const;
  if (!validPacket(answer) || !answer.body.trim()) return fallback('schema');

  const closing = answer.body.trim();
  const words = closing.slice(0, -1).toLowerCase().split(' ');
  if (!closingPattern.test(closing) || words.length > writing.maxWords || !words.every(word => closingWords.has(word))) {
    return fallback('wording');
  }
  return { body: basic + '\n' + closing, source: 'model' } as const;
}
