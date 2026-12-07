/// Azan and iqama recordings bundled with the app (android/app/src/main/res/raw),
/// so everything works fully offline. [id] is the raw resource name.
class AzanSound {
  final String id;
  final String name;
  final String group;
  final String note;
  final String credit;
  const AzanSound(this.id, this.name, this.group, this.credit, {this.note = ''});

  String get label => '$name — $group';
}

const soundGroups = ['السعودية', 'مصر', 'أصوات أخرى'];

const defaultSound = 'azan_egypt_radio2';
const fajrSound = 'azan_fajr_makkah';

const azanSounds = [
  AzanSound('azan_makkah', 'الحرم المكي – عبدالملك الملا', 'السعودية',
      'Internet Archive "azaan-of-world-mosques_202608" – Public Domain Mark'),
  AzanSound('azan_madinah', 'المسجد النبوي – المدينة المنورة', 'السعودية',
      'ejaz215 (freesound 33937), Wikimedia Commons – CC BY 3.0'),
  AzanSound('azan_quba', 'مسجد قباء – عبدالمجيد السريحي', 'السعودية',
      'Internet Archive "zied_hadj_hassen1" – Public Domain Mark'),
  AzanSound('azan_egypt_harak', 'عبدالناصر حركة', 'مصر',
      'Internet Archive "adhan-from-egypt-abdulnasser-harak" – Public Domain Mark'),
  AzanSound('azan_egypt_radio1', 'أذان مصري ١', 'مصر',
      'Internet Archive "azaan-of-world-mosques_202608" (Egypt) – Public Domain Mark',
      note: 'تسجيل إذاعي قديم'),
  AzanSound('azan_egypt_radio2', 'أذان مصري ٢', 'مصر',
      'Internet Archive "azaan-of-world-mosques_202608" (Egypt 2) – Public Domain Mark',
      note: 'تسجيل إذاعي قديم'),
  AzanSound('azan_egypt_ismail_azhar', 'مصطفى إسماعيل – الجامع الأزهر ١٩٦٠', 'مصر',
      'Mustafa Ismail, Al-Azhar 1960 – Internet Archive "Mustafa_Azan"; Egyptian recording over 50 years old',
      note: 'تسجيل قديم'),
  AzanSound('azan_egypt_ismail_alex', 'مصطفى إسماعيل – الإسكندرية ١٩٦٤', 'مصر',
      'Mustafa Ismail, Alexandria 1964 – Internet Archive "Mustafa_Azan"; Egyptian recording over 50 years old',
      note: 'تسجيل قديم'),
  AzanSound('azan_egypt_ismail_1948', 'مصطفى إسماعيل – القصر الملكي ١٩٤٨', 'مصر',
      'Mustafa Ismail, Royal Palace 1948 – Internet Archive "Mustafa_Azan"; Egyptian recording over 50 years old',
      note: 'تسجيل قديم جدًا'),
  AzanSound('azan_fakhri', 'صباح فخري – حلب', 'أصوات أخرى',
      'Sabah Fakhri, Wikimedia Commons – public domain'),
  AzanSound('azan_calm', 'أذان هادئ', 'أصوات أخرى',
      '"Beautiful adhan" by Adam-synagda, Wikimedia Commons – CC0'),
];

/// Fajr-only recordings (with «الصلاة خير من النوم»), offered for Fajr.
const fajrSounds = [fajrSound, 'azan_fajr_fashni'];

/// Fajr azan and iqama sounds.
const extraSounds = [
  AzanSound(fajrSound, 'أذان الفجر – الحرم المكي', 'الفجر',
      'Internet Archive "28MayFajrAdhanMakkah" – CC0'),
  AzanSound('azan_fajr_fashni', 'أذان الفجر – طه الفشني (مصر)', 'الفجر',
      'Taha al-Fashni – Internet Archive "nourigrissa_yahoo_20160323" – CC0',
      note: 'تسجيل قديم'),
  AzanSound('iqama', 'الإقامة', 'الإقامة',
      'Internet Archive "IqamatInTongiIjtema2015_201501" – Public Domain Mark'),
  AzanSound('iqama_chime', 'نغمة تنبيه قصيرة', 'الإقامة', 'Made for this app'),
];

const iqamaSounds = ['iqama', 'iqama_chime'];

AzanSound? soundById(String id) {
  for (final s in [...azanSounds, ...extraSounds]) {
    if (s.id == id) return s;
  }
  return null;
}
