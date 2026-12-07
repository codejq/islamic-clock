import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'cities.dart';
import 'main.dart';
import 'prayer_times.dart';
import 'sounds.dart';

const privacyUrl = 'https://codejq.github.io/islamic-clock/privacy.html';

/// Asks the user for the place on first start, then for the permissions the
/// azan needs.
Future<void> showFirstRun(BuildContext context) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('مرحبًا بك في ساعة الأذان'),
      content: const Text(
          'لحساب مواقيت الصلاة بدقة يحدد التطبيق مدينتك تلقائيًا من موقعك التقريبي '
          '(لا يغادر هاتفك أبدًا)، ويغيّر المواقيت عند سفرك. يمكنك بدلًا من ذلك اختيار المدينة من القائمة.\n\n'
          'سيُرفع الأذان تلقائيًا في وقت كل صلاة.'),
      actions: [
        TextButton(
          onPressed: () async {
            Navigator.of(ctx).pop();
            await pickCity(context);
          },
          child: const Text('اختيار المدينة'),
        ),
        FilledButton(
          onPressed: () async {
            Navigator.of(ctx).pop();
            await useMyLocation(context);
          },
          child: const Text('تحديد تلقائي'),
        ),
      ],
    ),
  );
  state.setupDone = true;
  await state.save();
  await Native.requestNotifications();
  if (!await Native.canExact() && context.mounted) {
    await askExact(context);
  }
}

Future<void> askExact(BuildContext context) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('السماح بالمنبّهات الدقيقة'),
      content: const Text(
          'ليُرفع الأذان في وقته تمامًا، اسمح لتطبيق «ساعة الأذان» بضبط المنبّهات والتذكيرات '
          'من الشاشة التالية. بدون ذلك قد يتأخر الأذان بضع دقائق.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('لاحقًا')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('فتح الإعدادات')),
      ],
    ),
  );
  if (go == true) await Native.openExactSettings();
}

Future<void> useMyLocation(BuildContext context) async {
  final loc = await Native.location();
  if (loc == null) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('تعذّر تحديد الموقع. اختر مدينتك من القائمة.')));
      await pickCity(context);
    }
    return;
  }
  state.autoLocation = true;
  await state.setFromLocation(loc[0], loc[1]);
}

Future<void> pickCity(BuildContext context) async {
  final c = await showDialog<City>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('اختر المدينة'),
      children: [
        SizedBox(
          width: double.maxFinite,
          height: 420,
          child: ListView(
            children: [
              for (final c in cities)
                ListTile(title: Text(c.name), onTap: () => Navigator.of(ctx).pop(c)),
            ],
          ),
        ),
      ],
    ),
  );
  if (c == null) return;
  state.lat = c.lat;
  state.lng = c.lng;
  state.placeName = c.name;
  state.autoLocation = false; // a chosen city stays fixed
  await state.save();
}

