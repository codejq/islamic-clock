import 'dart:math' as math;

/// Prayer time calculation from the standard astronomical formulas
/// (sun declination and equation of time, then hour angles for each prayer).
/// All results are local [DateTime]s in the phone's time zone.

enum Prayer { fajr, sunrise, dhuhr, asr, maghrib, isha }

const prayerNames = {
  Prayer.fajr: 'الفجر',
  Prayer.sunrise: 'الشروق',
  Prayer.dhuhr: 'الظهر',
  Prayer.asr: 'العصر',
  Prayer.maghrib: 'المغرب',
  Prayer.isha: 'العشاء',
};

/// Short labels for the clock's table, as on the original web clock.
const prayerShort = {
  Prayer.fajr: 'فجر',
  Prayer.sunrise: 'شروق',
  Prayer.dhuhr: 'ظهر',
  Prayer.asr: 'عصر',
  Prayer.maghrib: 'مغرب',
  Prayer.isha: 'عشاء',
};

/// Prayers that have an azan (sunrise has none).
const azanPrayers = [
  Prayer.fajr,
  Prayer.dhuhr,
  Prayer.asr,
  Prayer.maghrib,
  Prayer.isha,
];

class CalcMethod {
  final String id;
  final String name;
  final double fajrAngle;

  /// Isha: an angle, or a fixed number of minutes after maghrib.
  final double? ishaAngle;
  final int? ishaMinutes;
  const CalcMethod(this.id, this.name, this.fajrAngle,
      {this.ishaAngle, this.ishaMinutes});
}

const calcMethods = [
  CalcMethod('makkah', 'أم القرى (مكة المكرمة)', 18.5, ishaMinutes: 90),
  CalcMethod('egypt', 'الهيئة المصرية العامة للمساحة', 19.5, ishaAngle: 17.5),
  CalcMethod('mwl', 'رابطة العالم الإسلامي', 18, ishaAngle: 17),
  CalcMethod('karachi', 'جامعة العلوم الإسلامية بكراتشي', 18, ishaAngle: 18),
  CalcMethod('isna', 'أمريكا الشمالية (ISNA)', 15, ishaAngle: 15),
  CalcMethod('dubai', 'دبي', 18.2, ishaAngle: 18.2),
  CalcMethod('kuwait', 'الكويت', 18, ishaAngle: 17.5),
  CalcMethod('qatar', 'قطر', 18, ishaMinutes: 90),
  CalcMethod('turkey', 'تركيا (ديانت)', 18, ishaAngle: 17),
];

CalcMethod methodById(String id) =>
    calcMethods.firstWhere((m) => m.id == id, orElse: () => calcMethods.first);

class PrayerCalculator {
  final double lat;
  final double lng;
  final CalcMethod method;

  /// 1 = Shafi'i, Maliki, Hanbali; 2 = Hanafi.
  final int asrFactor;

  /// Minutes added to each prayer (fine tuning to match the local mosque).
  final Map<Prayer, int> offsets;

  PrayerCalculator({
    required this.lat,
    required this.lng,
    required this.method,
    this.asrFactor = 1,
    this.offsets = const {},
  });

  Map<Prayer, DateTime> timesFor(DateTime day) {
    final y = day.year, m = day.month, d = day.day;
    final jDate = _julian(y, m, d) - lng / (15 * 24);

    // Initial guesses (hours), refined twice.
    var t = <Prayer, double>{
      Prayer.fajr: 5,
      Prayer.sunrise: 6,
      Prayer.dhuhr: 12,
      Prayer.asr: 13,
      Prayer.maghrib: 18,
      Prayer.isha: 18,
    };
    for (var i = 0; i < 2; i++) {
      t = _compute(jDate, t);
    }

    // Isha by minutes after maghrib.
    if (method.ishaMinutes != null) {
      t[Prayer.isha] = t[Prayer.maghrib]! + method.ishaMinutes! / 60;
    }

    // High latitudes: if fajr/isha cannot be computed, use a part of the night.
    final night = _fix24(t[Prayer.sunrise]! - t[Prayer.maghrib]!);
    if (t[Prayer.fajr]!.isNaN) {
      t[Prayer.fajr] = t[Prayer.sunrise]! - night * method.fajrAngle / 60;
    }
    if (t[Prayer.isha]!.isNaN) {
      t[Prayer.isha] =
          t[Prayer.maghrib]! + night * (method.ishaAngle ?? 18) / 60;
    }

    // Hours are in UTC once the longitude is removed.
    final base = DateTime.utc(y, m, d);
    final out = <Prayer, DateTime>{};
    for (final p in Prayer.values) {
      var hours = t[p]! - lng / 15;
      final minutes = (hours * 60).round() + (offsets[p] ?? 0);
      out[p] = base.add(Duration(minutes: minutes)).toLocal();
    }
    return out;
  }

