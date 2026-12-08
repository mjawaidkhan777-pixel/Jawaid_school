import { useState, type FormEvent } from 'react';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { money, toMinor } from '../lib/format';
import type { PosItem } from '../lib/types';
import { Alert, Badge, Card, Empty, Field, Loading, PageHeader } from '../components/ui';

export default function Canteen() {
  const items = useLoad(() => api.get<PosItem[]>('/pos/items'));
  const [form, setForm] = useState({ name: '', category: '', price: '', allergens: '' });
  const { busy, error, run } = useAction();
  const set = (k: keyof typeof form) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });
  const categories = [...new Set(items.data?.map((i) => i.category) ?? [])];

  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      await api.post('/pos/items', {
        name: form.name,
        category: form.category.trim().toLowerCase().replace(/\s+/g, '_'),
        priceMinor: toMinor(form.price),
        allergens: form.allergens.split(',').map((a) => a.trim().toLowerCase()).filter(Boolean),
      });
      setForm({ name: '', category: form.category, price: '', allergens: '' });
      await items.reload();
    });
  };

  return (
    <>
      <PageHeader title="Canteen items" subtitle="Prices are set here, never at the counter. Parents can block categories, and items containing a child's allergens are refused automatically." />
      <div className="grid-2 align-start">
        <Card title="Items">
          {items.loading && !items.data ? <Loading /> : items.data?.length === 0 ? <Empty>No items yet.</Empty> : (
            <table className="table compact">
              <thead><tr><th>Item</th><th>Category</th><th>Allergens</th><th className="num">Price</th></tr></thead>
              <tbody>
                {items.data?.map((i) => (
                  <tr key={i.id}>
                    <td>{i.name}</td>
                    <td>{i.category.replace(/_/g, ' ')}</td>
                    <td>{i.allergens.length ? i.allergens.map((a) => <Badge key={a} tone="warn">{a}</Badge>) : '—'}</td>
                    <td className="num">{money(i.price_minor)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </Card>
        <Card title="Add item">
          <form className="form" onSubmit={submit}>
            <Alert>{error ?? items.error}</Alert>
            <Field label="Name"><input value={form.name} onChange={set('name')} required /></Field>
            <div className="grid-2">
              <Field label="Category" hint="Parents block by category, e.g. soft drinks">
                <input value={form.category} onChange={set('category')} list="categories" required />
                <datalist id="categories">{categories.map((c) => <option key={c} value={c} />)}</datalist>
              </Field>
              <Field label="Price (Rs)"><input inputMode="decimal" value={form.price} onChange={set('price')} required /></Field>
            </div>
            <Field label="Allergens" hint="Comma separated, e.g. peanuts, dairy, gluten"><input value={form.allergens} onChange={set('allergens')} /></Field>
            <div className="form-actions"><button className="btn btn-primary" disabled={busy}>Add item</button></div>
          </form>
        </Card>
      </div>
    </>
  );
}
