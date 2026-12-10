import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'help_screen.dart';

const _bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

String _age(String dob, {DateTime? now}) {
  final d = DateTime.parse(dob);
  final n = now ?? DateTime.now();
  var years = n.year - d.year;
  if (n.month < d.month || (n.month == d.month && n.day < d.day)) years--;
  return '$years years';
}

/// A child's profile: details from the school, health notes and the family's emergency contacts.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.childId, required this.color, this.photoPath});
  final String childId;
  final Color color;
  final String? photoPath;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile & health'), actions: const [HelpButton('profile-health')]),
      body: AsyncView<StudentProfile>(
        key: ValueKey(_version),
        load: () => repo.profile(widget.childId),
        builder: (context, p, reload) {
          Future<void> edit(Widget screen) async {
            final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => screen));
            if (saved == true) setState(() => _version++);
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 40),
            children: [
              Surface(
                child: Row(
                  children: [
                    KidAvatar(
                      initials: '${p.firstName[0]}${p.lastName.isEmpty ? '' : p.lastName[0]}',
                      color: widget.color,
                      photoPath: widget.photoPath,
                      size: 60,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name, style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 2),
                          Text(
                            [if (p.className != null) p.className!, 'Adm. no. ${p.admissionNo}'].join(' · '),
                            style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ---------------------------------------------------- health
              SectionHeader(
                'Health',
                action: p.canEditHealth ? 'Edit' : null,
                onAction: () => edit(EditHealthScreen(profile: p)),
              ),
              _HealthCard(p: p, onAdd: p.canEditHealth ? () => edit(EditHealthScreen(profile: p)) : null),

              // ---------------------------------------------------- contacts
              SectionHeader(
                'Emergency contacts',
                action: p.canEditContacts ? 'Edit' : null,
                onAction: () => edit(EditContactsScreen(profile: p)),
              ),
              Surface(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: p.contacts.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'No emergency contacts yet. Add the people the school should call if you cannot be reached, and who may collect your children.',
                              style: TextStyle(color: AppColors.ink2, height: 1.4),
                            ),
                            if (p.canEditContacts) ...[
                              const SizedBox(height: 12),
                              FilledButton.tonalIcon(
                                onPressed: () => edit(EditContactsScreen(profile: p)),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Add contacts'),
                              ),
                            ],
                          ],
                        ),
                      )
                    : Column(
                        children: [
                          for (final (i, c) in p.contacts.indexed) ...[
                            if (i > 0) const Divider(indent: 72, endIndent: 16),
                            ListTile(
                              contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                              leading: CircleAvatar(
                                backgroundColor: tint(AppColors.info, 0.12),
                                child: Text('${i + 1}', style: const TextStyle(color: AppColors.info, fontWeight: FontWeight.w800)),
                              ),
                              title: Text('${c.name} · ${c.relation}', style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(c.phone, style: const TextStyle(fontFeatures: tabular)),
                              trailing: c.canCollect
                                  ? const Pill('Can collect', tone: Tone.success, icon: Icons.directions_walk_rounded)
                                  : null,
                            ),
                          ],
                        ],
                      ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                child: Text(
                  'The school calls these numbers in this order. The list is shared by all your children. Only people marked "Can collect" may take them home.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4),
                ),
              ),

              // ---------------------------------------------------- details
              const SectionHeader('Details from the school'),
              Surface(
                padding: const EdgeInsets.all(18),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 16,
                  children: [
                    _Half(LabelValue('Date of birth', '${dateLabel(p.dateOfBirth)} (${_age(p.dateOfBirth)})')),
                    _Half(LabelValue('Gender', switch (p.gender) { 'male' => 'Boy', 'female' => 'Girl', _ => '—' })),
                    _Half(LabelValue('B-Form number', p.bFormNo ?? '—')),
                    _Half(LabelValue('Admitted', dateLabel(p.admittedOn))),
                    LabelValue('Home address', p.homeAddress ?? '—'),
                    if (p.previousSchool != null) LabelValue('Previous school', p.previousSchool!),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                child: Text(
                  'Something wrong here? Please tell the school office; these details are on official records.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4),
                ),
              ),
              if (p.updatedAt != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 18, 8, 0),
                  child: Text(
                    'Last updated ${whenLabel(p.updatedAt!)}${p.updatedBy == null ? '' : ' by ${p.updatedBy}'}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.faint, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Half extends StatelessWidget {
  const _Half(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(width: 140, child: child);
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({required this.p, this.onAdd});
  final StudentProfile p;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final h = p.health;
    if (h.isEmpty) {
      return Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'No health notes for ${p.firstName}. Add allergies, conditions or medicines so teachers know what to do.',
              style: const TextStyle(color: AppColors.ink2, height: 1.4),
            ),
            if (onAdd != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonalIcon(onPressed: onAdd, icon: const Icon(Icons.add_rounded), label: const Text('Add health notes')),
            ],
          ],
        ),
      );
    }
    Widget row(IconData icon, Color color, String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon, color: color, size: 38),
          const SizedBox(width: 12),
          Expanded(child: LabelValue(label, value)),
        ],
      ),
    );
    return Surface(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (h.allergies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const IconBadge(Icons.warning_amber_rounded, color: AppColors.danger, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ALLERGIES', style: Theme.of(context).textTheme.labelSmall),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [for (final a in h.allergies) Pill(categoryLabel(a), tone: Tone.danger)],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (h.conditions != null) row(Icons.monitor_heart_outlined, const Color(0xFFE11D48), 'Conditions', h.conditions!),
          if (h.medications != null) row(Icons.medication_outlined, const Color(0xFF8B5CF6), 'Medicines', h.medications!),
          if (h.bloodGroup != null) row(Icons.bloodtype_outlined, AppColors.danger, 'Blood group', h.bloodGroup!),
          if (h.doctorName != null)
            row(
              Icons.local_hospital_outlined,
              AppColors.info,
              'Family doctor',
              [h.doctorName!, if (h.doctorPhone != null) h.doctorPhone!].join(' · '),
            ),
        ],
      ),
    );
  }
}

