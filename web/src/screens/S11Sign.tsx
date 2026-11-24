import { useRef, useState } from 'preact/hooks';
import { closeGuard } from '@shared/logic/closeGuard';
import type { Phase, Rental, Signed } from '@shared/logic/records';
import rules from '@shared/rules/return_rules.json';
import { app, guarded } from '../app/core';
import { go, rentalRoute } from '../app/route';
import { signatureKey } from '../data/photos';
import type { RentalView } from '../logic/rentalView';
import { BottomAction, Button, Field, t } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';
import { keepFormFieldFocus, useEvidenceUrl } from './S06Out';

type Reason = ReturnType<typeof closeGuard>['reason'];
type Party = 'staff' | 'renter';
const parties: Party[] = ['staff', 'renter'];
const drawingWidth = 540;
const drawingHeight = 180;

export function CloseReason({ reason }: { reason: Reason }) {
  return <p role="status">{t(`reason.${reason}`)}</p>;
}

export function SignaturePicture({ rentalId, slot, label, draft }: {
  rentalId: string; slot: keyof Signed; label: string; draft?: Blob;
}) {
  const url = useEvidenceUrl(signatureKey(rentalId, slot), draft, true);
  return url ? <img class="rw-signature" src={url} alt={label} /> : null;
}

function Signature({ rental, phase, party }: { rental: Rental; phase: Phase; party: Party }) {
  const label = t(`sign.${party}`);
  const slot = `${phase}_${party}` as const;
  const [drawing, setDrawing] = useState(false);
  const [marked, setMarked] = useState(false);
  const [busy, setBusy] = useState(false);
  const [saved, setSaved] = useState<Blob>();
  const canvas = useRef<HTMLCanvasElement>(null);
  const pointer = useRef<number | null>(null);
  const keyboard = useRef({ x: 32, y: 64, draw: false });
  const pen = useRef({ x: 0, y: 0 });

  function stroke(x: number, y: number) {
    const surface = canvas.current;
    const ink = surface?.getContext('2d');
    if (!surface || !ink) return;
    ink.strokeStyle = getComputedStyle(surface).color;
    ink.lineWidth = 3;
    ink.lineCap = 'round';
    ink.beginPath();
    ink.moveTo(pen.current.x, pen.current.y);
    ink.lineTo(x, y);
    ink.stroke();
    pen.current = { x, y };
    setMarked(true);
  }

  function coords(e: PointerEvent) {
    const surface = canvas.current!;
    const rect = surface.getBoundingClientRect();
    return { x: (e.clientX - rect.left) * surface.width / rect.width, y: (e.clientY - rect.top) * surface.height / rect.height };
  }

  function clear() {
    const surface = canvas.current;
    if (surface) surface.getContext('2d')?.clearRect(0, 0, surface.width, surface.height);
    keyboard.current = { x: 32, y: 64, draw: false };
    setMarked(false);
  }

  async function finish() {
    if (!marked || busy || !canvas.current) return;
    const surface = canvas.current;
    const repo = app.repo;
    setBusy(true);
    try {
      const ok = await guarded(async () => {
        const drawing = await new Promise<Blob | null>((resolve) => surface.toBlob(resolve, 'image/png'));
        if (!drawing || repo !== app.repo) return false;
        await repo.signRental(rental.id, slot, drawing);
        setSaved(drawing);
        app.telemetry.log('sign');
        return true;
      });
      if (ok) setDrawing(false);
    } finally {
      setBusy(false);
    }
  }

  return <div class="card" role="group" aria-label={label}>
    <h3>{label}</h3>
    {drawing ? <>
      <canvas class="rw-signature" ref={canvas} width={drawingWidth} height={drawingHeight}
        tabIndex={0} role="img" aria-label={t('sign.draw')}
        onPointerDown={(e) => {
          if (pointer.current !== null) return;
          pointer.current = e.pointerId;
          e.currentTarget.setPointerCapture(e.pointerId);
          pen.current = coords(e);
        }}
        onPointerMove={(e) => { if (pointer.current === e.pointerId) { const { x, y } = coords(e); stroke(x, y); } }}
        onPointerUp={(e) => { if (pointer.current === e.pointerId) pointer.current = null; }}
        onPointerCancel={(e) => { if (pointer.current === e.pointerId) pointer.current = null; }}
        onLostPointerCapture={() => { pointer.current = null; }}
        onKeyDown={(event) => {
          const cursor = keyboard.current;
          if (event.key === ' ') {
            event.preventDefault();
            cursor.draw = !cursor.draw;
            pen.current = { x: cursor.x, y: cursor.y };
            return;
          }
          if (!['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown'].includes(event.key)) return;
          event.preventDefault();
          cursor.x = Math.max(0, Math.min(event.currentTarget.width, cursor.x + (event.key === 'ArrowRight' ? 8 : event.key === 'ArrowLeft' ? -8 : 0)));
          cursor.y = Math.max(0, Math.min(event.currentTarget.height, cursor.y + (event.key === 'ArrowDown' ? 8 : event.key === 'ArrowUp' ? -8 : 0)));
          if (cursor.draw) stroke(cursor.x, cursor.y);
        }}
      />
      <div class="row-btns">
        <Button disabled={busy} onClick={clear}>{t('sign.clear')}</Button>
        <Button disabled={busy || !marked} onClick={() => void finish()}><Icon name="check" />{t('sign.done')}</Button>
      </div>
    </> : <>
      {rental.signed[slot] ? <SignaturePicture rentalId={rental.id} slot={slot} label={label} draft={saved} />
        : <p class="flush">{t('sign.not_signed')}</p>}
      <Button onClick={() => { setMarked(false); keyboard.current = { x: 32, y: 64, draw: false }; setDrawing(true); }}>{t('sign.draw')}</Button>
    </>}
  </div>;
}

