#!/usr/bin/env python3
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path


ANDROID = 'http://schemas.android.com/apk/res/android'
ET.register_namespace('android', ANDROID)

manifest_path = Path('android/app/src/main/AndroidManifest.xml')
if not manifest_path.is_file():
    raise SystemExit(f'Android manifest not found: {manifest_path}')

tree = ET.parse(manifest_path)
application = tree.getroot().find('application')
if application is None:
    raise SystemExit('Android manifest has no <application> element')

application.set(f'{{{ANDROID}}}icon', '@mipmap/ic_launcher')
application.set(f'{{{ANDROID}}}roundIcon', '@mipmap/ic_launcher')
tree.write(manifest_path, encoding='utf-8', xml_declaration=True)

source = Path('tool/android_branding/res')
if not source.is_dir():
    raise SystemExit(f'Android icon resources not found: {source}')

resource_dir = Path('android/app/src/main/res')
for resource in source.rglob('*'):
    if resource.is_file():
        destination = resource_dir / resource.relative_to(source)
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(resource, destination)
