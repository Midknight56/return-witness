import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import { assertFails, assertSucceeds, initializeTestEnvironment, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, setDoc, updateDoc, type Firestore } from 'firebase/firestore';
import records from '../../shared/fixtures/logic/domain_records.json';

// The refusal cases R1 to R15 of the Return Witness Firebase plan (R16 is the kit's job test in sync-walk.test.ts).
type Rec = Record<string, unknown>;
const wsId = '00000000-0000-4000-8000-000000000001';
const date = '2026-11-20T15:00:00.000Z';
const workspace = { id: wsId, schema_version: 1, name: 'Desk', revision: 1, created_at: date, updated_at: date };
const ws = `users/alice/workspaces/${wsId}`;
const rental = `${ws}/rentals/rent-1`;
const P = {
  settings: `${ws}/settings/shop`,
  kits: `${ws}/kits/kit-a7-v1`,
  rentals: rental,
  observations: `${rental}/observations/obs-1`,
  marks: `${rental}/marks/mark-1`,
  revisions: `${rental}/revisions/rev-1`,
};
const R = records as unknown as Record<keyof typeof P, Rec>;
const all = Object.keys(P) as (keyof typeof P)[];

const rulesFile = process.env.RULES_FILE ?? new URL('../../firebase/firestore.rules', import.meta.url);
const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8081').split(':');
let env: RulesTestEnvironment;
const as = (uid: string) => env.authenticatedContext(uid).firestore() as unknown as Firestore;
const guest = () => env.unauthenticatedContext().firestore() as unknown as Firestore;

