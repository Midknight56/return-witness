import { useState } from 'preact/hooks';
import { countReturn, notCountedParts, type MissingPart } from '@shared/logic/counts';
import { skippedLine } from '@shared/logic/packetSlots';
import rules from '@shared/rules/return_rules.json';
import { app, guarded } from '../app/core';
import { go, rentalRoute } from '../app/route';
import type { RentalView } from '../logic/rentalView';
import { BottomAction, Button, Field, t } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';
import { keepFormFieldFocus } from './S06Out';

export function MissingRows({ kit, rental, observations, revisions = [], onFound }: Pick<RentalView, 'kit' | 'rental' | 'observations'> & {
  revisions?: RentalView['revisions']; onFound?: (item: MissingPart) => void;
}) {
  const { counts, missing } = countReturn(kit, rental, observations, revisions);
  const skipped = notCountedParts(kit, rental, observations, revisions);
  // Board 03: three counts and the tray itself, a filled slot for each part counted back and a dashed one for each short.
  // A slot that is neither (the part was skipped) is dashed in the quiet colour.
  const short = missing.length > 0;
  const filled = Math.min(counts.back, counts.expected);
  const gone = missing.reduce((total, item) => total + item.missing, 0);
  return <div class="stack">
    <div class="card">
      <dl class="rw-counts">
        <div><dt>{t('missing.expected')}</dt><dd>{counts.expected}</dd></div>
        <div><dt>{t('missing.counted_out')}</dt><dd>{counts.out}</dd></div>
        <div class={short ? 'short' : undefined}><dt>{t('missing.counted_back')}</dt><dd>{counts.back}{short && <Icon name="error" />}</dd></div>
      </dl>
      {counts.expected > 0 && <div class="rw-tray" aria-hidden="true">
        {Array.from({ length: counts.expected }, (_, i) => i < filled
          ? <span class="full" key={i}><Icon name="check" /></span>
          : <span class={i < filled + gone ? 'empty' : 'skip'} key={i} />)}
      </div>}
    </div>
    {missing.length ? <ul class="list">
      {missing.map((item) => <li class="card rw-missing rw-wrap" key={item.part_id}>
        <strong class="rw-name">{item.label}</strong>
        <span class="rw-miss"><Icon name="error" />{t('missing.line', { n: item.missing })}</span>
        {onFound && <Button onClick={() => onFound(item)}>{t('missing.mark_found_late')}</Button>}
      </li>)}
    </ul> : !skipped.length && <p>{t('missing.none')}</p>}
    {skipped.map((item) => <p class="card rw-wrap flush" key={item.part_id + item.phase}>{skippedLine(item)}</p>)}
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
    <ScreenHead title={t('missing.title')} back={() => go(rentalRoute('pair', id))} />
    {found && <div class="card" role="status"><strong>{t('missing.found_late')}</strong><span>{found}</span></div>}
    <MissingRows {...view} onFound={view.rental.state === 'back' ? (row) => { setItem(row); setNote(''); } : undefined} />
    {item && <form class="card" onSubmit={(event) => { event.preventDefault(); void save(); }}>
      <strong>{item.label}</strong>
      <Field id="found-note" label={t('missing.found_note')}>
        <textarea id="found-note" class="input" required value={note} maxLength={rules.confirmed_note_max.value}
          onInput={(event) => setNote(event.currentTarget.value)} />
      </Field>
      <div class="row-btns">
        <Button type="submit" disabled={busy || !note.trim()}
          onPointerDown={keepFormFieldFocus}>{t('missing.found_late')}</Button>
        <Button onClick={() => setItem(undefined)}>{t('common.cancel')}</Button>
      </div>
    </form>}
    <BottomAction>
      <Button kind="main" onClick={() => go(rentalRoute('marks', id))}>{t('common.next')}<Icon name="arrow_forward" /></Button>
    </BottomAction>
  </section>;
}
