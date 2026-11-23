import type { Mark, MarkStatus } from '@shared/logic/records';
import { setMarkStatus } from '@shared/logic/marks';
import enums from '@shared/schemas/domain_enums.json';
import { app, guarded } from '../app/core';
import { go, rentalRoute } from '../app/route';
import type { RentalView } from '../logic/rentalView';
import { Button, t } from '../ui/parts';

const statuses = enums.$defs.mark_status.enum as MarkStatus[];

export function MarkRow({ mark, label, onSet }: { mark: Mark; label?: string; onSet?: (mark: Mark) => void }) {
  return <article class="card rw-wrap" data-mark-status={mark.status}>
    {label && <strong>{label}</strong>}
    <span class="small">{t(`mark.kind.${mark.kind}`)}</span>
    <p class="flush">{mark.text}</p>
    {onSet ? <div class="seg" role="group" aria-label={mark.text}>
      {statuses.map((status) => <Button key={status} aria-pressed={status === mark.status}
        onClick={() => onSet(setMarkStatus(mark, status, 'person'))}>{t(`mark.status.${status}`)}</Button>)}
    </div> : <strong>{t(`mark.status.${mark.status}`)}</strong>}
  </article>;
}

export function Marks({ kit, rental, marks }: RentalView) {
  const reviewing = rental.state === 'back';
  const rows = marks.filter((mark) => mark.first_seen === 'back');
  async function set(mark: Mark) {
    await guarded(async () => {
      await app.repo.saveMark(mark);
      app.telemetry.log('mark_set', { status: mark.status });
    });
  }

  return <section data-screen="S10" class="stack">
    <h1 class="title">{t('marks.title')}</h1>
    <Button onClick={() => go(rentalRoute('missing', rental.id))}>{t('common.back')}</Button>
    {rows.length ? <div class="stack">
      {rows.map((mark) => <MarkRow key={mark.id} mark={mark} label={kit.parts.find((part) => part.part_id === mark.part_id)?.label}
        onSet={reviewing ? (changed) => void set(changed) : undefined} />)}
    </div> : <p>{t('marks.empty')}</p>}
    <Button kind="main" onClick={() => go(rentalRoute(reviewing ? 'sign' : 'packet', rental.id))}>{t('common.next')}</Button>
  </section>;
}
