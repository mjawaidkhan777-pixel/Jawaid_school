import PDFDocument from 'pdfkit';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

/** What a report card shows; the same data the apps get from GET /students/:id/report-cards/:examId. */
export interface ReportCardData {
  exam: { name: string; startsOn: string; endsOn: string };
  school: { name: string; motto: string | null };
  student: { name: string; admissionNo: string; dateOfBirth: string | null; className: string };
  classTeacher: string | null;
  subjects: {
    subject: string;
    maxMarks: number;
    obtained: number | null;
    absent: boolean;
    percent: number | null;
    grade: string | null;
    passed: boolean | null;
    classAverage: number | null;
    highest: number | null;
    remark: string | null;
  }[];
  total: { obtained: number; maxMarks: number; percent: number | null; grade: string | null; gradeLabel: string | null; passed: boolean | null; complete: boolean };
  positionText: string | null;
  classSize: number;
  classAverage: number | null;
  remark: { text: string; by: string | null } | null;
  attendance: { days: number; percent: number | null; present: number; absent: number; late: number; leave: number };
  gradingScale: { grade: string; min: number; label: string }[];
  passPercent: number;
}

export interface Letterhead {
  logo: Buffer | null;
  logoType: string | null;
  brandColor: string;
  phone: string | null;
  email: string | null;
  address: string | null;
}

const FONTS = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../assets/fonts');
const INK = '#17212f';
const MUTED = '#6b7686';
const LINE = '#e3e7ee';
const BAD = '#b42318';
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'June', 'July', 'Aug', 'Sept', 'Oct', 'Nov', 'Dec'];

const dateLabel = (iso: string | null) => {
  if (!iso) return '—';
  const [y, m, d] = iso.slice(0, 10).split('-').map(Number);
  return `${d} ${MONTHS[m - 1]} ${y}`;
};
const num = (n: number | null) => (n === null ? '—' : Number.isInteger(n) ? String(n) : n.toFixed(1));
const pct = (n: number | null, digits = 1) => (n === null ? '—' : n.toFixed(digits));

/** "#0B6E5F" mixed with white: the soft tint used behind the student details. */
function tint(hex: string, amount: number) {
  const c = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
  return '#' + c.map((v) => Math.round(v + (255 - v) * amount).toString(16).padStart(2, '0')).join('');
}

/** "A1 80%+ · A 70–79% · …" */
function gradesLine(scale: ReportCardData['gradingScale']) {
  const sorted = [...scale].sort((a, b) => b.min - a.min);
  return sorted
    .map((g, i) => (i === 0 ? `${g.grade} ${g.min}%+` : `${g.grade} ${g.min}–${sorted[i - 1].min - 1}%`))
    .join(' · ');
}

/**
 * Report cards as an A4 PDF, one page each, laid out like the printed card from the office portal:
 * letterhead, student details, marks by subject, the headline result, remarks and signature lines.
 */
export function reportCardsPdf(cards: ReportCardData[], head: Letterhead): Promise<Buffer> {
  const doc = new PDFDocument({ size: 'A4', margin: 40, autoFirstPage: false, info: { Title: cards.length === 1 ? `${cards[0].student.name} – ${cards[0].exam.name} report card` : 'Report cards', Author: cards[0]?.school.name ?? '' } });
  doc.registerFont('R', path.join(FONTS, 'PlusJakartaSans-Regular.ttf'));
  doc.registerFont('S', path.join(FONTS, 'PlusJakartaSans-SemiBold.ttf'));
  doc.registerFont('B', path.join(FONTS, 'PlusJakartaSans-Bold.ttf'));
  const chunks: Buffer[] = [];
  doc.on('data', (c: Buffer) => chunks.push(c));
  const done = new Promise<Buffer>((resolve) => doc.on('end', () => resolve(Buffer.concat(chunks))));
  for (const c of cards) page(doc, c, head);
  doc.end();
  return done;
}

