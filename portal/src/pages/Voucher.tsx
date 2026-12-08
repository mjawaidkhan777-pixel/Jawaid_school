import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { api } from '../lib/api';
import { useLoad } from '../lib/hooks';
import { dateLabel, money, monthLabel, ordinal } from '../lib/format';
import type { DashboardSummary, InvoiceDetail } from '../lib/types';
import { Alert, Loading, StatusBadge } from '../components/ui';

/** Printable fee voucher with the payment QR code. */
export default function Voucher() {
  const { id } = useParams<{ id: string }>();
  const inv = useLoad(() => api.get<InvoiceDetail>(`/invoices/${id}`), [id]);
  const school = useLoad(() => api.get<DashboardSummary>('/dashboard/summary'));
  const [qr, setQr] = useState<string | null>(null);

  useEffect(() => {
    let url: string | null = null;
    api.imageUrl(`/invoices/${id}/qr.png`).then((u) => { url = u; setQr(u); }).catch(() => setQr(null));
    return () => { if (url) URL.revokeObjectURL(url); };
  }, [id]);

  if (inv.loading && !inv.data) return <Loading />;
  if (inv.error || !inv.data) return <Alert>{inv.error}</Alert>;
  const v = inv.data;
  const discounts = v.lines.filter((l) => l.kind !== 'charge');
  const balance = v.total_minor - v.paid_minor;

  return (
    <>
      <div className="no-print toolbar">
        <Link to="/billing" className="btn btn-ghost">← Vouchers</Link>
        <button className="btn btn-primary" onClick={() => window.print()}>Print voucher</button>
      </div>
      <article className="voucher">
        <header className="voucher-head">
          <div>
            <h1>{school.data?.school.name ?? 'School'}</h1>
            <p>Fee voucher · {monthLabel(v.period)}</p>
          </div>
          <StatusBadge status={v.status} />
        </header>

        <dl className="voucher-meta">
          <div><dt>Voucher no.</dt><dd className="mono">{v.voucher_no}</dd></div>
          <div><dt>Student</dt><dd>{v.student_name}</dd></div>
          <div><dt>Admission no.</dt><dd className="mono">{v.admission_no}</dd></div>
          <div><dt>Family</dt><dd>{v.family_code}</dd></div>
          <div><dt>Due date</dt><dd>{dateLabel(v.due_date)}</dd></div>
          <div><dt>Sibling</dt><dd>{v.sibling_position === 1 ? 'Full-fee child' : `${ordinal(v.sibling_position)} child`}</dd></div>
        </dl>

        <table className="table voucher-lines">
          <tbody>
            {v.lines.map((l, i) => (
              <tr key={i} className={l.amount_minor < 0 ? 'discount' : ''}>
                <td>{l.description}</td>
                <td className="num">{money(l.amount_minor, v.currency)}</td>
              </tr>
            ))}
            <tr className="total-row"><td>Total</td><td className="num">{money(v.total_minor, v.currency)}</td></tr>
            {v.paid_minor > 0 && <tr><td>Paid</td><td className="num">{money(-v.paid_minor, v.currency)}</td></tr>}
            {v.paid_minor > 0 && <tr className="total-row"><td>Balance due</td><td className="num">{money(balance, v.currency)}</td></tr>}
          </tbody>
        </table>

        {discounts.length > 0 && (
          <p className="voucher-note">You save {money(-discounts.reduce((t, l) => t + l.amount_minor, 0), v.currency)} this month.</p>
        )}

        {balance > 0 && v.status !== 'void' && (
          <div className="voucher-pay">
            {qr ? <img src={qr} alt={`Payment QR code for voucher ${v.voucher_no}`} width={140} height={140} /> : <div className="qr-placeholder" />}
            <div>
              <strong>Scan to pay {money(balance, v.currency)}</strong>
              <p>Scan with your phone camera or banking app, or pay at the school accounts office quoting voucher no. <span className="mono">{v.voucher_no}</span>.</p>
            </div>
          </div>
        )}
      </article>
    </>
  );
}
