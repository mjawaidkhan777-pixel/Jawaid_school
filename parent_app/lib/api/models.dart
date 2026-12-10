// Plain data classes for API responses. Money is in minor units (paisa).

import '../l10n/l10n.dart';

int _int(dynamic v) => v == null ? 0 : (v is int ? v : (v as num).toInt());
int? _intOrNull(dynamic v) => v == null ? null : _int(v);
List<String> _strings(dynamic v) =>
    v == null ? const [] : (v as List).map((e) => e.toString()).toList();
DateTime? _date(dynamic v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

class SessionUser {
  SessionUser({required this.id, required this.name, required this.role});
  final String id;
  final String name;
  final String role;

  factory SessionUser.fromJson(Map<String, dynamic> j) => SessionUser(
    id: j['id'] as String,
    name: j['name'] as String,
    role: j['role'] as String,
  );
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'role': role};
}

/// The school's name, logo, colour and contact details, shown throughout the app.
class School {
  School({
    required this.id,
    required this.name,
    this.shortName,
    this.motto,
    this.brandColor,
    this.logoPath,
    this.phone,
    this.email,
    this.address,
  });
  final String id;
  final String name;
  final String? shortName;
  final String? motto;
  final String? brandColor; // "#0B6E5F"
  final String? logoPath; // API path, public
  final String? phone;
  final String? email;
  final String? address;

  String get initials => (shortName?.isNotEmpty ?? false)
      ? shortName!
      : name
            .split(' ')
            .where((w) => w.isNotEmpty && w[0].toUpperCase() == w[0])
            .map((w) => w[0])
            .take(3)
            .join();

  factory School.fromJson(Map<String, dynamic> j) => School(
    id: j['schoolId'] as String,
    name: j['schoolName'] as String,
    shortName: j['shortName'] as String?,
    motto: j['motto'] as String?,
    brandColor: j['brandColor'] as String?,
    logoPath: j['logoUrl'] as String?,
    phone: j['phone'] as String?,
    email: j['email'] as String?,
    address: j['address'] as String?,
  );
  Map<String, dynamic> toJson() => {
    'schoolId': id,
    'schoolName': name,
    'shortName': shortName,
    'motto': motto,
    'brandColor': brandColor,
    'logoUrl': logoPath,
    'phone': phone,
    'email': email,
    'address': address,
  };
}

class Child {
  Child({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.admissionNo,
    required this.className,
    required this.allergies,
    required this.walletBalanceMinor,
    required this.dailyLimitMinor,
    required this.activeCardId,
    required this.lastScanKind,
    required this.lastScanAt,
    this.photoPath,
  });

  final String? photoPath;
  final String id;
  final String firstName;
  final String lastName;
  final String admissionNo;
  final String? className;
  final List<String> allergies;
  final int walletBalanceMinor;
  final int? dailyLimitMinor;
  final String? activeCardId;
  final String? lastScanKind;
  final DateTime? lastScanAt;

  String get name => '$firstName $lastName';
  String get initials =>
      '${firstName.isNotEmpty ? firstName[0] : ''}${lastName.isNotEmpty ? lastName[0] : ''}';

  factory Child.fromJson(Map<String, dynamic> j) => Child(
    id: j['id'] as String,
    firstName: j['first_name'] as String,
    lastName: j['last_name'] as String,
    admissionNo: j['admission_no'] as String,
    className: j['class_name'] as String?,
    allergies: _strings(j['allergies']),
    walletBalanceMinor: _int(j['wallet_balance_minor']),
    dailyLimitMinor: _intOrNull(j['daily_limit_minor']),
    activeCardId: j['active_card_id'] as String?,
    lastScanKind: j['last_scan_kind'] as String?,
    lastScanAt: _date(j['last_scan_at']),
    photoPath: j['photo_url'] as String?,
  );
}

class Invoice {
  Invoice({
    required this.id,
    required this.voucherNo,
    required this.period,
    required this.status,
    required this.dueDate,
    required this.totalMinor,
    required this.paidMinor,
    required this.siblingPosition,
    required this.studentId,
    required this.studentName,
    required this.siblingDiscountMinor,
  });

  final String id;
  final String voucherNo;
  final String period; // YYYY-MM-DD, first of month
  final String status; // unpaid | partial | paid
  final String dueDate;
  final int totalMinor;
  final int paidMinor;
  final int siblingPosition;
  final String studentId;
  final String studentName;
  final int siblingDiscountMinor;

  int get outstandingMinor => totalMinor - paidMinor;
  bool get isOpen => status == 'unpaid' || status == 'partial';

  factory Invoice.fromJson(Map<String, dynamic> j) => Invoice(
    id: j['id'] as String,
    voucherNo: j['voucher_no'] as String,
    period: j['period'] as String,
    status: j['status'] as String,
    dueDate: j['due_date'] as String,
    totalMinor: _int(j['total_minor']),
    paidMinor: _int(j['paid_minor']),
    siblingPosition: _int(j['sibling_position']),
    studentId: j['student_id'] as String,
    studentName: j['student_name'] as String,
    siblingDiscountMinor: _int(j['sibling_discount_minor']),
  );
}

