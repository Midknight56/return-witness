import { afterEach, expect, it } from 'vitest';
import fixture from '@shared/fixtures/returns/r02.json';
import type { Part } from '@shared/logic/records';
import { boot, openGate, stop } from './app/boot';

// A renter's name and contact are device only (shared/tables/device_only.json). A cloud send whose words hold a
// saved renter value must be held, even when no pattern matches it.
let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

const send = (prompt: string) =>
  core.app.hybrid.router.run('model_test', { prompt }, { mode: 'ONLY_IN_CLOUD', consentGiven: true });

async function openRentalFor(renter: { renter_name: string; renter_contact: string }) {
  const { app } = core;
  const kit = await app.repo.saveKit({ name: fixture.kit.name, parts: fixture.kit.parts as Part[] });
  return app.repo.openRental(kit.id, fixture.rental.due_at, renter);
}

it('holds a cloud send that holds a saved renter name or contact, and sends other words', async () => {
  core = await boot('', { seedWorkspace: true });
  await core.saveConsent({ sync_on: false });
  await openRentalFor({ renter_name: 'Jordan Quill', renter_contact: 'Studio Nine desk' });
  await openGate(core);
  await expect(send('The lens cap is new.')).resolves.toMatchObject({ source: 'cloud' });
  const sent = core.app.demo!.calls.length;
  for (const prompt of ['Jordan Quill returned the kit.', 'Call Studio Nine desk about the clamp.']) {
    await expect(send(prompt)).rejects.toMatchObject({ kind: 'forbidden_mode' });
  }
  expect(core.app.demo!.calls).toHaveLength(sent);
});