/// Health notes form.
class EditHealthScreen extends StatefulWidget {
  const EditHealthScreen({super.key, required this.profile});
  final StudentProfile profile;

  @override
  State<EditHealthScreen> createState() => _EditHealthScreenState();
}

class _EditHealthScreenState extends State<EditHealthScreen> {
  late final h = widget.profile.health;
  late final List<String> _allergies = [...h.allergies];
  late String? _blood = h.bloodGroup;
  late final _allergy = TextEditingController();
  late final _conditions = TextEditingController(text: h.conditions ?? '');
  late final _meds = TextEditingController(text: h.medications ?? '');
  late final _doctor = TextEditingController(text: h.doctorName ?? '');
  late final _doctorPhone = TextEditingController(text: h.doctorPhone ?? '');
  bool _saving = false;

  static const _common = ['peanuts', 'nuts', 'milk', 'eggs', 'wheat', 'fish', 'dust', 'penicillin'];

  @override
  void dispose() {
    for (final c in [_allergy, _conditions, _meds, _doctor, _doctorPhone]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addAllergy(String a) {
    final v = a.trim().toLowerCase();
    if (v.isEmpty || _allergies.contains(v)) return;
    setState(() => _allergies.add(v));
    _allergy.clear();
  }

  Future<void> _save() async {
    if (_allergy.text.trim().isNotEmpty) _addAllergy(_allergy.text);
    String? opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    setState(() => _saving = true);
    try {
      await AppScope.of(context).repo.saveHealth(
        widget.profile.id,
        Health(
          allergies: _allergies,
          bloodGroup: _blood,
          conditions: opt(_conditions),
          medications: opt(_meds),
          doctorName: opt(_doctor),
          doctorPhone: opt(_doctorPhone),
        ),
      );
      if (!mounted) return;
      showSnack(context, 'Health notes saved. ${widget.profile.firstName}\'s teachers can see them.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.profile.firstName;
    return Scaffold(
      appBar: AppBar(title: Text('$first\'s health')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, 40),
        children: [
          Text('Allergies', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text(
            'The canteen refuses food with these, and teachers see them in class.',
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in _allergies)
                InputChip(
                  label: Text(categoryLabel(a)),
                  onDeleted: () => setState(() => _allergies.remove(a)),
                  deleteButtonTooltipMessage: 'Remove $a',
                ),
              for (final a in _common.where((a) => !_allergies.contains(a)))
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: Text(categoryLabel(a)),
                  onPressed: () => _addAllergy(a),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _allergy,
            decoration: InputDecoration(
              labelText: 'Another allergy',
              suffixIcon: IconButton(tooltip: 'Add allergy', icon: const Icon(Icons.add_rounded), onPressed: () => _addAllergy(_allergy.text)),
            ),
            textInputAction: TextInputAction.done,
            onSubmitted: _addAllergy,
          ),
          const SizedBox(height: Gap.xl),
          TextField(
            controller: _conditions,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Conditions', hintText: 'e.g. Asthma, uses an inhaler before sport'),
          ),
          const SizedBox(height: Gap.sm),
          TextField(
            controller: _meds,
            minLines: 1,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Medicines at school', hintText: 'What, when, and where it is kept'),
          ),
          const SizedBox(height: Gap.sm),
          Text('Blood group', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final b in _bloodGroups)
                ChoiceChip(label: Text(b), selected: _blood == b, onSelected: (on) => setState(() => _blood = on ? b : null)),
              ChoiceChip(label: const Text('Not sure'), selected: _blood == null, onSelected: (_) => setState(() => _blood = null)),
            ],
          ),
          const SizedBox(height: Gap.xl),
          TextField(
            controller: _doctor,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Family doctor (optional)'),
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _doctorPhone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Doctor\'s phone (optional)', hintText: '0300 1234567'),
          ),
          const SizedBox(height: Gap.xl),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save health notes'),
          ),
        ],
      ),
    );
  }
}