async function seed(...keys: (keyof typeof P)[]) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore() as unknown as Firestore;
    await setDoc(doc(db, ws), workspace);
    for (const key of keys) await setDoc(doc(db, P[key]), R[key]);
  });
}

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-return-witness',
    firestore: { rules: readFileSync(rulesFile, 'utf8'), host, port: Number(port) },
  });
});
afterAll(async () => { await env?.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

describe('allowed: the owner keeps the desk records', () => {
  it('creates, reads and lists every record, then deletes them', async () => {
    await seed();
    const db = as('alice');
    for (const key of all) await assertSucceeds(setDoc(doc(db, P[key]), R[key]));
    for (const key of all) await assertSucceeds(getDoc(doc(db, P[key])));
    for (const path of [`${ws}/kits`, `${ws}/rentals`, `${rental}/observations`, `${rental}/marks`, `${rental}/revisions`]) {
      await assertSucceeds(getDocs(collection(db, path)));
    }
    for (const key of [...all].reverse()) await assertSucceeds(deleteDoc(doc(db, P[key])));
  });

  it('updates with the next revision: shop name, kit name, a return, a confirmed note and a mark status', async () => {
    await seed(...all);
    const db = as('alice');
    await assertSucceeds(updateDoc(doc(db, P.settings), { shop_name: 'North Lens', revision: 2 }));
    await assertSucceeds(updateDoc(doc(db, P.kits), { name: 'Body kit', revision: 2 }));
    await assertSucceeds(updateDoc(doc(db, P.rentals), {
      state: 'back', back_at: '2026-11-22T16:00:00.000Z', revision: 2,
      signed: { ...(R.rentals.signed as Rec), back_staff: '2026-11-22T16:00:00.000Z', back_renter: '2026-11-22T16:00:00.000Z' },
    }));
    await assertSucceeds(updateDoc(doc(db, P.observations), { 'confirmed.note': 'Two scuffs.', revision: 2 }));
    await assertSucceeds(updateDoc(doc(db, P.marks), { status: 'unsure', revision: 2 }));
  });

  it('accepts a kit with the most parts, 60', async () => {
    await seed();
    const part = (R.kits.parts as Rec[])[1];
    const parts = Array.from({ length: 60 }, (_, i) => ({ ...part, part_id: `p${i}` }));
    await assertSucceeds(setDoc(doc(as('alice'), `${ws}/kits/kit-big-v1`), { ...R.kits, id: 'kit-big-v1', kit_id: 'kit-big', parts }));
  });

  it('closes a rental with every signature time, or with a reason when one is missing', async () => {
    await seed();
    const db = as('alice');
    const t = '2026-11-22T16:00:00.000Z';
    const full = { out_staff: date, out_renter: date, back_staff: t, back_renter: t };
    await assertSucceeds(setDoc(doc(db, `${ws}/rentals/rent-2`), { ...R.rentals, id: 'rent-2', state: 'closed', back_at: t, signed: full }));
    await assertSucceeds(setDoc(doc(db, `${ws}/rentals/rent-3`), {
      ...R.rentals, id: 'rent-3', state: 'closed', back_at: t, signed: { ...full, back_renter: null }, close_reason: 'Renter left before signing.',
    }));
  });
});

describe('refused', () => {
  it('R1: a stranger cannot read, write or delete another person\'s records', async () => {
    await seed(...all);
    const bob = as('bob');
    for (const key of all) {
      await assertFails(getDoc(doc(bob, P[key])));
      await assertFails(setDoc(doc(bob, P[key]), R[key]));
      await assertFails(deleteDoc(doc(bob, P[key])));
    }
    await assertFails(getDocs(collection(bob, `${ws}/rentals`)));
  });

  it('R2: a signed out person can neither read nor write', async () => {
    await seed(...all);
    for (const key of all) {
      await assertFails(getDoc(doc(guest(), P[key])));
      await assertFails(setDoc(doc(guest(), P[key]), R[key]));
    }
  });

  it('R3: unknown collections are denied, and there is no charge path', async () => {
    await seed('rentals');
    const db = as('alice');
    await assertFails(setDoc(doc(db, `${rental}/photos/p1`), { image: 'x' }));
    await assertFails(setDoc(doc(db, `${ws}/charges/c1`), { amount: 100 }));
    await assertFails(getDoc(doc(db, `${ws}/charges/c1`)));
  });

  it('R4: any record with an unknown key, a missing key or another id is refused', async () => {
    await seed('rentals');
    const db = as('alice');
    for (const key of all) await assertFails(setDoc(doc(db, P[key]), { ...R[key], extra: true }));
    const { state: _s, ...noState } = R.rentals;
    await assertFails(setDoc(doc(db, `${ws}/rentals/rent-9`), { ...noState, id: 'rent-9' }));
    await assertFails(setDoc(doc(db, `${ws}/rentals/rent-9`), R.rentals));
    await assertFails(setDoc(doc(db, `${ws}/settings/other`), { ...R.settings, id: 'other' }));
    await assertFails(setDoc(doc(db, `${ws}/kits/kit-a7-v2`), R.kits));
  });

  it('R5: a rental holding the renter\'s name, contact or any signature drawing never reaches the cloud', async () => {
    await seed();
    const db = as('alice');
    for (const field of ['renter_name', 'renter_contact', 'signature', 'signature_out_staff', 'signature_out_renter',
      'signature_back_staff', 'signature_back_renter']) {
      await assertFails(setDoc(doc(db, P.rentals), { ...R.rentals, [field]: 'local-1' }));
    }
  });

  it('R6: an observation holding a picture never reaches the cloud', async () => {
    await seed('rentals');
    const db = as('alice');
    for (const field of ['photo_local_id', 'image', 'picture']) {
      await assertFails(setDoc(doc(db, P.observations), { ...R.observations, [field]: 'local-1' }));
    }
  });

  it('R7: code owns the counts: a rental holding counts is refused', async () => {
    await seed('rentals');
    const db = as('alice');
    await assertFails(setDoc(doc(db, `${ws}/rentals/rent-4`), { ...R.rentals, id: 'rent-4', counts: { missing: 1 } }));
    await assertFails(updateDoc(doc(db, P.rentals), { counts: { missing: 1 }, revision: 2 }));
  });

  it('R8: a kit version keeps its parts, and a rental keeps its kit version', async () => {
    await seed('kits', 'rentals');
    const db = as('alice');
    await assertFails(updateDoc(doc(db, P.kits), { version: 2, revision: 2 }));
    await assertFails(updateDoc(doc(db, P.kits), { parts: [(R.kits.parts as Rec[])[0]], revision: 2 }));
    await assertFails(updateDoc(doc(db, P.rentals), { kit_version: 2, revision: 2 }));
    await assertFails(updateDoc(doc(db, P.rentals), { kit_id: 'kit-b1', revision: 2 }));
  });

  it('R9: revisions are append only', async () => {
    await seed('rentals', 'revisions');
    const db = as('alice');
    await assertFails(updateDoc(doc(db, P.revisions), { new: 'Something else.' }));
    await assertFails(setDoc(doc(db, P.revisions), { ...R.revisions, old: 'Changed.' }));
  });

  it('R10: an update cannot change the creation time, and the revision steps by exactly 1', async () => {
    await seed('settings', 'rentals', 'observations', 'marks');
    const db = as('alice');
    for (const key of ['settings', 'rentals', 'observations', 'marks'] as const) {
      await assertFails(updateDoc(doc(db, P[key]), { created_at: '2026-11-21T00:00:00.000Z', revision: 2 }));
      await assertFails(updateDoc(doc(db, P[key]), { updated_at: '2026-11-21T00:00:00.000Z' }));
      await assertFails(updateDoc(doc(db, P[key]), { updated_at: '2026-11-21T00:00:00.000Z', revision: 3 }));
    }
  });

  it('R11: a value outside its list is refused', async () => {
    await seed('rentals');
    const db = as('alice');
    const bad: [keyof typeof P, Rec][] = [
      ['rentals', { state: 'lost' }], ['observations', { phase: 'during' }], ['observations', { view: 'top' }],
      ['observations', { side: 'server' }], ['marks', { kind: 'burn' }], ['marks', { first_seen: 'later' }],
      ['marks', { status: 'maybe' }], ['revisions', { by: 'model' }],
    ];
    for (const [key, change] of bad) await assertFails(setDoc(doc(db, P[key]), { ...R[key], ...change }));
  });

  it('R11b: a kit with no parts or with 61 parts is refused', async () => {
    await seed();
    const part = (R.kits.parts as Rec[])[1];
    const db = as('alice');
    const parts = Array.from({ length: 61 }, (_, i) => ({ ...part, part_id: `p${i}` }));
    await assertFails(setDoc(doc(db, `${ws}/kits/kit-big-v1`), { ...R.kits, id: 'kit-big-v1', kit_id: 'kit-big', parts }));
    await assertFails(setDoc(doc(db, `${ws}/kits/kit-big-v1`), { ...R.kits, id: 'kit-big-v1', kit_id: 'kit-big', parts: [] }));
  });

  it('R12b: a confirmed count is a whole number from 0 to 99, and 0 when the part is not there', async () => {
    await seed('kits', 'rentals');
    const db = as('alice');
    const c = R.observations.confirmed as Rec;
    for (const bad of [{ count: 100 }, { count: -1 }, { count: 1.5 }, { present: false, count: 2 }]) {
      await assertFails(setDoc(doc(db, P.observations), { ...R.observations, confirmed: { ...c, ...bad } }));
    }
    const { count: _c, ...noCount } = c;
    await assertFails(setDoc(doc(db, P.observations), { ...R.observations, confirmed: noCount }));
    await assertSucceeds(setDoc(doc(db, P.observations), { ...R.observations, confirmed: { ...c, count: 2 } }));
  });

  it('R12: a proposal with 4 marks, or a label over its limit, is refused', async () => {
    await seed('rentals');
    const db = as('alice');
    const proposed = R.observations.proposed as { marks: Rec[] } & Rec;
    const four = Array.from({ length: 4 }, () => proposed.marks[0]);
    await assertFails(setDoc(doc(db, P.observations), { ...R.observations, proposed: { ...proposed, marks: four } }));
    await assertFails(setDoc(doc(db, P.observations), { ...R.observations, proposed: { ...proposed, label_text: 'a'.repeat(121) } }));
    await assertFails(setDoc(doc(db, P.observations), {
      ...R.observations, confirmed: { ...(R.observations.confirmed as Rec), label_text: 'a'.repeat(121) },
    }));
    await assertSucceeds(setDoc(doc(db, P.observations), { ...R.observations, proposed: { ...proposed, marks: four.slice(1) } }));
  });

  it('R13: an observation, mark or revision must belong to its parent rental', async () => {
    await seed('rentals');
    const db = as('alice');
    for (const key of ['observations', 'marks', 'revisions'] as const) {
      await assertFails(setDoc(doc(db, P[key]), { ...R[key], rental_id: 'rent-9' }));
    }
  });

  it('R14: a closed rental with a missing signature time needs a close reason', async () => {
    await seed();
    const t = '2026-11-22T16:00:00.000Z';
    await assertFails(setDoc(doc(as('alice'), P.rentals), {
      ...R.rentals, state: 'closed', back_at: t, signed: { ...(R.rentals.signed as Rec), back_staff: t }, close_reason: null,
    }));
  });

  it('R15: while Delete my data runs, writes stop but cleanup deletes still work', async () => {
    await seed(...all);
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore() as unknown as Firestore, 'users/alice/deletion/marker'), { schema_version: 1, started_at: new Date() });
    });
    const db = as('alice');
    await assertFails(setDoc(doc(db, `${ws}/rentals/rent-5`), { ...R.rentals, id: 'rent-5' }));
    await assertFails(updateDoc(doc(db, P.marks), { status: 'new', revision: 2 }));
    await assertFails(setDoc(doc(db, `${rental}/revisions/rev-2`), { ...R.revisions, id: 'rev-2' }));
    for (const key of [...all].reverse()) await assertSucceeds(deleteDoc(doc(db, P[key])));
  });
});
