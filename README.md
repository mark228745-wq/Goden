# Годен

Мобильное приложение для учёта продуктов, семейного списка покупок и рецептов на основе Gemini.

## Возможности
- Регистрация и вход по email/паролю через Supabase Auth.
- Добавление, редактирование и учёт продуктов; список обновляется между устройствами семьи.
- Сканирование штрихкода с поиском названия и бренда в Open Food Facts.
- Семейные аккаунты с кодом приглашения и совместным редактированием.
- Помощник рецептов Gemini; API key хранится в защищённом хранилище устройства.
- Pushy push-уведомления о сроках годности продуктов всей семьи.
- Светлая и тёмная темы, а также зелёная, синяя, бирюзовая, янтарная и фиолетовая цветовые схемы.
- Иконка приложения переключает светлый/тёмный вариант; Android 13+ поддерживает тематическую иконку.

## Запуск
Требуется Flutter stable и Android Studio / Xcode для соответствующей платформы.

```bash
flutter pub get
flutter create --platforms=android --org com.goden .
python3 tool/configure_pushy_android.py
flutter run
```

Для Android package name должен быть `com.goden.goden`, как настроено в Pushy. Codemagic автоматически создаёт Android-проект и применяет Pushy-конфигурацию.

Для iOS включите Push Notifications capability в Xcode, укажите bundle ID `goden_ios` и настройте APNs Auth Key в Pushy Dashboard. Сборка iOS требует macOS и настроенной подписи Apple.

## Безопасность
В клиенте используются только Supabase publishable key, Pushy App ID и введённый самим пользователем Gemini key. Не добавляйте в приложение Pushy Secret API Key, Supabase service-role key или пароль базы данных.

## Supabase и Pushy
Миграция `20261215070000_family_sharing.sql` добавляет семейные аккаунты, RLS и доступ к общим продуктам. Уведомления используют уже настроенную таблицу `device_tokens`, секреты `CRON_SECRET`/`PUSHY_API_KEY` и hourly-задачу `goden-expiry-push`.

```bash
supabase link --project-ref vfdaovzbuebswxcnswif
supabase functions deploy send-expiry-push --use-api --no-verify-jwt
```

Push-уведомления включаются пользователем в профиле. Доставка использует часовой пояс и время из `reminder_settings`; устройства семьи получают напоминания обо всех общих продуктах.

Pushy App ID: `6b1e47917ca47b382f255af2`. Pushy Dashboard должен содержать Android package `com.goden.goden` и iOS bundle ID `goden_ios`. На iOS Pushy также требуется настроенный APNs Auth Key.

Мобильное приложение хранит только Pushy device token в `device_tokens`; Pushy API key остаётся на стороне Supabase. Не добавляйте `PUSHY_API_KEY`, `CRON_SECRET` или Supabase service-role key в клиент или репозиторий.
