import { plainAnswer, type LeftOut } from '@kit';
import { t } from '../app/strings';

export function readNotices(value: Record<string, unknown>, leftOut: readonly LeftOut[], list: 'marks' | 'changes') {
  const missing = Object.values(value).some(field => field === null);
  const entryPath = new RegExp(`^/${list}/(\\d+)$`);
  const entries = leftOut.flatMap(({ path, raw }) => {
    const match = entryPath.exec(path);
    if (!match) return [];
    const row = raw as { text?: unknown; quote?: unknown } | null;
    const name = row?.text ?? row?.quote;
    return [leftOutNotice(name, Number(match[1]) + 1)];
  });
  return [...(missing ? [t('reason.required_fields')] : []), ...entries];
}

/** Did the repair change this answer: an entry taken out, or a field left blank? */
export const neededRepair = (value: Record<string, unknown>, leftOut: readonly LeftOut[] | undefined) =>
  Boolean(leftOut) && (leftOut!.length > 0 || Object.values(value).some(field => field === null));

export function leftOutNotice(name: unknown, position: number) {
  const text = typeof name === 'string' ? plainAnswer(name).trim() : '';
  return `${t('reason.read_left_out')} ${text || `${t('reason.read_entry')} ${position}`}`;
}
