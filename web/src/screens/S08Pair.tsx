import type { ComponentChildren } from 'preact';
import { useState } from 'preact/hooks';
import { countedRows, notCountedRow } from '@shared/logic/counts';
import { pairObservations } from '@shared/logic/pair';
import type { Kit, Observation, Revision } from '@shared/logic/records';
import { comparePartNotes } from '../ai/features';
import { queueKitCompare } from '../ai/jobs';
import { sourceSide } from '../ai/jobNote';
import { app, guarded, useApp } from '../app/core';
import { go, rentalRoute } from '../app/route';
import type { RentalView } from '../logic/rentalView';
import { BottomAction, Button, Sheet, SourceChip, t, type ChipSource } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';
import { EvidencePicture } from './S06Out';
import { hasCloudUser, waitMessageKey } from '../ui/waitMessage';
import { ReadModelCard } from '../ui/modelCard';
import { ReadNotices } from '../ui/ReadNotices';

// Board 02: Out and Back are two slots cut into the foam, side by side; they stack when there is no room.
function side(row: Observation | null, phase: 'out' | 'back', revisions: readonly Revision[]) {
  return <div class="card rw-slot">
    <h3>{t(`pair.${phase}`)}</h3>
    {row ? <>
      <EvidencePicture id={row.photo_local_id} label={t(`pair.${phase}`)} />
      {row.confirmed.label_text && <strong>{row.confirmed.label_text}</strong>}
      {row.confirmed.note && <p class="flush rw-note"><Icon name="flag" /><span>{row.confirmed.note}</span></p>}
      {notCountedRow(row, revisions) ? <span class="rw-tag">{t('capture.skipped')}</span> : row.confirmed.present
        ? <span class="rw-present"><Icon name="check" />{t('capture.present')} {row.confirmed.count}</span>
        : <span class="rw-absent"><Icon name="error" />{t('capture.absent')} {row.confirmed.count}</span>}
    </> : <p class="flush">{t(`pair.no_${phase}`)}</p>}
  </div>;
}

export function PairRows({ rentalId, observations, revisions = [], kit, index, children }: {
  rentalId: string; observations: readonly Observation[]; revisions?: readonly Revision[]; kit?: Kit; index?: number; children?: ComponentChildren;
}) {
  const pairs = pairObservations(rentalId, observations, kit);
  const visible = index === undefined ? pairs : pairs.slice(index, index + 1);
  return <div class="stack">
    {!visible.length && <p>{t('pair.no_pair')}</p>}
    {visible.map((pair) => <article class="card stack" key={pair.part_id + ':' + pair.view}>
      <div class="rw-cardhead">
        <h3 class="rw-wrap">{kit?.parts.find((part) => part.part_id === pair.part_id)?.label ?? t('capture.object')}</h3>
        <span class="rw-tag">{t(`view.${pair.view}`)}</span>
      </div>
      <div class="rw-pairs">{side(pair.out, 'out', revisions)}{side(pair.back, 'back', revisions)}</div>
      {children}
    </article>)}
  </div>;
}

export function PairBoard(view: RentalView) {
  const { rental, kit, observations } = view;
  const { jobs, online } = useApp();
  const [index, setIndex] = useState(0);
  const [zoom, setZoom] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [notices, setNotices] = useState<string[]>([]);
  const [source, setSource] = useState<ChipSource>();
  const pairs = pairObservations(rental.id, observations, kit);
  const selected = pairs[Math.min(index, pairs.length - 1)];
  const pending = jobs.find((job) => job.kind === 'f4_compare_kit' && job.sourceVersion?.startsWith(rental.id + ':') &&
    ['waiting', 'running', 'waiting_quota'].includes(job.status));
  const wait = pending?.status === 'waiting' ? waitMessageKey(online, hasCloudUser(), pending.lastError) : undefined;

  async function compare(kind: 'part' | 'kit') {
    if (busy) return;
    setBusy(true);
    setMessage('');
    setNotices([]);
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
        // A skipped view's note is why it was skipped, not a note about the part.
        const out = selected.out && countedRows([selected.out], view.revisions)[0];
        const result = await comparePartNotes(out?.confirmed.note ?? '', back.confirmed.note);
        if (!result) {
          setMessage('reason.part_compare_refused');
          return;
        }
        if (repo !== app.repo) return;
        setNotices(result.notices);
        await repo.recordComparedMarks(rental.id, result.changes.map(({ quote, kind }) => ({ observationId: back.id, text: quote, kind })));
        const reported = sourceSide(result.answer);
        setSource(reported);
        app.telemetry.log('compare', { kind: 'part', side: reported === 'device' ? 'device' : 'typed' });
      });
    } finally {
      setBusy(false);
    }
  }

  const pairProps = { rentalId: rental.id, observations, revisions: view.revisions, kit, index: Math.max(0, Math.min(index, pairs.length - 1)) };
  const comparable = !!selected?.back?.confirmed.note && !notCountedRow(selected.back, view.revisions);
  return <section data-screen="S8" class="stack rw-print">
    <div class="rw-titlerow">
      <ScreenHead title={t('pair.title')} back={() => go(rentalRoute(rental.state === 'closed' ? 'packet' : rental.state, rental.id))} />
      <div class="row-btns tight rw-noprint">
        <Button class="rw-tool" onClick={() => setZoom(true)} disabled={!selected}><Icon name="zoom_in" />{t('pair.zoom')}</Button>
        <Button class="rw-tool" onClick={() => window.print()}><Icon name="print" />{t('pair.print')}</Button>
      </div>
    </div>
    <PairRows {...pairProps}>
      <div class="rw-steps rw-noprint">
        <button type="button" class="rw-link" disabled={index === 0} onClick={() => { setIndex(index - 1); setNotices([]); }}><Icon name="chevron_left" />{t('pair.previous')}</button>
        <button type="button" class="rw-link" disabled={index >= pairs.length - 1} onClick={() => { setIndex(index + 1); setNotices([]); }}>{t('pair.next')}<Icon name="chevron_right" /></button>
      </div>
    </PairRows>
    {rental.state === 'back' && <div class="stack rw-noprint">
      <div class="row-btns">
        <Button disabled={busy || !comparable} onClick={() => void compare('part')}>{t('compare.part')}</Button>
        <Button disabled={busy} onClick={() => void compare('kit')}>{t('compare.kit')}</Button>
      </div>
      <ReadModelCard busy={busy} onType={() => {
        const slot = selected ? '?type=' + encodeURIComponent(selected.part_id + ':' + selected.view) : '';
        go(rentalRoute('back', rental.id) + slot);
      }} />
      {pending && <p class="flush" role="status">{t(wait ?? 'ledger.waiting')}</p>}
      {message && <CompareMessage message={message} />}
      <ReadNotices notices={notices} />
      <SourceChip source={source} />
    </div>}
    <BottomAction>
      <Button class="rw-noprint" kind="main" onClick={() => go(rentalRoute('missing', rental.id))}>{t('missing.title')}<Icon name="arrow_forward" /></Button>
    </BottomAction>
    {zoom && <Sheet title={t('pair.zoom')} onClose={() => setZoom(false)}>
      <div class="rw-zoom"><PairRows {...pairProps} /></div>
    </Sheet>}
  </section>;
}

function CompareMessage({ message }: { message: string }) {
  const { gate } = useApp();
  if (message === 'reason.part_compare_refused' && gate.kind !== 'available') return null;
  return <p class="flush" role="status">{t(message)}</p>;
}
