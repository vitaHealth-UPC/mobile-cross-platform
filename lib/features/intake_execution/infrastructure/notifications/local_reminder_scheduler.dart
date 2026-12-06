import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../l10n/generated/app_localizations.dart';
import '../../../../shared/infrastructure/notifications/local_notification_platform.dart';
import '../../application/ports/reminder_scheduler.dart';
import '../../application/readmodels/intake_reminder.dart';

/// [ReminderScheduler] on the platform's scheduled local notifications. The
/// alarms survive closing the app and are restored after a reboot.
final class LocalReminderScheduler implements ReminderScheduler {
  LocalReminderScheduler({
    required this._texts,
    FlutterLocalNotificationsPlugin? plugin,
    LocalNotificationPlatform? notifications,
  }) : _notifications =
           notifications ?? LocalNotificationPlatform(plugin: plugin);

  /// Texts in the app language of the adult, read when reminders change.
  final Future<AppLocalizations> Function() _texts;
  final LocalNotificationPlatform _notifications;
  FlutterLocalNotificationsPlugin get _plugin => _notifications.plugin;
  bool _launchTaken = false;

  static const _channel = 'intake_reminders';

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  static const _prefix = 'intake:';
  static const _voiceAction = 'intake_confirm_by_voice';
  static final _legacyId = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static String? _dose(String? payload) {
    if (payload == null) return null;
    if (payload.startsWith(_prefix)) {
      final id = payload.substring(_prefix.length);
      return id.isEmpty ? null : id;
    }
    return _legacyId.hasMatch(payload) ? payload : null;
  }

  Future<bool> _initialize() => _notifications.initialize();

  @override
  Stream<ReminderSelection> get opened => _notifications.responses
      .map(_selection)
      .where((selection) => selection != null)
      .cast<ReminderSelection>();

  static ReminderSelection? _selection(NotificationResponse? response) {
    final id = _dose(response?.payload);
    if (id == null) return null;
    return (intakeId: id, byVoice: response?.actionId == _voiceAction);
  }

  @override
  Future<void> prepare() async {
    if (!await _initialize()) return;
    try {
      final text = await _texts();
      await _android?.createNotificationChannel(
        AndroidNotificationChannel(
          _channel,
          text.reminderChannelName,
          description: text.reminderChannelDescription,
          importance: Importance.high,
        ),
      );
      await _android?.requestNotificationsPermission();
      await _askForExactAlarmsOnce();
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true);
      }
    } on Object {
      // Without permission the reminders inside the app still work.
    }
  }

  static const _exactAsked = 'intake_reminders.exact_alarms_asked';

  /// Since Android 14 exact alarms need "Alarms & reminders", off by default;
  /// without it a reminder may arrive up to an hour late. The system screen is
  /// opened once per install, so a refusal is not asked again on every start.
  Future<void> _askForExactAlarmsOnce() async {
    final android = _android;
    if (android == null) return;
    if (await android.canScheduleExactNotifications() ?? true) return;
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_exactAsked) ?? false) return;
    await preferences.setBool(_exactAsked, true);
    await android.requestExactAlarmsPermission();
  }

  @override
  Future<void> replaceAll(List<IntakeReminder> reminders) async {
    if (!await _initialize()) return;
    final text = await _texts();
    await _notifications.cancelPending((payload) => _dose(payload) != null);
    // Exact alarms keep the dose time; without that permission Android may
    // delay an inexact one by a few minutes.
    final exact = await _android?.canScheduleExactNotifications() ?? true;
    final mode = exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    for (final reminder in reminders) {
      final due = reminder.kind == ReminderKind.due;
      await _plugin.zonedSchedule(
        id: reminder.notificationId,
        scheduledDate: tz.TZDateTime.from(reminder.at, tz.UTC),
        title: due ? text.homeDueTitle : text.homeReinforcedTitle,
        body: due
            ? text.reminderDueBody(reminder.medicationName, reminder.dose)
            : text.reminderReinforcedBody(reminder.medicationName),
        payload: '$_prefix${reminder.intakeId}',
        androidScheduleMode: mode,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel,
            text.reminderChannelName,
            channelDescription: text.reminderChannelDescription,
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
            actions: [
              AndroidNotificationAction(
                _voiceAction,
                text.voiceTitle,
                showsUserInterface: true,
              ),
            ],
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    if (!await _initialize()) return;
    try {
      await _notifications.cancelPending((payload) => _dose(payload) != null);
      await _notifications.cancelDisplayed(
        channel: _channel,
        ownsPayload: (payload) => _dose(payload) != null,
      );
    } on Object {
      // Nothing scheduled on this platform.
    }
  }

  @override
  Future<ReminderSelection?> takeLaunchDose() async {
    if (_launchTaken || !await _initialize()) return null;
    _launchTaken = true;
    try {
      return _selection(await _notifications.launchResponse());
    } on Object {
      return null;
    }
  }
}
