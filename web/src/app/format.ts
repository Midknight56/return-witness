export const time = (ms: number) => new Date(ms).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' });
/** A saved time (ISO) as a short local date, for "saved {date}". A due day kept by an older Android build (the chosen
 *  day at 00:00:00.000Z) shows the chosen day. */
const keptDay = (iso: string) => /^\d{4}-\d{2}-\d{2}(T00:00:00\.000Z)?$/.test(iso)
  ? new Date(Number(iso.slice(0, 4)), Number(iso.slice(5, 7)) - 1, Number(iso.slice(8, 10))) : new Date(iso);
export const savedText = (iso: string) => keptDay(iso).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' });
export const todayIso = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; };
