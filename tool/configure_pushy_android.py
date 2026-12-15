#!/usr/bin/env python3
import xml.etree.ElementTree as ET
from pathlib import Path


ANDROID = 'http://schemas.android.com/apk/res/android'
ET.register_namespace('android', ANDROID)

manifest_path = Path('android/app/src/main/AndroidManifest.xml')
if not manifest_path.is_file():
    raise SystemExit(f'Android manifest not found: {manifest_path}')

tree = ET.parse(manifest_path)
root = tree.getroot()
application = root.find('application')
if application is None:
    raise SystemExit('Android manifest has no <application> element')
application_index = list(root).index(application)

for permission in (
    'android.permission.INTERNET',
    'android.permission.CAMERA',
    'android.permission.WAKE_LOCK',
    'android.permission.POST_NOTIFICATIONS',
    'android.permission.ACCESS_NETWORK_STATE',
    'android.permission.RECEIVE_BOOT_COMPLETED',
    'android.permission.SCHEDULE_EXACT_ALARM',
):
    if not any(
        element.tag == 'uses-permission'
        and element.get(f'{{{ANDROID}}}name') == permission
        for element in root
    ):
        root.insert(
            application_index,
            ET.Element(
                'uses-permission',
                {f'{{{ANDROID}}}name': permission},
            ),
        )
        application_index += 1


def has_component(tag: str, name: str) -> bool:
    return any(
        element.tag == tag and element.get(f'{{{ANDROID}}}name') == name
        for element in application
    )


def add_receiver(name: str, action: str) -> None:
    if has_component('receiver', name):
        return
    receiver = ET.SubElement(
        application,
        'receiver',
        {
            f'{{{ANDROID}}}name': name,
            f'{{{ANDROID}}}exported': 'false',
        },
    )
    intent_filter = ET.SubElement(receiver, 'intent-filter')
    ET.SubElement(intent_filter, 'action', {f'{{{ANDROID}}}name': action})


add_receiver(
    'me.pushy.sdk.flutter.internal.PushyInternalReceiver',
    'pushy.me',
)
add_receiver(
    'me.pushy.sdk.receivers.PushyUpdateReceiver',
    'android.intent.action.MY_PACKAGE_REPLACED',
)
add_receiver(
    'me.pushy.sdk.receivers.PushyBootReceiver',
    'android.intent.action.BOOT_COMPLETED',
)

if not has_component('service', 'me.pushy.sdk.services.PushySocketService'):
    ET.SubElement(
        application,
        'service',
        {
            f'{{{ANDROID}}}name': 'me.pushy.sdk.services.PushySocketService',
            f'{{{ANDROID}}}stopWithTask': 'false',
        },
    )

if not has_component('service', 'me.pushy.sdk.services.PushyJobService'):
    ET.SubElement(
        application,
        'service',
        {
            f'{{{ANDROID}}}name': 'me.pushy.sdk.services.PushyJobService',
            f'{{{ANDROID}}}permission': 'android.permission.BIND_JOB_SERVICE',
            f'{{{ANDROID}}}stopWithTask': 'false',
        },
    )

main_activity = next(
    (
        element
        for element in application.findall('activity')
        if element.get(f'{{{ANDROID}}}name', '').endswith('.MainActivity')
    ),
    None,
)
if main_activity is None:
    raise SystemExit('Android manifest has no MainActivity')

callback_filter_exists = any(
    any(
        data.get(f'{{{ANDROID}}}scheme') == 'goden'
        and data.get(f'{{{ANDROID}}}host') == 'auth-callback'
        for data in intent_filter.findall('data')
    )
    for intent_filter in main_activity.findall('intent-filter')
)
if not callback_filter_exists:
    intent_filter = ET.SubElement(main_activity, 'intent-filter')
    ET.SubElement(
        intent_filter,
        'action',
        {f'{{{ANDROID}}}name': 'android.intent.action.VIEW'},
    )
    ET.SubElement(
        intent_filter,
        'category',
        {f'{{{ANDROID}}}name': 'android.intent.category.DEFAULT'},
    )
    ET.SubElement(
        intent_filter,
        'category',
        {f'{{{ANDROID}}}name': 'android.intent.category.BROWSABLE'},
    )
    ET.SubElement(
        intent_filter,
        'data',
        {
            f'{{{ANDROID}}}scheme': 'goden',
            f'{{{ANDROID}}}host': 'auth-callback',
        },
    )

tree.write(manifest_path, encoding='utf-8', xml_declaration=True)

proguard_path = Path('android/app/proguard-rules.pro')
proguard_path.parent.mkdir(parents=True, exist_ok=True)
rules = (
    '-dontwarn me.pushy.**\n'
    '-keep class me.pushy.** { *; }\n'
    '-keep class androidx.core.app.** { *; }\n'
    '-keep class android.support.v4.app.** { *; }\n'
)
existing = proguard_path.read_text() if proguard_path.exists() else ''
for rule in rules.splitlines():
    if rule not in existing.splitlines():
        existing += f'{rule}\n'
proguard_path.write_text(existing)