class InvoiceSummary {
  InvoiceSummary({
    required this.outstandingMinor,
    required this.nextDueDate,
    required this.invoices,
  });
  final int outstandingMinor;
  final String? nextDueDate;
  final List<Invoice> invoices;

  List<Invoice> get open => invoices.where((i) => i.isOpen).toList();

  factory InvoiceSummary.fromJson(Map<String, dynamic> j) => InvoiceSummary(
    outstandingMinor: _int(j['outstandingMinor']),
    nextDueDate: j['nextDueDate'] as String?,
    invoices: (j['invoices'] as List)
        .map((e) => Invoice.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class InvoiceLine {
  InvoiceLine({
    required this.kind,
    required this.description,
    required this.amountMinor,
  });
  final String kind; // charge | sibling_discount | scholarship
  final String description;
  final int amountMinor;
  bool get isDiscount => amountMinor < 0;

  factory InvoiceLine.fromJson(Map<String, dynamic> j) => InvoiceLine(
    kind: j['kind'] as String,
    description: j['description'] as String,
    amountMinor: _int(j['amount_minor']),
  );
}

class InvoiceDetail {
  InvoiceDetail({
    required this.id,
    required this.voucherNo,
    required this.period,
    required this.status,
    required this.dueDate,
    required this.totalMinor,
    required this.paidMinor,
    required this.siblingPosition,
    required this.studentName,
    required this.admissionNo,
    required this.lines,
  });

  final String id;
  final String voucherNo;
  final String period;
  final String status;
  final String dueDate;
  final int totalMinor;
  final int paidMinor;
  final int siblingPosition;
  final String studentName;
  final String admissionNo;
  final List<InvoiceLine> lines;

  int get outstandingMinor => totalMinor - paidMinor;

  factory InvoiceDetail.fromJson(Map<String, dynamic> j) => InvoiceDetail(
    id: j['id'] as String,
    voucherNo: j['voucher_no'] as String,
    period: j['period'] as String,
    status: j['status'] as String,
    dueDate: j['due_date'] as String,
    totalMinor: _int(j['total_minor']),
    paidMinor: _int(j['paid_minor']),
    siblingPosition: _int(j['sibling_position']),
    studentName: j['student_name'] as String,
    admissionNo: j['admission_no'] as String,
    lines: (j['lines'] as List)
        .map((e) => InvoiceLine.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class WalletTxn {
  WalletTxn({
    required this.id,
    required this.type,
    required this.amountMinor,
    required this.balanceAfter,
    required this.items,
    required this.offline,
    required this.flagged,
    required this.occurredAt,
  });
  final String id;
  final String type; // topup | purchase | refund | adjustment
  final int amountMinor;
  final int balanceAfter;
  final List<Map<String, dynamic>> items;
  final bool offline;
  final String? flagged;
  final DateTime occurredAt;

  String get title {
    if (type == 'topup') return tr('Top-up');
    if (type == 'purchase' && items.isNotEmpty) {
      return items.map((i) => '${i['qty']}× ${i['name']}').join(', ');
    }
    return tr(type[0].toUpperCase() + type.substring(1));
  }

  factory WalletTxn.fromJson(Map<String, dynamic> j) {
    final raw = j['items'];
    return WalletTxn(
      id: j['id'] as String,
      type: j['type'] as String,
      amountMinor: _int(j['amount_minor']),
      balanceAfter: _int(j['balance_after']),
      items: raw is List ? raw.cast<Map<String, dynamic>>() : const [],
      offline: j['offline'] as bool? ?? false,
      flagged: j['flagged'] as String?,
      occurredAt: _date(j['occurred_at'])!,
    );
  }
}

class Wallet {
  Wallet({
    required this.balanceMinor,
    required this.dailyLimitMinor,
    required this.pinThresholdMinor,
    required this.pinSet,
    required this.blockedCategories,
    required this.blockedItemIds,
    required this.transactions,
  });

  final int balanceMinor;
  final int? dailyLimitMinor;
  final int? pinThresholdMinor;
  final bool pinSet;
  final List<String> blockedCategories;
  final List<String> blockedItemIds;
  final List<WalletTxn> transactions;

  factory Wallet.fromJson(Map<String, dynamic> j) => Wallet(
    balanceMinor: _int(j['balance_minor']),
    dailyLimitMinor: _intOrNull(j['daily_limit_minor']),
    pinThresholdMinor: _intOrNull(j['pin_threshold_minor']),
    pinSet: j['pin_set'] as bool? ?? false,
    blockedCategories: _strings(j['blocked_categories']),
    blockedItemIds: _strings(j['blocked_item_ids']),
    transactions: ((j['transactions'] as List?) ?? const [])
        .map((e) => WalletTxn.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class CanteenItem {
  CanteenItem({
    required this.id,
    required this.name,
    required this.category,
    required this.priceMinor,
    required this.allergens,
  });
  final String id;
  final String name;
  final String category;
  final int priceMinor;
  final List<String> allergens;

  factory CanteenItem.fromJson(Map<String, dynamic> j) => CanteenItem(
    id: j['id'] as String,
    name: j['name'] as String,
    category: j['category'] as String,
    priceMinor: _int(j['price_minor']),
    allergens: _strings(j['allergens']),
  );
}

class ScanEvent {
  ScanEvent({
    required this.kind,
    required this.location,
    required this.scannedAt,
  });
  final String kind;
  final String? location;
  final DateTime scannedAt;

  factory ScanEvent.fromJson(Map<String, dynamic> j) => ScanEvent(
    kind: j['kind'] as String,
    location: j['location'] as String?,
    scannedAt: _date(j['scanned_at'])!,
  );
}

class AppNotification {
  AppNotification({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.read,
    this.conversationId,
  });
  final String id;
  final String category; // fees | wallet | attendance | message …
  /// For 'message' alerts: the conversation to open.
  final String? conversationId;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool read;

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
    id: j['id'] as String,
    category: j['category'] as String,
    title: j['title'] as String,
    body: j['body'] as String,
    createdAt: _date(j['created_at'])!,
    read: j['read_at'] != null,
    conversationId:
        (j['data'] as Map<String, dynamic>?)?['conversationId'] as String?,
  );
}

/// A pending payment (pay-all batch or wallet top-up) the parent completes at the gateway.
class PendingPayment {
  PendingPayment({
    required this.reference,
    required this.amountMinor,
    required this.checkoutUrl,
    required this.demoPayments,
    this.voucherCount,
  });
  final String reference;
  final int amountMinor;
  final String? checkoutUrl;
  final bool demoPayments;
  final int? voucherCount;
}

// ---------------------------------------------------------------- academics

/// One piece of homework for a class. [studentIds] are the parent's children in that class.
class Homework {
  Homework({
    required this.id,
    required this.subject,
    required this.title,
    this.details,
    required this.assignedOn,
    required this.dueOn,
    required this.className,
    this.teacherName,
    required this.studentIds,
  });
  final String id;
  final String subject;
  final String title;
  final String? details;
  final String assignedOn; // YYYY-MM-DD
  final String dueOn; // YYYY-MM-DD
  final String className;
  final String? teacherName;
  final List<String> studentIds;

  factory Homework.fromJson(Map<String, dynamic> j) => Homework(
    id: j['id'] as String,
    subject: j['subject'] as String,
    title: j['title'] as String,
    details: j['details'] as String?,
    assignedOn: j['assigned_on'] as String,
    dueOn: j['due_on'] as String,
    className: j['class_name'] as String? ?? '',
    teacherName: j['teacher_name'] as String?,
    studentIds: _strings(j['student_ids']),
  );
}

class AttendanceSummary {
  AttendanceSummary({
    required this.present,
    required this.absent,
    required this.late,
    required this.leave,
    required this.days,
    this.percent,
  });
  final int present, absent, late, leave, days;

  /// Present + late, out of marked days. Null when nothing is marked yet.
  final double? percent;

  factory AttendanceSummary.fromJson(Map<String, dynamic> j) =>
      AttendanceSummary(
        present: _int(j['present']),
        absent: _int(j['absent']),
        late: _int(j['late']),
        leave: _int(j['leave']),
        days: _int(j['days']),
        percent: (j['percent'] as num?)?.toDouble(),
      );
}

class AttendanceDay {
  AttendanceDay({required this.date, required this.status, this.note});
  final String date; // YYYY-MM-DD
  final String status; // present | absent | late | leave
  final String? note;
}

class AttendanceMonth {
  AttendanceMonth({
    required this.month,
    required this.days,
    required this.holidays,
    required this.summary,
    required this.yearSummary,
  });
  final String month; // YYYY-MM
  final Map<String, AttendanceDay> days; // by date
  final List<SchoolEvent> holidays;
  final AttendanceSummary summary;
  final AttendanceSummary yearSummary;

  factory AttendanceMonth.fromJson(Map<String, dynamic> j) => AttendanceMonth(
    month: j['month'] as String,
    days: {
      for (final d in (j['days'] as List).cast<Map<String, dynamic>>())
        d['date'] as String: AttendanceDay(
          date: d['date'] as String,
          status: d['status'] as String,
          note: d['note'] as String?,
        ),
    },
    holidays: (j['holidays'] as List)
        .map((e) => SchoolEvent.fromJson(e as Map<String, dynamic>))
        .toList(),
    summary: AttendanceSummary.fromJson(j['summary'] as Map<String, dynamic>),
    yearSummary: AttendanceSummary.fromJson(
      j['yearSummary'] as Map<String, dynamic>,
    ),
  );

  /// The holiday covering [date], if any.
  SchoolEvent? holidayOn(String date) {
    for (final h in holidays) {
      if (date.compareTo(h.startsOn) >= 0 && date.compareTo(h.endsOn) <= 0) {
        return h;
      }
    }
    return null;
  }
}

class Notice {
  Notice({
    required this.id,
    required this.title,
    required this.body,
    required this.pinned,
    required this.createdAt,
    this.className,
    this.author,
  });
  final String id;
  final String title;
  final String body;
  final bool pinned;
  final DateTime createdAt;
  final String? className; // null = whole school
  final String? author;

  factory Notice.fromJson(Map<String, dynamic> j) => Notice(
    id: j['id'] as String,
    title: j['title'] as String,
    body: j['body'] as String,
    pinned: j['pinned'] as bool? ?? false,
    createdAt: _date(j['created_at'])!,
    className: j['class_name'] as String?,
    author: j['author'] as String?,
  );
}

/// An entry in the school calendar.
class SchoolEvent {
  SchoolEvent({
    required this.title,
    required this.kind,
    required this.startsOn,
    required this.endsOn,
    this.details,
  });
  final String title;
  final String kind; // holiday | exam | event | meeting
  final String startsOn;
  final String endsOn;
  final String? details;

  bool get multiDay => endsOn != startsOn;

  factory SchoolEvent.fromJson(Map<String, dynamic> j) => SchoolEvent(
    title: j['title'] as String,
    kind: j['kind'] as String,
    startsOn: j['starts_on'] as String,
    endsOn: j['ends_on'] as String,
    details: j['details'] as String?,
  );
}

double? _num(Object? v) => v == null ? null : (v as num).toDouble();

/// One line in a child's list of report cards.
class ReportCardSummary {
  ReportCardSummary({
    required this.examId,
    required this.name,
    required this.startsOn,
    required this.endsOn,
    required this.published,
    required this.percent,
    required this.grade,
    required this.gradeLabel,
    required this.passed,
    required this.position,
    required this.classSize,
  });
  final String examId;
  final String name;
  final String startsOn;
  final String endsOn;
  final bool published;
  final double? percent;
  final String? grade;
  final String? gradeLabel;
  final bool? passed;
  final int? position;
  final int classSize;

  factory ReportCardSummary.fromJson(Map<String, dynamic> j) =>
      ReportCardSummary(
        examId: j['id'] as String,
        name: j['name'] as String,
        startsOn: j['startsOn'] as String,
        endsOn: j['endsOn'] as String,
        published: j['published'] as bool? ?? true,
        percent: _num(j['percent']),
        grade: j['grade'] as String?,
        gradeLabel: j['gradeLabel'] as String?,
        passed: j['passed'] as bool?,
        position: j['position'] as int?,
        classSize: j['classSize'] as int? ?? 0,
      );
}

class SubjectResult {
  SubjectResult({
    required this.subject,
    required this.maxMarks,
    required this.obtained,
    required this.absent,
    required this.percent,
    required this.grade,
    required this.passed,
    required this.classAverage,
    required this.highest,
    required this.remark,
  });
  final String subject;
  final double maxMarks;
  final double? obtained;
  final bool absent;
  final double? percent;
  final String? grade;
  final bool? passed;
  final double? classAverage;
  final double? highest;
  final String? remark;

  factory SubjectResult.fromJson(Map<String, dynamic> j) => SubjectResult(
    subject: j['subject'] as String,
    maxMarks: _num(j['maxMarks'])!,
    obtained: _num(j['obtained']),
    absent: j['absent'] as bool? ?? false,
    percent: _num(j['percent']),
    grade: j['grade'] as String?,
    passed: j['passed'] as bool?,
    classAverage: _num(j['classAverage']),
    highest: _num(j['highest']),
    remark: j['remark'] as String?,
  );
}

class GradeBand {
  GradeBand(this.grade, this.min, this.label);
  final String grade;
  final double min;
  final String label;
}

class ReportCard {
  ReportCard({
    required this.examName,
    required this.startsOn,
    required this.endsOn,
    required this.schoolName,
    required this.studentName,
    required this.firstName,
    required this.admissionNo,
    required this.className,
    required this.classTeacher,
    required this.subjects,
    required this.obtained,
    required this.maxMarks,
    required this.percent,
    required this.grade,
    required this.gradeLabel,
    required this.passed,
    required this.position,
    required this.positionText,
    required this.classSize,
    required this.classAverage,
    required this.remark,
    required this.remarkBy,
    required this.attendance,
    required this.scale,
    required this.passPercent,
  });
  final String examName;
  final String startsOn;
  final String endsOn;
  final String schoolName;
  final String studentName;
  final String firstName;
  final String admissionNo;
  final String className;
  final String? classTeacher;
  final List<SubjectResult> subjects;
  final double obtained;
  final double maxMarks;
  final double? percent;
  final String? grade;
  final String? gradeLabel;
  final bool? passed;
  final int? position;
  final String? positionText;
  final int classSize;
  final double? classAverage;
  final String? remark;
  final String? remarkBy;
  final AttendanceSummary attendance;
  final List<GradeBand> scale;
  final double passPercent;

  factory ReportCard.fromJson(Map<String, dynamic> j) {
    final exam = j['exam'] as Map<String, dynamic>;
    final st = j['student'] as Map<String, dynamic>;
    final total = j['total'] as Map<String, dynamic>;
    final remark = j['remark'] as Map<String, dynamic>?;
    return ReportCard(
      examName: exam['name'] as String,
      startsOn: exam['startsOn'] as String,
      endsOn: exam['endsOn'] as String,
      schoolName: (j['school'] as Map<String, dynamic>)['name'] as String,
      studentName: st['name'] as String,
      firstName: st['firstName'] as String,
      admissionNo: st['admissionNo'] as String,
      className: st['className'] as String,
      classTeacher: j['classTeacher'] as String?,
      subjects: (j['subjects'] as List)
          .map((e) => SubjectResult.fromJson(e as Map<String, dynamic>))
          .toList(),
      obtained: _num(total['obtained'])!,
      maxMarks: _num(total['maxMarks'])!,
      percent: _num(total['percent']),
      grade: total['grade'] as String?,
      gradeLabel: total['gradeLabel'] as String?,
      passed: total['passed'] as bool?,
      position: j['position'] as int?,
      positionText: j['positionText'] as String?,
      classSize: j['classSize'] as int? ?? 0,
      classAverage: _num(j['classAverage']),
      remark: remark?['text'] as String?,
      remarkBy: remark?['by'] as String?,
      attendance: AttendanceSummary.fromJson(
        j['attendance'] as Map<String, dynamic>,
      ),
      scale: [
        for (final b
            in (j['gradingScale'] as List).cast<Map<String, dynamic>>())
          GradeBand(
            b['grade'] as String,
            _num(b['min'])!,
            b['label'] as String,
          ),
      ],
      passPercent: _num(j['passPercent']) ?? 33,
    );
  }
}

class SyllabusTopic {
  SyllabusTopic({
    required this.title,
    required this.term,
    required this.doneOn,
  });
  final String title;
  final String? term;
  final String? doneOn;
  bool get done => doneOn != null;
}

class SyllabusSubject {
  SyllabusSubject({
    required this.subject,
    required this.total,
    required this.done,
    required this.percent,
    required this.next,
    required this.topics,
  });
  final String subject;
  final int total;
  final int done;
  final int percent;
  final String? next;
  final List<SyllabusTopic> topics;
}

class Syllabus {
  Syllabus({
    required this.total,
    required this.done,
    required this.percent,
    required this.subjects,
  });
  final int total;
  final int done;
  final int percent;
  final List<SyllabusSubject> subjects;

  factory Syllabus.fromJson(Map<String, dynamic> j) => Syllabus(
    total: j['total'] as int,
    done: j['done'] as int,
    percent: j['percent'] as int,
    subjects: [
      for (final s in (j['subjects'] as List).cast<Map<String, dynamic>>())
        SyllabusSubject(
          subject: s['subject'] as String,
          total: s['total'] as int,
          done: s['done'] as int,
          percent: s['percent'] as int,
          next: s['next'] as String?,
          topics: [
            for (final t in (s['topics'] as List).cast<Map<String, dynamic>>())
              SyllabusTopic(
                title: t['title'] as String,
                term: t['term'] as String?,
                doneOn: t['doneOn'] as String?,
              ),
          ],
        ),
    ],
  );
}

// ------------------------------------------------------------ messages

/// One conversation in the list: a teacher, about one child.
class Conversation {
  Conversation({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.className,
    required this.teacherName,
    required this.isClassTeacher,
    required this.lastBody,
    required this.lastAt,
    required this.lastMine,
    required this.unread,
  });
  final String id;
  final String studentId;
  final String studentName;
  final String? className;
  final String teacherName;
  final bool isClassTeacher;
  final String lastBody;
  final DateTime lastAt;
  final bool lastMine;
  final int unread;

  factory Conversation.fromJson(Map<String, dynamic> j) {
    final s = j['student'] as Map<String, dynamic>;
    final t = j['teacher'] as Map<String, dynamic>;
    final l = j['last'] as Map<String, dynamic>;
    return Conversation(
      id: j['id'] as String,
      studentId: s['id'] as String,
      studentName: s['name'] as String,
      className: s['className'] as String?,
      teacherName: t['name'] as String,
      isClassTeacher: t['isClassTeacher'] as bool? ?? false,
      lastBody: l['body'] as String,
      lastAt: _date(l['at'])!,
      lastMine: l['mine'] as bool? ?? false,
      unread: _int(j['unread']),
    );
  }
}

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.body,
    required this.createdAt,
    required this.mine,
    required this.senderName,
  });
  final String id;
  final String body;
  final DateTime createdAt;
  final bool mine;
  final String senderName;

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as String,
    body: j['body'] as String,
    createdAt: _date(j['createdAt'])!,
    mine: j['mine'] as bool? ?? false,
    senderName: j['senderName'] as String? ?? '',
  );
}

/// An open conversation with its messages.
class ChatThread {
  ChatThread({
    required this.id,
    required this.studentId,
    required this.studentFirstName,
    required this.className,
    required this.teacherName,
    required this.isClassTeacher,
    required this.canReply,
    required this.blockedReason,
    required this.seenAt,
    required this.messages,
  });
  final String id;
  final String studentId;
  final String studentFirstName;
  final String? className;
  final String teacherName;
  final bool isClassTeacher;
  final bool canReply;
  final String? blockedReason;
  final DateTime? seenAt;
  final List<ChatMessage> messages;

  factory ChatThread.fromJson(Map<String, dynamic> j) {
    final s = j['student'] as Map<String, dynamic>;
    final t = j['teacher'] as Map<String, dynamic>;
    return ChatThread(
      id: j['id'] as String,
      studentId: s['id'] as String,
      studentFirstName: s['firstName'] as String,
      className: s['className'] as String?,
      teacherName: t['name'] as String,
      isClassTeacher: t['isClassTeacher'] as bool? ?? false,
      canReply: j['canReply'] as bool? ?? false,
      blockedReason: j['replyBlockedReason'] as String?,
      seenAt: _date(j['seenAt']),
      messages: (j['messages'] as List)
          .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// A teacher the parent can write to about a child.
class TeacherContact {
  TeacherContact({
    required this.id,
    required this.name,
    required this.isClassTeacher,
    this.conversationId,
  });
  final String id;
  final String name;
  final bool isClassTeacher;
  final String? conversationId;
}

class ChildTeachers {
  ChildTeachers({
    required this.studentId,
    required this.studentName,
    required this.className,
    required this.teachers,
  });
  final String studentId;
  final String studentName;
  final String? className;
  final List<TeacherContact> teachers;

  factory ChildTeachers.fromJson(Map<String, dynamic> j) => ChildTeachers(
    studentId: j['studentId'] as String,
    studentName: j['studentName'] as String,
    className: j['className'] as String?,
    teachers: (j['teachers'] as List).map((t) {
      final m = t as Map<String, dynamic>;
      return TeacherContact(
        id: m['id'] as String,
        name: m['name'] as String,
        isClassTeacher: m['isClassTeacher'] as bool? ?? false,
        conversationId: m['conversationId'] as String?,
      );
    }).toList(),
  );
}

// ------------------------------------------------------------ profile

class EmergencyContact {
  EmergencyContact({
    required this.name,
    required this.relation,
    required this.phone,
    required this.canCollect,
  });
  String name;
  String relation;
  String phone;
  bool canCollect;

  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
    name: j['name'] as String,
    relation: j['relation'] as String,
    phone: j['phone'] as String,
    canCollect: j['canCollect'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'relation': relation,
    'phone': phone,
    'canCollect': canCollect,
  };
}

class Health {
  Health({
    required this.allergies,
    this.bloodGroup,
    this.conditions,
    this.medications,
    this.doctorName,
    this.doctorPhone,
  });
  final List<String> allergies;
  final String? bloodGroup;
  final String? conditions;
  final String? medications;
  final String? doctorName;
  final String? doctorPhone;

  bool get isEmpty =>
      allergies.isEmpty &&
      bloodGroup == null &&
      conditions == null &&
      medications == null &&
      doctorName == null;

  factory Health.fromJson(Map<String, dynamic> j) => Health(
    allergies: _strings(j['allergies']),
    bloodGroup: j['bloodGroup'] as String?,
    conditions: j['conditions'] as String?,
    medications: j['medications'] as String?,
    doctorName: j['doctorName'] as String?,
    doctorPhone: j['doctorPhone'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'allergies': allergies,
    'bloodGroup': bloodGroup,
    'conditions': conditions,
    'medications': medications,
    'doctorName': doctorName,
    'doctorPhone': doctorPhone,
  };
}

class StudentProfile {
  StudentProfile({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.admissionNo,
    required this.className,
    required this.dateOfBirth,
    required this.admittedOn,
    required this.gender,
    required this.bFormNo,
    required this.homeAddress,
    required this.previousSchool,
    required this.health,
    required this.contacts,
    required this.updatedAt,
    required this.updatedBy,
    required this.canEditHealth,
    required this.canEditContacts,
  });
  final String id;
  final String firstName;
  final String lastName;
  final String admissionNo;
  final String? className;
  final String dateOfBirth;
  final String admittedOn;
  final String? gender;
  final String? bFormNo;
  final String? homeAddress;
  final String? previousSchool;
  final Health health;
  final List<EmergencyContact> contacts;
  final DateTime? updatedAt;
  final String? updatedBy;
  final bool canEditHealth;
  final bool canEditContacts;

  String get name => '$firstName $lastName';

  factory StudentProfile.fromJson(Map<String, dynamic> j) {
    final s = j['student'] as Map<String, dynamic>;
    final u = j['updated'] as Map<String, dynamic>?;
    final can = j['canEdit'] as Map<String, dynamic>;
    return StudentProfile(
      id: s['id'] as String,
      firstName: s['firstName'] as String,
      lastName: s['lastName'] as String,
      admissionNo: s['admissionNo'] as String,
      className: s['className'] as String?,
      dateOfBirth: s['dateOfBirth'] as String,
      admittedOn: s['admittedOn'] as String,
      gender: s['gender'] as String?,
      bFormNo: s['bFormNo'] as String?,
      homeAddress: s['homeAddress'] as String?,
      previousSchool: s['previousSchool'] as String?,
      health: Health.fromJson(j['health'] as Map<String, dynamic>),
      contacts: [
        for (final c in j['contacts'] as List)
          EmergencyContact.fromJson(c as Map<String, dynamic>),
      ],
      updatedAt: _date(u?['at']),
      updatedBy: u?['by'] as String?,
      canEditHealth: can['health'] as bool? ?? false,
      canEditContacts: can['contacts'] as bool? ?? false,
    );
  }
}

/// A help guide: a few short steps and, often, a short video.
class HelpGuide {
  HelpGuide({
    required this.key,
    required this.topic,
    required this.topicKey,
    required this.title,
    this.summary,
    required this.steps,
    this.videoUrl,
    this.myAnswer,
  });
  final String key;
  final String topic;

  /// The topic in English, whatever the language: picks the icon and colour.
  final String topicKey;
  final String title;
  final String? summary;
  final List<String> steps;
  final String? videoUrl;

  /// What this person said to "Was this helpful?", if anything.
  final bool? myAnswer;

  /// Our own video file, played inside the app. Other links (YouTube…) open outside it.
  bool get playsHere =>
      videoUrl != null &&
      (videoUrl!.startsWith('/media/') ||
          videoUrl!.toLowerCase().endsWith('.mp4'));

  factory HelpGuide.fromJson(Map<String, dynamic> j) => HelpGuide(
    key: j['key'] as String,
    topic: j['topic'] as String,
    topicKey: (j['topicKey'] ?? j['topic']) as String,
    title: j['title'] as String,
    summary: j['summary'] as String?,
    steps: _strings(j['steps']),
    videoUrl: j['videoUrl'] as String?,
    myAnswer: j['myAnswer'] as bool?,
  );
}

/// One bell of the school day: a lesson period or a break. Times are "HH:MM", 24-hour.
class Bell {
  Bell({
    required this.position,
    required this.label,
    required this.startsAt,
    required this.endsAt,
    required this.isBreak,
  });
  final int position;
  final String? label;
  final String startsAt;
  final String endsAt;
  final bool isBreak;

  int get startMin => minutesOf(startsAt);
  int get endMin => minutesOf(endsAt);

  factory Bell.fromJson(Map<String, dynamic> j) => Bell(
    position: j['position'] as int,
    label: j['label'] as String?,
    startsAt: j['startsAt'] as String,
    endsAt: j['endsAt'] as String,
    isBreak: j['isBreak'] as bool? ?? false,
  );
}

/// "08:40" -> 520
int minutesOf(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

class Lesson {
  Lesson({
    required this.weekday,
    required this.position,
    required this.subject,
    this.room,
    this.teacherName,
    this.coverTeacher,
  });
  final int weekday;
  final int position;
  final String subject;
  final String? room;
  final String? teacherName;

  /// Who takes the lesson on this date because its own teacher is away.
  final String? coverTeacher;

  Lesson withCover(String name) =>
      Lesson(weekday: weekday, position: position, subject: subject, room: room, teacherName: teacherName, coverTeacher: name);

  factory Lesson.fromJson(Map<String, dynamic> j) => Lesson(
    weekday: j['weekday'] as int,
    position: j['position'] as int,
    subject: j['subject'] as String,
    room: j['room'] as String?,
    teacherName: j['teacherName'] as String?,
  );
}

/// One entry of a school day: the bell and, for a lesson period, what is taught.
class Period {
  Period(this.bell, this.lesson);
  final Bell bell;
  final Lesson? lesson;
}

/// A child's week at school, with the school's "now" so the app can show the current lesson.
class Timetable {
  Timetable({
    required this.className,
    required this.weekday,
    required this.time,
    required this.date,
    required this.days,
    required this.lessons,
    required this.holidays,
    this.covers = const [],
    DateTime? loadedAt,
  }) : loadedAt = loadedAt ?? DateTime.now();
  final String? className;

  /// Cover teachers in the coming week, while a lesson's own teacher is away.
  final List<({String date, int position, String teacherName})> covers;

  /// Today at the school: ISO weekday (1 = Monday), "HH:MM" and "YYYY-MM-DD".
  final int weekday;
  final String time;
  final String date;
  final Map<int, List<Bell>> days;
  final List<Lesson> lessons;
  final List<({String title, String startsOn, String endsOn})> holidays;
  final DateTime loadedAt;

  factory Timetable.fromJson(Map<String, dynamic> j) {
    final now = j['now'] as Map<String, dynamic>;
    return Timetable(
      className: j['className'] as String?,
      weekday: now['weekday'] as int,
      time: now['time'] as String,
      date: now['date'] as String,
      days: {
        for (final d in (j['days'] as List).cast<Map<String, dynamic>>())
          d['weekday'] as int: [
            for (final b in (d['bells'] as List).cast<Map<String, dynamic>>())
              Bell.fromJson(b),
          ],
      },
      lessons: [
        for (final s in (j['slots'] as List).cast<Map<String, dynamic>>())
          Lesson.fromJson(s),
      ],
      holidays: [
        for (final h in (j['holidays'] as List? ?? const []).cast<Map<String, dynamic>>())
          (
            title: h['title'] as String,
            startsOn: h['startsOn'] as String,
            endsOn: h['endsOn'] as String,
          ),
      ],
      covers: [
        for (final c in (j['covers'] as List? ?? const []).cast<Map<String, dynamic>>())
          (date: c['date'] as String, position: c['position'] as int, teacherName: c['teacherName'] as String),
      ],
    );
  }

  bool get isEmpty => lessons.isEmpty;
  List<int> get schoolDays => days.keys.toList()..sort();

  /// Minutes past midnight at the school right now (moves on while the screen stays open).
  int get nowMin => minutesOf(time) + DateTime.now().difference(loadedAt).inMinutes;

  List<Period> periodsOn(int weekday) {
    final d = dateOf(weekday);
    Lesson? lessonAt(Bell b) {
      final l = lessons.where((l) => l.weekday == weekday && l.position == b.position).firstOrNull;
      final cover = covers.where((c) => c.date == d && c.position == b.position).firstOrNull;
      return l != null && cover != null ? l.withCover(cover.teacherName) : l;
    }

    return [for (final b in days[weekday] ?? const <Bell>[]) Period(b, b.isBreak ? null : lessonAt(b))];
  }

  /// The date of [weekday] in the current school week, as "YYYY-MM-DD".
  String dateOf(int weekday) {
    final d = DateTime.parse('${date}T00:00:00Z').add(Duration(days: weekday - this.weekday));
    return d.toIso8601String().substring(0, 10);
  }

  /// A holiday from the school calendar on that date, if any.
  String? holidayOn(String isoDate) {
    for (final h in holidays) {
      if (h.startsOn.compareTo(isoDate) <= 0 && h.endsOn.compareTo(isoDate) >= 0) return h.title;
    }
    return null;
  }

  bool isSchoolDay(int wd) => (days[wd]?.isNotEmpty ?? false) && holidayOn(dateOf(wd)) == null;

  /// The next school day after today (wrapping into next week), or null if there is none.
  int? get nextSchoolDay {
    for (var i = 1; i <= 7; i++) {
      final wd = (weekday - 1 + i) % 7 + 1;
      // Next week's dates are past the calendar window, so only check the bell schedule there.
      final nextWeek = weekday - 1 + i >= 7;
      if ((days[wd]?.isNotEmpty ?? false) && (nextWeek || holidayOn(dateOf(wd)) == null)) return wd;
    }
    return null;
  }

  /// Which day to open on: today while school is on or about to start, otherwise the next school day.
  int get openingDay {
    final today = days[weekday];
    if (today != null && today.isNotEmpty && isSchoolDay(weekday) && nowMin < today.last.endMin) {
      return weekday;
    }
    return nextSchoolDay ?? schoolDays.firstOrNull ?? weekday;
  }

  /// The period happening now (lesson or break), today only.
  Period? get current {
    if (!isSchoolDay(weekday)) return null;
    final m = nowMin;
    for (final p in periodsOn(weekday)) {
      if (p.bell.startMin <= m && m < p.bell.endMin) return p;
    }
    return null;
  }

  /// The next lesson today that has not started yet.
  Period? get nextToday {
    if (!isSchoolDay(weekday)) return null;
    final m = nowMin;
    for (final p in periodsOn(weekday)) {
      if (p.lesson != null && p.bell.startMin > m) return p;
    }
    return null;
  }
}
