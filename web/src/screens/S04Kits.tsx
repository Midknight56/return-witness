import type { Kit } from '@shared/logic/records';
import { go } from '../app/route';
import { Button, t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';

export function Kits({ kits }: { kits: Kit[] }) {
  return <section data-screen="S4" class="stack">
    <ScreenHead title={t('kits.title')} back={() => go('home')} />
    <div class="row-btns">
      <Button kind="main" onClick={() => go('kit')}>{t('kits.new')}</Button>
    </div>
    {kits.length ? <ul class="list">{kits.map((kit) => <li key={kit.id}>
      <button class="rowlink" onClick={() => go('kit/' + kit.id)}>
        <strong class="grow rw-wrap">{kit.name}</strong>
      </button>
    </li>)}</ul> : <p>{t('kits.empty')}</p>}
  </section>;
}
