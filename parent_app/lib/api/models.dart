// Plain data classes for API responses. Money is in minor units (paisa).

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
    if (type == 'topup') return 'Top-up';
    if (type == 'purchase' && items.isNotEmpty) {
      return items.map((i) => '${i['qty']}× ${i['name']}').join(', ');
    }
    return type[0].toUpperCase() + type.substring(1);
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
  });
  final String id;
  final String category; // fees | wallet | attendance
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