export function Sign({ rental }: RentalView) {
  const [reason, setReason] = useState('');
  const [result, setResult] = useState<Reason>();
  const [busy, setBusy] = useState(false);
  const id = rental.id;
  const phase = rental.state;

  async function close() {
    if (busy) return;
    setBusy(true);
    try {
      const outcome = await guarded(() => app.repo.closeRental(id, reason));
      if (!outcome) return;
      setResult(outcome.reason);
      if (outcome.ok) {
        app.telemetry.log('close', { outcome: outcome.reason === 'signed' ? 'signed' : 'reason' });
        go(rentalRoute('packet', id));
      }
    } finally {
      setBusy(false);
    }
  }

  if (phase === 'closed') return <section data-screen="S11" class="stack">
    <ScreenHead title={t('sign.title')} />
    <Button onClick={() => go(rentalRoute('packet', id))}>{t('packet.title')}</Button>
  </section>;

  const signed = parties.map((party) => rental.signed[`${phase}_${party}`]);
  const signatureStatus = signed.every(Boolean) ? 'sign.both_signed' : signed.some(Boolean) ? 'sign.one_signed' : 'sign.not_signed';
  return <section data-screen="S11" class="stack">
    <ScreenHead title={t('sign.title')} back={() => go(rentalRoute(phase === 'out' ? 'out' : 'marks', id))} />
    <h2>{t(phase === 'out' ? 'sign.out' : 'sign.back')}</h2>
    <p class="flush" role="status">{t(signatureStatus)}</p>
    {parties.map((party) => <Signature key={party} rental={rental} party={party} phase={phase} />)}
    {phase === 'out' ? <BottomAction><Button kind="main" onClick={() => go(rentalRoute('out', id))}>{t('sign.done')}</Button></BottomAction> :
      <form class="stack" id="rw-close" onSubmit={(event) => { event.preventDefault(); void close(); }}>
        {!closeGuard(rental).ok && <Field id="close-reason" label={t('rental.close_reason')}>
          <textarea class="input" id="close-reason" value={reason} maxLength={rules.close_reason_max.value}
            onInput={(event) => setReason(event.currentTarget.value)} />
        </Field>}
        {result && <CloseReason reason={result} />}
        <BottomAction>
          <Button kind="main" type="submit" disabled={busy} onPointerDown={keepFormFieldFocus}>{t('rental.close')}</Button>
        </BottomAction>
      </form>}
  </section>;
}