/// Lets the user choose an azan recording, grouped by country, with a preview
/// button for each. With [prayer]: that prayer's voice, where "default" (the
/// general choice) is the first option; Fajr also offers the Fajr recording.
Future<void> pickSound(BuildContext context, {Prayer? prayer}) async {
  final current = prayer == null ? state.azanSound : state.prayerSound[prayer]!;
  Widget tile(AzanSound s) => RadioListTile<String>(
        value: s.id,
        title: Text(s.name),
        subtitle: s.note.isEmpty ? null : Text(s.note),
        secondary: IconButton(
          tooltip: 'استماع',
          icon: const Icon(Icons.play_circle_outline),
          onPressed: () => Native.testAzan('', s.id),
        ),
      );
  Widget group(BuildContext ctx, String g) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(g,
            style: TextStyle(
                color: Theme.of(ctx).colorScheme.primary, fontWeight: FontWeight.w700)),
      );
  final id = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      builder: (ctx, scroll) => RadioGroup<String>(
        groupValue: current,
        onChanged: (v) => Navigator.of(ctx).pop(v),
        child: ListView(controller: scroll, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
                prayer == null
                    ? 'الصوت الافتراضي للأذان (المس ▶ للاستماع)'
                    : 'صوت أذان ${prayerNames[prayer]} (المس ▶ للاستماع)',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          if (prayer != null)
            RadioListTile<String>(
              value: '',
              title: const Text('الصوت الافتراضي'),
              subtitle: Text(soundById(state.azanSound)?.name ?? ''),
            ),
          if (prayer == Prayer.fajr) ...[
            group(ctx, 'الفجر'),
            for (final id in fajrSounds) tile(soundById(id)!),
          ],
          for (final g in soundGroups) ...[
            group(ctx, g),
            for (final s in azanSounds.where((s) => s.group == g)) tile(s),
          ],
          const SizedBox(height: 24),
        ]),
      ),
    ),
  );
  await Native.stopAzan();
  if (id == null) return;
  if (prayer == null) {
    state.azanSound = id;
  } else {
    state.prayerSound[prayer] = id;
  }
  await state.save();
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with WidgetsBindingObserver {
  bool _exactOk = true;
  bool _notifOk = true;
  bool _overlayOk = true;
  DateTime? _nextAzan;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final e = await Native.canExact();
    final n = await Native.notificationsEnabled();
    final o = await Native.canOverlay();
    final next = await state.reschedule();
    if (mounted) setState(() { _exactOk = e; _notifOk = n; _overlayOk = o; _nextAzan = next; });
  }

  Future<void> _save() async {
    await state.save();
    await _refresh();
  }

  /// Android only lets an app open itself from the background (after boot or a
  /// crash) when it may "display over other apps".
  Future<void> _askOverlay() async {
    if (await Native.canOverlay() || !mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إذن مطلوب'),
        content: const Text(
            'ليفتح التطبيق نفسه تلقائيًا يحتاج أندرويد إلى إذن «الظهور فوق التطبيقات الأخرى». '
            'فعّل الإذن لساعة الأذان في الصفحة التالية.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لاحقًا')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('فتح الإعدادات')),
        ],
      ),
    );
    if (go == true) await Native.openOverlaySettings();
  }

  Widget _header(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
        child: Text(t,
            style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    final times = state.timesFor(DateTime.now());
    return Scaffold(
      backgroundColor: const Color(0xFF0E1418),
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (!_exactOk)
            Card(
              color: Colors.amber.shade900,
              margin: const EdgeInsets.all(12),
              child: ListTile(
                leading: const Icon(Icons.alarm),
                title: const Text('اسمح بالمنبّهات الدقيقة ليُرفع الأذان في وقته'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => askExact(context),
              ),
            ),
          if (!_notifOk)
            Card(
              color: Colors.amber.shade900,
              margin: const EdgeInsets.all(12),
              child: ListTile(
                leading: const Icon(Icons.notifications_active),
                title: const Text('اسمح بالإشعارات ليظهر زر إيقاف الأذان'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () async {
                  await Native.requestNotifications();
                  await Future<void>.delayed(const Duration(seconds: 1));
                  _refresh();
                },
              ),
            ),
          _header('الموقع'),
          ListTile(
            leading: const Icon(Icons.place),
            title: Text(state.placeName),
            subtitle: const Text('تُعرض الأوقات بتوقيت هاتفك'),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.gps_fixed),
            title: const Text('تحديد المدينة تلقائيًا'),
            subtitle: const Text('تتغير المدينة ومواقيت الأذان عند انتقالك إلى مدينة أخرى'),
            value: state.autoLocation,
            onChanged: (v) async {
              if (v) {
                await useMyLocation(context);
              } else {
                state.autoLocation = false;
                await state.save();
              }
              _refresh();
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              FilledButton.tonalIcon(
                onPressed: () async {
                  await useMyLocation(context);
                  _refresh();
                },
                icon: const Icon(Icons.my_location),
                label: const Text('استخدام موقعي'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await pickCity(context);
                  _refresh();
                },
                icon: const Icon(Icons.location_city),
                label: const Text('اختيار مدينة'),
              ),
            ]),
          ),
          _header('طريقة الحساب'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButton<String>(
              isExpanded: true,
              value: state.methodId,
              items: [
                for (final m in calcMethods)
                  DropdownMenuItem(value: m.id, child: Text(m.name)),
              ],
              onChanged: (v) {
                if (v == null) return;
                state.methodId = v;
                _save();
              },
            ),
          ),
          RadioGroup<int>(
            groupValue: state.asrFactor,
            onChanged: (v) {
              state.asrFactor = v ?? 1;
              _save();
            },
            child: const Column(children: [
              RadioListTile<int>(value: 1, title: Text('العصر: الجمهور (الشافعي والمالكي والحنبلي)')),
              RadioListTile<int>(value: 2, title: Text('العصر: الحنفي')),
            ]),
          ),
          _header('الأذان'),
          ListTile(
            leading: const Icon(Icons.record_voice_over),
            title: const Text('الصوت الافتراضي للأذان'),
            subtitle: Text(soundById(state.azanSound)?.label ?? ''),
            trailing: const Icon(Icons.chevron_left),
            onTap: () async {
              await pickSound(context);
              _refresh();
            },
          ),
          if (_nextAzan != null)
            ListTile(
              leading: const Icon(Icons.schedule),
              title: Text('الأذان القادم: ${formatTime(_nextAzan!, state.hour24)}'
                  '${_nextAzan!.day != DateTime.now().day ? ' (غدًا)' : ''}'),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text('المس اسم الصلاة لاختيار صوت خاص بها، وإلا يُستخدم الصوت الافتراضي.',
                style: TextStyle(color: Colors.white60)),
          ),
          for (final p in azanPrayers)
            ListTile(
              title: Text('أذان ${prayerNames[p]} — ${formatTime(times[p]!, state.hour24)}'),
              subtitle: Text(state.prayerSound[p]!.isEmpty
                  ? 'الصوت الافتراضي'
                  : soundById(state.prayerSound[p]!)?.name ?? ''),
              onTap: () async {
                await pickSound(context, prayer: p);
                _refresh();
              },
              trailing: Switch(
                value: state.azanOn[p]!,
                onChanged: (v) {
                  state.azanOn[p] = v;
                  _save();
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              FilledButton.icon(
                onPressed: () => Native.testAzan('', state.azanSound),
                icon: const Icon(Icons.volume_up),
                label: const Text('تجربة الأذان'),
              ),
              OutlinedButton.icon(
                onPressed: Native.stopAzan,
                icon: const Icon(Icons.stop),
                label: const Text('إيقاف'),
              ),
            ]),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('يُرفع الأذان بمستوى صوت المنبّه في هاتفك.',
                style: TextStyle(color: Colors.white60)),
          ),
          _header('الإقامة'),
          SwitchListTile(
            secondary: const Icon(Icons.campaign_outlined),
            title: const Text('تشغيل الإقامة بعد الأذان'),
            subtitle: const Text('تُرفع الإقامة بعد عدد الدقائق المحدد لكل صلاة'),
            value: state.iqamaOn,
            onChanged: (v) {
              state.iqamaOn = v;
              _save();
            },
          ),
          if (state.iqamaOn) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: SegmentedButton<String>(
                segments: [
                  for (final id in iqamaSounds)
                    ButtonSegment(value: id, label: Text(soundById(id)!.name)),
                ],
                selected: {state.iqamaSound},
                onSelectionChanged: (v) {
                  state.iqamaSound = v.first;
                  _save();
                },
              ),
            ),
            for (final p in azanPrayers)
              ListTile(
                title: Text('إقامة ${prayerNames[p]}'),
                subtitle: Text('بعد ${state.iqamaMin[p]} دقيقة من الأذان — '
                    '${formatTime(times[p]!.add(Duration(minutes: state.iqamaMin[p]!)), state.hour24)}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'إنقاص',
                    icon: const Icon(Icons.remove),
                    onPressed: state.iqamaMin[p]! <= 1
                        ? null
                        : () {
                            state.iqamaMin[p] = state.iqamaMin[p]! - 1;
                            _save();
                          },
                  ),
                  SizedBox(
                      width: 36,
                      child: Text('${state.iqamaMin[p]}', textAlign: TextAlign.center)),
                  IconButton(
                    tooltip: 'زيادة',
                    icon: const Icon(Icons.add),
                    onPressed: state.iqamaMin[p]! >= 90
                        ? null
                        : () {
                            state.iqamaMin[p] = state.iqamaMin[p]! + 1;
                            _save();
                          },
                  ),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, children: [
                FilledButton.tonalIcon(
                  onPressed: () => Native.testAzan('', state.iqamaSound, kind: 'i'),
                  icon: const Icon(Icons.volume_up),
                  label: const Text('تجربة الإقامة'),
                ),
                OutlinedButton.icon(
                  onPressed: Native.stopAzan,
                  icon: const Icon(Icons.stop),
                  label: const Text('إيقاف'),
                ),
              ]),
            ),
          ],
          _header('تعديل الأوقات (بالدقائق)'),
          for (final p in Prayer.values)
            ListTile(
              title: Text(prayerNames[p]!),
              subtitle: Text(formatTime(times[p]!, state.hour24)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: () {
                    state.offsets[p] = state.offsets[p]! - 1;
                    _save();
                  },
                ),
                SizedBox(
                    width: 36,
                    child: Text('${state.offsets[p]}', textAlign: TextAlign.center)),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    state.offsets[p] = state.offsets[p]! + 1;
                    _save();
                  },
                ),
              ]),
            ),
          _header('العرض'),
          SwitchListTile(
            title: const Text('نظام 24 ساعة'),
            value: state.hour24,
            onChanged: (v) {
              state.hour24 = v;
              _save();
            },
          ),
          SwitchListTile(
            title: const Text('عرض الثواني'),
            value: state.showSeconds,
            onChanged: (v) {
              state.showSeconds = v;
              _save();
            },
          ),
          SwitchListTile(
            title: const Text('إبقاء الشاشة مضاءة'),
            subtitle: const Text('مناسب لاستخدام الهاتف أو الجهاز اللوحي كساعة حائط'),
            value: state.keepScreenOn,
            onChanged: (v) {
              state.keepScreenOn = v;
              _save();
            },
          ),
          const ListTile(
            leading: Icon(Icons.palette_outlined),
            title: Text('المس الساعة لتغيير لونها'),
          ),
          const ListTile(
            leading: Icon(Icons.screen_rotation),
            title: Text('اتجاه الشاشة'),
            subtitle: Text('«أفقي دائمًا» يعمل حتى لو كان تدوير الشاشة مقفلًا في الهاتف'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'auto', label: Text('تلقائي')),
                ButtonSegment(value: 'landscape', label: Text('أفقي دائمًا')),
                ButtonSegment(value: 'portrait', label: Text('عمودي دائمًا')),
              ],
              selected: {state.orientation},
              onSelectionChanged: (v) {
                state.orientation = v.first;
                _save();
              },
            ),
          ),
          _header('جهاز مخصص كساعة'),
          SwitchListTile(
            secondary: const Icon(Icons.power_settings_new),
            title: const Text('التشغيل تلقائيًا عند تشغيل الجهاز'),
            subtitle: const Text(
                'تظهر الساعة بعد إعادة تشغيل الهاتف، وتُعرض فوق شاشة القفل دون فتح القفل'),
            value: state.bootStart,
            onChanged: (v) async {
              state.bootStart = v;
              await _save();
              if (v) await _askOverlay();
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.restart_alt),
            title: const Text('إعادة فتح التطبيق تلقائيًا'),
            subtitle: const Text(
                'إذا أُغلق التطبيق أو توقف فجأة يعود خلال دقيقة. مناسب للأجهزة القديمة المخصصة كساعة. '
                'لإغلاقه نهائيًا أوقف هذا الخيار أولًا'),
            value: state.relaunch,
            onChanged: (v) async {
              state.relaunch = v;
              await _save();
              if (v) await _askOverlay();
            },
          ),
          if ((state.bootStart || state.relaunch) && !_overlayOk)
            Card(
              color: Colors.amber.shade900,
              margin: const EdgeInsets.all(12),
              child: ListTile(
                leading: const Icon(Icons.layers),
                title: const Text('اسمح بـ«الظهور فوق التطبيقات الأخرى»'),
                subtitle: const Text('يحتاجه أندرويد ليفتح التطبيق نفسه تلقائيًا'),
                trailing: const Icon(Icons.chevron_left),
                onTap: Native.openOverlaySettings,
              ),
            ),
          _header('حول التطبيق'),
          const ListTile(
            title: Text('ساعة الأذان'),
            subtitle: Text(
                'من quantum-billing.com — Quantum Billing, LLC\n'
                'الخط: Cairo (رخصة SIL Open Font).\n'
                'كل الأصوات مضمّنة في التطبيق ويعمل دون إنترنت.\n'
                'لا يجمع التطبيق أي بيانات ولا يتصل بالإنترنت.'),
          ),
          ExpansionTile(
            leading: const Icon(Icons.library_music_outlined),
            title: const Text('مصادر التسجيلات الصوتية'),
            children: [
              for (final s in [...azanSounds, ...extraSounds])
                ListTile(
                  dense: true,
                  title: Text(s.name),
                  subtitle: Text(s.credit, textDirection: TextDirection.ltr),
                ),
            ],
          ),
          const ListTile(
            leading: Icon(Icons.privacy_tip_outlined),
            title: Text('سياسة الخصوصية'),
            subtitle: Text(privacyUrl, textDirection: TextDirection.ltr),
          ),
        ],
      ),
    );
  }
}
