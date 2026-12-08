/** Amounts from the API are in minor units (paisa). */
export function money(minor: number | null | undefined, currency = 'PKR'): string {
  if (minor === null || minor === undefined) return '—';
  const symbol = currency === 'PKR' ? 'Rs' : currency;
  const major = minor / 100;
  const s = Math.abs(major).toLocaleString('en-US', { maximumFractionDigits: 2 });
  return `${major < 0 ? '−' : ''}${symbol} ${s}`;
}

/** Converts a rupee string typed into a form to minor units. */
export function toMinor(rupees: string): number {
  const n = Number(rupees.replace(/,/g, ''));
  if (!Number.isFinite(n) || n < 0) throw new Error('Enter a valid amount');
  return Math.round(n * 100);
}

export function monthLabel(period: string): string {
  return new Date(`${period.slice(0, 10)}T00:00:00Z`).toLocaleString('en-US', { month: 'long', year: 'numeric', timeZone: 'UTC' });
}

export function dateLabel(d: string | null | undefined): string {
  if (!d) return '—';
  return new Date(d.length === 10 ? `${d}T00:00:00Z` : d).toLocaleDateString('en-GB', {
    day: 'numeric', month: 'short', year: 'numeric', ...(d.length === 10 ? { timeZone: 'UTC' } : {}),
  });
}

export function dateTimeLabel(d: string): string {
  return new Date(d).toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
}

export function firstOfMonth(offsetMonths = 0): string {
  const d = new Date();
  const x = new Date(Date.UTC(d.getFullYear(), d.getMonth() + offsetMonths, 1));
  return x.toISOString().slice(0, 10);
}

export function ordinal(n: number): string {
  const s = ['th', 'st', 'nd', 'rd'];
  const v = n % 100;
  return n + (s[(v - 20) % 10] || s[v] || s[0]);
}
