import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Doctors and patients from this device's recent prescription bills, so a
/// regular is a tap away. Newest first, at most [max] each.
class RecentPrescriptions {
  RecentPrescriptions._();

  static const int max = 12;
  static const String _doctors = 'rx_recent_doctors';
  static const String _patients = 'rx_recent_patients';

  /// (name, registration no.) pairs.
  static Future<List<(String, String)>> doctors() => _load(_doctors);

  /// (name, address) pairs.
  static Future<List<(String, String)>> patients() => _load(_patients);

  /// Remember a bill's doctor and patient (moved to the front if known).
  static Future<void> remember({
    required String doctorName,
    required String doctorRegNo,
    required String patientName,
    required String patientAddress,
  }) async {
    await _add(_doctors, (doctorName.trim(), doctorRegNo.trim()));
    await _add(_patients, (patientName.trim(), patientAddress.trim()));
  }

  static Future<List<(String, String)>> _load(String key) async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    final List<String> raw = p.getStringList(key) ?? const <String>[];
    return <(String, String)>[
      for (final String r in raw)
        if (jsonDecode(r) case <dynamic>[final String a, final String b]) (a, b),
    ];
  }

  static Future<void> _add(String key, (String, String) entry) async {
    if (entry.$1.isEmpty) return;
    final List<(String, String)> list = (await _load(key))
      ..removeWhere(((String, String) e) => e.$1.toLowerCase() == entry.$1.toLowerCase())
      ..insert(0, entry);
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setStringList(key, <String>[
      for (final (String a, String b) in list.take(max)) jsonEncode(<String>[a, b]),
    ]);
  }
}
