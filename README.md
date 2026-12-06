# Islamic Clock — ساعة الأذان

- **Web clock** (`index.html`): https://codejq.github.io/islamic-clock/
- **Android app** (Flutter, `lib/` + `android/`): a full-screen wall clock with the day's
  prayer times that **plays the azan aloud at each prayer time**, even when the app is closed
  (exact alarm → foreground media service; re-armed after reboot or clock changes).

Prayer times are computed on the device (Umm al-Qura and 8 other methods, Hanafi/majority Asr,
per-prayer minute adjustments). Place: approximate location (stays on the phone) or a city list.

Build: the `Android` workflow runs `flutter create` to add the standard platform files, then
builds the signed AAB/APK. Run it manually with *emulator* on to get screenshots, a demo video and
an automatic-azan test.

Works fully offline: every recording is bundled in the app (`android/app/src/main/res/raw`).
Azan voices to choose from — Saudi: Makkah (Abdulmalik al-Mulla), Madinah (Prophet's Mosque),
Quba (Abdulmajid al-Suraihi); Egypt: Abdulnasser Harak and two old radio recordings; others:
Sabah Fakhri, a calm azan. A separate Fajr azan (Makkah, with «الصلاة خير من النوم»), and an
iqama (or a short chime) some minutes after each azan (default 15 minutes, Maghrib 5).

Recording sources and licences are listed in `lib/sounds.dart` and in the app (Settings → About):
Wikimedia Commons (CC0, CC BY 3.0, public domain) and Internet Archive items marked CC0 or
Public Domain Mark by their uploaders. The chime is generated for this app.
Font: Cairo (SIL Open Font License). Privacy: https://codejq.github.io/islamic-clock/privacy.html
