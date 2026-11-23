import type { MarkStatus } from './records';

export interface PartNotes {
  part_id: string;
  out: readonly string[];
  back: readonly string[];
}

export interface PacketFacts {
  counts: { expected: number; out: number; back: number };
  missing: readonly { label: string; missing: number }[];
  marks: readonly { text: string; status: MarkStatus }[];
}

type PictureInput = { part_label: string; image: string; consent?: boolean };
type KitInput = { parts: readonly PartNotes[] };
type PictureBody = { part_label: string; image: string };
type KitBody = { parts: PartNotes[] };

function text<T extends string>(value: T): T {
  if (typeof value !== 'string') throw new TypeError('Expected text');
  return value;
}

function count(value: number): number {
  if (!Number.isSafeInteger(value) || value < 0) throw new TypeError('Expected a count');
  return value;
}

export function cloudBody(feature: 'F1', input: PictureInput): PictureBody;
export function cloudBody(feature: 'F4', input: KitInput): KitBody;
export function cloudBody(feature: 'F5', input: PacketFacts): PacketFacts;
export function cloudBody(...[feature, input]:
  ['F1', PictureInput] | ['F4', KitInput] | ['F5', PacketFacts]): PictureBody | KitBody | PacketFacts {
  switch (feature) {
    case 'F1':
      if (input.consent !== true) throw new Error('Picture upload needs explicit consent');
      return { part_label: text(input.part_label), image: text(input.image) };
    case 'F4':
      return {
        parts: input.parts.map(part => ({
          part_id: text(part.part_id),
          out: part.out.map(text),
          back: part.back.map(text),
        })),
      };
    case 'F5':
      return {
        counts: {
          expected: count(input.counts.expected),
          out: count(input.counts.out),
          back: count(input.counts.back),
        },
        missing: input.missing.map(item => ({ label: text(item.label), missing: count(item.missing) })),
        marks: input.marks.map(mark => ({ text: text(mark.text), status: text(mark.status) })),
      };
  }
}
