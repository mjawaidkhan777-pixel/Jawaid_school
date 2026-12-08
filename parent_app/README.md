# School Parent app (Flutter)

The parents' app for the school platform. One codebase for Android, iOS and the web.

| Home | Fees | Pay all | Child & wallet | Wallet controls | Alerts |
|---|---|---|---|---|---|
| ![](../docs/screenshots/parent-app/1-home.png) | ![](../docs/screenshots/parent-app/2-fees.png) | ![](../docs/screenshots/parent-app/3-pay-all.png) | ![](../docs/screenshots/parent-app/4-child-wallet.png) | ![](../docs/screenshots/parent-app/5-wallet-controls.png) | ![](../docs/screenshots/parent-app/6-alerts.png) |

## What parents can do

- **Home:** every child with today's gate/bus status and canteen balance; total fees due and how much the sibling discount saves
- **Fees:** vouchers by month with the sibling-discount line; **pay everything in one payment** (or a single voucher); payment QR for paying at a bank
- **Child:** canteen wallet, top-up, recent purchases (offline sales and flags shown), gate and bus history
- **Wallet controls:** daily limit, PIN above an amount, block whole categories (e.g. soft drinks) or single items; shows allergy protection
- **Lost card:** block it instantly; it stops working at the gate, bus and canteen
- **Alerts:** attendance, purchases, vouchers and payments
- **Account:** change password, sign out

Security: the login token is kept in the phone's secure storage (Android Keystore / iOS Keychain); staff accounts are refused; signing out clears it.

## Run

Needs Flutter 3.50+ and the backend running (see the main README).

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api      # Android emulator, backend on your PC
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000/api
flutter test                                                           # 11 tests, no backend needed
```

For the web build, start the backend with `CORS_ORIGINS=http://localhost:<port>`.
To try payments before a gateway account exists, start the backend with `ALLOW_DEMO_PAYMENTS=true`;
the pay sheet then shows a "Demo: mark as paid" button. **Never enable this in production.**

## Release builds

```bash
flutter build appbundle --dart-define=API_BASE_URL=https://your-school-domain/api   # Google Play
flutter build ipa       --dart-define=API_BASE_URL=https://your-school-domain/api   # App Store (on a Mac)
flutter build web --no-web-resources-cdn --dart-define=API_BASE_URL=https://your-school-domain/api
```

Before publishing: set the app ID (`pk.school.parent_app`) to the school's own, add the school logo as the app icon, and sign the Android build with the school's key.

## Not done yet

- Push notifications (Firebase): the backend already stores device tokens (`POST /api/me/devices`) and keeps an outbox of alerts; the app needs a Firebase project to register for them.
- Urdu translation and right-to-left layout.
- Homework, timetable, results and teacher messaging (they arrive with the academics module).
