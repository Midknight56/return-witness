import type { ComponentChildren, TargetedPointerEvent } from 'preact';
import { useEffect, useRef, useState } from 'preact/hooks';
import type { MarkKind, Observation, Part, Phase, View } from '@shared/logic/records';
import { countReturn } from '@shared/logic/counts';
import { countedRows, notCountedRow } from '@shared/logic/counts';
import { pairObservations } from '@shared/logic/pair';
import rules from '@shared/rules/return_rules.json';
import aiRules from '@shared/rules/ai_rules.json';
import { readNoteMarks, readPartPicture } from '../ai/features';
import { ReadNotices } from '../ui/ReadNotices';
import { sourceSide } from '../ai/jobNote';
import { app, cloudOpen, guarded, useApp } from '../app/core';
import { go, rentalRoute } from '../app/route';
import { photoFor, preparePhoto } from '../data/photos';
import type { MarkDraft } from '../data/rentals';
import type { RentalView } from '../logic/rentalView';
import { BottomAction, Button, Field, Reading, Seg, Select, SourceChip, t, type ChipSource } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';
import { ReadModelCard } from '../ui/modelCard';

export function keepFormFieldFocus(event: TargetedPointerEvent<HTMLButtonElement>) {
  const form = event.currentTarget.form;
  const field = form?.ownerDocument.activeElement;
  // Losing focus before the tap ends can bring the phone tab bar over the button.
  if (field?.matches('input, textarea, select') && form?.contains(field)) event.preventDefault();
}

export function useEvidenceUrl(key: string | null | undefined, draft?: Blob, signature = false) {
  const store = app.store;
  const [picture, setPicture] = useState<{ key: typeof key; draft?: Blob; url: string }>();
  useEffect(() => {
    let active = true;
    let url: string | undefined;
    void (async () => {
      const blob = draft ?? (key ? await (signature ? store.get<Blob>('blobs', key) : photoFor(store, key)) : undefined);
      if (!blob || !active) return;
      url = URL.createObjectURL(blob);
      setPicture({ key, draft, url });
    })().catch(() => undefined);
    return () => {
      active = false;
      if (url) URL.revokeObjectURL(url);
    };
  }, [store, key, draft, signature]);
  return picture && picture.key === key && picture.draft === draft ? picture.url : undefined;
}

export function EvidencePicture({ id, draft, label, empty }: { id?: string | null; draft?: Blob; label: string; empty?: string }) {
  const url = useEvidenceUrl(id, draft);
  return url ? <img class="rw-photo" src={url} alt={label} />
    : empty ? <p class="flush">{empty}</p> : null;
}

export function OutCapture(props: RentalView) {
  return <Capture {...props} phase="out" />;
}

