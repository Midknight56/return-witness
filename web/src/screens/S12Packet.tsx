import { useState } from 'preact/hooks';
import type { Signed } from '@shared/logic/records';
import { closeGuard } from '@shared/logic/closeGuard';
import { checkF5 } from '@shared/logic/packetSlots';
import { writePacket } from '../ai/features';
import { sourceSide } from '../ai/jobNote';
import { app, guarded, toast } from '../app/core';
import { exportCopy } from '../app/copy';
import { savedText } from '../app/format';
import { go, rentalRoute } from '../app/route';
import { packetFacts, type RentalView } from '../logic/rentalView';
import { Button, SourceChip, t, type ChipSource } from '../ui/parts';
import { PairRows } from './S08Pair';
import { CloseReason, SignaturePicture } from './S11Sign';

type PacketView = RentalView & { shop: string; draft?: unknown; source?: ChipSource };
const slots = (view: PacketView) => ({ SHOP: view.shop, DATE: savedText(view.rental.back_at ?? view.rental.out_at) });
const phases = ['out', 'back'] as const;
const parties = ['staff', 'renter'] as const;

export function PacketPreview(view: PacketView) {
  const { rental, kit, observations, marks, draft, source } = view;
  const facts = packetFacts(view);
  const summary = checkF5(draft, facts, slots(view));
  const unresolved = marks.filter((mark) => mark.status === 'unsure');
  const needsSignatures = !phases.every((phase) => parties.every((party) => rental.signed[`${phase}_${party}`]));
  return <article class="stack rw-wrap">
    <h2>{t('packet.preview')}</h2>
    <h3>{kit.name}</h3>
    <div class="card">
      <p class="flush rw-summary">{summary.body}</p>
      {summary.source === 'model' && <SourceChip source={source} />}
      {draft != null && summary.source === 'builtin' && <p class="flush">{t(`reason.${summary.reason}`)}</p>}
    </div>
    <section class="stack">
      <h3>{t('packet.unresolved')}</h3>
      {!facts.missing.length && !unresolved.length && !needsSignatures && <p class="flush">{t('missing.none')}</p>}
      {facts.missing.map(({ part_id, label, missing }) => <div class="card rw-missing" key={part_id}>
        <strong>{label}</strong><span class="err">{t('missing.line', { n: missing })}</span>
      </div>)}
      {unresolved.map((mark) => <div class="card" key={mark.id}>
        <strong>{t('mark.status.unsure')}</strong><span>{mark.text}</span>
      </div>)}
      {needsSignatures && <CloseReason reason={closeGuard(rental).reason} />}
      {rental.close_reason && <div class="card"><strong>{t('packet.close_reason')}</strong><span>{rental.close_reason}</span></div>}
    </section>
    {phases.map((phase) => <section class="stack" key={phase}>
      <h3>{t(`sign.${phase}`)}</h3>
      <div class="rw-pairs">
        {parties.map((party) => {
          const key: keyof Signed = `${phase}_${party}`;
          const label = t(`sign.${party}`);
          const signed = rental.signed[key];
          return <div class="card" key={party}>
            <strong>{label}</strong>
            {signed ? <>
              <time dateTime={signed}>{new Date(signed).toLocaleString()}</time>
              <SignaturePicture rentalId={rental.id} slot={key} label={label} />
            </> : <span>{t('sign.not_signed')}</span>}
          </div>;
        })}
      </div>
    </section>)}
    <h3>{t('pair.title')}</h3>
    <PairRows rentalId={rental.id} observations={observations} kit={kit} />
  </article>;
}

export function Packet(view: PacketView) {
  const [writing, setWriting] = useState(false);
  const [busy, setBusy] = useState(false);
  const [draft, setDraft] = useState<unknown>();
  const [source, setSource] = useState<ChipSource>();
  const [refused, setRefused] = useState(false);

  async function write(cloud: boolean) {
    if (busy) return;
    setBusy(true);
    setRefused(false);
    try {
      const version = app.repo;
      const answer = await guarded(() => writePacket(packetFacts(view), slots(view), cloud));
      if (version !== app.repo) return;
      setDraft(answer?.value);
      setSource(answer ? sourceSide(answer) : null);
      setRefused(!answer);
    } finally {
      setBusy(false);
    }
  }

  async function share() {
    const title = t('packet.title');
    const facts = packetFacts(view);
    const basic = checkF5(undefined, facts, slots(view)).body;
    const summary = checkF5(draft, facts, slots(view));
    const reason = view.rental.close_reason;
    const signatures = t(`reason.${closeGuard(view.rental).reason}`);
    const text = [
      view.kit.name, summary.source === 'model' ? summary.body : null, basic, signatures,
      reason ? t('packet.close_reason') + ': ' + reason : null,
    ].filter(Boolean).join('\n\n');
    try {
      if (navigator.share) await navigator.share({ title, text });
      else {
        await navigator.clipboard.writeText(text);
        toast(t('ledger.copied'));
      }
    } catch (error) {
      if (!(error instanceof DOMException && error.name === 'AbortError')) toast(t('err.save'));
    }
  }

  return <section data-screen="S12" class="stack rw-print">
    <h1 class="title">{t('packet.title')}</h1>
    <div class="row-btns rw-noprint">
      <Button onClick={() => go('home')}>{t('home.title')}</Button>
      <Button onClick={() => go(rentalRoute('pair', view.rental.id))}>{t('pair.title')}</Button>
      <Button onClick={() => { app.telemetry.log('packet_export', { format: 'pdf' }); window.print(); }}>{t('packet.pdf')}</Button>
      <Button onClick={() => void share()}>{t('packet.share')}</Button>
      <Button onClick={() => void exportCopy().then(() => app.telemetry.log('copy_save'))}>{t('packet.save_copy')}</Button>
      <Button onClick={() => go('more?sheet=restore')}>{t('packet.open_copy')}</Button>
    </div>
    <div class="stack rw-noprint">
      <Button aria-expanded={writing} onClick={() => setWriting(!writing)}>{t('packet.write_summary')}</Button>
      {writing && <div class="row-btns">
        <Button disabled={busy} onClick={() => void write(false)}>{t('packet.on_device')}</Button>
        <Button disabled={busy} onClick={() => void write(true)}>{t('packet.in_cloud')}</Button>
      </div>}
      {busy && <p role="status" class="flush">{t('common.reading')}</p>}
      {refused && <p role="status" class="flush">{t('reason.schema')}</p>}
    </div>
    <PacketPreview {...view} draft={draft} source={source} />
  </section>;
}
