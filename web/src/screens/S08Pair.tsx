import { useState } from 'preact/hooks';
import { pairObservations } from '@shared/logic/pair';
import type { Kit, Observation } from '@shared/logic/records';
import { comparePartNotes } from '../ai/features';
import { queueKitCompare } from '../ai/jobs';
import { sourceSide } from '../ai/jobNote';
import { app, guarded, useApp } from '../app/core';
import { go, rentalRoute } from '../app/route';
import type { RentalView } from '../logic/rentalView';
import { Button, Sheet, SourceChip, t, type ChipSource } from '../ui/parts';
import { EvidencePicture } from './S06Out';

function side(row: Observation | null, phase: 'out' | 'back') {
  return <div class="card">
    <h3>{t(`pair.${phase}`)}</h3>
    {row ? <>
      <EvidencePicture id={row.photo_local_id} label={t(`pair.${phase}`)} />
      {row.confirmed.label_text && <strong>{row.confirmed.label_text}</strong>}
      {row.confirmed.note && <p class="flush">{row.confirmed.note}</p>}
      <span>{t(row.confirmed.present ? 'capture.present' : 'capture.absent')} {row.confirmed.count}</span>
    </> : <p class="flush">{t(`pair.no_${phase}`)}</p>}
  </div>;
}

export function PairRows({ rentalId, observations, kit, index }: {
  rentalId: string; observations: readonly Observation[]; kit?: Kit; index?: number;
}) {
  const pairs = pairObservations(rentalId, observations);
  const visible = index === undefined ? pairs : pairs.slice(index, index + 1);
  return <div class="stack">
    {!visible.length && <p>{t('pair.no_pair')}</p>}
    {visible.map((pair) => <article class="stack" key={pair.part_id + ':' + pair.view}>
      <h3 class="rw-wrap">{kit?.parts.find((part) => part.part_id === pair.part_id)?.label ?? t('capture.object')}</h3>
      <span class="small">{t(`view.${pair.view}`)}</span>
      <div class="rw-pairs">{side(pair.out, 'out')}{side(pair.back, 'back')}</div>
    </article>)}
  </div>;
}

export function PairBoard(view: RentalView) {
  const { rental, kit, observations } = view;
  const { jobs } = useApp();
  const [index, setIndex] = useState(0);
  const [zoom, setZoom] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [source, setSource] = useState<ChipSource>();
  const pairs = pairObservations(rental.id, observations);
  const selected = pairs[Math.min(index, pairs.length - 1)];
  const waiting = jobs.some((job) => job.kind === 'f4_compare_kit' && job.sourceVersion?.startsWith(rental.id + ':') &&
    ['waiting', 'running', 'waiting_quota'].includes(job.status));

  async function compare(kind: 'part' | 'kit') {
    if (busy) return;
    setBusy(true);
    setMessage('');
    setSource(null);
    try {
      await guarded(async () => {
        if (kind === 'kit') {
          const outcome = await queueKitCompare(view);
          if (outcome === 'declined') setMessage('reason.kit_compare_refused');
          return;
        }
        if (!selected?.back) return;
        const back = selected.back;
        const repo = app.repo;
        const result = await comparePartNotes(selected.out?.confirmed.note ?? '', back.confirmed.note);
        if (!result) {
          setMessage('reason.part_compare_refused');
          return;
        }
        if (repo !== app.repo) return;
        await repo.recordComparedMarks(rental.id, result.changes.map(({ quote, kind }) => ({ observationId: back.id, text: quote, kind })));
        const reported = sourceSide(result.answer);
        setSource(reported);
        app.telemetry.log('compare', { kind: 'part', side: reported === 'device' ? 'device' : 'typed' });
      });
    } finally {
      setBusy(false);
    }
  }

  const pairProps = { rentalId: rental.id, observations, kit, index: Math.max(0, Math.min(index, pairs.length - 1)) };
  return <section data-screen="S8" class="stack rw-print">
    <h1 class="title">{t('pair.title')}</h1>
    <div class="row-btns rw-noprint">
      <Button onClick={() => go(rentalRoute(rental.state === 'closed' ? 'packet' : rental.state, rental.id))}>{t('common.back')}</Button>
      <Button onClick={() => setZoom(true)} disabled={!selected}>{t('pair.zoom')}</Button>
      <Button onClick={() => window.print()}>{t('pair.print')}</Button>
    </div>
    <PairRows {...pairProps} />
    <div class="row-btns rw-noprint">
      <Button disabled={index === 0} onClick={() => setIndex(index - 1)}>{t('pair.previous')}</Button>
      <Button disabled={index >= pairs.length - 1} onClick={() => setIndex(index + 1)}>{t('pair.next')}</Button>
    </div>
    {rental.state === 'back' && <div class="stack rw-noprint">
      <div class="row-btns">
        <Button disabled={busy || !selected?.back?.confirmed.note} onClick={() => void compare('part')}>{t('compare.part')}</Button>
        <Button disabled={busy} onClick={() => void compare('kit')}>{t('compare.kit')}</Button>
      </div>
      {waiting && <p class="flush" role="status">{t('ledger.waiting')}</p>}
      {message && <p class="flush" role="status">{t(message)}</p>}
      <SourceChip source={source} />
    </div>}
    <Button class="rw-noprint" kind="main" onClick={() => go(rentalRoute('missing', rental.id))}>{t('missing.title')}</Button>
    {zoom && <Sheet title={t('pair.zoom')} onClose={() => setZoom(false)}>
      <div class="rw-zoom"><PairRows {...pairProps} /></div>
    </Sheet>}
  </section>;
}
