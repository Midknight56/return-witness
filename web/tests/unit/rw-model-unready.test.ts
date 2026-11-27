import { beforeEach, expect, it, vi } from 'vitest';
import { h, type VNode } from 'preact';
import type { GateState } from '@kit';
import noteCapture from '@shared/fixtures/ai/note_capture_part.json';
import fixture from '@shared/fixtures/returns/r02.json';
import type { RentalView } from '../../src/logic/rentalView';
import { Capture } from '../../src/screens/S06Out';
import { PairBoard } from '../../src/screens/S08Pair';
import { Packet } from '../../src/screens/S12Packet';
import { t } from '../../src/ui/parts';
import { ModelScreen } from '../../src/screens/S20Model';
import { ModelMissing } from '../../src/ui/modelCard';

const state = vi.hoisted(() => ({
  hooks: new Map<string, unknown>(), path: '', hook: 0,
  app: { gate: { kind: 'downloadable' } as GateState, online: true, jobs: [] },
  cloud: false,
  download: vi.fn(),
  refresh: vi.fn(),
  readPicture: vi.fn(),
  readMarks: vi.fn(),
  runChecked: vi.fn(),
  comparePart: vi.fn(),
  writePacket: vi.fn(),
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
  app: { state: state.app, hybrid: { gate: { get: state.download }, router: { runChecked: state.runChecked } },
    repo: { snap: () => ({ rentals: [] }) }, telemetry: { log: vi.fn() } },
  useApp: () => state.app, cloudOpen: () => state.cloud, guarded: (run: () => unknown) => run(),
  refreshModelGate: state.refresh,
}));
vi.mock('../../src/ai/features', async (original) => ({
  ...await original<typeof import('../../src/ai/features')>(),
  readPartPicture: state.readPicture,
  readNoteMarks: state.readMarks,
  comparePartNotes: state.comparePart,
  writePacket: state.writePacket,
}));
vi.mock('../../src/data/photos', async (original) => ({
  ...await original<typeof import('../../src/data/photos')>(),
  preparePhoto: async (file: File) => file,
}));

const view = { ...fixture, revisions: [] } as RentalView;
type Control = { text: string; disabled?: boolean; checked?: boolean; click?: () => void; enter?: (value: string) => void };
function render(node: unknown, path = 'root', controls: Control[] = []): string {
  if (Array.isArray(node)) return node.map((child, i) => render(child, path + '/' + i, controls)).join(' ');
  if (typeof node === 'string' || typeof node === 'number') return String(node);
  if (!node || typeof node !== 'object' || !('props' in node)) return '';
  const { type, props } = node as VNode<{ children?: unknown; disabled?: boolean; checked?: boolean; onClick?: () => void; onInput?: (event: object) => void; oninput?: (event: object) => void; onChange?: (event: object) => void; onchange?: (event: object) => void; id?: string; type?: string }>;
  if (typeof type === 'function') {
    state.path = path + '/' + type.name;
    state.hook = 0;
    return render((type as (props: object) => unknown)(props), path + '/' + type.name, controls);
  }
  if (type === 'textarea' && props.id === 'capture-note') {
    controls.push({ text: 'capture-note', enter: (value) => (props.onInput ?? props.oninput)!({ currentTarget: { value } }) });
  }
  if (type === 'input' && props.type === 'checkbox') {
    controls.push({ text: 'checkbox', checked: props.checked });
  }
  if (type === 'input' && props.type === 'file') {
    controls.push({ text: 'picture-file', click: () => (props.onChange ?? props.onchange)!({
      currentTarget: { files: [new File(['part'], 'part.png', { type: 'image/png' })], value: 'part.png' },
    }) });
  }
  const text = render(props.children, path + '/children', controls).trim();
  if (type === 'button') controls.push({ text, disabled: props.disabled, click: props.onClick });
  return text;
}

function screen(node: unknown) {
  const controls: Control[] = [];
  const text = render(node, 'root', controls);
  return { text, button: (key: string) => controls.find(button => button.text === t(key)),
    enterNote: (value = 'Small scratch') => controls.find(control => control.text === 'capture-note')!.enter!(value),
    checkboxes: controls.filter(control => control.text === 'checkbox'),
    choosePicture: () => controls.find(control => control.text === 'picture-file')!.click!(),
  };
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
  state.readPicture.mockReset().mockResolvedValue(null);
  state.readMarks.mockReset().mockResolvedValue(null);
  state.comparePart.mockReset().mockResolvedValue(null);
  state.writePacket.mockReset().mockResolvedValue({ answer: null, reason: 'schema' });
  state.app.gate = { kind: 'downloadable' };
  state.cloud = false;
  state.app.online = true;
});

