import rules from '../rules/return_rules.json';
import type { Kit, Rental } from './records';

type KitReference = Pick<Rental, 'kit_id' | 'kit_version'>;

function matchesVersion(kit: Kit, rental: KitReference): boolean {
  return kit.kit_id === rental.kit_id && kit.version === rental.kit_version;
}

export function kitForRental(kits: readonly Kit[], rental: KitReference): Kit | undefined {
  return kits.find((kit) => matchesVersion(kit, rental));
}

export function editKit(
  kit: Kit,
  changes: Partial<Pick<Kit, 'name' | 'parts'>>,
  rentals: readonly (KitReference & Pick<Rental, 'state'>)[],
  at: string,
): Kit {
  const parts = changes.parts ?? kit.parts;
  if (parts.length < rules.part_count_min.value || parts.length > rules.part_count_max.value) {
    throw new RangeError('Kit part count is out of range');
  }
  for (const { qty } of parts) {
    if (!Number.isInteger(qty) || qty < rules.part_qty_min.value || qty > rules.part_qty_max.value) {
      throw new RangeError('Part quantity is out of range');
    }
  }

  const name = changes.name ?? kit.name;
  const nameLength = [...name].length;
  if (nameLength < rules.kit_name_min.value || nameLength > rules.kit_name_max.value) {
    throw new RangeError('Kit name length is out of range');
  }

  // A parts change always makes a new version: closed rentals keep the parts they were checked against, and the
  // Firestore rules refuse any parts change on an existing kit document. A name change is new only while in use.
  const partsChanged = JSON.stringify(parts) !== JSON.stringify(kit.parts);
  const inUse = partsChanged || rentals.some((rental) => rental.state !== 'closed' && matchesVersion(kit, rental));
  const version = inUse ? kit.version + 1 : kit.version;
  const revision = inUse ? rules.kit_revision_min.value : kit.revision + 1;
  if (version > rules.kit_version_max.value || revision > rules.kit_revision_max.value) {
    throw new RangeError('Kit version or revision is out of range');
  }

  return {
    ...kit,
    id: inUse ? `${kit.kit_id}-v${version}` : kit.id,
    version,
    name,
    parts: parts.map((part) => ({ ...part, views: [...part.views] })),
    created_at: inUse ? at : kit.created_at,
    updated_at: at,
    revision,
  };
}
