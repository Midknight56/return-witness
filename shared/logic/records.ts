export type Phase = 'out' | 'back';
export type View = 'front' | 'back' | 'label' | 'other';
export type RentalState = Phase | 'closed';
export type MarkKind = 'scratch' | 'dent' | 'crack' | 'missing_piece' | 'dirt' | 'other';
export type MarkStatus = 'known' | 'new' | 'unsure';
export type Side = 'device' | 'cloud' | 'typed';

interface RecordMetadata {
  created_at: string;
  updated_at: string;
  revision: number;
}

export interface Part {
  part_id: string;
  label: string;
  qty: number;
  asset_tag: string | null;
  views: View[];
}

export interface Kit extends RecordMetadata {
  id: string;
  kit_id: string;
  name: string;
  version: number;
  parts: Part[];
}

export interface Counts {
  expected: number;
  out: number;
  back: number;
}

export interface Signed {
  out_staff: string | null;
  out_renter: string | null;
  back_staff: string | null;
  back_renter: string | null;
}

export interface Rental extends RecordMetadata {
  id: string;
  kit_id: string;
  kit_version: number;
  out_at: string;
  due_at: string;
  back_at: string | null;
  state: RentalState;
  signed: Signed;
  close_reason: string | null;
  counts: object | null;
  renter_name?: string | null;
  renter_contact?: string | null;
  signature?: string | null;
  signature_out_staff?: string | null;
  signature_out_renter?: string | null;
  signature_back_staff?: string | null;
  signature_back_renter?: string | null;
}

interface ProposedMark {
  text: string;
  kind: MarkKind;
}

export interface ConfirmedObservation {
  label_text: string;
  note: string;
  present: boolean;
  count: number;
}

export interface Observation extends RecordMetadata {
  id: string;
  rental_id: string;
  phase: Phase;
  part_id: string;
  view: View;
  proposed: { object: string; label_text: string; marks: ProposedMark[] } | null;
  confirmed: ConfirmedObservation;
  side: Side;
  model: string | null;
  at: string;
  photo_local_id?: string | null;
  image?: string | null;
  picture?: string | null;
}

export interface Mark extends RecordMetadata {
  id: string;
  rental_id: string;
  part_id: string;
  text: string;
  kind: MarkKind;
  first_seen: Phase;
  status: MarkStatus;
  quote_from: string;
}

export interface Revision {
  id: string;
  rental_id: string;
  target: string;
  field: string;
  old: string;
  new: string;
  by: 'staff';
  at: string;
}

export interface Settings extends RecordMetadata {
  id: 'shop';
  shop_name: string;
}
