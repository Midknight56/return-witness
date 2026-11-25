import type { Job, JobHandler } from '@kit';
import { HybridError } from '@kit';
import { checkF4 } from '@shared/logic/aiChecks';
import { kitForRental } from '@shared/logic/kitVersion';
import { pairObservations } from '@shared/logic/pair';
import { app, askUp, cloudOpen } from '../app/core';
import { sha256Hex } from '../data/journal';
import { jobDoc } from '../data/jobDoc';
import { kitNotes, type RentalView } from '../logic/rentalView';
import { containsPersonal, kitCompareInput } from './features';

export async function queueKitCompare(view: RentalView) {
  const { jobs, queue, router, preview } = app.hybrid;
  const owner = app.store;
  const rentalId = view.rental.id;
  const input = kitCompareInput(kitNotes(view));
  if (containsPersonal(input.prompt)) return 'declined';
  preview.assertClean?.(input.prompt);
  const sourceVersion = rentalId + ':' + await sha256Hex(input.prompt);
  const queued = (await jobs.list()).find((job) => job.sourceVersion === sourceVersion && job.kind === 'f4_compare_kit'
    && ['waiting', 'running', 'waiting_quota'].includes(job.status));
  if (queued?.approved) return 'queued';
  const desc = router.describe('f4_compare_kit', input);
  let approved = false;
  if (app.signal.online() || cloudOpen()) {
    approved = await askUp(desc) === 'send' && cloudOpen();
    if (!approved) return 'declined';
  }
  if (app.store !== owner) return 'declined';
  if (queued) {
    if (approved) await jobs.update(queued.id, { approved: true });
  } else {
    const job = await queue.enqueue('f4_compare_kit', 'f4_compare_kit', { rentalId },
      { approved, private: true, bytes: desc.bytes, sourceVersion });
    await mirrorJob(job);
  }
  void queue.tick();
  return 'queued';
}

const compareKit: JobHandler = async (job, { payload, modelIndex }) => {
  const { router } = app.hybrid;
  const repo = app.repo;
  const rentalId = (payload as { rentalId?: string } | null)?.rentalId;
  const snap = repo.snap();
  const rental = snap.rentals.find((row) => row.id === rentalId);
  const kit = rental && kitForRental(snap.kits, rental);
  if (!kit || !rental || rental.state !== 'back') return null;
  if (!job.approved) throw new HybridError('declined', 'The kit comparison is waiting for approval');
  const parts = kitNotes({ kit, rental, observations: snap.observations, marks: [], revisions: snap.revisions });
  const input = kitCompareInput(parts);
  if (job.sourceVersion !== rental.id + ':' + await sha256Hex(input.prompt) || containsPersonal(input.prompt)) return null;
  const result = await router.run('f4_compare_kit', input, { consentGiven: true, modelIndex, stepDown: false });
  const comparable = checkF4(result.value, parts, { parts: [] });
  if (repo !== app.repo) return null;
  const pairs = pairObservations(rental.id, repo.snap().observations);
  const evidence = comparable.parts.flatMap(({ part_id, changes }) => changes.flatMap(({ quote, kind }) => {
    const match = pairs.find((pair) => pair.part_id === part_id && pair.back?.confirmed.note.includes(quote));
    return match?.back ? [{ observationId: match.back.id, text: quote, kind }] : [];
  }));
  await repo.recordComparedMarks(rental.id, evidence);
  app.telemetry.log('compare', { kind: 'kit', side: result.sourceReported && result.source === 'cloud' ? 'cloud' : 'typed' });
  return { reviewed: true };
};

export function jobHandlers(): Record<string, JobHandler> {
  return { f4_compare_kit: compareKit };
}

async function jobDocumentId(id: string): Promise<string> {
  if (/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(id)) return id;
  // The queue uses ULIDs. The journal and cloud job records use UUIDs.
  const hash = await sha256Hex(id);
  const variant = '89ab'[Number.parseInt(hash[16]!, 16) & 3];
  return `${hash.slice(0, 8)}-${hash.slice(8, 12)}-4${hash.slice(13, 16)}-${variant}${hash.slice(17, 20)}-${hash.slice(20, 32)}`;
}

export async function mirrorJob(job: Job) {
  if (!app.state.snap.workspace || job.deviceId !== app.state.prefs.device_id) return;
  const repo = app.repo;
  const id = await jobDocumentId(job.id);
  if (app.repo !== repo) return;
  const previous = repo.snap().jobs.find((row) => row.id === id);
  await repo.putJob(jobDoc(job, id, previous, job.deviceId, new Date(job.updatedAt).toISOString()));
}
