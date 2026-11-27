import rules from '../rules/ai_words.json';

const filler = new Set(rules.filler);
const orderWords = new Set(rules.order_words);
const exactWords = new Set([...rules.number_words, ...rules.order_words]);
const distinctWords = new Set(rules.distinct_words);
const noDamage = new Set(rules.no_damage_quotes.map(quote => contentWords(quote).join(' ')));
const emptyLabels = new Set(rules.empty_labels.map(placeholderWords));
const emptyDescriptions = new Set(rules.empty_descriptions.map(placeholderWords));
const deviceNoDamage = new Set(rules.device_no_damage_quotes);
const deviceNoDamagePattern = new RegExp(`^(?:${rules.device_no_damage_patterns.join('|')})$`, 'u');
const scratchWords = new Set(rules.scratch_words);
const deviceReturnPattern = new RegExp(`^(?:${rules.device_return_pattern})$`, 'u');
const deviceReturnExclusion = new RegExp(rules.device_return_exclusion, 'u');
const unchangedPhrase = `(?:${rules.unchanged_phrases.join('|')})`;
const unchangedSeparator = '[\\s,;:.!?]+';
const unchangedPrefix = new RegExp(`^${unchangedPhrase}${unchangedSeparator}`, 'iu');
const unchangedSuffix = new RegExp(`${unchangedSeparator}${unchangedPhrase}[.!?]*$`, 'iu');

function placeholderWords(text: string): string {
  return (text.toLowerCase().match(/[\p{L}\p{M}\p{N}]+/gu) ?? []).join(' ');
}

export function pictureText(text: string, field: 'label' | 'description'): string {
  const words = placeholderWords(text);
  const placeholders = field === 'label' ? emptyLabels : emptyDescriptions;
  return !words || placeholders.has(words) ? '' : text;
}

export function contentWords(text: string): string[] {
  return (text.toLowerCase().match(/[+\u2212-]?\p{N}+(?:[.,/\u2013-]\p{N}+)*|[\p{L}\p{M}\p{N}]+/gu) ?? []).filter(word => !filler.has(word));
}

export function oneLetterApart(first: string, second: string): boolean {
  if (!/^\p{L}+$/u.test(first) || !/^\p{L}+$/u.test(second)) return false;
  const a = Array.from(first);
  const b = Array.from(second);
  const [short, long] = a.length <= b.length ? [a, b] : [b, a];
  if (short.length < rules.min_typo_letters || long.length - short.length > 1) return false;
  const index = short.findIndex((letter, i) => letter !== long[i]);
  if (index < 0) return true;
  const from = short.length === long.length ? index + 1 : index;
  return short.slice(from).join('') === long.slice(index + 1).join('');
}

export function saysNoDamage(quote: string): boolean {
  return noDamage.has(contentWords(quote).join(' '));
}

export function saysNoDeviceDamage(quote: string): boolean {
  const normalized = quote.trim().toLowerCase().replace(/’/gu, "'").replace(/[.!?]+$/u, '').replace(/\s+/gu, ' ');
  return deviceNoDamage.has(normalized) || deviceNoDamagePattern.test(normalized);
}

export function onlyNoDamageClauses(quote: string): boolean {
  const clauses = quote.split(/[,;.!?\n]+/u).map(clause => clause.trim()).filter(Boolean);
  return clauses.length > 0 && clauses.every(clause => saysNoDamage(clause) || saysNoDeviceDamage(clause));
}

export function namesScratch(quote: string): boolean {
  return contentWords(quote.normalize()).some(word => scratchWords.has(word));
}

export function onlyReportsReturn(quote: string): boolean {
  const words = quote.trim().toLowerCase().replace(/[.!?]+$/u, '').replace(/\s+/gu, ' ');
  return deviceReturnPattern.test(words) && !deviceReturnExclusion.test(words) && !namesScratch(words);
}

export function explicitlyRestates(before: string, quote: string): boolean {
  const trimmed = quote.trim();
  const remainder = unchangedPrefix.test(trimmed) ? trimmed.replace(unchangedPrefix, '') : trimmed.replace(unchangedSuffix, '');
  return remainder !== trimmed && restates(before, remainder, false);
}

export function restates(before: string, quote: string, allowTypo = true): boolean {
  const left = contentWords(before);
  const right = contentWords(quote);
  const exact = (word: string) => exactWords.has(word) || /\p{N}/u.test(word);
  const typo = (a: string, b: string) => !(distinctWords.has(a) && distinctWords.has(b)) &&
    a !== b + 's' && b !== a + 's' && oneLetterApart(a, b);
  const matches = (a: string[], b: string[]) => a.length > 0 && a.length === b.length &&
    a.every((word, i) => word === b[i] || allowTypo && !exact(word) && !exact(b[i]!) && typo(word, b[i]!));
  if (matches(left, right)) return true;
  // Only reorder a single statement. Word order can move a count, negation or mark to another part.
  if ([...left, ...right].some(word => orderWords.has(word)) ||
      [before, quote].some(note => /[,;.!?\n]/u.test(note.trim().replace(/[.!?]+$/u, '')))) return false;
  const possession = (text: string) => {
    const match = text.match(/^(.+?)\b(?:has|have|had)\b(.+)$/iu);
    return match ? [...contentWords(match[2]!), 'on', ...contentWords(match[1]!)] : [];
  };
  return matches(possession(before), right) || matches(left, possession(quote));
}
