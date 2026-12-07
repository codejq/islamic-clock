import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cities.dart';
import 'sounds.dart';
import 'prayer_times.dart';

double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// Calls into the Android side (alarm, azan playback, Hijri date, location).
class Native {
  static const _ch = MethodChannel('islamic_clock/native');

  static Future<T?> _call<T>(String m, [Map<String, dynamic>? a]) async {
    try {
      return await _ch.invokeMethod<T>(m, a);
    } catch (e) {
      debugPrint('native $m: $e');
      return null;
    }
  }

  static Future<int?> schedule(String json) => _call<int>('schedule', {'json': json});
  static Future<void> testAzan(String label, String sound, {String kind = 'a'}) =>
      _call('testAzan', {'label': label, 'sound': sound, 'kind': kind});
  static Future<void> stopAzan() => _call('stopAzan');
  static Future<bool> isPlaying() async => await _call<bool>('isPlaying') ?? false;
  static Future<bool> canExact() async => await _call<bool>('canExact') ?? true;
  static Future<void> openExactSettings() => _call('openExactSettings');
  static Future<bool> notificationsEnabled() async =>
      await _call<bool>('notificationsEnabled') ?? true;
  static Future<void> requestNotifications() => _call('requestNotifications');
  static Future<String?> hijri(DateTime t) =>
      _call<String>('hijri', {'t': t.millisecondsSinceEpoch});
  static Future<void> keepScreenOn(bool on) => _call('keepScreenOn', {'on': on});

  /// Clock-device options, kept on the Android side too (boot receiver, watchdog).
  static Future<void> setDevice({required bool boot, required bool relaunch}) =>
      _call('setDevice', {'boot': boot, 'relaunch': relaunch});
  static Future<bool> canOverlay() async => await _call<bool>('canOverlay') ?? true;
  static Future<void> openOverlaySettings() => _call('openOverlaySettings');
  static Future<String?> placeName(double lat, double lng) =>
      _call<String>('placeName', {'lat': lat, 'lng': lng});
  static Future<List<double>?> location({bool ask = true}) async {
    final r = await _call<List<dynamic>>('location', {'ask': ask});
    if (r == null || r.length < 2) return null;
    return [(r[0] as num).toDouble(), (r[1] as num).toDouble()];
  }
}

/// User settings, saved on the phone.
class AppState extends ChangeNotifier {
  late SharedPreferences _p;

  String placeName = 'الرياض';
  double lat = 24.7136;
  double lng = 46.6753;
  String methodId = 'makkah';
  int asrFactor = 1;
  bool hour24 = false;
  bool showSeconds = false;
  bool keepScreenOn = true;
  int colorIndex = 0;
  bool setupDone = false;

  /// Follow the phone's location: the city and prayer times update when it moves.
  bool autoLocation = true;
  final Map<Prayer, bool> azanOn = {for (final p in azanPrayers) p: true};

  /// Azan recording (see [azanSounds]); all are bundled, so it works offline.
  String azanSound = defaultSound;

  /// Per-prayer voice; '' = use the default [azanSound].
  final Map<Prayer, String> prayerSound = {for (final p in azanPrayers) p: ''};

  /// Screen orientation: 'auto' (follow the phone), 'landscape' or 'portrait'
  /// (forced, even when the phone's rotation is locked).
  String orientation = 'auto';

  /// Open the clock by itself after the phone restarts, shown over the lock screen.
  bool bootStart = false;

  /// Reopen the clock within a minute whenever it is closed or crashes.
  bool relaunch = false;

  /// Iqama sound some minutes after each azan.
  bool iqamaOn = true;
  String iqamaSound = 'iqama';
  final Map<Prayer, int> iqamaMin = {
    for (final p in azanPrayers) p: p == Prayer.maghrib ? 5 : 15
  };
  final Map<Prayer, int> offsets = {for (final p in Prayer.values) p: 0};

