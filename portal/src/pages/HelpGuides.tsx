import { useState, type FormEvent } from 'react';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { Alert, Badge, Card, Empty, Field, Loading, Modal, PageHeader } from '../components/ui';

type Audience = 'parent' | 'teacher' | 'gate' | 'canteen' | 'office';
interface Guide {
  key: string;
  builtIn: boolean;
  audience: Audience;
  topic: string;
  title: string;
  summary: string | null;
  steps: string[];
  videoUrl: string | null;
  standardVideoUrl: string | null;
  ownVideo: boolean;
  hidden: boolean;
  feedback: { helpful: number; notHelpful: number };
}

const AUDIENCES: { value: Audience; label: string; where: string }[] = [
  { value: 'parent', label: 'Parents', where: 'parent app' },
  { value: 'teacher', label: 'Teachers', where: 'staff app' },
  { value: 'gate', label: 'Gate & bus', where: 'staff app' },
  { value: 'canteen', label: 'Canteen', where: 'staff app' },
  { value: 'office', label: 'Office', where: 'this portal' },
];

const isFile = (url: string) => url.startsWith('/media/') || /\.mp4($|\?)/i.test(url);

function VideoCell({ g }: { g: Guide }) {
  if (!g.videoUrl) return <span className="muted">None</span>;
  if (g.ownVideo) return <Badge tone="info">Your video</Badge>;
  return <Badge tone="good">Standard video</Badge>;
}

function Helpful({ f }: { f: Guide['feedback'] }) {
  const total = f.helpful + f.notHelpful;
  if (total === 0) return <span className="muted">No answers yet</span>;
  const pct = Math.round((f.helpful / total) * 100);
  return (
    <span title={`${f.helpful} yes, ${f.notHelpful} no`}>
      <strong className={pct >= 70 ? 'text-good' : pct < 50 ? 'text-bad' : ''}>{pct}%</strong>{' '}
      <span className="muted small">of {total}</span>
    </span>
  );
}