export function Capture(props: RentalView & { phase: Phase; manualSlot?: string }) {
  const { kit, rental, observations, phase } = props;
  const pairs = pairObservations(rental.id, observations);
  const slots = kit.parts.flatMap((part) => part.views.map((view) => ({ part, view, pair: pairs.find((row) => row.part_id === part.part_id && row.view === view) })));
  const [index, setIndex] = useState(() => {
    const manual = slots.findIndex(({ part, view }) => part.part_id + ':' + view === props.manualSlot);
    if (manual >= 0) return manual;
    const first = slots.findIndex((slot) => !slot.pair?.[phase]);
    return first < 0 ? slots.length : first;
  });
  const [startingReturn, setStartingReturn] = useState(false);
  const id = rental.id;
  const inPhase = rental.state === phase;
  const slot = inPhase ? slots[index] : undefined;
  const phaseTitle = t(phase === 'out' ? 'capture.out_title' : 'capture.back_title');
  const signLabel = t(phase === 'out' ? 'sign.out' : 'sign.back');
  // Once both have signed the checkout, the next step is the return: it takes the one filled button.
  const checkedOut = phase === 'out' && !!rental.signed.out_staff && !!rental.signed.out_renter;

  async function startReturn() {
    if (startingReturn) return;
    setStartingReturn(true);
    try {
      if (await guarded(() => app.repo.startReturn(id))) go(rentalRoute('back', id));
    } finally {
      setStartingReturn(false);
    }
  }

  function advance() {
    if (index + 1 < slots.length) setIndex(index + 1);
    else go(rentalRoute(phase === 'out' ? 'sign' : 'pair', id));
  }

  // Board 01: Home in the header, the part in one foam card, the next steps pinned at the bottom. Sign is the one filled button.
  return <section data-screen={phase === 'out' ? 'S6' : 'S7'} class="stack">
    <ScreenHead title={phaseTitle} back={() => go('home')} backWord="home" />
    {slot && <CaptureSlot key={slot.part.part_id + ':' + slot.view}
      {...props} part={slot.part} view={slot.view} old={slot.pair?.[phase] ?? null} out={slot.pair?.out ?? null}
      advance={advance} startTyping={props.manualSlot === slot.part.part_id + ':' + slot.view}>
      {inPhase && <div class="rw-steps">
        <button type="button" class="rw-link" disabled={index === 0} onClick={() => setIndex(Math.min(index - 1, slots.length - 1))}><Icon name="chevron_left" />{t('pair.previous')}</button>
        <button type="button" class="rw-link" disabled={index >= slots.length - 1} onClick={() => setIndex(index + 1)}>{t('pair.next')}<Icon name="chevron_right" /></button>
      </div>}
    </CaptureSlot>}
    {/* Every part of this check is recorded: say so where the part card was. */}
    {inPhase && !slot && <p class="flush" role="status"><span class="rw-present" data-all-confirmed><Icon name="check" />{t('capture.confirmed')}</span></p>}
    {inPhase && !slot && <div class="rw-steps">
      <button type="button" class="rw-link" disabled={index === 0} onClick={() => setIndex(Math.min(index - 1, slots.length - 1))}><Icon name="chevron_left" />{t('pair.previous')}</button>
    </div>}
    <BottomAction>
      {inPhase && phase === 'out' && <Button kind={checkedOut ? 'main' : undefined} class={checkedOut ? 'rw-wide' : undefined}
        disabled={startingReturn} onClick={() => void startReturn()}>{t('capture.back_title')}</Button>}
      {inPhase && phase === 'back' && <Button onClick={() => go(rentalRoute('pair', id))}><Icon name="compare" />{t('pair.title')}</Button>}
      {inPhase && <Button kind={checkedOut ? undefined : 'main'} class={checkedOut ? undefined : 'rw-wide'}
        onClick={() => go(rentalRoute('sign', id))}><Icon name="draw" />{signLabel}</Button>}
      {!inPhase && <Button kind="main" onClick={() => go(rentalRoute(rental.state === 'closed' ? 'packet' : rental.state, id))}>{t('rental.open')}</Button>}
    </BottomAction>
  </section>;
}

type DraftMark = { text: string; kind: MarkKind; part_id: string; picked: boolean };

