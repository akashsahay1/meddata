import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';

/// Persists lightweight user preferences and cached entitlement.
class SettingsService extends ChangeNotifier {
  static const String _kThemeMode = 'theme_mode';
  static const String _kWarningDays = 'expiry_warning_days';
  static const String _kReminderHour = 'reminder_hour';
  static const String _kReminderMinute = 'reminder_minute';
  static const String _kNotifExpiry = 'notif_expiry_enabled';
  static const String _kNotifLowStock = 'notif_low_stock_enabled';
  static const String _kOnboarded = 'onboarded';
  static const String _kPremium = 'cached_premium';
  static const String _kTrialEndsAt = 'trial_ends_at';
  static const String _kCurrency = 'currency_symbol';
  static const String _kPlanSource = 'plan_source';
  static const String _kPlanProductId = 'plan_product_id';
  static const String _kPlanEndsAt = 'plan_ends_at';

  /// Entitlement sources that mean the shop paid (or was given) a plan, as
  /// opposed to the free trial.
  static const Set<String> paidSources = <String>{
    'razorpay', 'manual', 'coupon', 'google_play',
  };

  late SharedPreferences _prefs;

  ThemeMode _themeMode = ThemeMode.system;
  int _warningDays = AppConstants.defaultExpiryWarningDays;
  int _reminderHour = 9;
  int _reminderMinute = 0;
  bool _notifExpiry = true;
  bool _notifLowStock = true;
  bool _onboarded = false;
  bool _premium = false;
  DateTime? _trialEndsAt;
  String _currency = '₹';
  String? _planSource;
  String? _planProductId;
  DateTime? _planEndsAt;

  ThemeMode get themeMode => _themeMode;
  int get warningDays => _warningDays;
  int get reminderHour => _reminderHour;
  int get reminderMinute => _reminderMinute;
  TimeOfDay get reminderTime =>
      TimeOfDay(hour: _reminderHour, minute: _reminderMinute);
  bool get notifExpiry => _notifExpiry;
  bool get notifLowStock => _notifLowStock;
  bool get onboarded => _onboarded;
  bool get isPremium => _premium;
  DateTime? get trialEndsAt => _trialEndsAt;

  /// Where the paid plan came from: razorpay (Windows/Mac), google_play
  /// (Android), manual or coupon (given by Medikabiz). Null when not paid.
  String? get planSource => _planSource;

  /// The paid plan's product id, e.g. premium_yearly. Null when not paid.
  String? get planProductId => _planProductId;

  /// When the paid plan ends; null for a lifetime plan or when not paid.
  DateTime? get planEndsAt => _planEndsAt;

  /// Calendar days until the paid plan ends (1 on the last day).
  int get planDaysLeft {
    final DateTime? end = _planEndsAt;
    if (end == null) return 0;
    final DateTime now = DateTime.now();
    final int days = DateTime(end.year, end.month, end.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    return days < 0 ? 0 : (days == 0 ? 1 : days);
  }
  String get currency => _currency;
  /// English (India): dates read day/month/year (date pickers, typed
  /// dates). The app is English only.
  Locale get locale => const Locale('en', 'IN');

  static const List<Locale> supportedLocales = <Locale>[Locale('en', 'IN')];
  /// Whether the free trial is currently active.
  bool get isTrialActive =>
      _trialEndsAt != null && _trialEndsAt!.isAfter(DateTime.now());

  /// Days remaining in the trial (0 if none / expired).
  /// Calendar days until the trial's end date (so a 7-day trial reads 7 and a
  /// few minutes of clock drift can't make it 8); 1 on the last day, 0 after.
  int get trialDaysLeft {
    final DateTime? end = _trialEndsAt;
    final DateTime now = DateTime.now();
    if (end == null || !end.isAfter(now)) return 0;
    // Rounded so a DST shift between the two midnights can't drop a day.
    final int d = (DateTime(end.year, end.month, end.day)
                .difference(DateTime(now.year, now.month, now.day))
                .inHours /
            24)
        .round();
    return d < 1 ? 1 : d;
  }

  /// The app is usable if the user has paid premium OR is within the trial.
  /// Otherwise the app is locked behind the subscribe paywall.
  bool get hasAccess => _premium || isTrialActive;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _themeMode = ThemeMode.values[_prefs.getInt(_kThemeMode) ?? 0];
    _warningDays =
        _prefs.getInt(_kWarningDays) ?? AppConstants.defaultExpiryWarningDays;
    _reminderHour = _prefs.getInt(_kReminderHour) ?? 9;
    _reminderMinute = _prefs.getInt(_kReminderMinute) ?? 0;
    _notifExpiry = _prefs.getBool(_kNotifExpiry) ?? true;
    _notifLowStock = _prefs.getBool(_kNotifLowStock) ?? true;
    _onboarded = _prefs.getBool(_kOnboarded) ?? false;
    _premium = _prefs.getBool(_kPremium) ?? false;
    final int? trialMs = _prefs.getInt(_kTrialEndsAt);
    _trialEndsAt =
        trialMs == null ? null : DateTime.fromMillisecondsSinceEpoch(trialMs);
    _planSource = _prefs.getString(_kPlanSource);
    _planProductId = _prefs.getString(_kPlanProductId);
    final int? planMs = _prefs.getInt(_kPlanEndsAt);
    _planEndsAt =
        planMs == null ? null : DateTime.fromMillisecondsSinceEpoch(planMs);
    _watchTrialEnd();
    _currency = _prefs.getString(_kCurrency) ?? '₹';
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _prefs.setInt(_kThemeMode, mode.index);
    notifyListeners();
  }

