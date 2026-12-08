import { useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { api, qs } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { dateLabel, firstOfMonth, money, monthLabel, toMinor } from '../lib/format';
import type { InvoiceRow } from '../lib/types';
import { Alert, Card, Empty, Field, Loading, Modal, PageHeader, Stat, StatusBadge } from '../components/ui';

export default function Billing() {
  const [period, setPeriod] = useState(firstOfMonth());
  const [status, setStatus] = useState('');
  const invoices = useLoad(() => api.get<InvoiceRow[]>(`/invoices${qs({ period, status })}`), [period, status]);
  const [generating, setGenerating] = useState(false);
  const [paying, setPaying] = useState<InvoiceRow | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  const rows = invoices.data ?? [];
  const billed = rows.filter((r) => r.status !== 'void').reduce((t, r) => t + r.total_minor, 0);
  const paid = rows.reduce((t, r) => t + r.paid_minor, 0);

  return (
    <>
      <PageHeader
        title="Fee vouchers"
        subtitle="Generate monthly vouchers with sibling discounts, track payments and record cash received."
        actions={<button className="btn btn-primary" onClick={() => setGenerating(true)}>Generate vouchers</button>}
      />
      <Alert kind="success">{notice}</Alert>

      <Card>
        <div className="toolbar">
          <Field label="Month">
            <input type="month" value={period.slice(0, 7)} onChange={(e) => e.target.value && setPeriod(`${e.target.value}-01`)} />
          </Field>
          <Field label="Status">
            <select value={status} onChange={(e) => setStatus(e.target.value)}>
              <option value="">All</option>
              <option value="unpaid">Unpaid</option>
              <option value="partial">Partly paid</option>
              <option value="paid">Paid</option>
              <option value="void">Cancelled</option>
            </select>
          </Field>
        </div>

        {rows.length > 0 && (
          <div className="stats stats-inline">
            <Stat label={`Billed · ${monthLabel(period)}`} value={money(billed)} hint={`${rows.length} vouchers`} />
            <Stat label="Received" value={money(paid)} tone="good" />
            <Stat label="Outstanding" value={money(billed - paid)} tone={billed - paid > 0 ? 'bad' : undefined} />
          </div>
        )}

        <Alert>{invoices.error}</Alert>
        {invoices.loading && !invoices.data ? <Loading /> : rows.length === 0 ? (
          <Empty>No vouchers for {monthLabel(period)}{status ? ` with status "${status}"` : ''}. Use "Generate vouchers" to create them.</Empty>
        ) : (
          <table className="table">
            <thead>
              <tr><th>Voucher</th><th>Family</th><th>Child</th><th>Sibling</th><th>Due</th><th className="num">Amount</th><th className="num">Paid</th><th>Status</th><th /></tr>
            </thead>
            <tbody>
              {rows.map((i) => (
                <tr key={i.id}>
                  <td><Link className="mono" to={`/vouchers/${i.id}`}>{i.voucher_no}</Link></td>
                  <td>{i.family_code}</td>
                  <td>{i.student_name}</td>
                  <td>{i.sibling_position === 1 ? 'Full fee' : `#${i.sibling_position}`}</td>
                  <td>{dateLabel(i.due_date)}</td>
                  <td className="num">{money(i.total_minor)}</td>
                  <td className="num">{money(i.paid_minor)}</td>
                  <td><StatusBadge status={i.status} /></td>
                  <td className="num">
                    {(i.status === 'unpaid' || i.status === 'partial') && (
                      <button className="btn btn-sm" onClick={() => setPaying(i)}>Record payment</button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>

      {generating && (
        <GenerateModal
          defaultPeriod={period}
          onClose={() => setGenerating(false)}
          onDone={(msg, p) => { setGenerating(false); setNotice(msg); setPeriod(p); void invoices.reload(); }}
        />
      )}
      {paying && (
        <PaymentModal
          invoice={paying}
          onClose={() => setPaying(null)}
          onDone={(msg) => { setPaying(null); setNotice(msg); void invoices.reload(); }}
        />
      )}
    </>
  );
}

function GenerateModal({ defaultPeriod, onClose, onDone }: { defaultPeriod: string; onClose: () => void; onDone: (msg: string, period: string) => void }) {
  const [period, setPeriod] = useState(defaultPeriod);
  const [dueDate, setDueDate] = useState(`${defaultPeriod.slice(0, 8)}10`);
  const { busy, error, run } = useAction();
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      const r = await api.post<{ created: number; skippedExisting: number; families: number }>('/billing/generate', { period, dueDate });
      onDone(
        r.created
          ? `${r.created} vouchers created for ${r.families} families (${monthLabel(period)}). Parents have been notified.` +
              (r.skippedExisting ? ` ${r.skippedExisting} already existed and were left unchanged.` : '')
          : `No new vouchers: all ${r.skippedExisting} students already have a voucher for ${monthLabel(period)}.`,
        period,
      );
    });
  };
  return (
    <Modal title="Generate monthly vouchers" onClose={onClose}>
      <form className="form" onSubmit={submit}>
        <Alert>{error}</Alert>
        <p className="muted">Creates one voucher per active student. Students who already have a voucher for this month are skipped, so it is safe to run again after new admissions.</p>
        <div className="grid-2">
          <Field label="Month"><input type="month" value={period.slice(0, 7)} onChange={(e) => { if (!e.target.value) return; setPeriod(`${e.target.value}-01`); setDueDate(`${e.target.value}-10`); }} required /></Field>
          <Field label="Due date"><input type="date" value={dueDate} onChange={(e) => setDueDate(e.target.value)} required /></Field>
        </div>
        <div className="form-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy}>{busy ? 'Generating…' : 'Generate'}</button>
        </div>
      </form>
    </Modal>
  );
}

function PaymentModal({ invoice, onClose, onDone }: { invoice: InvoiceRow; onClose: () => void; onDone: (msg: string) => void }) {
  const due = invoice.total_minor - invoice.paid_minor;
  const [amount, setAmount] = useState(String(due / 100));
  const [method, setMethod] = useState('cash');
  const [receiptNo, setReceiptNo] = useState('');
  const { busy, error, run } = useAction();
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      const r = await api.post<{ status: string }>('/payments/manual', { voucherNo: invoice.voucher_no, amountMinor: toMinor(amount), method, receiptNo });
      onDone(r.status === 'duplicate' ? `Receipt ${receiptNo} was already recorded; nothing changed.` : `Payment of ${money(toMinor(amount))} recorded for voucher ${invoice.voucher_no}.`);
    });
  };
  return (
    <Modal title={`Record payment · ${invoice.voucher_no}`} onClose={onClose}>
      <form className="form" onSubmit={submit}>
        <Alert>{error}</Alert>
        <p>{invoice.student_name} · {monthLabel(invoice.period)} · balance due <strong>{money(due)}</strong></p>
        <div className="grid-2">
          <Field label="Amount (Rs)"><input inputMode="decimal" value={amount} onChange={(e) => setAmount(e.target.value)} required /></Field>
          <Field label="Method">
            <select value={method} onChange={(e) => setMethod(e.target.value)}>
              <option value="cash">Cash</option>
              <option value="cheque">Cheque</option>
              <option value="bank_transfer">Bank transfer</option>
            </select>
          </Field>
        </div>
        <Field label="Receipt / cheque / transfer no." hint="Recording the same number twice is ignored, so double entry can't happen.">
          <input value={receiptNo} onChange={(e) => setReceiptNo(e.target.value)} required />
        </Field>
        <div className="form-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy}>Record payment</button>
        </div>
      </form>
    </Modal>
  );
}
