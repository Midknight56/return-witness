import { useState } from 'preact/hooks';
import type { Kit, Mark, Rental } from '@shared/logic/records';
import { kitForRental } from '@shared/logic/kitVersion';
import { savedText } from '../app/format';
import { go, rentalRoute } from '../app/route';
import { Button, Field, t } from '../ui/parts';

export function History({ rentals, kits, marks }: { rentals: Rental[]; kits: Kit[]; marks: Mark[] }) {
  const [search, setSearch] = useState('');
  const closed = rentals.filter((rental) => rental.state === 'closed').sort((a, b) => b.updated_at.localeCompare(a.updated_at));
  const tag = search.trim().toLocaleLowerCase();
  const matches = tag ? rentals.flatMap((rental) => {
    const kit = kitForRental(kits, rental);
    if (!kit) return [];
    const parts = kit.parts.filter(({ asset_tag }) => asset_tag?.toLocaleLowerCase() === tag);
    return marks.flatMap((mark) => {
      const part = parts.find((item) => item.part_id === mark.part_id);
      return mark.rental_id === rental.id && part ? [{ mark, label: part.label, rental }] : [];
    });
  }).sort((a, b) => a.mark.created_at.localeCompare(b.mark.created_at)) : [];

  return <section data-screen="S13" class="stack">
    <h1 class="title">{t('history.title')}</h1>
    <Button onClick={() => go('home')}>{t('common.back')}</Button>
    <Field id="history-tag" label={t('history.search')}>
      <input id="history-tag" type="search" class="input" value={search} onInput={(event) => setSearch(event.currentTarget.value)} />
    </Field>
    {tag ? <section class="stack">
      <h2>{t('history.marks')}</h2>
      {matches.length ? <ul class="list">{matches.map(({ mark, label, rental }) => <li class="card rw-wrap" key={mark.id}>
        <strong>{label}</strong>
        <time dateTime={mark.created_at}>{savedText(mark.created_at)}</time>
        <span>{t(`mark.status.${mark.status}`)}</span>
        <span>{mark.text}</span>
        {rental.state === 'closed' && <Button onClick={() => go(rentalRoute('packet', rental.id))}>{t('packet.title')}</Button>}
      </li>)}</ul> : <p>{t('history.no_matches')}</p>}
    </section> : <section class="stack">
      <h2>{t('history.closed')}</h2>
      {closed.length ? <ul class="list">{closed.map((rental) => {
        const kit = kitForRental(kits, rental);
        return <li key={rental.id}>
          <button class="rowlink" disabled={!kit} onClick={() => go(rentalRoute('packet', rental.id))}>
            <span class="grow stack-s rw-wrap">
              <strong>{kit?.name ?? t('rental.kit')}</strong>
              <span>{t('rental.back_at')} {savedText(rental.back_at ?? rental.updated_at)}</span>
            </span>
          </button>
        </li>;
      })}</ul> : <p>{t('history.empty')}</p>}
    </section>}
  </section>;
}
