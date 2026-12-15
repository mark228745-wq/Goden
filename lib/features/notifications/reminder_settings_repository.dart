import 'package:flutter_timezone/flutter_timezone.dart';

import '../../core/supabase_client.dart';

class ReminderPreferences {
  const ReminderPreferences({
    required this.pushEnabled,
    required this.reminderHour,
  });

  final bool pushEnabled;
  final int reminderHour;
}

class ReminderSettingsRepository {
  Future<ReminderPreferences> getPreferences() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('Войдите в аккаунт.');

    final row = await supabase
        .from('reminder_settings')
        .select('push_enabled, remind_time')
        .eq('user_id', userId)
        .maybeSingle();
    if (row != null) {
      await supabase
          .from('reminder_settings')
          .update({'timezone': await FlutterTimezone.getLocalTimezone()})
          .eq('user_id', userId);
    }
    final time = (row?['remind_time'] as String?) ?? '09:00:00';
    final hour = int.tryParse(time.split(':').first) ?? 9;
    return ReminderPreferences(
      pushEnabled: row?['push_enabled'] as bool? ?? false,
      reminderHour: hour >= 0 && hour <= 23 ? hour : 9,
    );
  }

  Future<bool> isPushEnabled() async {
    return (await getPreferences()).pushEnabled;
  }

  Future<void> setPushEnabled(bool enabled) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('Войдите в аккаунт.');

    final existing = await supabase
        .from('reminder_settings')
        .select('user_id')
        .eq('user_id', userId)
        .maybeSingle();
    if (existing == null) {
      await supabase.from('reminder_settings').insert({
        'user_id': userId,
        'enabled': true,
        'days_before': [3, 1, 0],
        'push_enabled': enabled,
        'remind_time': '09:00:00',
        'timezone': await FlutterTimezone.getLocalTimezone(),
      });
      return;
    }

    await supabase
        .from('reminder_settings')
        .update({
          'push_enabled': enabled,
          'timezone': await FlutterTimezone.getLocalTimezone(),
        })
        .eq('user_id', userId);
  }

  Future<void> setReminderHour(int hour) async {
    if (hour < 0 || hour > 23) {
      throw ArgumentError.value(hour, 'hour', 'Must be between 0 and 23.');
    }
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('Войдите в аккаунт.');

    final time = '${hour.toString().padLeft(2, '0')}:00:00';
    final timezone = await FlutterTimezone.getLocalTimezone();
    final existing = await supabase
        .from('reminder_settings')
        .select('user_id')
        .eq('user_id', userId)
        .maybeSingle();
    if (existing == null) {
      await supabase.from('reminder_settings').insert({
        'user_id': userId,
        'enabled': true,
        'days_before': [3, 1, 0],
        'push_enabled': false,
        'remind_time': time,
        'timezone': timezone,
      });
      return;
    }

    await supabase
        .from('reminder_settings')
        .update({'remind_time': time, 'timezone': timezone})
        .eq('user_id', userId);
  }
}
