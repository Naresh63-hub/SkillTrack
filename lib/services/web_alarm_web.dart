import 'dart:js_interop';

@JS('requestSkillTrackWebNotificationPermission')
external bool _requestPermission();

@JS('triggerSkillTrackWebAlarm')
external bool _triggerAlarm(String title, String body);

bool requestWebNotificationPermissionPlatform() {
  try {
    return _requestPermission();
  } catch (_) {
    return false;
  }
}

bool triggerWebAlarmPlatform(String title, String body) {
  try {
    return _triggerAlarm(title, body);
  } catch (_) {
    return false;
  }
}
