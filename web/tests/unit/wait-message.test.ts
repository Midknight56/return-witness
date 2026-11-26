import { beforeEach, expect, it, vi } from 'vitest';
import { useEffect, useState } from 'preact/hooks';
import type { Job } from '@kit';
import type { RentalView } from '../../src/logic/rentalView';
import { Ledger } from '../../src/screens/S22Ledger';
import { PairBoard } from '../../src/screens/S08Pair';
import { WaitCard } from '../../src/ui/modelCard';
import { matches } from '../../src/ui/theme';

const { app, state } = vi.hoisted(() => {
  const state = { online: true, account: 'none', gate: { kind: 'unavailable' }, jobs: [] as Job[], prefs: { device_id: 'test' }, conflicts: [] };
  const app = { state, fb: null as { kit: { currentUser: () => object | null } } | null };
  return { app, state };
});
vi.mock('../../src/app/core', () => ({ app, useApp: () => state, cloudOpen: () => true }));
vi.mock('../../src/ui/theme', { spy: true });
vi.mock('preact/hooks', { spy: true });

function words(node: unknown): string {
  if (typeof node === 'string') return node;
  if (Array.isArray(node)) return node.map(words).join(' ');
  if (node && typeof node === 'object' && 'props' in node) {
    return words((node.props as { children?: unknown }).children);
  }
  return '';
}

beforeEach(() => {
  vi.mocked(useState).mockImplementation((value?: unknown): ReturnType<typeof useState> => [value, vi.fn()]);
  vi.mocked(useEffect).mockImplementation(() => {});
  vi.mocked(matches).mockReturnValue(false);
  app.fb = null;
  state.jobs = [{
    id: 'waiting', kind: 'f4_compare_kit', feature: 'f4_compare_kit', status: 'waiting',
    attempts: 0, modelIndex: 0, quotaHits: 0, nextTryAt: null, claimedBy: null, claimUntil: null,
    deviceId: 'test', payload: null, payloadRef: null, bytes: 0, sourceVersion: 'rental:version',
    lastError: 'offline', result: null, createdAt: 0, updatedAt: 0,
  }];
});

const view = {
  rental: { id: 'rental', state: 'back' }, observations: [], revisions: [],
} as unknown as RentalView;

it.each([
  ['ledger row', () => Ledger()],
  ['kit comparison status', () => PairBoard(view)],
] as const)('%s uses the current signal and account for a waiting send', (_place, render) => {
  const displayed = (online: boolean, account: string) => {
    Object.assign(state, { online, account });
    return words(render());
  };
  expect(displayed(false, 'none')).toContain('Waiting for signal');
  expect(displayed(true, 'none')).toContain('Still waiting for sign in.');
  const signedIn = displayed(true, 'anonymous');
  expect(signedIn).toContain('Waiting for the cloud.');
  expect(signedIn).not.toContain('Waiting for signal');
  app.fb = { kit: { currentUser: () => ({}) } };
  expect(displayed(true, 'none')).toContain('Waiting for the cloud.');
});

it('shows sign-in words on the wait card and keeps the quota time', () => {
  Object.assign(state, { online: false, account: 'none' });
  expect(words(WaitCard({}))).toBe('Waiting for signal');
  state.online = true;
  expect(words(WaitCard({}))).toBe('Still waiting for sign in.');
  expect(words(WaitCard({ next: 1000, saved: true }))).toContain('Saved. Next try');
});
