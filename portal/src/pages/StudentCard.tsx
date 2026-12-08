import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { api } from '../lib/api';
import { useLoad } from '../lib/hooks';
import { dateLabel } from '../lib/format';
import type { Student } from '../lib/types';
import { Alert, Loading } from '../components/ui';

interface StudentWithCard extends Student {
  school_name: string;
  card_issued_at: string | null;
}

/** Printable ID card at the standard ID-1 / CR80 size (85.6 × 54 mm). */
export default function StudentCard() {
  const { id } = useParams<{ id: string }>();
  const s = useLoad(() => api.get<StudentWithCard>(`/students/${id}`), [id]);
  const [qr, setQr] = useState<string | null>(null);
  const cardId = s.data?.active_card_id;

  useEffect(() => {
    if (!cardId) return;
    let url: string | null = null;
    api.imageUrl(`/cards/${cardId}/qr.png`).then((u) => { url = u; setQr(u); });
    return () => { if (url) URL.revokeObjectURL(url); };
  }, [cardId]);

  if (s.loading && !s.data) return <Loading />;
  if (s.error || !s.data) return <Alert>{s.error}</Alert>;
  const st = s.data;
  if (!cardId) return <Alert>This student has no active card. Issue one from Students & ID cards.</Alert>;
  const initials = `${st.first_name[0] ?? ''}${st.last_name[0] ?? ''}`;

  return (
    <>
      <div className="no-print toolbar">
        <Link to="/students" className="btn btn-ghost">← Students</Link>
        <button className="btn btn-primary" onClick={() => window.print()} disabled={!qr}>Print card</button>
        <span className="muted small">Print at 100% scale on a PVC card printer, or on card stock and laminate.</span>
      </div>
      <div className="id-card-wrap">
        <div className="id-card">
          <div className="id-card-band">{st.school_name}</div>
          <div className="id-card-body">
            <div className="id-photo">
              {st.photo_url ? <img src={st.photo_url} alt="" /> : <span>{initials}</span>}
            </div>
            <div className="id-details">
              <div className="id-name">{st.first_name} {st.last_name}</div>
              <div><span>Class</span> {st.class_name ?? '—'}</div>
              <div><span>Adm. no.</span> {st.admission_no}</div>
              <div><span>Issued</span> {dateLabel(st.card_issued_at)}</div>
            </div>
            <div className="id-qr">{qr && <img src={qr} alt="Student card QR code" />}</div>
          </div>
          <div className="id-card-foot">If found, please return to the school office.</div>
        </div>
      </div>
    </>
  );
}