  static const colors = [
    0xFFFDFFFF, 0xFFFF1DB9, 0xFFDC1DFF, 0xFF1D97FF, 0xFF1DFFEA,
    0xFF20FF1D, 0xFFD2FF1D, 0xFFFF901D, 0xFFFF1D1D, 0xFFF5C66B,
  ];

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    placeName = _p.getString('place') ?? placeName;
    lat = _p.getDouble('lat') ?? lat;
    lng = _p.getDouble('lng') ?? lng;
    methodId = _p.getString('method') ?? methodId;
    asrFactor = _p.getInt('asr') ?? asrFactor;
    hour24 = _p.getBool('h24') ?? hour24;
    showSeconds = _p.getBool('sec') ?? showSeconds;
    keepScreenOn = _p.getBool('screen') ?? keepScreenOn;
    colorIndex = _p.getInt('color') ?? colorIndex;
    setupDone = _p.getBool('setup') ?? false;
    autoLocation = _p.getBool('auto_loc') ?? true;
    azanSound = _p.getString('sound') ?? defaultSound;
    if (soundById(azanSound) == null) azanSound = defaultSound;
    for (final p in azanPrayers) {
      final s = _p.getString('snd_${p.name}') ?? '';
      prayerSound[p] = soundById(s) == null ? '' : s;
    }
    orientation = _p.getString('orientation') ?? 'auto';
    bootStart = _p.getBool('boot_start') ?? false;
    relaunch = _p.getBool('relaunch') ?? false;
    iqamaOn = _p.getBool('iqama') ?? true;
    iqamaSound = _p.getString('iqama_sound') ?? 'iqama';
    if (!iqamaSounds.contains(iqamaSound)) iqamaSound = 'iqama';
    for (final p in azanPrayers) {
      iqamaMin[p] = _p.getInt('iq_${p.name}') ?? iqamaMin[p]!;
    }
    for (final p in azanPrayers) {
      azanOn[p] = _p.getBool('azan_${p.name}') ?? true;
    }
    for (final p in Prayer.values) {
      offsets[p] = _p.getInt('off_${p.name}') ?? 0;
    }
  }

  Future<void> save() async {
    await _p.setString('place', placeName);
    await _p.setDouble('lat', lat);
    await _p.setDouble('lng', lng);
    await _p.setString('method', methodId);
    await _p.setInt('asr', asrFactor);
    await _p.setBool('h24', hour24);
    await _p.setBool('sec', showSeconds);
    await _p.setBool('screen', keepScreenOn);
    await _p.setInt('color', colorIndex);
    await _p.setBool('setup', setupDone);
    await _p.setBool('auto_loc', autoLocation);
    await _p.setString('sound', azanSound);
    for (final p in azanPrayers) {
      await _p.setString('snd_${p.name}', prayerSound[p]!);
    }
    await _p.setString('orientation', orientation);
    await _p.setBool('boot_start', bootStart);
    await _p.setBool('relaunch', relaunch);
    await _p.setBool('iqama', iqamaOn);
    await _p.setString('iqama_sound', iqamaSound);
    for (final p in azanPrayers) {
      await _p.setInt('iq_${p.name}', iqamaMin[p]!);
    }
    for (final p in azanPrayers) {
      await _p.setBool('azan_${p.name}', azanOn[p]!);
    }
    for (final p in Prayer.values) {
      await _p.setInt('off_${p.name}', offsets[p]!);
    }
    notifyListeners();
    await applyDevice();
    await reschedule();
  }

  /// Applies the orientation and clock-device options.
  Future<void> applyDevice() async {
    await SystemChrome.setPreferredOrientations(switch (orientation) {
      'landscape' => [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
      'portrait' => [DeviceOrientation.portraitUp],
      _ => <DeviceOrientation>[],
    });
    await Native.setDevice(boot: bootStart, relaunch: relaunch);
  }

  /// Sets the place from a location: city name from the system geocoder, else
  /// the nearest listed city within 40 km, else the coordinates.
  Future<void> setFromLocation(double la, double ln) async {
    lat = la;
    lng = ln;
    var name = await Native.placeName(la, ln);
    if (name == null || name.isEmpty) {
      City? best;
      var bestKm = 40.0;
      for (final c in cities) {
        final km = distanceKm(la, ln, c.lat, c.lng);
        if (km < bestKm) {
          bestKm = km;
          best = c;
        }
      }
      name = best?.name ?? 'موقعي (${la.toStringAsFixed(2)}، ${ln.toStringAsFixed(2)})';
    }
    placeName = name;
    await save();
  }

  /// Automatic mode: re-reads the approximate location and, if the phone moved
  /// more than 10 km, updates the city and the prayer/azan times. Never asks
  /// for permission here. Returns true if the place changed.
  Future<bool> refreshLocation() async {
    if (!autoLocation) return false;
    final loc = await Native.location(ask: false);
    if (loc == null) return false;
    if (distanceKm(lat, lng, loc[0], loc[1]) < 10 && !placeName.startsWith('موقعي')) {
      return false;
    }
    await setFromLocation(loc[0], loc[1]);
    return true;
  }

  int get color => colors[colorIndex % colors.length];

  void nextColor() {
    colorIndex = (colorIndex + 1) % colors.length;
    _p.setInt('color', colorIndex);
    notifyListeners();
  }

  PrayerCalculator get calculator => PrayerCalculator(
        lat: lat,
        lng: lng,
        method: methodById(methodId),
        asrFactor: asrFactor,
        offsets: offsets,
      );

  Map<Prayer, DateTime> timesFor(DateTime day) => calculator.timesFor(day);

  /// The recording for [p]'s azan.
  String soundFor(Prayer p) =>
      prayerSound[p]!.isNotEmpty ? prayerSound[p]! : azanSound;

  /// Sends the next 60 days of azan (and iqama) times to the alarm on the
  /// Android side.
  Future<DateTime?> reschedule() async {
    final now = DateTime.now();
    final calc = calculator;
    final list = <Map<String, Object>>[];
    for (var i = 0; i < 60; i++) {
      final day = DateTime(now.year, now.month, now.day + i);
      final t = calc.timesFor(day);
      for (final p in azanPrayers) {
        if (azanOn[p] != true) continue;
        final at = t[p]!;
        if (at.isAfter(now)) {
          list.add({
            't': at.millisecondsSinceEpoch,
            'l': prayerNames[p]!,
            's': soundFor(p),
            'k': 'a',
          });
        }
        final iq = at.add(Duration(minutes: iqamaMin[p]!));
        if (iqamaOn && iq.isAfter(now)) {
          list.add({
            't': iq.millisecondsSinceEpoch,
            'l': prayerNames[p]!,
            's': iqamaSound,
            'k': 'i',
          });
        }
      }
    }
    final next = await Native.schedule(jsonEncode(list));
    return (next == null || next == 0)
        ? null
        : DateTime.fromMillisecondsSinceEpoch(next);
  }
}
