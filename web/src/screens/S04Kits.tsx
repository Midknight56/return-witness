import type { Kit } from '@shared/logic/records';
import { go } from '../app/route';
import { Button, t } from '../ui/parts';

export function Kits({ kits }: { kits: Kit[] }) {
  return <section data-screen="S4" class="stack">
    <h1 class="title">{t('kits.title')}</h1>
    <div class="row-btns">
      <Button onClick={() => go('home')}>{t('common.back')}</Button>
      <Button kind="main" onClick={() => go('kit')}>{t('kits.new')}</Button>
    </div>
    {kits.length ? <ul class="list">{kits.map((kit) => <li key={kit.id}>
      <button class="rowlink" onClick={() => go('kit/' + kit.id)}>
        <strong class="grow rw-wrap">{kit.name}</strong>
      </button>
    </li>)}</ul> : <p>{t('kits.empty')}</p>}
  </section>;
}
