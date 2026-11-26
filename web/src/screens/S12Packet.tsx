import type { ComponentChildren } from 'preact';
import { useState } from 'preact/hooks';
import type { Signed } from '@shared/logic/records';
import { closeGuard } from '@shared/logic/closeGuard';
import { checkF5, skippedLine } from '@shared/logic/packetSlots';
import rules from '@shared/rules/return_rules.json';
import { writePacket } from '../ai/features';
import { sourceSide } from '../ai/jobNote';
import { app, cloudOpen, guarded, toast, useApp } from '../app/core';
import { exportCopy } from '../app/copy';
import { savedText } from '../app/format';
import { go, rentalRoute } from '../app/route';
import { packetFacts, type RentalView } from '../logic/rentalView';
import { BottomAction, Button, Field, SourceChip, t, type ChipSource } from '../ui/parts';
import { ModelMissing } from '../ui/modelCard';
import { Icon, ListCard, ListRow, ScreenHead } from '../ui/frame';
import { PairRows } from './S08Pair';
import { CloseReason, SignaturePicture } from './S11Sign';

type PacketView = RentalView & { shop: string; draft?: unknown; closing?: string; source?: ChipSource; summaryTools?: ComponentChildren; afterOpen?: ComponentChildren };
const slots = (view: PacketView) => ({ SHOP: view.shop, DATE: savedText(view.rental.back_at ?? view.rental.out_at) });
const phases = ['out', 'back'] as const;
const parties = ['staff', 'renter'] as const;

