# Amaliyot widget — sozlash

Ma'lumot manbai: `https://amaliyot.uznpu.uz/ai/api` (faqat GET, `Authorization: Bearer <token>`).
Tokenni ilova ichida ⚙ Sozlamalar orqali kiritasiz. U kodga yozilmaydi.

## 1. Paketlarni o'rnatish

```bash
flutter pub get
```

## 2. Windows / macOS / Linux — doim ochiq oyna

```bash
flutter run -d macos      # yoki windows / linux
flutter build macos       # build/macos/Build/Products/Release/amaliyot_wdg.app
flutter build windows     # build/windows/x64/runner/Release/
flutter build linux       # build/linux/x64/release/bundle/
```

- Ramkasiz 340×540 oyna, ekranning o'ng yuqori burchagida ochiladi.
- 📌 tugmasi bilan "doim boshqa oynalar ustida" rejimi yoqiladi yoki o'chiriladi. Tanlov saqlanib qoladi.
- Oynani sarlavhasidan ushlab surish mumkin.
- Yangilash oralig'i Sozlamalarda o'zgartiriladi (standart 5 daqiqa).
- macOS: `DebugProfile.entitlements` va `Release.entitlements` fayllariga
  `com.apple.security.network.client` qo'shildi. Busiz macOS ilovasi internetga chiqa olmaydi.
- Linux'da `window_manager` uchun quyidagi paket kerak: `sudo apt install libgtk-3-dev`.

## 3. Android bosh ekran widgeti

Hammasi tayyor: `AmaliyotWidgetProvider.kt`, `res/layout/amaliyot_widget.xml`, manifest.

```bash
flutter run -d <android>
```

Ilovada tokenni kiriting. Keyin bosh ekranni uzoq bosing → Vidjetlar → **amaliyot_wdg**.
Ilova yopiq bo'lsa ham widget har 30 daqiqada o'zi yangilanadi (WorkManager).
⟳ tugmasi bosilganda darhol yangilanadi.

## 4. iOS bosh ekran widgeti (Xcode'da bir marta qilinadi)

1. `open ios/Runner.xcworkspace`
2. **File → New → Target → Widget Extension**. Nomi: `AmaliyotWidget`.
   "Include Configuration App Intent" belgisini olib tashlang. Activate scheme → Cancel.
3. Xcode yaratgan `AmaliyotWidget/` ichidagi `.swift` fayllarni o'chiring. O'rniga shu
   papkadagi `ios/AmaliyotWidget/AmaliyotWidget.swift` faylini target'ga qo'shing.
4. **Runner** va **AmaliyotWidget** target'larining har birida: Signing & Capabilities → + Capability →
   **App Groups** → `group.uz.npuu.amaliyot`.
5. AmaliyotWidget target → General → Minimum Deployments: **iOS 17.0**.
6. Runner target → Build Phases → "Embed Foundation Extensions" bo'limini
   "Run Script" (Flutter) bosqichidan **yuqoriga** suring. Aks holda "Cycle inside Runner" xatosi chiqadi.
7. `flutter run -d <iphone>` → tokenni kiriting → bosh ekranda "+" → Amaliyot.

## Ko'rsatkichlar

| Ko'rsatkich | Endpoint |
|---|---|
| Talabalar | `/students` |
| Amaliyotlar | `/internships` (+ desktop'da so'nggi 5 tasi) |
| Amaliyot joylari | `/companies` |
| Bugungi davomat | `/attendance?date=YYYY-MM-DD` |
| Topshiriqlar | `/submissions` |
| Xavf guruhi | `/reports/risk` |

Ro'yxatni o'zgartirish uchun 3 joyni tahrirlang:
- `lib/api.dart` → `metricDefs`
- `AmaliyotWidgetProvider.kt` → `defs`
- `AmaliyotWidget.swift` → `defs`
