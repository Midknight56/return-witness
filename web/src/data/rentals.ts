import { closeGuard } from '@shared/logic/closeGuard';
import { countReturn, validateConfirmedCount } from '@shared/logic/counts';
import { editKit, kitForRental } from '@shared/logic/kitVersion';
import { createMark } from '@shared/logic/marks';
import { pairObservations } from '@shared/logic/pair';
import { editConfirmedField } from '@shared/logic/revisions';
import type { Kit, Mark, MarkKind, Observation, Rental, Revision, Settings, Signed } from '@shared/logic/records';
import type { OwnerStore, Table, Tx } from './ownerStore';
import { recordChange } from './journal';
import { checkPhoto, PHOTO_MAX_BYTES, pictureKey, signatureKey } from './photos';
import { schemaGuard, syncPath } from './schemas';

type KitFields = Pick<Kit, 'name' | 'parts'>;
type Renter = Pick<Rental, 'renter_name' | 'renter_contact'>;
export type CaptureFields = Pick<Observation, 'phase' | 'part_id' | 'view' | 'confirmed' | 'proposed' | 'side' | 'model' | 'photo_local_id'>;
export type MarkDraft = Pick<Mark, 'part_id' | 'text' | 'kind'>;
type RecordKind = 'kits' | 'rentals' | 'observations' | 'marks' | 'revisions' | 'settings';
type RecordByKind = { kits: Kit; rentals: Rental; observations: Observation; marks: Mark; revisions: Revision; settings: Settings };
export interface RentalRecords {
  kits: Kit[];
  rentals: Rental[];
  observations: Observation[];
  marks: Mark[];
  revisions: Revision[];
  settings: Settings | null;
}

export function rentalRecords(rows: { key: string; value: unknown }[], workspace: string | undefined): RentalRecords {
  const records: RentalRecords = { kits: [], rentals: [], observations: [], marks: [], revisions: [], settings: null };
  if (!workspace) return records;
  for (const { key, value } of rows) {
    if (!key.startsWith(workspace + '/')) continue;
    const kind = syncPath(key)?.kind;
    if (kind === 'settings') records.settings = value as Settings;
    if (kind === 'kits') records.kits.push(value as Kit);
    if (kind === 'rentals') records.rentals.push(value as Rental);
    if (kind === 'observations') records.observations.push(value as Observation);
    if (kind === 'marks') records.marks.push(value as Mark);
    if (kind === 'revisions') records.revisions.push(value as Revision);
  }
  return records;
}

export function currentKits(kits: readonly Kit[]) {
  const latest = new Map<string, Kit>();
  for (const kit of kits) {
    const previous = latest.get(kit.kit_id);
    if (!previous || kit.version > previous.version) latest.set(kit.kit_id, kit);
  }
  return [...latest.values()].sort((a, b) => a.name.localeCompare(b.name));
}

const meta = (at: string) => ({ created_at: at, updated_at: at, revision: 1 });
const update = (record: { revision: number }, at: string) => ({ updated_at: at, revision: record.revision + 1 });
const rentalPath = (root: string, id: string) => `${root}/rentals/${id}`;

async function rows<T extends RecordKind>(tx: Tx, path: string, kind: T): Promise<RecordByKind[T][]> {
  const keys = (await tx.keys('records')).filter((key) => key.startsWith(path + '/') && syncPath(key)?.kind === kind);
  return Promise.all(keys.map(async (key) => (await tx.get<RecordByKind[T]>('records', key))!));
}

async function readRental(tx: Tx, path: string) {
  const rental = await tx.get<Rental>('records', path);
  if (!rental) throw new Error('Rental has no saved record');
  return rental;
}

export async function makeShop(store: OwnerStore, tx: Tx, path: string, name: string, fields: KitFields, id: string, at: string) {
  const settings: Settings = { id: 'shop', shop_name: name, ...meta(at) };
  await recordChange(store, tx, path + '/settings/shop', { ...settings });
  await makeKit(store, tx, path, fields, id, at);
}

async function makeKit(store: OwnerStore, tx: Tx, path: string, fields: KitFields, id: string, at: string) {
  const kit: Kit = { ...fields, id: id + '-v1', kit_id: id, version: 1, ...meta(at) };
  await recordChange(store, tx, `${path}/kits/${kit.id}`, { ...kit });
  return kit;
}

type DomainWrite = <T>(fn: (tx: Tx, path: string) => Promise<T>, extra?: Table[]) => Promise<T>;