function page(doc: PDFKit.PDFDocument, c: ReportCardData, head: Letterhead) {
  doc.addPage();
  const brand = /^#[0-9a-f]{6}$/i.test(head.brandColor) ? head.brandColor : '#0B6E5F';
  const L = 40;
  const R = doc.page.width - 40;
  const W = R - L;
  let y = 40;

  // ---- letterhead
  let textX = L;
  if (head.logo && /png|jpe?g/i.test(head.logoType ?? '')) {
    try {
      doc.image(head.logo, L, y, { fit: [58, 58], align: 'center', valign: 'center' });
      textX = L + 72;
    } catch {
      // A logo pdfkit cannot read is left out rather than failing the card.
    }
  }
  const rightW = 170;
  doc.font('B').fontSize(19).fillColor(INK).text(c.school.name, textX, y + 2, { width: R - rightW - textX - 10 });
  let ty = doc.y + 1;
  if (c.school.motto) {
    doc.font('R').fontSize(10).fillColor(MUTED).text(c.school.motto, textX, ty, { width: R - rightW - textX - 10 });
    ty = doc.y + 2;
  }
  const contact = [head.address, head.phone, head.email].filter(Boolean).join(' · ');
  if (contact) doc.font('R').fontSize(8.5).fillColor(MUTED).text(contact, textX, ty, { width: R - rightW - textX - 10 });
  const leftBottom = Math.max(doc.y, y + 58);

  doc.font('B').fontSize(7.5).fillColor(brand).text('REPORT CARD', R - rightW, y + 6, { width: rightW, align: 'right', characterSpacing: 1.2 });
  doc.font('B').fontSize(15).fillColor(INK).text(c.exam.name, R - rightW, doc.y + 1, { width: rightW, align: 'right' });
  doc.font('R').fontSize(8.5).fillColor(MUTED).text(`${dateLabel(c.exam.startsOn)} – ${dateLabel(c.exam.endsOn)}`, R - rightW, doc.y + 1, { width: rightW, align: 'right' });
  y = Math.max(leftBottom, doc.y) + 12;
  doc.rect(L, y, W, 2.2).fill(brand);
  y += 14;

  // ---- student details
  const info: [string, string][] = [
    ['STUDENT', c.student.name],
    ['CLASS', c.student.className],
    ['ADMISSION NO.', c.student.admissionNo],
    ['DATE OF BIRTH', dateLabel(c.student.dateOfBirth)],
    ['CLASS TEACHER', c.classTeacher ?? '—'],
  ];
  doc.roundedRect(L, y, W, 46, 8).fill(tint(brand, 0.93));
  const colW = W / info.length;
  info.forEach(([label, value], i) => {
    const x = L + 12 + i * colW;
    doc.font('S').fontSize(6.8).fillColor(MUTED).text(label, x, y + 10, { width: colW - 14, characterSpacing: 0.8 });
    doc.font('B').fontSize(10).fillColor(INK).text(value, x, y + 21, { width: colW - 14, lineBreak: false, ellipsis: true });
  });
  y += 46 + 14;

  // ---- marks table
  const cols: { title: string; w: number; align: 'left' | 'right' | 'center' }[] = [
    { title: 'Subject', w: 100, align: 'left' },
    { title: 'Total', w: 40, align: 'right' },
    { title: 'Obtained', w: 60, align: 'right' },
    { title: '%', w: 40, align: 'right' },
    { title: 'Grade', w: 44, align: 'center' },
    { title: 'Class avg', w: 60, align: 'right' },
    { title: 'Highest', w: 48, align: 'right' },
    { title: "Teacher's note", w: 0, align: 'left' },
  ];
  cols[cols.length - 1].w = W - cols.reduce((t, k) => t + k.w, 0);
  const cell = (text: string, i: number, top: number, font = 'R', color = INK, size = 9.5) => {
    const x = L + cols.slice(0, i).reduce((t, k) => t + k.w, 0);
    doc.font(font).fontSize(size).fillColor(color).text(text, x + 7, top, { width: cols[i].w - 14, align: cols[i].align });
  };
  doc.rect(L, y, W, 22).fill(brand);
  cols.forEach((k, i) => cell(k.title, i, y + 6.5, 'S', '#ffffff', 8.5));
  y += 22;
  for (const s of c.subjects) {
    const note = s.remark ?? '';
    doc.font('R').fontSize(8.5);
    const noteH = note ? doc.heightOfString(note, { width: cols[7].w - 14 }) : 0;
    const h = Math.max(22, noteH + 12);
    const top = y + (h - 11) / 2;
    const failed = s.passed === false;
    cell(s.subject, 0, top);
    cell(num(s.maxMarks), 1, top);
    cell(s.absent ? 'Absent' : num(s.obtained), 2, top, 'R', s.absent ? BAD : INK);
    cell(pct(s.percent), 3, top);
    cell(s.grade ?? '—', 4, top, 'B', failed ? BAD : INK);
    cell(s.classAverage === null ? '—' : `${Math.round(s.classAverage)}%`, 5, top);
    cell(num(s.highest), 6, top);
    if (note) cell(note, 7, y + 6, 'R', '#4a5567', 8.5);
    y += h;
    doc.rect(L, y - 0.5, W, 0.6).fill(LINE);
  }
  doc.rect(L, y, W, 1.4).fill(INK);
  const totTop = y + 7;
  cell('Total', 0, totTop, 'B');
  cell(num(c.total.maxMarks), 1, totTop, 'B');
  cell(num(c.total.obtained), 2, totTop, 'B');
  cell(pct(c.total.percent), 3, totTop, 'B');
  cell(c.total.grade ?? '—', 4, totTop, 'B');
  cell(c.classAverage === null ? '' : `${Math.round(c.classAverage)}%`, 5, totTop, 'B');
  y += 34;

  // ---- headline result
  const att = c.attendance;
  const stats: [string, string, string, string][] = [
    ['GRADE', c.total.grade ?? '—', c.total.gradeLabel ?? '', brand],
    ['PERCENTAGE', c.total.percent === null ? '—' : `${c.total.percent.toFixed(1)}%`, `${num(c.total.obtained)} / ${num(c.total.maxMarks)}`, brand],
    ['POSITION', c.positionText ?? '—', c.positionText ? `out of ${c.classSize}` : 'not ranked', brand],
    [
      'RESULT',
      c.total.passed === null ? '—' : c.total.passed ? 'Pass' : 'Not passed',
      c.total.passed ? 'all subjects' : c.total.passed === false ? `pass mark ${c.passPercent}% per subject` : '',
      c.total.passed === false ? BAD : brand,
    ],
    ['ATTENDANCE', att.percent === null ? '—' : `${att.percent.toFixed(1)}%`, att.days ? `${att.present + att.late} of ${att.days} days` : 'not recorded', brand],
  ];
  const gap = 8;
  const boxW = (W - gap * (stats.length - 1)) / stats.length;
  stats.forEach(([label, value, sub, color], i) => {
    const x = L + i * (boxW + gap);
    doc.roundedRect(x, y, boxW, 58, 7).lineWidth(0.8).strokeColor(LINE).stroke();
    doc.font('S').fontSize(6.8).fillColor(MUTED).text(label, x, y + 9, { width: boxW, align: 'center', characterSpacing: 0.8 });
    doc.font('B').fontSize(value.length > 6 ? 14 : 18).fillColor(color).text(value, x + 4, y + 20, { width: boxW - 8, align: 'center', lineBreak: false });
    doc.font('R').fontSize(7.8).fillColor(MUTED).text(sub, x + 4, y + 42, { width: boxW - 8, align: 'center', lineBreak: false, ellipsis: true });
  });
  y += 58 + 12;

  // ---- remarks
  if (c.remark) {
    doc.font('R').fontSize(10);
    const textH = doc.heightOfString(c.remark.text, { width: W - 28 });
    const h = textH + 34 + (c.remark.by ? 12 : 0);
    doc.roundedRect(L, y, W, h, 8).lineWidth(0.8).strokeColor(LINE).stroke();
    doc.font('S').fontSize(6.8).fillColor(MUTED).text("CLASS TEACHER'S REMARKS", L + 14, y + 10, { characterSpacing: 0.8 });
    doc.font('R').fontSize(10).fillColor(INK).text(c.remark.text, L + 14, y + 22, { width: W - 28, lineGap: 1.5 });
    if (c.remark.by) doc.font('R').fontSize(8.5).fillColor(MUTED).text(`— ${c.remark.by}`, L + 14, doc.y + 2, { width: W - 28, align: 'right' });
    y += h + 12;
  }

  // ---- how grades work
  if (c.gradingScale.length) {
    doc.font('B').fontSize(8).fillColor(MUTED).text('Grades: ', L, y, { continued: true })
      .font('R').text(`${gradesLine(c.gradingScale)}. Pass mark ${c.passPercent}% per subject.`, { width: W });
  }

  // ---- signatures, at the foot of the page
  const sy = doc.page.height - 40 - 46;
  const sigW = (W - 2 * 24) / 3;
  ['Class teacher', 'Principal', 'Parent / guardian'].forEach((label, i) => {
    const x = L + i * (sigW + 24);
    doc.rect(x, sy, sigW, 0.8).fill(INK);
    doc.font('R').fontSize(8.5).fillColor(MUTED).text(label, x, sy + 6, { width: sigW, align: 'center' });
  });
  doc.font('R').fontSize(7).fillColor('#a3acb9')
    .text(`${c.school.name} · ${c.student.name} · ${c.student.admissionNo} · ${c.exam.name}`, L, doc.page.height - 40 - 10, { width: W, align: 'center', lineBreak: false });
}
