import { Link } from 'react-router-dom';
import { api } from '../lib/api';
import { useLoad } from '../lib/hooks';
import { money, monthLabel, firstOfMonth } from '../lib/format';
import type { DashboardSummary } from '../lib/types';
import { Alert, Card, Loading, PageHeader, Stat } from '../components/ui';

export default function Dashboard() {
  const { data, error, loading } = useLoad(() => api.get<DashboardSummary>('/dashboard/summary'));
  if (loading && !data) return <Loading />;
  if (error || !data) return <Alert>{error}</Alert>;
  const c = data.school.currency;
  const attendancePct = data.active_students ? Math.round((data.present_today / data.active_students) * 100) : 0;

  return (
    <>
      <PageHeader title={data.school.name} subtitle={`Overview · ${monthLabel(firstOfMonth())}`} />
      <div className="stats">
        <Stat label="Active students" value={data.active_students} hint={`${data.families} families`} />
        <Stat label="Present today" value={`${data.present_today}`} hint={`${attendancePct}% scanned in at the gate`} />
        <Stat label="Fees outstanding" value={money(data.outstanding_minor, c)} hint={`${data.overdue_invoices} vouchers overdue`} tone={data.overdue_invoices ? 'bad' : undefined} />
        <Stat label="Collected this month" value={money(data.collected_this_month_minor, c)} tone="good" />
        <Stat label="Sibling discounts this month" value={money(data.sibling_discount_this_month_minor, c)} />
        <Stat label="Canteen sales today" value={money(data.canteen_sales_today_minor, c)} hint={data.flagged_purchases_week ? `${data.flagged_purchases_week} flagged offline purchases this week` : undefined} />
      </div>

      <div className="grid-2">
        <Card title="Monthly billing">
          <p className="muted">Generate this month's fee vouchers. Sibling discounts are applied automatically and families are notified.</p>
          <Link className="btn btn-primary" to="/billing">Go to fee vouchers</Link>
        </Card>
        <Card title="New admission">
          <p className="muted">Search the guardian's CNIC first so siblings are linked to the same family and get their discount.</p>
          <Link className="btn" to="/families?new=1">Add family / student</Link>
        </Card>
      </div>
    </>
  );
}