export function rentalWrites(store: OwnerStore, write: DomainWrite, now: () => string, id: () => string) {
  async function addMarks(tx: Tx, path: string, observation: Observation, drafts: readonly MarkDraft[]) {
    const existing = await rows(tx, path, 'marks');
    for (const draft of drafts) {
      if (existing.some((mark) => mark.part_id === draft.part_id && mark.text === draft.text && mark.quote_from === observation.id)) continue;
      const value = createMark({
        ...draft, id: id(), rental_id: observation.rental_id, first_seen: observation.phase,
        quote_from: observation.id, ...meta(now()),
      });
      if (!schemaGuard.check('mark.schema.json', value).ok) continue;
      await recordChange(store, tx, `${path}/marks/${value.id}`, { ...value });
      existing.push(value);
    }
  }

  // The same "skipped" revision on every platform: the reason, or empty once the view is captured.
  async function saveSkip(tx: Tx, path: string, observation: Observation, reason: string) {
    const history = (await rows(tx, path, 'revisions')).filter((row) => row.target === observation.id && row.field === 'skipped');
    const old = history.reduce<Revision | undefined>((last, row) => !last || row.at >= last.at ? row : last, undefined)?.new ?? '';
    if (old === reason) return;
    const revision: Revision = {
      id: id(), rental_id: observation.rental_id, target: observation.id, field: 'skipped',
      old, new: reason, by: 'staff', at: observation.at,
    };
    await recordChange(store, tx, `${path}/revisions/${revision.id}`, { ...revision });
  }

  async function saveCapture(tx: Tx, path: string, rental: Rental, fields: CaptureFields, drafts: readonly MarkDraft[], skip = '') {
    if (rental.state !== fields.phase) throw new Error('Capture phase has ended');
    validateConfirmedCount(fields.confirmed);
    const observations = await rows(tx, path, 'observations');
    const pair = pairObservations(rental.id, observations).find((pair) => pair.part_id === fields.part_id && pair.view === fields.view);
    const previous = pair?.[fields.phase];
    const lastAt = observations.reduce((last, row) => Math.max(last, Date.parse(row.at)), 0);
    const at = new Date(Math.max(Date.parse(now()), lastAt + 1)).toISOString();
    const key = `${path}/observations/${previous?.id ?? id()}`;
    let observation: Observation;
    if (!previous) {
      observation = { ...fields, id: key.split('/').at(-1)!, rental_id: rental.id, at, ...meta(at) };
      await recordChange(store, tx, key, { ...observation });
    } else {
      observation = previous;
      // A zero count can be saved before marking absent. A positive count comes after marking present.
      const order = fields.confirmed.present ? (['present', 'count'] as const) : (['count', 'present'] as const);
      const { confirmed, ...evidence } = fields;
      for (const field of [...order, 'label_text', 'note'] as const) {
        const edited = editConfirmedField(observation, [], field, confirmed[field], { id: id(), at });
        if (edited.revisions.length === 0) continue;
        observation = { ...edited.record, ...evidence, at };
        await recordChange(store, tx, key, { ...observation });
        const revision = edited.revisions[0]!;
        await recordChange(store, tx, `${path}/revisions/${revision.id}`, { ...revision });
      }
      if (observation === previous) {
        observation = { ...previous, ...evidence, at, ...update(previous, at) };
        await recordChange(store, tx, key, { ...observation });
      }
    }
    await saveSkip(tx, path, observation, skip);
    await addMarks(tx, path, observation, drafts);
    return observation;
  }

  return {
    saveKit(fields: KitFields, editing?: string) {
      return write(async (tx, path) => {
        const at = now();
        if (!editing) return makeKit(store, tx, path, fields, id(), at);
        const kits = await rows(tx, path, 'kits');
        const previous = currentKits(kits).find((kit) => kit.id === editing);
        if (!previous) throw new Error('Kit version has changed');
        const kit = editKit(previous, fields, await rows(tx, path, 'rentals'), at);
        await recordChange(store, tx, `${path}/kits/${kit.id}`, { ...kit });
        return kit;
      });
    },
    openRental(kitId: string, dueAt: string, renter: Renter = {}) {
      return write(async (tx, path) => {
        const kit = await tx.get<Kit>('records', `${path}/kits/${kitId}`);
        if (!kit) throw new Error('Kit has no saved version');
        const at = now();
        const rental: Rental = {
          ...renter, id: id(), kit_id: kit.kit_id, kit_version: kit.version, out_at: at, due_at: dueAt,
          back_at: null, state: 'out', signed: { out_staff: null, out_renter: null, back_staff: null, back_renter: null },
          counts: null, close_reason: null, ...meta(at),
        };
        await recordChange(store, tx, rentalPath(path, rental.id), { ...rental });
        return rental;
      });
    },
    startReturn(rentalId: string) {
      return write(async (tx, root) => {
        const path = rentalPath(root, rentalId);
        const rental = await readRental(tx, path);
        if (rental.state !== 'out') return rental;
        const at = now();
        const next: Rental = { ...rental, state: 'back', back_at: at, ...update(rental, at) };
        await recordChange(store, tx, path, { ...next });
        return next;
      });
    },
    capture(rentalId: string, fields: CaptureFields, drafts: readonly MarkDraft[] = [], photo?: Blob, skip = '') {
      return write(async (tx, root) => {
        const path = rentalPath(root, rentalId);
        if (photo) {
          checkPhoto(photo);
          const photoId = id();
          tx.put('blobs', pictureKey(photoId), photo);
          fields = { ...fields, photo_local_id: photoId };
        }
        return saveCapture(tx, path, await readRental(tx, path), fields, drafts, skip);
      }, photo ? ['blobs'] : []);
    },
    foundLate(rentalId: string, partId: string, note: string) {
      return write(async (tx, root) => {
        const path = rentalPath(root, rentalId);
        const rental = await readRental(tx, path);
        const kit = kitForRental(await rows(tx, root, 'kits'), rental);
        const part = kit?.parts.find((part) => part.part_id === partId);
        if (!kit || !part || !note.trim()) return;
        const observations = await rows(tx, path, 'observations');
        const { counts, missing } = countReturn({ ...kit, parts: [part] }, rental, observations, await rows(tx, path, 'revisions'));
        if (missing.length === 0) return;
        const view = part.views[0]!;
        const previous = pairObservations(rental.id, observations).find((pair) => pair.part_id === partId && pair.view === view)?.back;
        return saveCapture(tx, path, rental, {
          ...previous, phase: 'back', part_id: partId, view, proposed: previous?.proposed ?? null, side: 'typed',
          model: null, confirmed: { label_text: previous?.confirmed.label_text ?? '', note: note.trim(), present: true, count: counts.back + 1 },
        }, []);
      });
    },
    recordComparedMarks(rentalId: string, evidence: readonly { observationId: string; text: string; kind: MarkKind }[]) {
      return write(async (tx, root) => {
        const path = rentalPath(root, rentalId);
        if ((await readRental(tx, path)).state !== 'back') return;
        for (const { observationId, text, kind } of evidence) {
          const observation = await tx.get<Observation>('records', `${path}/observations/${observationId}`);
          if (observation?.phase === 'back' && observation.confirmed.note.includes(text)) {
            await addMarks(tx, path, observation, [{ part_id: observation.part_id, text, kind }]);
          }
        }
      });
    },
    saveMark(mark: Mark) {
      return write(async (tx, root) => {
        const path = `${rentalPath(root, mark.rental_id)}/marks/${mark.id}`;
        const previous = await tx.get<Mark>('records', path);
        if (!previous || previous.revision !== mark.revision || previous.status === mark.status) return;
        await recordChange(store, tx, path, { ...mark, ...update(previous, now()) });
      });
    },
    signRental(rentalId: string, party: keyof Signed, drawing: Blob) {
      return write(async (tx, root) => {
        const path = rentalPath(root, rentalId);
        const rental = await readRental(tx, path);
        if (!party.startsWith(rental.state + '_')) throw new Error('Signing phase has ended');
        if (!drawing.size || drawing.size > PHOTO_MAX_BYTES || drawing.type !== 'image/png') throw new Error('Invalid signature drawing');
        const at = now();
        tx.put('blobs', signatureKey(rentalId, party), drawing);
        await recordChange(store, tx, path, { ...rental, signed: { ...rental.signed, [party]: at }, ...update(rental, at) });
      }, ['blobs']);
    },
    closeRental(rentalId: string, reason: string) {
      return write(async (tx, root) => {
        const path = rentalPath(root, rentalId);
        const rental = await readRental(tx, path);
        const close_reason = reason.trim() || null;
        const result = closeGuard({ ...rental, close_reason });
        if (result.ok && rental.state !== 'closed') {
          const at = now();
          await recordChange(store, tx, path, {
            ...rental, state: 'closed', close_reason: result.reason === 'reason_provided' ? close_reason : null,
            back_at: rental.back_at ?? at, ...update(rental, at),
          });
        }
        return result;
      });
    },
  };
}
