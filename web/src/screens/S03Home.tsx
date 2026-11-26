import { useState } from 'preact/hooks';
import { kitForRental } from '@shared/logic/kitVersion';
import type { Rental } from '@shared/logic/records';
import { app, guarded, useApp } from '../app/core';
import { savedText, todayIso } from '../app/format';
import { go, rentalRoute, useRoute } from '../app/route';
import { currentKits } from '../data/rentals';
import type { RentalSnapshot } from '../data/repo';
import { Button, Field, Select, t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';
import { Kits } from './S04Kits';
import { KitEditor } from './S05Kit';
import { keepFormFieldFocus, OutCapture } from './S06Out';
import { BackCapture } from './S07Back';
import { PairBoard } from './S08Pair';
import { Missing } from './S09Missing';
import { Marks } from './S10Marks';
import { Sign } from './S11Sign';
import { Packet } from './S12Packet';
import { History } from './S13History';

export function Home() {
  return <><RentalStyles /><RentalScreen /></>;
}

function RentalStyles() {
  return <style>{`
    .rw-wrap { overflow-wrap: anywhere; }
    .rw-pairs > * { min-width: auto; overflow-wrap: anywhere; }
    .rw-summary { white-space: pre-wrap; overflow-wrap: anywhere; }
    .rw-photo { display: block; max-width: min(100%, var(--bp-wide)); max-height: calc(var(--btn-h) * 6); object-fit: contain; }
    .rw-signature { max-width: min(100%, var(--bp-wide)); height: auto; background: var(--bg); }
    canvas.rw-signature { width: min(100%, var(--bp-wide)); min-height: var(--btn-h); touch-action: none; border: thin solid var(--line); }
    @media (56.25em <= width), print {
      .rw-pairs { grid-template-columns: repeat(2, minmax(0, 1fr)); }
    }
    .rw-zoom .rw-pairs { grid-template-columns: minmax(0, 1fr); }
    .rw-zoom .rw-photo { width: min(100%, var(--bp-wide)); max-height: none; }
    @media print {
      .shell .tabbar, .shell .topbar, .shell .dlbar, .bottom-action, .rw-noprint, .scrim, .toast { display: none !important; }
      .shell .content { padding: unset; }
      .rw-print .card { break-inside: avoid; }
    }
  `}</style>;
}

function RentalScreen() {
  // The shell uses Home as the entry point for its app's routes.
  const route = useRoute();
  const { snap } = useApp();
  if (!('kits' in snap)) return null;
  if (route.name === 'kits') return <Kits kits={currentKits(snap.kits)} />;
  if (route.name === 'kit') return <KitEditor key={route.id} kit={snap.kits.find(({ id }) => id === route.id)} rentals={snap.rentals} />;
  if (route.name === 'history') return <History rentals={snap.rentals} kits={snap.kits} marks={snap.marks} />;
  const rental = snap.rentals.find(({ id }) => id === route.id);
  const kit = rental && kitForRental(snap.kits, rental);
  if (kit && rental) {
    const view = {
      rental, kit, observations: snap.observations.filter((row) => row.rental_id === rental.id),
      marks: snap.marks.filter((row) => row.rental_id === rental.id),
      revisions: snap.revisions.filter((row) => row.rental_id === rental.id),
    };
    switch (route.name) {
      case 'out': return <OutCapture key={rental.id} {...view} />;
      case 'back': {
        const manualSlot = route.q.get('type') ?? undefined;
        return <BackCapture key={rental.id + ':' + (manualSlot ?? '')} {...view} manualSlot={manualSlot} />;
      }
      case 'pair': return <PairBoard key={rental.id} {...view} />;
      case 'missing': return <Missing key={rental.id} {...view} />;
      case 'marks': return <Marks key={rental.id} {...view} />;
      case 'sign': return <Sign key={rental.id + rental.state} {...view} />;
      case 'packet': return <Packet key={rental.id} {...view} shop={snap.settings?.shop_name ?? snap.workspace?.name ?? ''} />;
    }
  }
  return <Desk key={snap.workspace?.id} snap={snap} />;
}

function Desk({ snap }: { snap: RentalSnapshot }) {
  const [adding, setAdding] = useState(false);
  const [busy, setBusy] = useState(false);
  const kits = currentKits(snap.kits);
  const [chosen, setChosen] = useState('');
  const selected = kits.find((kit) => kit.id === chosen) ?? kits[0];
  const [due, setDue] = useState(todayIso);
  const now = new Date().toISOString();
  const groups = [
    { name: 'out', rows: snap.rentals.filter((r) => r.state === 'out' && r.due_at >= now) },
    { name: 'due_back', rows: snap.rentals.filter((r) => r.state === 'back' || r.state === 'out' && r.due_at < now) },
    { name: 'closed', rows: snap.rentals.filter((r) => r.state === 'closed') },
  ];

  async function open() {
    if (!selected || !due || busy) return;
    setBusy(true);
    try {
      const rental = await guarded(() => app.repo.openRental(selected.id, new Date(due + 'T23:59:59').toISOString()));
      if (!rental) return;
      app.telemetry.log('rental_open');
      setAdding(false);
      go(rentalRoute('out', rental.id));
    } finally {
      setBusy(false);
    }
  }

  function rentalRow(rental: Rental) {
    const kit = kitForRental(snap.kits, rental);
    const screen = rental.state === 'closed' ? 'packet' : rental.state;
    return <li key={rental.id}>
      <button class="rowlink" disabled={!kit} onClick={() => go(rentalRoute(screen, rental.id))}>
        <span class="grow stack-s rw-wrap">
          <strong>{kit?.name ?? t('rental.kit')}</strong>
          <span class="small">{t('rental.out_at')} {savedText(rental.out_at)}</span>
          <span class="small">{t('rental.due_at')} {savedText(rental.due_at)}</span>
        </span>
      </button>
    </li>;
  }

  return (
    <section data-screen="S3" class="stack">
      <ScreenHead title={t('home.title')} />
      <section class="stack" aria-labelledby="desk-title">
        <h2 class="title" id="desk-title">{t('desk.title')}</h2>
        {!snap.rentals.length && <p class="flush" role="status">{t('home.empty')}</p>}
        {adding && <form class="card" onSubmit={(event) => { event.preventDefault(); void open(); }}>
          <Field id="rental-kit" label={t('rental.kit')}>
            <Select id="rental-kit" value={selected?.id} onChange={(event) => setChosen(event.currentTarget.value)}>
              {kits.map((kit) => <option key={kit.id} value={kit.id}>{kit.name}</option>)}
            </Select>
          </Field>
          <Field id="rental-due" label={t('rental.due_at')}>
            <input class="input" id="rental-due" type="date" value={due} required onInput={(event) => setDue(event.currentTarget.value)} />
          </Field>
          <div class="row-btns">
            <Button kind="main" type="submit" onPointerDown={keepFormFieldFocus}
              disabled={!selected || !due || busy}>{t('rental.open')}</Button>
            <Button onClick={() => setAdding(false)}>{t('common.cancel')}</Button>
          </div>
        </form>}
        <div class="row-btns">
          {/* One filled button per screen: with the form open, Open rental is the filled one. */}
          <Button kind={adding ? 'second' : 'main'} class="rw-full" onClick={() => kits.length ? setAdding(true) : go('kit')}>{t('desk.new_rental')}</Button>
          <Button onClick={() => go('kits')}>{t('kits.title')}</Button>
          <Button onClick={() => go('history')}>{t('history.title')}</Button>
        </div>
        {groups.map(({ name, rows }) => <section class="card" key={name}>
          <h3>{t(`desk.${name}`)}</h3>
          {rows.length
            ? <ul class="list">{rows.slice().sort((a, b) => b.updated_at.localeCompare(a.updated_at)).map(rentalRow)}</ul>
            : <p class="flush">{t(`desk.${name}_empty`)}</p>}
        </section>)}
      </section>
    </section>
  );
}
