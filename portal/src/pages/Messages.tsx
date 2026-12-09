import { useEffect, useState } from 'react';
import { api, qs } from '../lib/api';
import { useLoad } from '../lib/hooks';
import { dateTimeLabel } from '../lib/format';
import { Alert, Badge, Card, Empty, Loading, PageHeader } from '../components/ui';

interface ConversationRow {
  id: string;
  student: { id: string; name: string; className: string | null };
  teacher: { id: string; name: string; isClassTeacher: boolean };
  guardianName: string;
  last: { body: string; at: string; fromTeacher: boolean };
  messageCount: number;
}
interface Thread {
  id: string;
  student: { name: string; className: string | null };
  teacher: { name: string; isClassTeacher: boolean };
  guardians: { name: string; relation: string }[];
  replyBlockedReason: string | null;
  messages: { id: string; body: string; createdAt: string; senderName: string; fromTeacher: boolean }[];
}

/**
 * Parent–teacher conversations, read-only for the office. Lets the school check a complaint or
 * a disagreement without asking anyone to forward screenshots. Reading here does not mark
 * anything as read for the teacher or the parents.
 */
export default function Messages() {
  const [q, setQ] = useState('');
  const [search, setSearch] = useState('');
  const list = useLoad(() => api.get<ConversationRow[]>(`/conversations${qs({ q: search || undefined })}`), [search]);
  const [openId, setOpenId] = useState<string | null>(null);
  const thread = useLoad(() => (openId ? api.get<Thread>(`/conversations/${openId}`) : Promise.resolve(null)), [openId]);

  // Search as the office types, without a request for every key.
  useEffect(() => {
    const t = setTimeout(() => setSearch(q.trim()), 300);
    return () => clearTimeout(t);
  }, [q]);

  const rows = list.data ?? [];
  const t = thread.data;
  return (
    <>
      <PageHeader
        title="Messages"
        subtitle="Conversations between parents and teachers. The office can read them to help with a concern, but cannot reply or delete anything."
      />
      {list.error && <Alert>{list.error}</Alert>}
      <div className="exams-layout messages-layout">
        <Card title={`Conversations${list.data ? ` (${rows.length})` : ''}`}>
          <input
            className="search"
            placeholder="Search a student, parent, teacher or class"
            value={q}
            onChange={(e) => setQ(e.target.value)}
            aria-label="Search conversations"
          />
          {list.loading && !list.data ? (
            <Loading />
          ) : rows.length === 0 ? (
            <Empty>{search ? 'No conversation matches.' : 'No messages yet.'}</Empty>
          ) : (
            <ul className="pick-list">
              {rows.map((c) => (
                <li key={c.id}>
                  <button className={c.id === openId ? 'active' : ''} onClick={() => setOpenId(c.id)}>
                    <span className="pick-title">
                      {c.student.name} <span className="pick-sub">· {c.student.className ?? 'No class'}</span>
                    </span>
                    <span className="pick-sub">
                      {c.guardianName} ↔ {c.teacher.name}
                    </span>
                    <span className="msg-snippet">
                      <b>{c.last.fromTeacher ? 'Teacher' : 'Parent'}:</b> {c.last.body}
                    </span>
                    <span className="pick-sub">
                      {dateTimeLabel(c.last.at)} · {c.messageCount} {c.messageCount === 1 ? 'message' : 'messages'}
                    </span>
                  </button>
                </li>
              ))}
            </ul>
          )}
        </Card>

        <Card
          title={t ? `${t.student.name} · ${t.teacher.name}` : 'Conversation'}
          actions={t && <Badge tone="info">Read only</Badge>}
        >
          {!openId ? (
            <Empty>Choose a conversation on the left to read it.</Empty>
          ) : thread.loading && !t ? (
            <Loading />
          ) : thread.error ? (
            <Alert>{thread.error}</Alert>
          ) : t ? (
            <>
              <p className="muted thread-who">
                {t.teacher.name}
                {t.teacher.isClassTeacher ? ' (class teacher)' : ''} and {t.guardians.map((g) => `${g.name} (${g.relation})`).join(', ') || 'no linked parent'}
                {t.student.className ? ` · ${t.student.className}` : ''}
              </p>
              {t.replyBlockedReason && t.replyBlockedReason.startsWith('The school office') === false && (
                <Alert kind="info">{t.replyBlockedReason}</Alert>
              )}
              <div className="thread">
                {t.messages.map((m) => (
                  <div key={m.id} className={`bubble ${m.fromTeacher ? 'from-teacher' : 'from-parent'}`}>
                    <div className="bubble-head">
                      <b>{m.senderName}</b> · {m.fromTeacher ? 'teacher' : 'parent'} · {dateTimeLabel(m.createdAt)}
                    </div>
                    <div className="bubble-body">{m.body}</div>
                  </div>
                ))}
              </div>
            </>
          ) : null}
        </Card>
      </div>
    </>
  );
}
