import { useState } from 'preact/hooks';
import type { Kit, Part, Rental, View } from '@shared/logic/records';
import { kitForRental } from '@shared/logic/kitVersion';
import enums from '@shared/schemas/domain_enums.json';
import rules from '@shared/rules/return_rules.json';
import { app, guarded } from '../app/core';
import { go } from '../app/route';
import { BottomAction, Button, Field, t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';
import { keepFormFieldFocus } from './S06Out';

const views = enums.$defs.view.enum as View[];
const { label, asset_tag: tag } = enums.$defs.part.properties;
const newPart = (): Part => ({ part_id: crypto.randomUUID(), label: '', qty: 1, asset_tag: null, views: ['front'] });

export function KitEditor({ kit, rentals }: { kit?: Kit; rentals: Rental[] }) {
  const [name, setName] = useState(kit?.name ?? '');
  const [parts, setParts] = useState(() => kit?.parts ?? [newPart()]);
  const [busy, setBusy] = useState(false);
  const inUse = kit && rentals.some((rental) => rental.state !== 'closed' && kitForRental([kit], rental));
  const update = (id: string, changes: Partial<Part>) => setParts((rows) => rows.map((row) => row.part_id === id ? { ...row, ...changes } : row));

  async function save() {
    if (busy || !name.trim() || parts.some((part) => !part.label.trim())) return;
    setBusy(true);
    try {
      const fields = { name: name.trim(), parts: parts.map((part) => ({ ...part, label: part.label.trim(), asset_tag: part.asset_tag?.trim() || null })) };
      if (!await guarded(() => app.repo.saveKit(fields, kit?.id))) return;
      app.telemetry.log('kit_save');
      go('kits');
    } finally {
      setBusy(false);
    }
  }

  return <section data-screen="S5" class="stack">
    <ScreenHead title={t(kit ? 'kit.edit_title' : 'kit.new_title')} />
    {inUse && <p>{t('kit.in_use')}</p>}
    <form class="stack" onSubmit={(event) => { event.preventDefault(); void save(); }}>
      <Field id="kit-name" label={t('kit.name')}>
        <input id="kit-name" class="input" value={name} required maxLength={rules.kit_name_max.value} onInput={(event) => setName(event.currentTarget.value)} />
      </Field>
      <h2>{t('kit.parts')}</h2>
      {parts.map((part) => {
        const id = part.part_id;
        return <div class="card raised" key={id}>
          <Field id={id + '-label'} label={t('kit.part_label')}>
            <input id={id + '-label'} class="input" value={part.label} required maxLength={label.maxLength} onInput={(event) => update(id, { label: event.currentTarget.value })} />
          </Field>
          <Field id={id + '-quantity'} label={t('kit.quantity')}>
            <input id={id + '-quantity'} class="input" type="number" value={part.qty} required min={rules.part_qty_min.value} max={rules.part_qty_max.value}
              onInput={(event) => update(id, { qty: event.currentTarget.valueAsNumber })} />
          </Field>
          <Field id={id + '-tag'} label={t('kit.asset_tag')}>
            <input id={id + '-tag'} class="input" value={part.asset_tag ?? ''} maxLength={tag.anyOf[0]!.maxLength} onInput={(event) => update(id, { asset_tag: event.currentTarget.value })} />
          </Field>
          <div class="stack" role="group" aria-label={t('kit.views')}>
            <strong>{t('kit.views')}</strong>
            <div class="seg">
              {views.map((view) => <Button key={view} aria-pressed={part.views.includes(view)}
                disabled={part.views.length === 1 && part.views.includes(view)}
                onClick={() => update(id, { views: part.views.includes(view) ? part.views.filter((chosen) => chosen !== view) : [...part.views, view] })}>
                {t(`view.${view}`)}
              </Button>)}
            </div>
          </div>
          <Button disabled={parts.length <= rules.part_count_min.value} onClick={() => setParts((rows) => rows.filter((row) => row.part_id !== id))}>
            {t('kit.remove_part')}
          </Button>
        </div>;
      })}
      <div class="row-btns">
        <Button disabled={parts.length >= rules.part_count_max.value} onClick={() => setParts((rows) => [...rows, newPart()])}>{t('kit.add_part')}</Button>
      </div>
      <BottomAction>
        <Button kind="main" type="submit" disabled={busy} onPointerDown={keepFormFieldFocus}>{t('kit.save')}</Button>
        <Button onClick={() => go('kits')}>{t('common.cancel')}</Button>
      </BottomAction>
    </form>
  </section>;
}