  Future<void> setWarningDays(int days) async {
    _warningDays = days;
    await _prefs.setInt(_kWarningDays, days);
    notifyListeners();
  }

  Future<void> setReminderTime(TimeOfDay t) async {
    _reminderHour = t.hour;
    _reminderMinute = t.minute;
    await _prefs.setInt(_kReminderHour, t.hour);
    await _prefs.setInt(_kReminderMinute, t.minute);
    notifyListeners();
  }

  Future<void> setNotifExpiry(bool v) async {
    _notifExpiry = v;
    await _prefs.setBool(_kNotifExpiry, v);
    notifyListeners();
  }

  Future<void> setNotifLowStock(bool v) async {
    _notifLowStock = v;
    await _prefs.setBool(_kNotifLowStock, v);
    notifyListeners();
  }

  Future<void> setOnboarded(bool v) async {
    _onboarded = v;
    await _prefs.setBool(_kOnboarded, v);
    notifyListeners();
  }

  Future<void> setPremium(bool v) async {
    _premium = v;
    await _prefs.setBool(_kPremium, v);
    notifyListeners();
  }

  /// Fires when the trial runs out, so the lock screen shows at that
  /// moment on a PC left open all day, not at the next restart.
  Timer? _trialEndTimer;

  /// Arms [_trialEndTimer] once the trial has under a day left; the app's
  /// hourly tick calls this again, so a later end is picked up in time.
  void recheckTrialEnd() => _watchTrialEnd();

  void _watchTrialEnd() {
    _trialEndTimer?.cancel();
    _trialEndTimer = null;
    final DateTime? end = _trialEndsAt;
    if (end == null) return;
    final Duration left = end.difference(DateTime.now());
    if (left.isNegative || left > const Duration(days: 1)) return;
    _trialEndTimer = Timer(left + const Duration(seconds: 1), notifyListeners);
  }

  @override
  void dispose() {
    _trialEndTimer?.cancel();
    super.dispose();
  }

  /// Caches the server's entitlement payload (GET /entitlement or the
  /// `entitlement` in /auth/me): paid premium, the trial end, and which plan
  /// is paid for and until when.
  Future<void> applyEntitlement(Map<String, dynamic> ent) async {
    final String? source = ent['source'] as String?;
    final bool paid = paidSources.contains(source) &&
        (ent['premium'] as bool? ?? false);
    await setPlan(
      source: paid ? source : null,
      productId: paid ? ent['product_id'] as String? : null,
      endsAt: paid ? _date(ent['expiry_time']) : null,
    );
    await setPremium(paid);
    final DateTime? trialEnds = _date(ent['trial_ends_at']);
    if (trialEnds != null) await setTrialEndsAt(trialEnds);
  }

  /// Caches the paid plan's details (all null when there is no paid plan).
  Future<void> setPlan({String? source, String? productId, DateTime? endsAt}) async {
    _planSource = source;
    _planProductId = productId;
    _planEndsAt = endsAt;
    if (source == null) {
      await _prefs.remove(_kPlanSource);
    } else {
      await _prefs.setString(_kPlanSource, source);
    }
    if (productId == null) {
      await _prefs.remove(_kPlanProductId);
    } else {
      await _prefs.setString(_kPlanProductId, productId);
    }
    if (endsAt == null) {
      await _prefs.remove(_kPlanEndsAt);
    } else {
      await _prefs.setInt(_kPlanEndsAt, endsAt.millisecondsSinceEpoch);
    }
    notifyListeners();
  }

  static DateTime? _date(dynamic v) =>
      v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;

  Future<void> setTrialEndsAt(DateTime? when) async {
    _trialEndsAt = when;
    _watchTrialEnd();
    if (when == null) {
      await _prefs.remove(_kTrialEndsAt);
    } else {
      await _prefs.setInt(_kTrialEndsAt, when.millisecondsSinceEpoch);
    }
    notifyListeners();
  }

  Future<void> setCurrency(String symbol) async {
    _currency = symbol;
    await _prefs.setString(_kCurrency, symbol);
    notifyListeners();
  }

}
