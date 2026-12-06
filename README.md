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

Credits: azan recording "Beautiful adhan" by Adam-synagda, Wikimedia Commons, CC0.
Font: Cairo (SIL Open Font License). Privacy: https://codejq.github.io/islamic-clock/privacy.html