it.each([true, false])('capture keeps Camera and offers the download and a manual path (online: %s)', async (online) => {
  state.app.online = online;
  state.cloud = !online;
  const node = h(Capture, { ...view, phase: 'back', observations: [] });
  const result = screen(node);
  expectDownloadCard(result);
  expect(result.button('capture.camera')?.disabled).toBe(false);
  result.choosePicture();
  await vi.waitFor(() => {
    const after = screen(node);
    expect(after.button('capture.confirm')?.disabled).toBe(false);
    expect(after.text).toContain(t('capture.typed_path'));
    expect(after.text).not.toContain(t('reason.picture_refused'));
  });
  screen(node).button('gate.get')!.click!();
  expect(state.download).toHaveBeenCalledTimes(1);
});

it('capture note marks explains why the read is unavailable', async () => {
  state.cloud = true;
  const node = h(Capture, { ...view, phase: 'back', observations: [] });
  const result = screen(node);
  result.button('capture.type')?.click?.();
  screen(node).enterNote();
  const typed = screen(node);
  expect(typed.text).toContain(t('capture.note'));
  expectDownloadCard(typed);
  expect(typed.button('up.feature_f2_note_marks')?.disabled).toBe(false);
  typed.button('up.feature_f2_note_marks')?.click?.();
  await vi.waitFor(() => {
    expect(state.readMarks).toHaveBeenCalledWith('Small scratch', expect.any(Array), view.kit.parts[0]!.label);
    const after = screen(node);
    expect(after.button('up.feature_f2_note_marks')?.disabled).toBe(false);
    expect(after.text).not.toContain(t('reason.note_refused'));
  });
});

it('ticks the judges’ note mark on the Camera body card without asking for a part', async () => {
  const { note, marks } = noteCapture.cases[0]!;
  const { readNoteMarks } = await vi.importActual<typeof import('../../src/ai/features')>('../../src/ai/features');
  state.app.gate = { kind: 'available' };
  state.runChecked.mockResolvedValueOnce({ ok: true, source: 'device', value: { marks } });
  state.readMarks.mockImplementationOnce(readNoteMarks);
  const parts = noteCapture.labels.map((label) => ({ ...view.kit.parts[0]!, label, part_id: label }));
  const node = h(Capture, { ...view, kit: { ...view.kit, parts }, phase: 'back', observations: [] });
  screen(node).button('capture.type')!.click!();
  screen(node).enterNote(note);
  screen(node).button('up.feature_f2_note_marks')!.click!();
  await vi.waitFor(() => {
    const after = screen(node);
    expect(after.text).toContain(note);
    expect(after.checkboxes).toContainEqual({ text: 'checkbox', checked: true });
    expect(after.text).not.toContain(t('reason.needs_pick'));
    expect(after.button('capture.confirm')?.disabled).toBe(false);
  });
});

it('compare offers the download and a manual path', async () => {
  const observations = view.observations.filter(row => row.part_id === view.observations.find(item => item.phase === 'back')?.part_id).map(row =>
    row.phase === 'back' ? { ...row, confirmed: { ...row.confirmed, note: 'Small dent' } } : row);
  const node = h(PairBoard, { ...view, observations });
  const result = screen(node);
  expectDownloadCard(result);
  expect(result.button('compare.part')?.disabled).toBe(false);
  expect(result.button('compare.kit')?.disabled).toBe(false);
  result.button('compare.part')?.click?.();
  await vi.waitFor(() => {
    expect(state.comparePart).toHaveBeenCalledWith(expect.any(String), 'Small dent');
    const after = screen(node);
    expect(after.button('compare.part')?.disabled).toBe(false);
    expect(after.text).not.toContain(t('reason.part_compare_refused'));
  });
});

