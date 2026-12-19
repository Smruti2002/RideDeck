import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dashboard_screen.dart';

/// Optional app PIN for ride history (SDD, Security: a handlebar phone often
/// has no screen lock). Only a salted hash is kept.
class AppLock {
  static DateTime? _unlockedUntil;

  static String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static Future<bool> hasPin() async =>
      (await SharedPreferences.getInstance()).getString('pinHash') != null;

  static Future<void> setPin(String pin) async {
    final p = await SharedPreferences.getInstance();
    final r = math.Random.secure();
    final salt = List.generate(
      16,
      (_) => r.nextInt(16).toRadixString(16),
    ).join();
    await p.setString('pinSalt', salt);
    await p.setString('pinHash', _hash(salt, pin));
  }

  static Future<void> clearPin() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('pinSalt');
    await p.remove('pinHash');
  }

  static Future<bool> verify(String pin) async {
    final p = await SharedPreferences.getInstance();
    final salt = p.getString('pinSalt'), hash = p.getString('pinHash');
    if (salt == null || hash == null) return true;
    return _hash(salt, pin) == hash;
  }

  /// True if there is no PIN, it was entered in the last 5 minutes, or the
  /// rider types it now.
  static Future<bool> check(BuildContext context) async {
    if (!await hasPin()) return true;
    final until = _unlockedUntil;
    if (until != null && DateTime.now().isBefore(until)) return true;
    if (!context.mounted) return false;
    final pin = await DashboardScreen.prompt(
      context,
      'App PIN',
      'PIN for ride history',
      type: TextInputType.number,
      obscure: true,
    );
    if (pin == null) return false;
    if (await verify(pin)) {
      _unlockedUntil = DateTime.now().add(const Duration(minutes: 5));
      return true;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Wrong PIN')));
    }
    return false;
  }
}
