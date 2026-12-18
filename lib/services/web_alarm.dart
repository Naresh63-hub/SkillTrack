import 'web_alarm_stub.dart'
    if (dart.library.js_interop) 'web_alarm_web.dart';

bool requestWebNotificationPermission() =>
    requestWebNotificationPermissionPlatform();

bool triggerWebAlarm(String title, String body) =>
    triggerWebAlarmPlatform(title, body);
