class StaffUser {
  StaffUser({required this.id, required this.name, required this.role});
  final String id;
  final String name;
  final String role;

  bool get canScanAttendance => role == 'gate' || role == 'admin' || role == 'teacher';
  bool get canSell => role == 'canteen' || role == 'admin';
  bool get canTeach => role == 'teacher' || role == 'admin';

  factory StaffUser.fromJson(Map<String, dynamic> j) => StaffUser(id: j['id'] as String, name: j['name'] as String, role: j['role'] as String);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'role': role};
}

/// A child holding an active card, as the scanner last downloaded it.
class RosterEntry {
  RosterEntry({required this.cardId, required this.studentId, required this.name, this.className, this.allergies = const []});
  final String cardId;
  final String studentId;
  final String name;
  final String? className;
  final List<String> allergies;

  factory RosterEntry.fromJson(Map<String, dynamic> j) => RosterEntry(
        cardId: j['card_id'] as String,
        studentId: j['student_id'] as String,
        name: j['name'] as String,
        className: j['class_name'] as String?,
        allergies: [for (final a in (j['allergies'] as List? ?? const [])) a as String],
      );
  Map<String, dynamic> toJson() => {'card_id': cardId, 'student_id': studentId, 'name': name, 'class_name': className, 'allergies': allergies};
}

class PosItem {
  PosItem({required this.id, required this.name, required this.category, required this.priceMinor, this.allergens = const []});
  final String id;
  final String name;
  final String category;
  final int priceMinor;
  final List<String> allergens;

  factory PosItem.fromJson(Map<String, dynamic> j) => PosItem(
        id: j['id'] as String,
        name: j['name'] as String,
        category: j['category'] as String,
        priceMinor: (j['price_minor'] as num).toInt(),
        allergens: [for (final a in (j['allergens'] as List? ?? const [])) a as String],
      );
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'category': category, 'price_minor': priceMinor, 'allergens': allergens};
}

enum Outcome { ok, duplicate, savedOffline, refused }

class ScanResult {
  ScanResult(this.outcome, {this.name, this.className, this.message, this.at});
  final Outcome outcome;
  final String? name;
  final String? className;
  final String? message;
  final DateTime? at;
}

class SaleResult {
  SaleResult(this.outcome, {this.name, this.totalMinor = 0, this.balanceAfterMinor, this.message, this.code, this.flags = const []});
  final Outcome outcome;
  final String? name;
  final int totalMinor;
  final int? balanceAfterMinor;
  final String? message;

  /// Server decline code, e.g. `pin_required`, `allergy`.
  final String? code;
  final List<String> flags;
  bool get needsPin => code == 'pin_required' || code == 'pin_incorrect';
}

/// An upload that the server refused, kept so staff can see it.
class SyncProblem {
  SyncProblem(this.what, this.error, this.at);
  final String what;
  final String error;
  final DateTime at;
}
