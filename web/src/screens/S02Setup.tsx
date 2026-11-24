import { useState } from 'preact/hooks';
import { app } from '../app/core';
import { act } from '../app/act';
import { go } from '../app/route';
import { WorkspaceExistsError } from '../data/repo';
import { BottomAction, Button, Field, Select, t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';
import { nameHint } from '../app/strings';
import camera from '@shared/fixtures/returns/r01.json';
import clamp from '@shared/fixtures/returns/r02.json';
import type { Part } from '@shared/logic/records';

const starters = [camera.kit, clamp.kit];

export function Setup() {
  const [name, setName] = useState('');
  const [busy, setBusy] = useState(false);
  const [starter, setStarter] = useState(starters[0]!.id);

  async function start() {
    if (busy || !name.trim()) return;
    setBusy(true);
    try {
      const saved = await act('workspace_create', {}, async () => {
        try {
          const kit = starters.find((value) => value.id === starter)!;
          await app.repo.createWorkspace({ name }, { name: kit.name, parts: kit.parts as Part[] });
          return true;
        } catch (error) {
          if (!(error instanceof WorkspaceExistsError)) throw error;
          await app.repo.load();
          return false;
        }
      }, (created) => created ? 'success' : 'blocked');
      if (saved !== undefined) {
        if (saved) app.telemetry.log('workspace_create');
        go('home', true);
      }
    } finally {
      setBusy(false);
    }
  }

  return (
    <section data-screen="S2" class="stack">
      <ScreenHead title={t('shop_setup.title')} />
      <form class="stack" onSubmit={(e) => { e.preventDefault(); void start(); }}>
        <div class="field">
          <label for="workspace-name">{t('shop_setup.shop_name')}<span class="sr-only"> {t('setup.name')}</span></label>
          <input id="workspace-name" class="input" value={name} placeholder={nameHint()} maxLength={60} required onInput={(e) => setName(e.currentTarget.value)} />
        </div>
        <Field id="starter-kit" label={t('shop_setup.starter_kit')} hint={t('shop_setup.first_run')}>
          <Select id="starter-kit" value={starter} onChange={(e) => setStarter(e.currentTarget.value)}>
            {starters.map((kit) => <option key={kit.id} value={kit.id}>{kit.name}</option>)}
          </Select>
        </Field>
        <BottomAction>
          <Button kind="main" type="submit" disabled={busy || !name.trim()}>{t('shop_setup.start')}</Button>
        </BottomAction>
      </form>
    </section>
  );
}
