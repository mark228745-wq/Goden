import '../../core/supabase_client.dart';

class ReminderSettingsRepository {
  Future<bool> isPushEnabled() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('Войдите в аккаунт.');

    final row = await supabase
        .from('reminder_settings')
        .select('push_enabled')
        .eq('user_id', userId)
        .maybeSingle();
    return row?['push_enabled'] as bool? ?? false;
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
        'timezone': 'UTC',
      });
      return;
    }

    await supabase
        .from('reminder_settings')
        .update({'push_enabled': enabled})
        .eq('user_id', userId);
  }
}
