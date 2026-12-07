import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_state.dart';
import 'prayer_times.dart';
import 'settings_page.dart';

final state = AppState();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await state.load();
  await state.applyDevice();
  runApp(const IslamicClockApp());
}

class IslamicClockApp extends StatelessWidget {
  const IslamicClockApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ساعة الأذان',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'Cairo',
        colorSchemeSeed: const Color(0xFFF5C66B),
        scaffoldBackgroundColor: Colors.black,
        useMaterial3: true,
      ),
      home: const ClockPage(),
    );
  }
}

const _weekdays = [
  'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'
];

String two(int n) => n.toString().padLeft(2, '0');

String formatTime(DateTime t, bool h24) {
  if (h24) return '${two(t.hour)}:${two(t.minute)}';
  var h = t.hour % 12;
  if (h == 0) h = 12;
  return '${two(h)}:${two(t.minute)}';
}

class ClockPage extends StatefulWidget {
  const ClockPage({super.key});

  @override
  State<ClockPage> createState() => _ClockPageState();
}

class _ClockPageState extends State<ClockPage> with WidgetsBindingObserver {
  Timer? _timer;
  DateTime _now = DateTime.now();
  String? _hijri;
  bool _showHijri = false;
  int _tick = 0;
  bool _playing = false;
  bool _exactOk = true;
  bool _notifOk = true;
  late Map<Prayer, DateTime> _today;
  late DateTime _todayKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    state.addListener(_onSettings);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _computeDay();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    await Native.keepScreenOn(state.keepScreenOn);
    await state.refreshLocation();
    await state.reschedule();
    _hijri = await Native.hijri(DateTime.now());
    await _checkPermissions();
    if (!state.setupDone && mounted) {
      await showFirstRun(context);
    }
  }

  Future<void> _checkPermissions() async {
    final e = await Native.canExact();
    final n = await Native.notificationsEnabled();
    if (mounted) setState(() { _exactOk = e; _notifOk = n; });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _checkPermissions();
      state.refreshLocation().then((changed) {
        if (!changed) state.reschedule();
      });
      _computeDay();
      Native.hijri(DateTime.now()).then((h) => _hijri = h);
    }
  }

  void _onSettings() {
    _computeDay();
    Native.keepScreenOn(state.keepScreenOn);
    setState(() {});
  }

  void _computeDay() {
    final n = DateTime.now();
    _todayKey = DateTime(n.year, n.month, n.day);
    _today = state.timesFor(_todayKey);
  }

  Future<void> _onTick() async {
    final n = DateTime.now();
    if (n.day != _todayKey.day) {
      _computeDay();
      _hijri = await Native.hijri(n);
      state.reschedule();
    }
    _tick++;
    if (_tick % 20 == 0) _showHijri = !_showHijri && _hijri != null;
    final playing = await Native.isPlaying();
    if (!mounted) return;
    setState(() {
      _now = n;
      _playing = playing;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    state.removeListener(_onSettings);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The next prayer (including sunrise) and its time.
  MapEntry<Prayer, DateTime> _next() {
    for (final p in Prayer.values) {
      if (_today[p]!.isAfter(_now)) return MapEntry(p, _today[p]!);
    }
    final tomorrow = state.timesFor(_todayKey.add(const Duration(days: 1)));
    return MapEntry(Prayer.fajr, tomorrow[Prayer.fajr]!);
  }

  /// While waiting for the iqama after an azan: the prayer and the iqama time.
  MapEntry<Prayer, DateTime>? _iqama() {
    if (!state.iqamaOn) return null;
    for (final p in azanPrayers) {
      if (state.azanOn[p] != true) continue;
      final iq = _today[p]!.add(Duration(minutes: state.iqamaMin[p]!));
      if (!_now.isBefore(_today[p]!) && _now.isBefore(iq)) return MapEntry(p, iq);
    }
    return null;
  }

  String _dateText() {
    if (_showHijri && _hijri != null) {
      return '${_weekdays[_now.weekday - 1]} $_hijri';
    }
    return '${_weekdays[_now.weekday - 1]} ${_now.day}/${_now.month}/${_now.year}';
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(state.color);
    final next = _next();
    final iqama = _iqama();
    final left = (iqama?.value ?? next.value).difference(_now);
    final countdown =
        '${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}';
    final countdownText = iqama != null
        ? 'إقامة ${prayerNames[iqama.key]} بعد ${two(left.inMinutes)}:${two(left.inSeconds % 60)}'
        : '${prayerNames[next.key]} بعد $countdown';
    final isPm = _now.hour >= 12;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final landscape = box.maxWidth > box.maxHeight;
          final base = (landscape ? box.maxHeight : box.maxWidth) / 20;
          return Stack(children: [
            Column(children: [
              SizedBox(height: base * 0.4),
              Padding(
                // keep clear of the settings button
                padding: const EdgeInsets.symmetric(horizontal: 56),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(_dateText(),
                      textDirection: TextDirection.rtl,
                      maxLines: 1,
                      style: TextStyle(
                          color: color,
                          fontSize: base * 1.6,
                          fontWeight: FontWeight.w800)),
                ),
              ),
              Text(state.placeName,
                  style: TextStyle(
                      color: color.withValues(alpha: 0.6), fontSize: base * 0.8)),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: state.nextColor,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          textDirection: TextDirection.ltr,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(formatTime(_now, state.hour24),
                                style: TextStyle(
                                    color: color,
                                    fontSize: 200,
                                    height: 1.1,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [FontFeature.tabularFigures()])),
                            if (state.showSeconds)
                              Text(' ${two(_now.second)}',
                                  style: TextStyle(color: color, fontSize: 70)),
                            if (!state.hour24)
                              Text(isPm ? ' م' : ' ص',
                                  style: TextStyle(color: color, fontSize: 50)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_playing)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14)),
                  onPressed: () async {
                    await Native.stopAzan();
                    setState(() => _playing = false);
                  },
                  icon: const Icon(Icons.stop_circle_outlined, size: 30),
                  label: const Text('إيقاف الصوت', style: TextStyle(fontSize: 22)),
                )
              else
                Text(countdownText,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                        color: color,
                        fontSize: base * 1.1,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              SizedBox(height: base * 0.4),
              _PrayerTable(
                  times: _today, next: next.key, color: color, base: base, h24: state.hour24),
              SizedBox(height: base * 0.4),
            ]),
            Positioned(
              top: 4,
              left: 4,
              child: IconButton(
                tooltip: 'الإعدادات',
                icon: Icon(Icons.settings, color: color.withValues(alpha: 0.5)),
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsPage())),
              ),
            ),
            if (!_exactOk || !_notifOk)
              Positioned(
                top: 4,
                right: 4,
                child: IconButton(
                  tooltip: 'تنبيه',
                  icon: const Icon(Icons.warning_amber_rounded, color: Colors.amber),
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsPage())),
                ),
              ),
          ]);
        }),
      ),
    );
  }
}

class _PrayerTable extends StatelessWidget {
  final Map<Prayer, DateTime> times;
  final Prayer next;
  final Color color;
  final double base;
  final bool h24;
  const _PrayerTable(
      {required this.times,
      required this.next,
      required this.color,
      required this.base,
      required this.h24});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          for (final p in Prayer.values)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: EdgeInsets.symmetric(vertical: base * 0.3),
                decoration: BoxDecoration(
                  border: Border.all(
                      color: p == next ? color : color.withValues(alpha: 0.35),
                      width: p == next ? 2.5 : 1),
                  borderRadius: BorderRadius.circular(10),
                  color: p == next ? color.withValues(alpha: 0.12) : null,
                ),
                child: Column(children: [
                  FittedBox(
                    child: Text(prayerShort[p]!,
                        style: TextStyle(color: color, fontSize: base * 1.0)),
                  ),
                  FittedBox(
                    child: Text(formatTime(times[p]!, h24),
                        style: TextStyle(
                            color: color,
                            fontSize: base * 1.1,
                            fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
