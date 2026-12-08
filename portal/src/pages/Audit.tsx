import { useState } from 'react';
import { api, qs } from '../lib/api';
import { useLoad } from '../lib/hooks';
import { dateTimeLabel } from '../lib/format';
import type { AuditEntry } from '../lib/types';
import { Alert, Card, Empty, Loading, PageHeader } from '../components/ui';

const ENTITIES: Record<string, string> = {
  '': 'Everything',
  sibling_discount_policies: 'Sibling discount rule',
  families: 'Family discounts',
  fee_structures: 'Fee amounts',
  fee_types: 'Fee types',
  scholarships: 'Scholarships',
  invoices: 'Vouchers',
  id_cards: 'ID cards',
  wallets: 'Wallet controls',
  users: 'Users',
  students: 'Students',
};

const ACTIONS: Record<string, string> = {
  'sibling_policy.set': 'Changed sibling discount rule',
  'family.sibling_discount_override': 'Changed family discount',
  'fee_structure.upsert': 'Set fee amount',
  'fee_type.update': 'Updated fee type',
  'scholarship.create': 'Granted scholarship',
  'billing.generate': 'Generated vouchers',
  'invoice.void': 'Cancelled voucher',
  'card.issue': 'Issued ID card',
  'card.revoke': 'Blocked ID card',
  'wallet.controls': 'Changed wallet controls',
  'user.create': 'Created user',
  'student.update': 'Updated student',
};

export default function Audit() {
  const [entity, setEntity] = useState('');
  const log = useLoad(() => api.get<AuditEntry[]>(`/audit-log${qs({ entity })}`), [entity]);
  return (
    <>
      <PageHeader title="Audit log" subtitle="Every change to fees, discounts, cards and accounts: who, when and why." />
      <Card>
        <div className="toolbar">
          <select value={entity} onChange={(e) => setEntity(e.target.value)} aria-label="Filter">
            {Object.entries(ENTITIES).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
          </select>
        </div>
        <Alert>{log.error}</Alert>
        {log.loading && !log.data ? <Loading /> : log.data?.length === 0 ? <Empty>No entries.</Empty> : (
          <table className="table">
            <thead><tr><th>When</th><th>Who</th><th>What</th><th>Reason</th><th>Details</th></tr></thead>
            <tbody>
              {log.data?.map((a) => (
                <tr key={a.id}>
                  <td className="nowrap">{dateTimeLabel(a.created_at)}</td>
                  <td>{a.actor_name ?? 'System'}</td>
                  <td>{ACTIONS[a.action] ?? a.action}</td>
                  <td>{a.reason ?? '—'}</td>
                  <td>
                    {(a.before !== null || a.after !== null) && (
                      <details>
                        <summary>View</summary>
                        {a.before !== null && <><div className="muted small">Before</div><pre>{JSON.stringify(a.before, null, 2)}</pre></>}
                        {a.after !== null && <><div className="muted small">After</div><pre>{JSON.stringify(a.after, null, 2)}</pre></>}
                      </details>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>
    </>
  );
}