export function PacketPreview(view: PacketView) {
  const { rental, kit, observations, marks, draft, source, summaryTools, afterOpen } = view;
  const facts = packetFacts(view);
  const summary = checkF5(draft, facts, slots(view));
  const unresolved = marks.filter((mark) => mark.status === 'unsure');
  const needsSignatures = !phases.every((phase) => parties.every((party) => rental.signed[`${phase}_${party}`]));
  // Board 04: the kit name, the preview card with Write summary in it, the open items, then the copy steps as rows.
  return <article class="stack rw-wrap">
    <h2 class="rw-name rw-kitname">{kit.name}</h2>
    <div class="card rw-summary-card">
      <h3 class="rw-section">{t('packet.preview')}</h3>
      {/* One paragraph per line of the summary; a missing part's line is in the missing colour (it is also worded). */}
      <div class="rw-summary stack-s">{[summary.body, view.closing].filter(Boolean).join('\n').split('\n').filter((line) => line.trim()).map((line, i) =>
        <p key={i} class={facts.missing.some(({ label }) => line.startsWith(label + ':')) ? 'flush rw-missline' : 'flush'}>{line}</p>)}</div>
      {summary.source === 'model' && <SourceChip source={source} />}
      {draft != null && summary.source === 'builtin' && <p class="flush">{t(`reason.${summary.reason}`)}</p>}
      {summaryTools}
    </div>
    <section class="stack">
      <h3 class="rw-section">{t('packet.unresolved')}</h3>
      {!facts.missing.length && !facts.skipped.length && !unresolved.length && !needsSignatures && <p class="flush">{t('missing.none')}</p>}
      {facts.missing.map(({ part_id, label, missing }) => <div class="card rw-missing rw-openitem" key={part_id}>
        <strong class="rw-name">{label}</strong><span class="rw-miss"><Icon name="error" />{t('missing.line', { n: missing })}</span>
      </div>)}
      {facts.skipped.map((item) => <p class="card rw-wrap flush" key={item.part_id + item.phase}>{skippedLine(item)}</p>)}
      {unresolved.map((mark) => <div class="card" key={mark.id}>
        <strong>{t('mark.status.unsure')}</strong><span>{mark.text}</span>
      </div>)}
      {needsSignatures && <CloseReason reason={closeGuard(rental).reason} />}
      {rental.close_reason && <div class="card"><strong>{t('packet.close_reason')}</strong><span>{rental.close_reason}</span></div>}
    </section>
    {afterOpen}
    {phases.map((phase) => <section class="stack" key={phase}>
      <h3 class="rw-section">{t(`sign.${phase}`)}</h3>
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
    <h3 class="rw-section">{t('pair.title')}</h3>
    <PairRows rentalId={rental.id} observations={observations} revisions={view.revisions} kit={kit} />
  </article>;
}

export function Packet(view: PacketView) {
  const { gate, online } = useApp();
  const deviceReady = gate.kind === 'available';
  const cloudReady = online && cloudOpen();
  const [writing, setWriting] = useState(false);
  const [typing, setTyping] = useState(false);
  const [closing, setClosing] = useState('');
  const [busy, setBusy] = useState(false);
  const [draft, setDraft] = useState<unknown>();
  const [source, setSource] = useState<ChipSource>();
  const [refused, setRefused] = useState<'schema' | 'wording' | null>(null);

  async function write(cloud: boolean) {
    if (busy || (cloud ? !cloudReady : app.state.gate.kind !== 'available')) return;
    setBusy(true);
    setRefused(null);
    try {
      const version = app.repo;
      const result = await guarded(() => writePacket(packetFacts(view), slots(view), cloud, !deviceReady));
      if (version !== app.repo) return;
      const answer = result?.answer;
      if (answer) { setClosing(''); setTyping(false); }
      setDraft(answer?.value);
      setSource(answer ? sourceSide(answer) : null);
      if (deviceReady && app.state.gate.kind === 'available') {
        setRefused(result?.reason ?? (result ? null : 'schema'));
      }
    } finally {
      setBusy(false);
    }
  }

  const summary = checkF5(draft, packetFacts(view), slots(view));

  async function share() {
    const title = t('packet.title');
    const reason = view.rental.close_reason;
    const signatures = t(`reason.${closeGuard(view.rental).reason}`);
    const text = [
      view.kit.name, summary.body, closing.trim(), signatures,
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

  const id = view.rental.id;
  const summaryTools = <div class="stack rw-noprint">
    <ModelMissing busy={busy} onType={() => { setTyping(true); setDraft(undefined); setRefused(null); }}
      onCloud={() => void write(true)} />
    {deviceReady && <Button aria-expanded={writing} onClick={() => setWriting(!writing)}><Icon name="edit_note" />{t('packet.write_summary')}</Button>}
    {deviceReady && writing && <div class="row-btns">
      <Button disabled={busy} onClick={() => void write(false)}><Icon name="mobile" />{t('packet.on_device')}</Button>
      {cloudReady && <Button disabled={busy} onClick={() => void write(true)}><Icon name="cloud" />{t('packet.in_cloud')}</Button>}
    </div>}
    {typing && <Field id="packet-closing" label={t('packet.closing_note')}>
      <textarea id="packet-closing" class="input" value={closing} maxLength={rules.confirmed_note_max.value}
        onInput={(event) => setClosing(event.currentTarget.value)} />
    </Field>}
    {busy && <p role="status" class="flush">{t('common.reading')}</p>}
    {refused && deviceReady && <p role="status" class="flush">{t(`reason.${refused}`)}</p>}
  </div>;
  const copies = <div class="rw-noprint"><ListCard>
    <ListRow lead="compare" name={t('pair.title')} onClick={() => go(rentalRoute('pair', id))} />
    <ListRow lead="save" name={t('packet.save_copy')} onClick={() => void exportCopy().then(() => app.telemetry.log('copy_save'))} />
    <ListRow lead="folder_open" name={t('packet.open_copy')} onClick={() => go('more?sheet=restore')} />
  </ListCard></div>;
  return <section data-screen="S12" class="stack rw-print">
    <ScreenHead title={t('packet.title')} back={() => go('home')} backWord="home" />
    <PacketPreview {...view} draft={draft} closing={closing.trim()} source={source} summaryTools={summaryTools} afterOpen={copies} />
    <BottomAction>
      <Button class="rw-noprint" onClick={() => { app.telemetry.log('packet_export', { format: 'pdf' }); window.print(); }}><Icon name="picture_as_pdf" />{t('packet.pdf')}</Button>
      <Button class="rw-noprint rw-wide" kind="main" onClick={() => void share()}><Icon name="ios_share" />{t('packet.share')}</Button>
    </BottomAction>
  </section>;
}
