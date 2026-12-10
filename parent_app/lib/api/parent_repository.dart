import 'dart:typed_data';

import 'api_client.dart';
import 'models.dart';

/// Every call the parent app makes to the school API.
class ParentRepository {
  ParentRepository(this.api);
  final ApiClient api;

  final Map<String, Future<Uint8List>> _photos = {};

  /// Student photo (needs the login). Cached: the path changes when the photo changes.
  Future<Uint8List> photo(String path) => _photos.putIfAbsent(
    path,
    () => api.bytes(path).catchError((Object e) {
      _photos.remove(path); // try again next time
      throw e;
    }),
  );

  /// Public URL of a school logo.
  String publicUrl(String path) => '${api.baseUrl}$path';

  Future<List<Child>> children() async =>
      (await api.get('/me/children') as List)
          .map((e) => Child.fromJson(e as Map<String, dynamic>))
          .toList();

  Future<InvoiceSummary> invoices() async => InvoiceSummary.fromJson(
    await api.get('/me/invoices') as Map<String, dynamic>,
  );

  Future<InvoiceDetail> invoice(String id) async => InvoiceDetail.fromJson(
    await api.get('/invoices/$id') as Map<String, dynamic>,
  );

  Future<Uint8List> invoiceQr(String id) => api.bytes('/invoices/$id/qr.png');

  Future<PendingPayment> payAll({List<String>? invoiceIds}) async {
    final r = await api.post('/me/payments', {
      'invoiceIds': ?invoiceIds,
    }) as Map<String, dynamic>;
    return PendingPayment(
      reference: r['reference'] as String,
      amountMinor: (r['amountMinor'] as num).toInt(),
      checkoutUrl: r['checkoutUrl'] as String?,
      demoPayments: r['demoPayments'] as bool? ?? false,
      voucherCount: (r['invoices'] as List).length,
    );
  }

  Future<PendingPayment> startTopup(String studentId, int amountMinor) async {
    final r = await api.post('/wallets/$studentId/topups', {
      'amountMinor': amountMinor,
    }) as Map<String, dynamic>;
    return PendingPayment(
      reference: r['reference'] as String,
      amountMinor: (r['amount_minor'] as num).toInt(),
      checkoutUrl: r['checkoutUrl'] as String?,
      demoPayments: r['demoPayments'] as bool? ?? false,
    );
  }

  /// pending | completed | failed | cancelled
  Future<String> paymentStatus(String reference) async =>
      ((await api.get('/me/payments/$reference'))
              as Map<String, dynamic>)['status']
          as String;

  /// Demo builds only: the server pretends the gateway confirmed the payment.
  Future<void> simulatePayment(String reference) =>
      api.post('/dev/simulate-payment', {'reference': reference});

  Future<Wallet> wallet(String studentId) async => Wallet.fromJson(
    await api.get('/wallets/$studentId') as Map<String, dynamic>,
  );

  Future<Wallet> updateWalletControls(
    String studentId,
    Map<String, Object?> changes,
  ) async => Wallet.fromJson(
    await api.put('/wallets/$studentId/controls', changes)
        as Map<String, dynamic>,
  );

  Future<List<CanteenItem>> canteenItems() async =>
      (await api.get('/me/canteen-items') as List)
          .map((e) => CanteenItem.fromJson(e as Map<String, dynamic>))
          .toList();

  Future<List<ScanEvent>> scans(String studentId) async =>
      (await api.get('/students/$studentId/scans') as List)
          .map((e) => ScanEvent.fromJson(e as Map<String, dynamic>))
          .toList();

  Future<void> blockCard(String cardId, String reason) =>
      api.post('/cards/$cardId/revoke', {'reason': reason});

  Future<List<AppNotification>> notifications() async =>
      (await api.get('/me/notifications') as List)
          .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
          .toList();

  Future<void> markAllRead() =>
      api.post('/me/notifications/read', {'all': true});

  Future<void> changePassword(String current, String next) => api.post(
    '/me/password',
    {'currentPassword': current, 'newPassword': next},
  );

  Future<List<Homework>> homework() async =>
      (await api.get('/me/homework') as List)
          .map((e) => Homework.fromJson(e as Map<String, dynamic>))
          .toList();

