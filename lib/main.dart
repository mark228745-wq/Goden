import 'package:flutter/material.dart';
import 'package:pushy_flutter/pushy_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config.dart';
import 'core/push_notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabasePublishableKey,
  );
  Pushy.setAppId(AppConfig.pushyAppId);
  Pushy.listen();
  Pushy.setNotificationListener(pushyBackgroundNotificationListener);
  Pushy.toggleInAppBanner(true);
  Pushy.setNotificationClickListener((_) => Pushy.clearBadge());
  runApp(const GodenApp());
}