/** The help centre the apps show: standard guides with short videos, plus the school's own. */
export default function HelpGuides() {
  const [audience, setAudience] = useState<Audience>('parent');
  const guides = useLoad(() => api.get<{ guides: Guide[] }>('/help?all=1'));
  const [open, setOpen] = useState<Guide | 'new' | null>(null);
  const all = guides.data?.guides ?? [];
  const shown = all.filter((g) => g.audience === audience);
  const count = (a: Audience) => all.filter((g) => g.audience === a && !g.hidden).length;
  const where = AUDIENCES.find((a) => a.value === audience)!.where;

  return (
    <>
      <PageHeader
        title="Help guides"
        subtitle="Short step-by-step guides with videos, shown in the apps under Help. Use your own video, hide what doesn't apply to your school, or add your own guides."
        actions={<button className="btn btn-primary" onClick={() => setOpen('new')}>New guide</button>}
      />
      <div className="seg" role="radiogroup" aria-label="Who the guides are for">
        {AUDIENCES.map((a) => (
          <label key={a.value} className={audience === a.value ? 'on' : ''}>
            <input type="radio" name="audience" value={a.value} checked={audience === a.value} onChange={() => setAudience(a.value)} />
            {a.label} <span className="seg-count">{guides.data ? count(a.value) : ''}</span>
          </label>
        ))}
      </div>
      <Card title={`${AUDIENCES.find((a) => a.value === audience)!.label}: shown in the ${where}`}>
        <Alert>{guides.error}</Alert>
        {guides.loading && !guides.data ? <Loading /> : shown.length === 0 ? <Empty>No guides yet.</Empty> : (
          <table className="table help-table">
            <thead>
              <tr><th>Guide</th><th>Topic</th><th>Video</th><th>Helpful</th><th /></tr>
            </thead>
            <tbody>
              {shown.map((g) => (
                <tr key={g.key} className={g.hidden ? 'row-muted' : ''}>
                  <td>
                    <button className="link-button" onClick={() => setOpen(g)}>{g.title}</button>
                    {!g.builtIn && <Badge tone="info" className="ml">Your guide</Badge>}
                    {g.hidden && <Badge className="ml">Hidden</Badge>}
                    {g.summary && <div className="muted small">{g.summary}</div>}
                  </td>
                  <td>{g.topic}</td>
                  <td><VideoCell g={g} /></td>
                  <td><Helpful f={g.feedback} /></td>
                  <td className="num"><button className="btn btn-sm" onClick={() => setOpen(g)}>Open</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>
      {open === 'new' && (
        <GuideForm audience={audience} onClose={() => setOpen(null)} onSaved={async (a) => { setOpen(null); setAudience(a); await guides.reload(); }} />
      )}
      {open && open !== 'new' && (open.builtIn
        ? <BuiltInGuide guide={open} onClose={() => setOpen(null)} onSaved={async () => { setOpen(null); await guides.reload(); }} />
        : <GuideForm guide={open} audience={open.audience} onClose={() => setOpen(null)} onSaved={async () => { setOpen(null); await guides.reload(); }} />)}
    </>
  );
}

function Preview({ url }: { url: string | null }) {
  if (!url) return <div className="video-preview empty muted">No video. People follow the steps.</div>;
  if (isFile(url)) return <video className="video-preview" src={url} controls muted playsInline preload="metadata" />;
  return (
    <div className="video-preview empty">
      <a href={url} target="_blank" rel="noreferrer">Open the video link ↗</a>
    </div>
  );
}

function Steps({ steps }: { steps: string[] }) {
  return <ol className="help-steps">{steps.map((s, i) => <li key={i}>{s}</li>)}</ol>;
}

/** A standard guide: the steps are fixed (they match the app), the video and visibility are the school's choice. */
function BuiltInGuide({ guide, onClose, onSaved }: { guide: Guide; onClose: () => void; onSaved: () => Promise<void> }) {
  const [video, setVideo] = useState(guide.ownVideo ? guide.videoUrl ?? '' : '');
  const [hidden, setHidden] = useState(guide.hidden);
  const { busy, error, run } = useAction();
  const effective = video.trim() || guide.standardVideoUrl;
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      await api.put(`/help/builtin/${guide.key}`, { videoUrl: video.trim() || null, hidden });
      await onSaved();
    });
  };
  return (
    <Modal title={guide.title} onClose={onClose} wide>
      <form className="form" onSubmit={submit}>
        <Alert>{error}</Alert>
        <div className="help-modal">
          <div>
            <p className="muted">{guide.summary}</p>
            <Steps steps={guide.steps} />
            <p className="muted small">The steps of standard guides match the app screens word for word, so they can't be changed. Add your own guide for anything else.</p>
          </div>
          <div>
            <Preview url={effective} />
          </div>
        </div>
        <Field label="Your own video (optional)" hint={guide.standardVideoUrl ? 'Leave empty to use the standard video. Paste a YouTube, Vimeo or Google Drive link to use yours, for example in Urdu.' : 'Paste a YouTube, Vimeo or Google Drive link.'}>
          <input value={video} onChange={(e) => setVideo(e.target.value)} placeholder="https://www.youtube.com/watch?v=…" maxLength={500} />
        </Field>
        <label className="check">
          <input type="checkbox" checked={hidden} onChange={(e) => setHidden(e.target.checked)} /> Hide this guide (it doesn't apply to our school)
        </label>
        <div className="form-actions">
          <button type="button" className="btn" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy}>Save</button>
        </div>
      </form>
    </Modal>
  );
}

/** The school's own guide: everything is editable. */
function GuideForm({ guide, audience, onClose, onSaved }: { guide?: Guide; audience: Audience; onClose: () => void; onSaved: (a: Audience) => Promise<void> }) {
  const [form, setForm] = useState({
    audience: guide?.audience ?? audience,
    topic: guide?.topic ?? '',
    title: guide?.title ?? '',
    summary: guide?.summary ?? '',
    steps: (guide?.steps ?? []).join('\n'),
    videoUrl: guide?.videoUrl ?? '',
    hidden: guide?.hidden ?? false,
  });
  const { busy, error, run } = useAction();
  const set = (k: 'audience' | 'topic' | 'title' | 'summary' | 'steps' | 'videoUrl') => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });
  const steps = form.steps.split('\n').map((s) => s.trim()).filter(Boolean);
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      const body = { ...form, summary: form.summary || null, steps, videoUrl: form.videoUrl.trim() || null };
      if (guide) await api.put(`/help/guides/${guide.key}`, body);
      else await api.post('/help/guides', body);
      await onSaved(form.audience);
    });
  };
  const remove = () => {
    if (!guide || !window.confirm(`Delete “${guide.title}”? It disappears from the apps.`)) return;
    void run(async () => {
      await api.del(`/help/guides/${guide.key}`);
      await onSaved(form.audience);
    });
  };
  return (
    <Modal title={guide ? 'Edit guide' : 'New guide'} onClose={onClose} wide>
      <form className="form" onSubmit={submit}>
        <Alert>{error}</Alert>
        <div className="grid-2">
          <Field label="Who is it for">
            <select value={form.audience} onChange={set('audience')}>
              {AUDIENCES.map((a) => <option key={a.value} value={a.value}>{a.label} ({a.where})</option>)}
            </select>
          </Field>
          <Field label="Topic" hint="Guides are grouped by topic">
            <input value={form.topic} onChange={set('topic')} maxLength={40} placeholder="e.g. School life" required list="help-topics" />
            <datalist id="help-topics">
              {['Getting started', 'Fees', 'Your child', 'Messages', 'Canteen', 'School life', 'Classes', 'Exams', 'Scanning'].map((t) => <option key={t} value={t} />)}
            </datalist>
          </Field>
        </div>
        <Field label="Title"><input value={form.title} onChange={set('title')} minLength={3} maxLength={100} placeholder="e.g. Our school uniform" required /></Field>
        <Field label="One-line summary (optional)"><input value={form.summary} onChange={set('summary')} maxLength={200} /></Field>
        <Field label="Steps" hint={`One step per line · ${steps.length} of 12`}>
          <textarea rows={6} value={form.steps} onChange={set('steps')} placeholder={'Boys: white shirt and grey trousers.\nGirls: white shirt and grey shalwar.'} />
        </Field>
        <Field label="Video link (optional)" hint="YouTube, Vimeo or Google Drive. Short videos (under 2 minutes) work best.">
          <input value={form.videoUrl} onChange={set('videoUrl')} maxLength={500} placeholder="https://…" />
        </Field>
        {steps.length > 0 && (
          <div className="help-preview">
            <div className="muted small">Preview</div>
            <strong>{form.title || 'Title'}</strong>
            <Steps steps={steps} />
          </div>
        )}
        <label className="check">
          <input type="checkbox" checked={form.hidden} onChange={(e) => setForm({ ...form, hidden: e.target.checked })} /> Hidden (keep it as a draft)
        </label>
        <div className="form-actions">
          {guide && <button type="button" className="btn btn-ghost text-bad" onClick={remove} disabled={busy}>Delete</button>}
          <span className="spacer" />
          <button type="button" className="btn" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy || steps.length > 12}>{guide ? 'Save' : 'Add guide'}</button>
        </div>
      </form>
    </Modal>
  );
}