it('packet summary offers the download and a manual path', async () => {
  const node = h(Packet, { ...view, shop: 'Sample shop' });
  const result = screen(node);
  expectDownloadCard(result);
  result.button('packet.write_summary')!.click!();
  expect(screen(node).button('packet.on_device')?.disabled).toBe(false);
  expect(screen(node).button('packet.in_cloud')?.disabled).toBe(false);
  screen(node).button('packet.on_device')!.click!();
  await vi.waitFor(() => {
    expect(state.writePacket).toHaveBeenCalledWith(expect.any(Object), expect.any(Object), false);
    const after = screen(node);
    expect(after.button('packet.on_device')?.disabled).toBe(false);
    expect(after.text).not.toContain(t('reason.schema'));
  });
  screen(node).button('gate.type_it')?.click?.();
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

it('keeps the normal picture path when cloud can read', async () => {
  state.cloud = true;
  const node = h(Capture, { ...view, phase: 'out', rental: { ...view.rental, state: 'out' }, observations: [] });
  const result = screen(node);
  expect(result.text).not.toContain(t('gate.not_ready'));
  expect(result.button('capture.camera')?.disabled).toBe(false);
  expect(result.button('gate.use_cloud')).toBeUndefined();
  result.choosePicture();
  await vi.waitFor(() => {
    expect(state.readPicture).toHaveBeenCalledWith(expect.any(File), expect.any(String), true, expect.any(AbortSignal));
    const after = screen(node);
    expect(after.button('capture.camera')?.disabled).toBe(false);
    expect(after.text).toContain(t('reason.picture_refused'));
  });
});

it('a picture the ready phone model read and could not use still says so', async () => {
  state.app.gate = { kind: 'available' };
  const node = h(Capture, { ...view, phase: 'out', rental: { ...view.rental, state: 'out' }, observations: [] });
  const result = screen(node);
  expect(result.text).not.toContain(t('gate.not_ready'));
  result.choosePicture();
  await vi.waitFor(() => expect(screen(node).text).toContain(t('reason.picture_refused')));
  expect(state.readPicture).toHaveBeenCalledTimes(1);
});

it('keeps the normal summary path when cloud can write', async () => {
  state.cloud = true;
  const node = h(Packet, { ...view, shop: 'Sample shop' });
  const result = screen(node);
  expect(result.text).not.toContain(t('gate.not_ready'));
  expect(result.button('gate.use_cloud')).toBeUndefined();
  result.button('packet.write_summary')!.click!();
  expect(screen(node).button('packet.on_device')?.disabled).toBe(false);
  expect(screen(node).button('packet.in_cloud')?.disabled).toBe(false);
  screen(node).button('packet.in_cloud')!.click!();
  await vi.waitFor(() => {
    expect(state.writePacket).toHaveBeenCalledWith(expect.any(Object), expect.any(Object), true);
    const after = screen(node);
    expect(after.button('packet.in_cloud')?.disabled).toBe(false);
    expect(after.text).toContain(t('reason.schema'));
  });
});

const failedCheck = { kind: 'error', reason: 'check_failed', message: 'Status check failed' } as const;
const checkFailedLine = 'Could not check the on device model. Try again.';

it.each([failedCheck, { ...failedCheck, timedOut: true } as const])(
  'a failed check is the missing card heading and keeps both actions (%j)', (gate) => {
    state.app.gate = gate;
    state.cloud = true;
    const onType = vi.fn();
    const onCloud = vi.fn();
    const result = screen(h(ModelMissing, { onType, onCloud }));
    result.button('gate.type_it')!.click!();
    result.button('gate.use_cloud')!.click!();
    expect(onType).toHaveBeenCalledOnce();
    expect(onCloud).toHaveBeenCalledOnce();
    expect(result.text.replace(/\s+/g, ' ').trim())
      .toBe(`${checkFailedLine} ${t('gate.type_it')} ${t('gate.use_cloud')}`);
  },
);

it('the model screen offers Check again and only reports still none after a definite missing result', async () => {
  state.app.gate = failedCheck;
  state.refresh
    .mockResolvedValueOnce(failedCheck)
    .mockImplementationOnce(async () => (state.app.gate = { kind: 'unavailable' }));
  const node = h(ModelScreen, {});
  expect(screen(node).button('gate.check')?.disabled).toBeFalsy();
  await screen(node).button('gate.check')!.click!();
  const afterFailure = screen(node);
  expect(afterFailure.text).not.toContain(t('model_still_none'));
  expect(afterFailure.text).toContain(checkFailedLine);
  await afterFailure.button('gate.check')!.click!();
  expect(screen(node).text).toContain(t('model_still_none'));
});

it('a failed picture check keeps the cloud path and offers typing when cloud help is off', async () => {
  state.app.gate = failedCheck;
  state.cloud = true;
  const node = h(Capture, { ...view, phase: 'out', rental: { ...view.rental, state: 'out' }, observations: [] });
  const cloud = screen(node);
  expect(cloud.text).not.toContain(checkFailedLine);
  expect(cloud.button('gate.type_it')).toBeUndefined();
  expect(cloud.button('capture.camera')?.disabled).toBe(false);
  cloud.choosePicture();
  await vi.waitFor(() => expect(state.readPicture)
    .toHaveBeenCalledWith(expect.any(File), expect.any(String), true, expect.any(AbortSignal)));

  state.hooks.clear();
  state.cloud = false;
  const manual = screen(node);
  expect(manual.button('gate.type_it')?.click).toBeTypeOf('function');
  expect(manual.button('gate.get')).toBeUndefined();
  expect(manual.text).toContain(checkFailedLine);
  expect(manual.text).not.toContain(t('reason.picture_refused'));
  manual.button('gate.type_it')!.click!();
  expect(screen(node).text).toContain(t('capture.note'));
});