  Map<Prayer, double> _compute(double jDate, Map<Prayer, double> t) {
    double p(Prayer x) => t[x]! / 24;
    return {
      Prayer.fajr: _sunAngleTime(jDate, method.fajrAngle, p(Prayer.fajr), ccw: true),
      Prayer.sunrise: _sunAngleTime(jDate, 0.833, p(Prayer.sunrise), ccw: true),
      Prayer.dhuhr: _midDay(jDate, p(Prayer.dhuhr)),
      Prayer.asr: _asrTime(jDate, asrFactor.toDouble(), p(Prayer.asr)),
      Prayer.maghrib: _sunAngleTime(jDate, 0.833, p(Prayer.maghrib)),
      Prayer.isha: method.ishaAngle != null
          ? _sunAngleTime(jDate, method.ishaAngle!, p(Prayer.isha))
          : 0,
    };
  }

  // ---- astronomy ----

  static double _julian(int y, int m, int d) {
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    return (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        d +
        b -
        1524.5;
  }

  /// [declination, equation of time] for a julian date.
  static List<double> _sunPosition(double jd) {
    final d = jd - 2451545.0;
    final g = _fix360(357.529 + 0.98560028 * d);
    final q = _fix360(280.459 + 0.98564736 * d);
    final l = _fix360(q + 1.915 * _sin(g) + 0.020 * _sin(2 * g));
    final e = 23.439 - 0.00000036 * d;
    final ra = _atan2(_cos(e) * _sin(l), _cos(l)) / 15;
    final eqt = q / 15 - _fix24(ra);
    final decl = _asin(_sin(e) * _sin(l));
    return [decl, eqt];
  }

  double _midDay(double jDate, double time) {
    final eqt = _sunPosition(jDate + time)[1];
    return _fix24(12 - eqt);
  }

  double _sunAngleTime(double jDate, double angle, double time,
      {bool ccw = false}) {
    final decl = _sunPosition(jDate + time)[0];
    final noon = _midDay(jDate, time);
    final x = (-_sin(angle) - _sin(decl) * _sin(lat)) /
        (_cos(decl) * _cos(lat));
    if (x < -1 || x > 1) return double.nan;
    final t = _acos(x) / 15;
    return noon + (ccw ? -t : t);
  }

  double _asrTime(double jDate, double factor, double time) {
    final decl = _sunPosition(jDate + time)[0];
    final angle = -_acot(factor + _tan((lat - decl).abs()));
    return _sunAngleTime(jDate, angle, time);
  }

  static double _rad(double d) => d * math.pi / 180;
  static double _deg(double r) => r * 180 / math.pi;
  static double _sin(double d) => math.sin(_rad(d));
  static double _cos(double d) => math.cos(_rad(d));
  static double _tan(double d) => math.tan(_rad(d));
  static double _asin(double x) => _deg(math.asin(x));
  static double _acos(double x) => _deg(math.acos(x));
  static double _atan2(double y, double x) => _deg(math.atan2(y, x));
  static double _acot(double x) => _deg(math.atan(1 / x));
  static double _fix360(double a) => a - 360 * (a / 360).floor();
  static double _fix24(double h) => h - 24 * (h / 24).floor();
}