/// Emergency contacts form (shared by all the family's children).
class EditContactsScreen extends StatefulWidget {
  const EditContactsScreen({super.key, required this.profile});
  final StudentProfile profile;

  @override
  State<EditContactsScreen> createState() => _EditContactsScreenState();
}

class _ContactRow {
  _ContactRow(EmergencyContact c)
    : name = TextEditingController(text: c.name),
      relation = TextEditingController(text: c.relation),
      phone = TextEditingController(text: c.phone),
      canCollect = c.canCollect;
  final TextEditingController name;
  final TextEditingController relation;
  final TextEditingController phone;
  bool canCollect;

  void dispose() {
    name.dispose();
    relation.dispose();
    phone.dispose();
  }

  bool get blank => name.text.trim().isEmpty && relation.text.trim().isEmpty && phone.text.trim().isEmpty;
}

class _EditContactsScreenState extends State<EditContactsScreen> {
  late final List<_ContactRow> _rows = [
    for (final c in widget.profile.contacts) _ContactRow(c),
    if (widget.profile.contacts.isEmpty) _ContactRow(EmergencyContact(name: '', relation: '', phone: '', canCollect: true)),
  ];
  final _form = GlobalKey<FormState>();
  bool _saving = false;

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    // Empty cards are dropped rather than refused.
    for (final r in _rows.where((r) => r.blank).toList()) {
      _rows.remove(r);
      r.dispose();
    }
    setState(() {});
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await AppScope.of(context).repo.saveContacts(widget.profile.id, [
        for (final r in _rows)
          EmergencyContact(name: r.name.text.trim(), relation: r.relation.text.trim(), phone: r.phone.text.trim(), canCollect: r.canCollect),
      ]);
      if (!mounted) return;
      showSnack(context, 'Emergency contacts saved for all your children.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? v, String what) => (v ?? '').trim().length < 2 ? 'Write the $what' : null;

  String? _phone(String? v) =>
      RegExp(r'^\+?[0-9][0-9 -]{6,18}$').hasMatch((v ?? '').trim()) ? null : 'Use a number like 0300 1234567';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency contacts')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, 40),
          children: [
            const Text(
              'Put the first person to call at the top. This list is used for all your children.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            for (final (i, r) in _rows.indexed) ...[
              const SizedBox(height: Gap.lg),
              Surface(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text('Contact ${i + 1}', style: Theme.of(context).textTheme.titleMedium),
                        const Spacer(),
                        if (i > 0)
                          IconButton(
                            tooltip: 'Move up',
                            icon: const Icon(Icons.arrow_upward_rounded),
                            onPressed: () => setState(() => _rows.insert(i - 1, _rows.removeAt(i))),
                          ),
                        IconButton(
                          tooltip: 'Remove contact ${i + 1}',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => setState(() => _rows.removeAt(i).dispose()),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Column(
                        children: [
                          TextFormField(
                            controller: r.name,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(labelText: 'Name'),
                            validator: (v) => _required(v, 'name'),
                          ),
                          const SizedBox(height: Gap.md),
                          TextFormField(
                            controller: r.relation,
                            decoration: const InputDecoration(labelText: 'Relation', hintText: 'e.g. mother, uncle, neighbour'),
                            validator: (v) => _required(v, 'relation'),
                          ),
                          const SizedBox(height: Gap.md),
                          TextFormField(
                            controller: r.phone,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(labelText: 'Phone', hintText: '0300 1234567'),
                            validator: _phone,
                          ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: const EdgeInsets.only(left: 0, right: 8),
                      value: r.canCollect,
                      onChanged: (v) => setState(() => r.canCollect = v),
                      title: const Text('Can collect from school', style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: const Text('The school lets them take the children home'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Gap.lg),
            if (_rows.length < 6)
              OutlinedButton.icon(
                onPressed: () => setState(
                  () => _rows.add(_ContactRow(EmergencyContact(name: '', relation: '', phone: '', canCollect: false))),
                ),
                icon: const Icon(Icons.person_add_alt_rounded),
                label: const Text('Add another contact'),
              ),
            const SizedBox(height: Gap.md),
            FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save contacts')),
          ],
        ),
      ),
    );
  }
}
