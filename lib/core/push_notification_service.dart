import 'dart:io';

import 'package:pushy_flutter/pushy_flutter.dart';

import 'supabase_client.dart';

class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();
  String? _deviceToken;

  Future<void> registerCurrentDevice() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null)
      throw StateError('Войдите в аккаунт для регистрации push.');

    final token = await Pushy.register();
    await supabase.from('device_tokens').upsert({
      'user_id': userId,
      'token': token,
      'platform': Platform.isIOS ? 'ios' : 'android',
    }, onConflict: 'token');
    _deviceToken = token;
  }

  Future<void> unregisterCurrentDevice() async {
    final userId = supabase.auth.currentUser?.id;
    final token = _deviceToken;
    if (userId == null || token == null) return;
    await supabase
        .from('device_tokens')
        .delete()
        .eq('user_id', userId)
        .eq('token', token);
    _deviceToken = null;
  }
}

@pragma('vm:entry-point')
void pushyBackgroundNotificationListener(Map<String, dynamic> data) {
  final title = data['title'] as String? ?? 'Годен';
  final message =
      data['body'] as String? ??
      data['message'] as String? ??
      'Проверьте продукты на кухне.';
  if (Platform.isAndroid) Pushy.notify(title, message, data);
  Pushy.clearBadge();
}
