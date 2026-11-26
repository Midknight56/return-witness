// The "model missing" card (3a) and the waiting card for a used up cloud limit.
import { t, Button } from './parts';
import { app, useApp, cloudOpen } from '../app/core';
import { time } from '../app/format';
import { hasCloudUser, waitMessageKey } from './waitMessage';

export function gateReason(kind: string, pct = 0): string {
  if (kind === 'no_api') return t('gate.no_api');
  if (kind === 'unavailable') return t('gate.unavailable');
  if (kind === 'downloadable') return t('gate.downloadable');
  if (kind === 'downloading') return t('gate.downloading', { pct });
  if (kind === 'error') return t('gate.error');
  return '';
}

export async function getDeviceModel() {
  if (app.state.gate.kind !== 'downloadable') return;
  app.telemetry.log('model_get_start', { platform: 'web' });
  const result = await app.hybrid.gate.get();
  app.telemetry.log('model_get_end', { platform: 'web', ok: result.kind === 'available' ? '1' : '0' });
}

export function ModelMissing({ onType, onCloud, busy }: { onType?: () => void; onCloud?: () => void; busy?: boolean }) {
  const s = useApp();
  if (s.gate.kind === 'available') return null;
  const canGet = s.gate.kind === 'downloadable';
  const pct = s.gate.kind === 'downloading' ? Math.round(s.gate.progress * 100) : 0;
  const cloud = !!onCloud && s.online && cloudOpen();
  return (
    <div class="card" data-state="model-missing">
      <strong>{t(onType ? 'gate.not_ready' : 'gate.missing')}</strong>
      <span class="small">{gateReason(s.gate.kind, pct)}</span>
      {(onType || cloud || canGet) && <div class="row-btns">
        {onType && <Button onClick={onType} disabled={busy}>{t('gate.type_it')}</Button>}
        {cloud && <Button onClick={onCloud} disabled={busy}>{t('gate.use_cloud')}</Button>}
        {canGet && <Button onClick={() => void getDeviceModel()}>{t('gate.get')}</Button>}
      </div>}
    </div>
  );
}

export function WaitCard({ next, saved }: { next?: number; saved?: boolean }) {
  const s = useApp();
  const wait = waitMessageKey(s.online, hasCloudUser());
  if (wait === 'wait.signal') return <div class="card wait" data-state="no-signal">{t(wait)}</div>;
  if (wait && next === undefined && !saved) return <div class="card wait" data-state="wait-cloud">{t(wait)}</div>;
  const at = time(next ?? Date.now() + 3_600_000);
  return <div class="card wait" data-state="wait-cloud">{saved ? t('wait.cloud_saved', { time: at }) : t('wait.cloud', { time: at })}</div>;
}