  /// [month] is "YYYY-MM"; null = this month.
  Future<AttendanceMonth> attendance(
    String studentId, {
    String? month,
  }) async => AttendanceMonth.fromJson(
    await api.get(
      '/students/$studentId/attendance${month == null ? '' : '?month=$month'}',
    ) as Map<String, dynamic>,
  );

  Future<List<Notice>> notices() async => (await api.get('/me/notices') as List)
      .map((e) => Notice.fromJson(e as Map<String, dynamic>))
      .toList();

  Future<List<SchoolEvent>> calendar() async =>
      (await api.get('/calendar') as List)
          .map((e) => SchoolEvent.fromJson(e as Map<String, dynamic>))
          .toList();

  Future<List<ReportCardSummary>> reportCards(String studentId) async =>
      (await api.get('/students/$studentId/report-cards') as List)
          .map((e) => ReportCardSummary.fromJson(e as Map<String, dynamic>))
          .toList();

  Future<ReportCard> reportCard(String studentId, String examId) async =>
      ReportCard.fromJson(
        await api.get('/students/$studentId/report-cards/$examId')
            as Map<String, dynamic>,
      );

  Future<Syllabus> syllabus(String studentId) async => Syllabus.fromJson(
    await api.get('/students/$studentId/syllabus') as Map<String, dynamic>,
  );

  // ------------------------------------------------------------ messages

  Future<List<Conversation>> conversations() async =>
      (await api.get('/conversations') as List)
          .map((j) => Conversation.fromJson(j as Map<String, dynamic>))
          .toList();

  Future<int> unreadMessages() async =>
      ((await api.get('/messages/unread')) as Map<String, dynamic>)['count']
          as int;

  Future<List<ChildTeachers>> teacherContacts() async =>
      ((await api.get('/messages/contacts') as Map<String, dynamic>)['children']
              as List)
          .map((j) => ChildTeachers.fromJson(j as Map<String, dynamic>))
          .toList();

  /// Opens (or starts) the conversation with a teacher about a child.
  Future<String> openConversation(String studentId, String teacherId) async =>
      ((await api.post('/conversations', {
            'studentId': studentId,
            'teacherId': teacherId,
          })) as Map<String, dynamic>)['id']
          as String;

  Future<ChatThread> thread(String id) async => ChatThread.fromJson(
    await api.get('/conversations/$id') as Map<String, dynamic>,
  );

  Future<void> sendMessage(String conversationId, String body) =>
      api.post('/conversations/$conversationId/messages', {'body': body});

  // ------------------------------------------------------------ profile

  Future<StudentProfile> profile(String studentId) async =>
      StudentProfile.fromJson(
        await api.get('/students/$studentId/profile') as Map<String, dynamic>,
      );

  Future<StudentProfile> saveHealth(String studentId, Health h) async =>
      StudentProfile.fromJson(
        await api.put('/students/$studentId/profile/health', h.toJson())
            as Map<String, dynamic>,
      );

  Future<StudentProfile> saveContacts(
    String studentId,
    List<EmergencyContact> contacts,
  ) async => StudentProfile.fromJson(
    await api.put('/students/$studentId/contacts', {
      'contacts': [for (final c in contacts) c.toJson()],
    }) as Map<String, dynamic>,
  );

  Future<List<HelpGuide>> helpGuides() async {
    final res = await api.get('/help') as Map<String, dynamic>;
    return [
      for (final g in res['guides'] as List)
        HelpGuide.fromJson(g as Map<String, dynamic>),
    ];
  }

  Future<void> helpFeedback(String key, {required bool helpful}) => api.post(
    '/help/${Uri.encodeComponent(key)}/feedback',
    {'helpful': helpful},
  );

  /// A full address for a link the server gives as a path (/media/help/pay-fees.mp4).
  String mediaUrl(String url) => url.startsWith('/')
      ? Uri.parse(api.baseUrl).resolve(url).toString()
      : url;

  Future<Timetable> timetable(String studentId) async => Timetable.fromJson(
    await api.get('/students/$studentId/timetable') as Map<String, dynamic>,
  );

  /// A 10-minute link to the report card as a PDF, for the phone's PDF viewer.
  Future<Uri> reportCardPdf(String studentId, String examId) async {
    final r = await api.post('/students/$studentId/report-cards/$examId/pdf-link') as Map<String, dynamic>;
    return Uri.parse(mediaUrl(r['url'] as String));
  }
}
