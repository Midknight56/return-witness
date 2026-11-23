import { useState } from 'preact/hooks';
import { countReturn, type MissingPart } from '@shared/logic/counts';
import rules from '@shared/rules/return_rules.json';
import { app, guarded } from '../app/core';
import { go, rentalRoute } from '../app/route';
import type { RentalView } from '../logic/rentalView';
import { Button, Field, t } from '../ui/parts';
import { keepFormFieldFocus } from './S06Out';

export function MissingRows({ kit, rental, observations, onFound }: Pick<RentalView, 'kit' | 'rental' | 'observations'> & {
  onFound?: (item: MissingPart) => void;
}) {
  const { counts, missing } = countReturn(kit, rental, observations);
  return <div class="stack">
    <dl class="card flush">
      <div><dt>{t('missing.expected')}</dt><dd>{counts.expected}</dd></div>
      <div><dt>{t('missing.counted_out')}</dt><dd>{counts.out}</dd></div>
      <div><dt>{t('missing.counted_back')}</dt><dd>{counts.back}</dd></div>
    </dl>
    {missing.length ? <ul class="list">
      {missing.map((item) => <li class="card rw-missing rw-wrap" key={item.part_id}>
        <strong>{item.label}</strong>
        <span class="err">{t('missing.line', { n: item.missing })}</span>
        {onFound && <Button onClick={() => onFound(item)}>{t('missing.mark_found_late')}</Button>}
      </li>)}
    </ul> : <p>{t('missing.none')}</p>}
  </div>;
}

export function Missing(view: RentalView) {
  const id = view.rental.id;
  const [item, setItem] = useState<MissingPart>();
  const [note, setNote] = useState('');
  const [found, setFound] = useState('');
  const [busy, setBusy] = useState(false);
  async function save() {
    if (!item || !note.trim() || busy) return;
    setBusy(true);
    try {
      const row = await guarded(() => app.repo.foundLate(id, item.part_id, note));
      if (row) {
        setFound(item.label);
        setItem(undefined);
        setNote('');
      }
    } finally {
      setBusy(false);
    }
  }
  return <section data-screen="S9" class="stack">
    <h1 class="title">{t('missing.title')}</h1>
    <Button onClick={() => go(rentalRoute('pair', id))}>{t('common.back')}</Button>
    {found && <div class="card" role="status"><strong>{t('missing.found_late')}</strong><span>{found}</span></div>}
    <MissingRows {...view} onFound={view.rental.state === 'back' ? (row) => { setItem(row); setNote(''); } : undefined} />
    {item && <form class="card" onSubmit={(event) => { event.preventDefault(); void save(); }}>
      <strong>{item.label}</strong>
      <Field id="found-note" label={t('missing.found_note')}>
        <textarea id="found-note" class="input" required value={note} maxLength={rules.confirmed_note_max.value}
          onInput={(event) => setNote(event.currentTarget.value)} />
      </Field>
      <div class="row-btns">
        <Button kind="main" type="submit" disabled={busy || !note.trim()}
          onPointerDown={keepFormFieldFocus}>{t('missing.found_late')}</Button>
        <Button onClick={() => setItem(undefined)}>{t('common.cancel')}</Button>
      </div>
    </form>}
    <Button kind="main" onClick={() => go(rentalRoute('marks', id))}>{t('common.next')}</Button>
  </section>;
}
