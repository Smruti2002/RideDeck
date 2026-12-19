import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/safety_state.dart';
import 'garage_screen.dart';

/// Safety settings: rider name, emergency contacts, home-safe check-in,
/// crash detection, medical ID and a test text (SDD, M2b). Nothing texts
/// anyone until the rider adds a contact and turns a feature on.
class SafetySettingsScreen extends StatelessWidget {
  const SafetySettingsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const SafetySettingsScreen()));

  static const _gets = {
    ContactGets.both: 'SOS and check-in',
    ContactGets.sos: 'SOS only',
    ContactGets.checkIn: 'Check-in only',
  };

  static Future<FormResult?> _form(BuildContext context, FormScreen f) =>
      Navigator.of(
        context,
      ).push<FormResult>(MaterialPageRoute(builder: (_) => f));

  static Future<void> editContact(
    BuildContext context, [
    EmergencyContact? existing,
    ({String name, String number})? picked,
  ]) async {
    final s = context.read<SafetyController>();
    final r = await _form(
      context,
      FormScreen(
        title: existing == null ? 'Add contact' : 'Edit contact',
        fields: [
          ('Name', existing?.name ?? picked?.name ?? '', false),
          ('Phone number', existing?.number ?? picked?.number ?? '', false),
        ],
        choices: _gets.values.toList(),
        choice: _gets[existing?.gets ?? ContactGets.both],
      ),
    );
    if (r == null || r.values[1].isEmpty) return;
    final gets = _gets.entries
        .firstWhere(
          (e) => e.value == r.choice,
          orElse: () => _gets.entries.first,
        )
        .key;
    if (existing != null) {
      existing
        ..name = r.values[0]
        ..number = r.values[1]
        ..gets = gets;
    } else {
      s.contacts.add(
        EmergencyContact(name: r.values[0], number: r.values[1], gets: gets),
      );
    }
    await s.save();
  }

  static Future<void> _editMedical(BuildContext context) async {
    final s = context.read<SafetyController>();
    final m = s.medical;
    final r = await _form(
      context,
      FormScreen(
        title: 'Medical ID',
        fields: [
          ('Blood group', m.bloodGroup, false),
          ('Allergies', m.allergies, false),
          ('Conditions or medicines', m.conditions, false),
          ('Emergency contact to show', m.emergencyContact, false),
        ],
        switchLabel: 'Show on the emergency screen when the phone is locked',
        switchValue: m.onLockScreen,
      ),
    );
    if (r == null) return;
    s.medical = MedicalId(
      bloodGroup: r.values[0],
      allergies: r.values[1],
      conditions: r.values[2],
      emergencyContact: r.values[3],
      onLockScreen: r.switchValue,
    );
    await s.save();
  }

  static Future<void> _editName(BuildContext context) async {
    final s = context.read<SafetyController>();
    final r = await _form(
      context,
      FormScreen(
        title: 'Your name',
        fields: [('Name used in texts', s.riderName, false)],
      ),
    );
    if (r == null) return;
    s.riderName = r.values[0];
    await s.save();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SafetyController>();
    final noContacts = s.contacts.isEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Safety')),
      body: ListView(
        children: [
          ListTile(
            key: const ValueKey('rider-name'),
            title: const Text('Your name'),
            subtitle: Text(s.riderName.isEmpty ? 'Not set' : s.riderName),
            onTap: () => _editName(context),
          ),
          const _Header('Emergency contacts'),
          for (final (i, c) in s.contacts.indexed)
            ListTile(
              key: ValueKey('contact-$i'),
              leading: const Icon(Icons.person),
              title: Text(c.name.isEmpty ? c.number : c.name),
              subtitle: Text('${c.number} · ${_gets[c.gets]}'),
              onTap: () => editContact(context, c),
              trailing: IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.delete_outline),
                onPressed: () {
                  s.contacts.remove(c);
                  s.save();
                },
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                key: const ValueKey('add-contact'),
                icon: const Icon(Icons.add),
                label: const Text('Type a number'),
                onPressed: () => editContact(context),
              ),
              TextButton.icon(
                key: const ValueKey('pick-contact'),
                icon: const Icon(Icons.contacts),
                label: const Text('Pick from contacts'),
                onPressed: () async {
                  final p = await s.bridge.pickContact();
                  if (p != null && context.mounted) {
                    await editContact(context, null, p);
                  }
                },
              ),
            ],
          ),
          const _Header('Home-safe check-in'),
          SwitchListTile(
            key: const ValueKey('checkin-switch'),
            title: const Text('Text my contacts if I don\'t arrive'),
            subtitle: Text(
              noContacts
                  ? 'Add a contact first'
                  : 'When a ride to a destination runs ${s.bufferMin} min past '
                        'its arrival time, RideDeck asks if you are OK, then '
                        'texts your location after 2 minutes.',
            ),
            value: s.checkInOn,
            onChanged: noContacts ? null : s.setCheckInOn,
          ),
          if (s.checkInOn) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: SegmentedButton<CheckInMode>(
                key: const ValueKey('checkin-mode'),
                segments: const [
                  ButtonSegment(
                    value: CheckInMode.always,
                    label: Text('On every route'),
                  ),
                  ButtonSegment(
                    value: CheckInMode.ask,
                    label: Text('Ask at start'),
                  ),
                ],
                selected: {s.checkInMode},
                onSelectionChanged: (v) {
                  s.checkInMode = v.first;
                  s.save();
                },
              ),
            ),
            ListTile(
              title: const Text('Spare time after arrival'),
              trailing: DropdownButton<int>(
                value: s.bufferMin,
                items: [
                  for (final m in const [15, 30, 45, 60, 90])
                    DropdownMenuItem(value: m, child: Text('$m min')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  s.bufferMin = v;
                  s.save();
                },
              ),
            ),
            SwitchListTile(
              title: const Text('Text when I arrive'),
              value: s.reachedText,
              onChanged: (v) {
                s.reachedText = v;
                s.save();
              },
            ),
          ],
          const _Header('Crash detection'),
          SwitchListTile(
            key: const ValueKey('crash-switch'),
            title: const Text('Detect a crash and send SOS'),
            subtitle: Text(
              noContacts
                  ? 'Add a contact first'
                  : 'Only while a ride is recording. A hard hit, a stop and no '
                        'movement start a 30 second countdown with an alarm. '
                        'If you don\'t cancel, your SOS contacts get a text '
                        'with your location.',
            ),
            value: s.crashOn,
            onChanged: noContacts ? null : s.setCrashOn,
          ),
          const _Header('Medical ID'),
          ListTile(
            key: const ValueKey('medical-edit'),
            title: const Text('Medical ID'),
            subtitle: Text(
              s.medical.isEmpty
                  ? 'Not set. Shown on the emergency screen for a helper.'
                  : [
                      if (s.medical.bloodGroup.isNotEmpty)
                        'Blood ${s.medical.bloodGroup}',
                      if (s.medical.allergies.isNotEmpty)
                        'Allergies: ${s.medical.allergies}',
                    ].join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editMedical(context),
          ),
          const _Header('Texts'),
          ListTile(
            title: Text(
              s.smsAllowed
                  ? 'RideDeck can send texts by itself'
                  : 'RideDeck will open your SMS app with the text ready',
            ),
            subtitle: s.smsAllowed
                ? null
                : const Text('Allow SMS so texts go out with no tap'),
            trailing: s.smsAllowed
                ? const Icon(Icons.check)
                : TextButton(onPressed: s.askSms, child: const Text('Allow')),
          ),
          ListTile(
            key: const ValueKey('send-test'),
            enabled: !noContacts,
            leading: const Icon(Icons.sms),
            title: const Text('Send a test text'),
            subtitle: s.sendStatus == null ? null : Text(s.sendStatus!),
            onTap: noContacts ? null : s.sendTest,
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Text(
              'This is a best-effort helper, not an emergency service. '
              'Texts need mobile signal and go out as soon as there is any. '
              'Crash detection can miss a crash or raise a false alarm. '
              'Contacts and medical details stay on this phone and are used '
              'only for these texts.',
              style: TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}
