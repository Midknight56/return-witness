// The "model missing" card (3a) and the waiting card for a used up cloud limit.
import { t, Button } from './parts';
import { app, useApp, cloudOpen, type AppGateState } from '../app/core';
import { time } from '../app/format';
import { hasCloudUser, waitMessageKey } from './waitMessage';

export function isCheckFailed(gate: AppGateState): boolean {
  return gate.kind === 'error' && gate.reason === 'check_failed';
}

export function gateReason(kind: string, pct?: number): string {
  if (kind === 'no_api') return t('gate.no_api');
  if (kind === 'unavailable') return t('gate.unavailable');
  if (kind === 'downloading' && pct !== undefined) return t('gate.downloading', { pct });
  if (kind === 'downloadable' || kind === 'downloading') return t('gate.downloadable');
  if (kind === 'error') return t('gate.error');
  return '';
}

export function ModelMissing({ onType, onCloud }: { onType?: () => void; onCloud?: () => void }) {
  const s = useApp();
  // Downloading shows the bar under the top bar instead (3a); manual work stays available.
  if (s.gate.kind === 'available' || s.gate.kind === 'downloading') return null;
  const cloud = !!onCloud && s.online && cloudOpen();
  const checkFailed = isCheckFailed(s.gate);
  const checking = s.gate.kind === 'checking';
  return (
    <div class="card" data-state="model-missing">
      <strong>{t(checking ? 'gate.checking' : checkFailed ? 'gate.check_failed' : 'gate.missing')}</strong>
      {!checking && !checkFailed && <span class="small">{gateReason(s.gate.kind)}</span>}
      {(onType || cloud) && <div class="row-btns">
        {onType && <Button onClick={onType}>{t('gate.type_it')}</Button>}
        {cloud && <Button onClick={onCloud}>{t('gate.use_cloud')}</Button>}
      </div>}
    </div>
  );
}

export function ReadModelCard({ onType, busy }: { onType: () => void; busy: boolean }) {
  const { gate } = useApp();
  if (gate.kind === 'available') return null;
  const checkFailed = isCheckFailed(gate);
  const checking = gate.kind === 'checking';
  const pct = gate.kind === 'downloading' ? Math.round(gate.progress * 100) : undefined;
  return <div class="card" data-state="model-missing">
    <strong>{t(checking ? 'gate.checking' : checkFailed ? 'gate.check_failed' : 'gate.not_ready')}</strong>
    {!checking && !checkFailed && <span class="small">{gateReason(gate.kind, pct)}</span>}
    <div class="row-btns">
      <Button onClick={onType} disabled={busy}>{t('gate.type_it')}</Button>
      {gate.kind === 'downloadable' && <Button onClick={async () => {
        app.telemetry.log('model_get_start', { platform: 'web' });
        const result = await app.hybrid.gate.get();
        app.telemetry.log('model_get_end', { platform: 'web', ok: result.kind === 'available' ? '1' : '0' });
      }}>{t('gate.get')}</Button>}
    </div>
  </div>;
}

export function WaitCard({ next, saved }: { next?: number; saved?: boolean }) {
  const s = useApp();
  const wait = waitMessageKey(s.online, hasCloudUser());
  if (wait === 'wait.signal') return <div class="card wait" data-state="no-signal">{t(wait)}</div>;
  if (wait && next === undefined && !saved) return <div class="card wait" data-state="wait-cloud">{t(wait)}</div>;
  const at = time(next ?? Date.now() + 3_600_000);
  return <div class="card wait" data-state="wait-cloud">{saved ? t('wait.cloud_saved', { time: at }) : t('wait.cloud', { time: at })}</div>;
}
