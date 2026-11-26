import { beforeEach, expect, it, vi } from 'vitest';
import { h, type VNode } from 'preact';
import type { GateState } from '@kit';
import fixture from '@shared/fixtures/returns/r02.json';
import type { RentalView } from '../../src/logic/rentalView';
import { Capture } from '../../src/screens/S06Out';
import { PairBoard } from '../../src/screens/S08Pair';
import { Packet } from '../../src/screens/S12Packet';
import { t } from '../../src/ui/parts';

const state = vi.hoisted(() => ({
  hooks: new Map<string, unknown>(), path: '', hook: 0,
  app: { gate: { kind: 'downloadable' } as GateState, online: true, jobs: [] },
  cloud: false,
  download: vi.fn(),
}));
vi.mock('preact/hooks', async (original) => ({
  ...await original<typeof import('preact/hooks')>(),
  useEffect: () => {},
  useLayoutEffect: () => {},
  useCallback: (fn: unknown) => fn,
  useContext: () => () => {},
  useRef: () => ({ current: null }),
  useState: (initial: unknown) => {
    const key = state.path + ':' + state.hook++;
    if (!state.hooks.has(key)) state.hooks.set(key, typeof initial === 'function' ? initial() : initial);
    return [state.hooks.get(key), (value: unknown) => state.hooks.set(key, value)];
  },
}));
vi.mock('../../src/app/core', () => ({
  app: { state: state.app, hybrid: { gate: { get: state.download } }, telemetry: { log: vi.fn() } },
  useApp: () => state.app, cloudOpen: () => state.cloud,
}));

const view = { ...fixture, revisions: [] } as RentalView;
type Control = { text: string; disabled?: boolean; click?: () => void };
function render(node: unknown, path = 'root', controls: Control[] = []): string {
  if (Array.isArray(node)) return node.map((child, i) => render(child, path + '/' + i, controls)).join(' ');
  if (typeof node === 'string' || typeof node === 'number') return String(node);
  if (!node || typeof node !== 'object' || !('props' in node)) return '';
  const { type, props } = node as VNode<{ children?: unknown; disabled?: boolean; onClick?: () => void }>;
  if (typeof type === 'function') {
    state.path = path + '/' + type.name;
    state.hook = 0;
    return render((type as (props: object) => unknown)(props), path + '/' + type.name, controls);
  }
  const text = render(props.children, path + '/children', controls).trim();
  if (type === 'button') controls.push({ text, disabled: props.disabled, click: props.onClick });
  return text;
}

function screen(node: unknown) {
  const controls: Control[] = [];
  const text = render(node, 'root', controls);
  return { text, button: (key: string) => controls.find(button => button.text === t(key)) };
}

function expectDownloadCard(result: ReturnType<typeof screen>) {
  expect(result.text).toContain(t('gate.not_ready'));
  expect(result.button('gate.type_it')?.click).toBeTypeOf('function');
  expect(result.button('gate.get')?.click).toBeTypeOf('function');
  expect(result.button('gate.use_cloud')).toBeUndefined();
  expect(state.download).not.toHaveBeenCalled();
}

beforeEach(() => {
  state.hooks.clear();
  state.download.mockReset().mockResolvedValue({ kind: 'available' });
  state.app.gate = { kind: 'downloadable' };
  state.cloud = false;
});

it('capture picture offers the download and a manual path', () => {
  const result = screen(h(Capture, { ...view, phase: 'back', observations: [] }));
  expectDownloadCard(result);
  result.button('gate.get')?.click?.();
  expect(state.download).toHaveBeenCalledTimes(1);
});

it('capture note marks explains why the read is unavailable', () => {
  const node = h(Capture, { ...view, phase: 'back', observations: [] });
  const result = screen(node);
  result.button('capture.type')?.click?.();
  const typed = screen(node);
  expect(typed.text).toContain(t('capture.note'));
  expectDownloadCard(typed);
  expect(typed.button('up.feature_f2_note_marks')?.disabled).toBe(true);
  typed.button('up.feature_f2_note_marks')?.click?.();
  expect(screen(node).text).not.toContain(t('reason.note_refused'));
});

it('compare offers the download and a manual path', () => {
  const node = h(PairBoard, view);
  const result = screen(node);
  expectDownloadCard(result);
  expect(result.button('compare.part')?.disabled).toBe(true);
  result.button('compare.part')?.click?.();
  expect(screen(node).text).not.toContain(t('reason.part_compare_refused'));
});

it('packet summary offers the download and a manual path', () => {
  const node = h(Packet, { ...view, shop: 'Sample shop' });
  const result = screen(node);
  expectDownloadCard(result);
  result.button('gate.type_it')?.click?.();
  expect(screen(node).text).toContain(t('packet.closing_note'));
});

it.each([
  [{ kind: 'downloading', progress: 0.6 }, t('gate.downloading', { pct: 60 })],
  [{ kind: 'unavailable' }, t('gate.unavailable')],
  [{ kind: 'error', message: 'Download failed' }, t('gate.error')],
] as const)('keeps manual capture while the model is %j', (gate, reason) => {
  state.app.gate = gate;
  const result = screen(h(Capture, { ...view, phase: 'back', observations: [] }));
  expect(result.text).toContain(t('gate.not_ready'));
  expect(result.text).toContain(reason);
  expect(result.button('gate.type_it')?.disabled).toBeFalsy();
  expect(result.button('gate.get')).toBeUndefined();
  expect(state.download).not.toHaveBeenCalled();
});

it('offers cloud only for picture and packet reads with cloud help on', () => {
  state.cloud = true;
  expect(screen(h(Capture, { ...view, phase: 'back', observations: [] })).button('gate.use_cloud')).toBeDefined();
  expect(screen(h(Packet, { ...view, shop: 'Sample shop' })).button('gate.use_cloud')).toBeDefined();
  const pair = screen(h(PairBoard, view));
  expect(pair.button('gate.use_cloud')).toBeUndefined();
  expect(pair.button('compare.kit')).toBeDefined();
});

