import '../api/api_client.dart';

class Contact {
  Contact({required this.name, required this.relation, required this.phone, required this.canCollect});
  final String name;
  final String relation;
  final String phone;
  final bool canCollect;
}

/// What a teacher sees about a child: health first, then who to call.
class ProfileView {
  ProfileView({
    required this.name,
    required this.className,
    required this.admissionNo,
    required this.dateOfBirth,
    required this.allergies,
    required this.bloodGroup,
    required this.conditions,
    required this.medications,
    required this.doctor,
    required this.guardians,
    required this.contacts,
  });
  final String name;
  final String? className;
  final String admissionNo;
  final String dateOfBirth;
  final List<String> allergies;
  final String? bloodGroup;
  final String? conditions;
  final String? medications;
  final String? doctor;
  final List<({String name, String relation, String? phone})> guardians;
  final List<Contact> contacts;

  bool get hasHealthNotes => allergies.isNotEmpty || conditions != null || medications != null;

  factory ProfileView.fromJson(Map<String, dynamic> j) {
    final s = j['student'] as Map<String, dynamic>;
    final h = j['health'] as Map<String, dynamic>;
    final f = j['family'] as Map<String, dynamic>;
    return ProfileView(
      name: '${s['firstName']} ${s['lastName']}',
      className: s['className'] as String?,
      admissionNo: s['admissionNo'] as String,
      dateOfBirth: s['dateOfBirth'] as String,
      allergies: [for (final a in h['allergies'] as List) a as String],
      bloodGroup: h['bloodGroup'] as String?,
      conditions: h['conditions'] as String?,
      medications: h['medications'] as String?,
      doctor: h['doctorName'] == null ? null : [h['doctorName'], if (h['doctorPhone'] != null) h['doctorPhone']].join(' · '),
      guardians: [
        for (final g in f['guardians'] as List)
          (name: (g as Map)['name'] as String, relation: g['relation'] as String, phone: g['phone'] as String?),
      ],
      contacts: [
        for (final c in j['contacts'] as List)
          Contact(
            name: (c as Map)['name'] as String,
            relation: c['relation'] as String,
            phone: c['phone'] as String,
            canCollect: c['canCollect'] as bool? ?? false,
          ),
      ],
    );
  }
}

/// One child with health notes, for the class list.
class HealthNote {
  HealthNote({required this.id, required this.name, required this.allergies, this.conditions, this.medications, this.firstContact});
  final String id;
  final String name;
  final List<String> allergies;
  final String? conditions;
  final String? medications;
  final String? firstContact;

  factory HealthNote.fromJson(Map<String, dynamic> j) => HealthNote(
        id: j['id'] as String,
        name: j['name'] as String,
        allergies: [for (final a in j['allergies'] as List) a as String],
        conditions: j['conditions'] as String?,
        medications: j['medications'] as String?,
        firstContact: j['firstContact'] as String?,
      );
}

class Profiles {
  Profiles(this.api);
  final ApiClient api;

  Future<ProfileView> profile(String studentId) async =>
      ProfileView.fromJson(await api.get('/students/$studentId/profile') as Map<String, dynamic>);

  Future<List<HealthNote>> classHealth(String classId) async =>
      [for (final j in await api.get('/classes/$classId/health') as List) HealthNote.fromJson(j as Map<String, dynamic>)];
}
