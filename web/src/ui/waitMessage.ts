import type { Job } from '@kit';
import { app } from '../app/core';

export function hasCloudUser() {
  return app.fb ? Boolean(app.fb.kit.currentUser()) : app.state.account !== 'none';
}

export function waitMessageKey(online: boolean, hasUser: boolean, lastError: Job['lastError'] = null) {
  if (!online) return 'wait.signal';
  if (!hasUser && (lastError === null || lastError === 'offline')) return 'wait.sign_in';
  if (lastError === 'offline') return 'wait.cloud_pending';
}
