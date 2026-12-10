/**
 * Urdu wording for alerts sent by the server. Numbers stay in Western digits and money stays
 * "Rs 1,500", which is how Pakistani parents read amounts on vouchers and bank apps.
 */
export type Lang = 'en' | 'ur';

const MONTHS = ['جنوری', 'فروری', 'مارچ', 'اپریل', 'مئی', 'جون', 'جولائی', 'اگست', 'ستمبر', 'اکتوبر', 'نومبر', 'دسمبر'];

/** "2026-12-12" -> "12 دسمبر 2026" */
export function urDate(isoDate: string): string {
  const d = new Date(`${isoDate.slice(0, 10)}T00:00:00Z`);
  return `${d.getUTCDate()} ${MONTHS[d.getUTCMonth()]} ${d.getUTCFullYear()}`;
}

/** "2027-01-01" -> "جنوری 2027" */
export function urMonth(isoDate: string): string {
  const d = new Date(`${isoDate.slice(0, 10)}T00:00:00Z`);
  return `${MONTHS[d.getUTCMonth()]} ${d.getUTCFullYear()}`;
}

/** A moment as Urdu speakers say it in that time zone: "صبح 7:52", "دوپہر 1:05", "شام 5:30", "رات 8:00". */
export function urTime(t: Date, timeZone: string): string {
  const parts = new Intl.DateTimeFormat('en-GB', { hour: 'numeric', minute: '2-digit', hourCycle: 'h23', timeZone }).formatToParts(t);
  const h = Number(parts.find((p) => p.type === 'hour')!.value);
  const m = parts.find((p) => p.type === 'minute')!.value;
  const part = h < 4 ? 'رات' : h < 12 ? 'صبح' : h < 16 ? 'دوپہر' : h < 19 ? 'شام' : 'رات';
  return `${part} ${h % 12 === 0 ? 12 : h % 12}:${m}`;
}

/** Verb endings follow the child's gender ("گیا" for a boy, "گئی" for a girl). Unknown reads as a boy. */
export function gone(gender: string | null | undefined): string {
  return gender === 'female' ? 'گئی' : 'گیا';
}

/** What a scan means, in Urdu, for a child of [gender]. */
export function urScan(kind: string, gender: string | null | undefined): string {
  const g = gone(gender);
  const map: Record<string, string> = {
    gate_in: `اسکول پہنچ ${g}`,
    gate_out: `اسکول سے نکل ${g}`,
    bus_board: `بس میں سوار ہو ${g}`,
    bus_alight: `بس سے اتر ${g}`,
    library: `لائبریری ${gender === 'female' ? 'گئی' : 'گیا'}`,
    exam_entry: `امتحانی ہال میں داخل ہو ${g}`,
  };
  return map[kind] ?? kind;
}

export const UR_ATTENDANCE: Record<string, string> = { absent: 'غیر حاضر', late: 'تاخیر سے', leave: 'چھٹی پر' };

/** Picks a language from an Accept-Language header ("ur", "ur-PK,en;q=0.8"). */
export function langFromHeader(h: string | string[] | undefined): Lang {
  const v = Array.isArray(h) ? h[0] : h;
  return v && /^\s*ur\b/i.test(v) ? 'ur' : 'en';
}
