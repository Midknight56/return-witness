import type { RentalView } from '../logic/rentalView';
import { Capture } from './S06Out';

export function BackCapture(props: RentalView) {
  return <Capture {...props} phase="back" />;
}