function CaptureSlot({ rental, kit, observations, revisions, phase, part, view, old, out, advance, startTyping, children }: RentalView & {
  phase: Phase; part: Part; view: View; old: Observation | null; out: Observation | null; advance: () => void;
  startTyping: boolean; children?: ComponentChildren;
}) {
  // A view that was skipped and not counted opens on its reason, and gives no count to this view or the next.
  const skippedOld = !!old && notCountedRow(old, revisions);
  const counted = skippedOld ? null : old;
  const [mode, setMode] = useState<'type' | 'skip' | 'picture' | null>(startTyping ? 'type' : skippedOld ? 'skip' : old ? 'type' : null);
  const [label, setLabel] = useState(counted?.confirmed.label_text ?? '');
  const [note, setNote] = useState(counted?.confirmed.note ?? '');
  const [mark, setMark] = useState('');
  const [skip, setSkip] = useState(() => skippedOld
    ? revisions.filter((row) => row.target === old.id && row.field === 'skipped').sort((a, b) => a.at.localeCompare(b.at)).at(-1)?.new ?? '' : '');
  const priorCount = countReturn({ ...kit, parts: [part] }, rental, observations, revisions).counts[phase];
  const capturedPart = countedRows(observations, revisions).some((row) => row.phase === phase && row.part_id === part.part_id);
  const initialCount = counted?.confirmed.count ?? (capturedPart ? priorCount : part.qty);
  const [count, setCount] = useState(initialCount);
  const [present, setPresent] = useState(counted?.confirmed.present ?? initialCount > 0);
  const [photo, setPhoto] = useState<Blob>();
  const [proposal, setProposal] = useState<Observation['proposed']>(old?.proposed ?? null);
  const [marks, setMarks] = useState<DraftMark[]>([]);
  const [source, setSource] = useState<ChipSource>();
  const [message, setMessage] = useState('');
  const [notices, setNotices] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const camera = useRef<HTMLInputElement>(null);
  const request = useRef<AbortController>(null);
  const { gate, online } = useApp();
  const deviceReady = gate.kind === 'available';
  const pictureUnavailable = !deviceReady && !(online && cloudOpen());
  useEffect(() => () => request.current?.abort(), []);

  function typeNote() {
    setMode('type');
    setMessage('');
    setNotices([]);
  }

  async function picture(file?: File) {
    if (!file || busy) return;
    setMode('picture');
    setMessage('');
    setNotices([]);
    setBusy(true);
    const controller = new AbortController();
    request.current = controller;
    try {
      const image = await preparePhoto(file);
      if (controller.signal.aborted) return;
      setPhoto(image);
      setProposal(null);
      setMarks([]);
      setSource(null);
      const result = await readPartPicture(image, part.label, true, controller.signal);
      if (controller.signal.aborted) return;
      if (!result) {
        setMessage('reason.picture_refused');
        return;
      }
      setProposal(result.proposal);
      setNotices(result.notices);
      if (result.proposal?.label_text) setLabel(result.proposal.label_text);
      else if (result.blankLabel && label === proposal?.label_text) setLabel('');
      setMarks(result.proposal?.marks.map((item) => ({ ...item, part_id: part.part_id, picked: true })) ?? []);
      if (result.proposal) setSource(sourceSide(result.answer));
    } catch {
      if (!controller.signal.aborted) setMessage('reason.picture_refused');
    } finally {
      if (!controller.signal.aborted) setBusy(false);
    }
  }

  async function getMarks() {
    if (busy || !note.trim()) return;
    setBusy(true);
    setMessage('');
    setNotices([]);
    try {
      const result = await readNoteMarks(note, kit.parts.map((item) => item.label), part.label);
      if (!result || !result.marks.length && !result.notices.length) {
        setMessage('reason.note_refused');
        return;
      }
      setNotices(result.notices);
      setSource(sourceSide(result.answer));
      setMarks(result.marks.map(({ part_label, text, kind, needs_pick }) => {
        const matches = part_label === part.label ? [part] : kit.parts.filter((item) => item.label === part_label);
        const partId = !needs_pick && matches.length === 1 ? matches[0]!.part_id : '';
        return { part_id: partId, text, kind, picked: true };
      }));
    } finally {
      setBusy(false);
    }
  }

  async function save() {
    const skipped = mode === 'skip';
    if (busy || skipped && !skip.trim() || marks.some((item) => item.picked && !item.part_id) && !skipped) return;
    setBusy(true);
    try {
      const drafts: MarkDraft[] = marks.flatMap(({ picked, part_id, text, kind }) => picked ? [{ part_id, text, kind }] : []);
      if (mark.trim()) drafts.push({ part_id: part.part_id, text: mark.trim(), kind: 'other' });
      const confirmed = skipped ? {
        present: priorCount > 0, count: priorCount, note: t('capture.skipped') + ': ' + skip.trim(), label_text: '',
      } : { present, count: present ? count : 0, note: note.trim(), label_text: label.trim() };
      const saved = await guarded(() => app.repo.capture(rental.id, {
        phase, part_id: part.part_id, view, confirmed,
        proposed: skipped ? null : proposal, model: null,
        side: !skipped && proposal && (source === 'device' || source === 'cloud') ? source : 'typed',
        photo_local_id: old?.photo_local_id ?? null,
      }, skipped ? [] : drafts, skipped ? undefined : photo, skipped ? skip.trim() : ''));
      if (!saved) return;
      app.telemetry.log('capture', { phase, source: saved.photo_local_id ? 'photo' : 'typed', outcome: skipped ? 'skipped' : 'confirmed' });
      advance();
    } finally {
      setBusy(false);
    }
  }

  const updateMark = (index: number, update: Partial<DraftMark>) => setMarks((rows) => rows.map((item, i) => i === index ? { ...item, ...update } : item));
  const chips = Array.from({ length: Math.min(part.qty, 5) + 1 }, (_, i) => [String(i), String(i)] as [string, string]);

  return <div class="card raised rw-wrap">
    <div class="rw-cardhead">
      <h2 class="rw-wrap">{part.label}</h2>
      <span class="rw-tag">{t(`view.${view}`)}</span>
    </div>
    {old && <span class="small">{t('capture.confirmed')}</span>}
    <div class={phase === 'back' ? 'rw-pairs' : 'stack'}>
      {phase === 'back' && <div class="stack">
        <strong>{t('capture.out_picture')}</strong>
        <EvidencePicture id={out?.photo_local_id} label={t('capture.out_picture')} empty={t('capture.no_out_picture')} />
      </div>}
      <div class="stack">
        <EvidencePicture id={old?.photo_local_id} draft={photo} label={t('capture.camera')} />
        <div class="row-btns">
          <Button disabled={busy} onClick={() => camera.current?.click()}><Icon name="photo_camera" />{t('capture.camera')}</Button>
          <Button disabled={busy} aria-pressed={mode === 'type'} onClick={() => setMode('type')}><Icon name="keyboard" />{t('capture.type')}</Button>
          <button type="button" class="rw-link under" disabled={busy} aria-pressed={mode === 'skip'} onClick={() => setMode('skip')}>{t('capture.skip')}</button>
        </div>
        <input ref={camera} type="file" accept="image/*" capture="environment" hidden
          onChange={(event) => { const input = event.currentTarget; void picture(input.files?.[0]); input.value = ''; }} />
      </div>
    </div>
    {busy && <Reading />}
    {pictureUnavailable && <ReadModelCard busy={busy} onType={typeNote} />}
    {message && !(message === 'reason.picture_refused' ? pictureUnavailable : !deviceReady) &&
      <p class="flush" role="status">{t(message)}</p>}
    <ReadNotices notices={notices} />
    {mode && <form class="stack" onSubmit={(event) => { event.preventDefault(); void save(); }}>
      {mode === 'skip' ? <Field id="capture-skip" label={t('capture.skip_reason')}>
        <textarea class="input" id="capture-skip" required value={skip}
          maxLength={rules.confirmed_note_max.value - t('capture.skipped').length - 2} onInput={(event) => setSkip(event.currentTarget.value)} />
      </Field> : <>
        {proposal ? <>
          <p class="flush rw-hint"><Icon name="info" /><span>{t('capture.proposal_waiting')}</span></p>
          <div class="rw-kv">
            <span class="stack-s"><span class="rw-kv-label">{t('capture.object')}</span> <span class="rw-name">{proposal.object}</span></span>
            <SourceChip source={source} />
          </div>
        </> : <>
          <p class="flush rw-hint"><Icon name="info" /><span>{t('capture.typed_path')}</span></p>
          <SourceChip source={source} />
        </>}
        <Field id="capture-label" label={t('capture.label_text')}>
          <input class="input" id="capture-label" maxLength={rules.confirmed_label_max.value} value={label} onInput={(event) => setLabel(event.currentTarget.value)} />
        </Field>
        <Field id="capture-note" label={t('capture.note')}>
          <textarea class="input" id="capture-note" maxLength={rules.confirmed_note_max.value} value={note}
            onInput={(event) => { setNote(event.currentTarget.value); setNotices([]); if (!proposal) setMarks([]); }} />
        </Field>
        <Button disabled={busy || !note.trim()} onClick={() => void getMarks()}>{t('up.feature_f2_note_marks')}</Button>
        {!pictureUnavailable && !deviceReady && note.trim() && <ReadModelCard busy={busy} onType={typeNote} />}
        {marks.map((item, i) => <div class="stack" key={i}>
          <label class="check rw-wrap">
            <input type="checkbox" checked={item.picked} onChange={(event) => updateMark(i, { picked: event.currentTarget.checked })} />
            {t(`mark.kind.${item.kind}`)} {item.text}
          </label>
          {item.picked && !item.part_id && <Field id={'mark-part-' + i} label={t('reason.needs_pick')}>
            <Select id={'mark-part-' + i} required value={item.part_id} onChange={(event) => updateMark(i, { part_id: event.currentTarget.value })}>
              <option value="">{t('rental.kit')}</option>
              {kit.parts.map((row) => <option key={row.part_id} value={row.part_id}>{row.label}</option>)}
            </Select>
          </Field>}
        </div>)}
        <Field id="capture-mark" label={t('capture.marks')}>
          <input class="input" id="capture-mark" value={mark} maxLength={aiRules.mark_text_max_length.value} onInput={(event) => setMark(event.currentTarget.value)} />
        </Field>
        <Seg label={t('capture.object')} options={[[true.toString(), t('capture.present')], [false.toString(), t('capture.absent')]]}
          value={String(present)} onChange={(value) => { setPresent(value === 'true'); if (value === 'true' && !count) setCount(part.qty || 1); }} />
        {present && <div class="stack">
          <Seg label={t('capture.count')} options={chips} value={String(count)} onChange={(value) => { setCount(Number(value)); setPresent(Number(value) > 0); }} />
          {part.qty > 5 && <Field id="capture-count" label={t('capture.count')}>
            <input class="input" type="number" id="capture-count" min={rules.confirmed_count_min.value} max={rules.confirmed_count_max.value}
              required value={count} onInput={(event) => setCount(event.currentTarget.valueAsNumber)} />
          </Field>}
        </div>}
      </>}
      <Button type="submit" onPointerDown={keepFormFieldFocus}
        disabled={busy || mode === 'skip' && !skip.trim()}><Icon name="check" />{t('capture.confirm')}</Button>
    </form>}
    {children}
  </div>;
}
