import type { Mark, MarkStatus } from './records';

export function createMark(fields: Omit<Mark, 'status'>): Mark {
  return { ...fields, status: 'unsure' };
}

export function setMarkStatus(mark: Mark, status: MarkStatus, actor: string): Mark {
  if (actor !== 'person') throw new Error('Mark status requires a person');
  return { ...mark, status };
}
