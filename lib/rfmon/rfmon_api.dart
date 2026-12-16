import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

class RfmonSession {
  RfmonSession({required this.login, required this.password, this.email = ''});

  final String login;
  final String password;
  final String email;
}

class RfmonProfile {
  RfmonProfile({
    required this.email,
    required this.login,
    required this.name,
    required this.callsign,
    required this.plan,
  });

  final String email;
  final String login;
  final String name;
  final String callsign;
  final String plan;

  factory RfmonProfile.fromJson(Map<String, dynamic> json) {
    return RfmonProfile(
      email: (json['email'] ?? '').toString(),
      login: (json['login'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      callsign: (json['callsign'] ?? '').toString(),
      plan: (json['plan'] ?? '').toString(),
    );
  }
}

class RfmonBoard {
  RfmonBoard({required this.mac, required this.label, required this.latest});

  final String mac;
  final String label;
  final Map<String, Map<String, dynamic>> latest;

  Map<String, dynamic>? readings(String device) {
    final row = latest[device];
    final readings = row?['readings'];
    if (readings is Map<String, dynamic>) return readings;
    if (readings is Map) return Map<String, dynamic>.from(readings);
    return null;
  }

  String? receivedAt(String device) {
    final at = latest[device]?['received_at'];
    if (at == null || at.toString().isEmpty) return null;
    return at.toString();
  }
}

class RfmonApi {
  static const base = 'https://rfmon.tmdrake.com';
  static const _loginKey = 'rfmon_login';
  static const _passKey = 'rfmon_app_password';
  static const _emailKey = 'rfmon_email';

  static Future<RfmonSession?> saved() async {
    final prefs = await SharedPreferences.getInstance();
    final login = prefs.getString(_loginKey) ?? '';
    final password = prefs.getString(_passKey) ?? '';
    if (login.isEmpty || password.isEmpty) return null;
    return RfmonSession(
      login: login,
      password: password,
      email: prefs.getString(_emailKey) ?? '',
    );
  }

  static Future<void> forget() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_loginKey);
    await prefs.remove(_passKey);
    await prefs.remove(_emailKey);
  }

  static Future<RfmonSession> signIn(String email, String password) async {
    final body = await _post('/wp-json/rfmon/v1/session', {
      'email': email.trim(),
      'login': email.trim(),
      'password': password,
    });
    final login = (body['login'] ?? '').toString();
    final appPassword = (body['password'] ?? '').toString();
    if (login.isEmpty || appPassword.isEmpty) {
      throw RfmonApiException('The site did not return an app password.');
    }
    final session = RfmonSession(
      login: login,
      password: appPassword,
      email: (body['email'] ?? email).toString(),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_loginKey, session.login);
    await prefs.setString(_passKey, session.password);
    await prefs.setString(_emailKey, session.email);
    return session;
  }

  static Future<void> claim(RfmonSession session, String mac, String label) async {
    await _post(
      '/wp-json/rfmon/v1/claim',
      {'mac': normalizeMac(mac), 'label': label.trim()},
      session: session,
    );
  }

  static Future<List<RfmonBoard>> monitors(RfmonSession session) async {
    final body = await _get('/wp-json/rfmon/v1/monitors', session);
    final raw = body['monitors'];
    if (raw is! List) return [];
    return raw.map((item) {
      final map = Map<String, dynamic>.from(item as Map);
      final latest = <String, Map<String, dynamic>>{};
      final rawLatest = map['latest'];
      if (rawLatest is Map) {
        rawLatest.forEach((key, value) {
          if (value is Map) latest[key.toString()] = Map<String, dynamic>.from(value);
        });
      }
      return RfmonBoard(
        mac: (map['mac'] ?? '').toString(),
        label: (map['label'] ?? '').toString(),
        latest: latest,
      );
    }).toList();
  }

  static Future<RfmonProfile> profile(RfmonSession session) async {
    return RfmonProfile.fromJson(await _get('/wp-json/rfmon/v1/profile', session));
  }

  static Future<RfmonProfile> saveProfile(
    RfmonSession session, {
    required String name,
    required String callsign,
    required String email,
    String currentPassword = '',
    String newPassword = '',
  }) async {
    final body = await _post(
      '/wp-json/rfmon/v1/profile',
      {
        'name': name.trim(),
        'callsign': callsign.trim(),
        'email': email.trim(),
        'password': currentPassword,
        'new_password': newPassword,
      },
      session: session,
    );
    final saved = RfmonProfile.fromJson(body);
    if (saved.email.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_emailKey, saved.email);
    }
    return saved;
  }

  static Future<void> release(RfmonSession session, String mac) async {
    await _post(
      '/wp-json/rfmon/v1/release',
      {'mac': normalizeMac(mac)},
      session: session,
    );
  }

  static String normalizeMac(String mac) {
    final hex = mac.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();
    if (hex.length != 12) {
      throw RfmonApiException('MAC must be 12 hex characters.');
    }
    return hex;
  }

  static String formatMac(String hex) {
    final n = normalizeMac(hex);
    return [
      n.substring(0, 2),
      n.substring(2, 4),
      n.substring(4, 6),
      n.substring(6, 8),
      n.substring(8, 10),
      n.substring(10, 12),
    ].join(':');
  }

  /// ESP32 public BLE address is the station MAC plus 2.
  static String stationMacFromBle(String ble) {
    final hex = ble.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (hex.length != 12) return '';
    var n = int.parse(hex, radix: 16) - 2;
    if (n < 0) n = 0;
    return n.toRadixString(16).padLeft(12, '0').toUpperCase();
  }

  static bool nameMatchesStation(String advName, String stationMac) {
    if (stationMac.length != 12) return false;
    return advName.toLowerCase() == 'rfmon-${stationMac.substring(6).toLowerCase()}';
  }

  static Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> json, {
    RfmonSession? session,
  }) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse('$base$path'));
      req.headers.contentType = ContentType.json;
      if (session != null) req.headers.add('authorization', _basic(session));
      req.add(utf8.encode(jsonEncode(json)));
      final res = await req.close();
      return _read(res);
    } finally {
      client.close();
    }
  }

  static Future<Map<String, dynamic>> _get(String path, RfmonSession session) async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse('$base$path'));
      req.headers.add('authorization', _basic(session));
      final res = await req.close();
      return _read(res);
    } finally {
      client.close();
    }
  }

  static String _basic(RfmonSession session) {
    return 'Basic ${base64Encode(utf8.encode('${session.login}:${session.password}'))}';
  }

  static Future<Map<String, dynamic>> _read(HttpClientResponse res) async {
    final text = await res.transform(utf8.decoder).join();
    Map<String, dynamic> body = {};
    if (text.isNotEmpty) {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) body = decoded;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final message = (body['message'] ?? 'Request failed (${res.statusCode})').toString();
      throw RfmonApiException(message);
    }
    return body;
  }
}

class RfmonApiException implements Exception {
  RfmonApiException(this.message);
  final String message;
  @override
  String toString() => message;
}
