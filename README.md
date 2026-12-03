# Book Lending

**A mobile book-lending system for a library owner and its readers.** Flutter app, Fastify REST API, SQLite. Arabic-first (right-to-left) with a full English mode.

Built as a final project for Damascus University. All book data (titles, authors, descriptions, covers) comes from the [Open Library](https://openlibrary.org/developers/api) API; stock and prices are generated for the demo.

| Reader (Arabic) | Reader (English) | Book details | Orders |
|---|---|---|---|
| ![Books, Arabic](docs/screenshots/01-books-ar.png) | ![Books, English](docs/screenshots/02-books-en.png) | ![Book details](docs/screenshots/03-details.png) | ![Orders](docs/screenshots/04-orders.png) |

| Owner catalogue | Owner orders | Reports and charts |
|---|---|---|
| ![Owner books](docs/screenshots/05-owner-books.png) | ![Owner orders](docs/screenshots/09-owner-orders.png) | ![Reports](docs/screenshots/06-reports.png) |

| User management | Reader notices and reminders |
|---|---|
| ![Manage users](docs/screenshots/07-manage.png) | ![Notices](docs/screenshots/08-notices.png) |

## Features

**For readers** (role id `borrower`, shown in the app as "Reader" / "قارئ")
- Browse a catalogue of 26 well-known books with real covers; search by title, author or category; filter by category and "available only"; sort by title, price or availability.
- Book details with description, category, price and live stock.
- Favourites, a cart, and checkout with delivery address, payment method (cash on receipt or bank transfer) and a return date per book.
- Orders list with status, cover, address and payment state; confirm receipt, or cancel while the order is still being prepared.
- Notices from the owner, and return reminders (also as local device notifications).

**For the owner**
- Add books by searching Open Library, edit any field, delete books (a book that has order history is archived instead of deleted).
- Order flow control: send, reject, cancel, mark paid, mark returned. Every action notifies the reader.
- Dashboard with low-stock counts and reports for 7, 30 or 90 days: orders, books borrowed, a bar chart by category and a donut chart by order status.
- User management: disable or enable accounts, change roles, reset passwords. An owner cannot disable or demote themselves.
- Send a notice to one reader or to all active readers.

**Across the app**
- Arabic-first right-to-left layout with a one-tap English toggle; the language is remembered.
- Mixed-direction text: English book titles inside Arabic screens keep correct punctuation and word order.
- Loading, empty and error states on every list; session expiry returns the user to the login screen with an explanation.

## Architecture

```text
Flutter app  --REST/JSON over HTTP-->  Fastify API  -->  SQLite (node:sqlite)
                                           |
                                           +--> Open Library (cached, owner search and seed)
```

The backend is layered — routes, schemas, services, repositories and database — so a layer talks only to the one below it: business rules are testable without HTTP and SQL lives in one place. Configuration, the API list and the mobile layer map are in [`docs/NOTES.md`](docs/NOTES.md); the design system is in [`mobile/DESIGN.md`](mobile/DESIGN.md).

Key decisions:
- **Stock integrity.** Stock changes once, inside a database transaction, when an order is sent, and is restored once on return or on cancel-after-send. Out-of-stock books cannot be ordered.
- **Security.** Passwords are hashed with scrypt and a random salt; JWT sessions last 7 days and stop working when the account is disabled or the password changes; the session token is kept in secure storage on the phone; login answers are identical for unknown phones and wrong passwords. Rate limits, a CORS allow-list, security headers and a 100 KB body limit are enforced, and production refuses to start without its required secrets. Sign-up as an owner always requires an invite code.
- **Offline-friendly catalogue.** A snapshot of the 26 catalogue books is stored in the repo, so a fresh database imports it without internet; `npm run seed` refreshes it from Open Library.
- **Few dependencies.** Backend: Fastify, `@fastify/jwt`, `@fastify/cors`, `@fastify/helmet`, `@fastify/rate-limit`; SQLite comes from Node itself. Mobile: `http`, `shared_preferences`, `flutter_secure_storage`, `flutter_local_notifications` (with `timezone`), `flex_color_scheme`/`material_ui`. No state-management or chart packages.

## Run it

Requirements: Node.js 22.13+ and Flutter 3.x.

```bash
# API
cd backend
npm install
npm start   # http://localhost:3000; creates data/library.db, imports the catalogue and seeds demo data
```

Demo accounts, created when `SEED_DEMO` is not `false` (development and test; never in production): owner `0999000000`, reader `0988111222`, password `demo1234`.

Optional: `npm run seed:demo` adds a lived-in demo dataset on top — four more readers, twelve orders in every state, loans due soon, due today and overdue, and notices. The screenshots above were taken with it. It is development-only (it refuses `NODE_ENV=production`), runs once, and needs the demo base accounts (with `SEED_DEMO=false` there is nothing to add).

```bash
# App
cd mobile
flutter pub get
flutter run -d chrome                                      # web, API on the same PC
flutter run --dart-define=API_URL=http://192.168.1.5:3000  # phone: the PC's LAN address
```

For a real phone, start the API with `HOST=0.0.0.0 npm start`. Backend settings are described in `backend/.env.example`.

## Testing

| Suite | Command | Result |
|---|---|---|
| Backend | `cd backend && npm run check` | ESLint, Prettier check and 62 tests passing |
| Mobile | `cd mobile && flutter analyze && flutter test` | Analyzer clean and 35 tests passing |

Backend tests run against an in-memory SQLite database and a fixture snapshot of Open Library, so they need no network; they cover authentication and role guards, input validation, the order lifecycle and stock, favourites, reports, reminders, security headers and configuration safety. Mobile tests run against a fake HTTP server, with the real app font loaded so text is measured as on a device, and cover every main screen and its key states, plus model parsing, login and session restore, network errors, automatic logout on a 401, bidi direction detection and chart rendering. The full coverage lists are in [`docs/NOTES.md`](docs/NOTES.md).

## Limitations

- **Web.** The app runs in a web build (Chrome) at phone width, verified against the live API with `flutter run -d chrome`.
- **Android.** The debug and release APKs compile, and the app was installed and launched on an API 36 x86_64 emulator, where reader login, catalogue, favourites, orders, notices and Open Library covers all worked against the live API. Untested: local notifications (no permission dialog was observed, and `Notifications.init()` swallows errors), the launcher icon, the splash screen and the release APK at runtime.
- **iOS.** iOS cannot be built on this machine: there is no `ios/` scaffolding and no macOS or Xcode. Adding it needs `flutter create --platforms=ios .` on a Mac.
- No dark mode.
- No push notifications; the app polls the server every 30 seconds and shows local reminders.
- No HTTPS setup or deployment; a release build refuses any non-https API base URL, so a real deployment must use HTTPS.
- Categories are derived from Open Library subjects by keyword rules, so a few are approximate; prices and stock are generated.
- The Android application id `com.booklending.app` is a placeholder, and no release signing key is configured.

---

<div dir="rtl" lang="ar">

## إعارة الكتب (ملخص بالعربية)

نظام إعارة كتب لمالك مكتبة وقرّائها: تطبيق **Flutter** وخادم **Fastify** وقاعدة بيانات **SQLite**. الواجهة عربية أولاً (من اليمين لليسار) مع زر للإنجليزية. مشروع تخرج في جامعة دمشق. كل بيانات الكتب (العنوان والمؤلف والوصف والغلاف) تأتي من واجهة Open Library، أما المخزون والسعر فمولّدان للعرض التجريبي.

**القارئ** (معرّف الدور في الـ API هو `borrower`، ويظهر في التطبيق باسم "قارئ"): تصفّح 26 كتاباً بأغلفتها الحقيقية، بحث وتصفية وترتيب، تفاصيل الكتاب، المفضلة، سلة وطلب مع العنوان وطريقة الدفع (نقداً عند الاستلام أو حوالة) وتاريخ إرجاع لكل كتاب، متابعة حالة الطلبات وتأكيد الاستلام أو الإلغاء قبل الإرسال، إشعارات من المالك وتذكيرات بموعد الإرجاع.

**المالك:** إضافة كتب بالبحث في Open Library وتعديلها وحذفها (الكتاب الذي له طلبات سابقة يُؤرشف)، التحكم بمسار الطلب (إرسال، رفض، إلغاء، تأشير الدفع، تأشير الإرجاع) مع إشعار القارئ عند كل إجراء، لوحة تقارير لمدة 7 أو 30 أو 90 يوماً مع مخطط أعمدة للتصنيفات ومخطط دائري لحالات الطلبات، إدارة المستخدمين (تعطيل، تغيير الدور، إعادة تعيين كلمة السر)، وإرسال إشعارات.

**في التطبيق عموماً:** واجهة عربية أولاً من اليمين لليسار مع زر للإنجليزية تُحفظ اللغة بعده، ومعالجة صريحة للنص مختلط الاتجاه (عناوين الكتب الإنجليزية داخل الشاشات العربية تحتفظ بعلامات الترقيم وترتيب الكلمات الصحيح)، وحالات تحميل وفراغ وخطأ في كل قائمة، وعند انتهاء الجلسة يعود المستخدم إلى شاشة الدخول مع توضيح.

**البنية:** تطبيق Flutter يتصل بخادم Fastify عبر REST/JSON، والخادم يخزّن في SQLite. الخادم مقسّم إلى طبقات (مسارات، مخططات تحقق، خدمات، مستودعات، قاعدة بيانات)، وكل طبقة تتخاطب مع التي تليها فقط، فتبقى قواعد العمل قابلة للاختبار دون HTTP ويبقى SQL في مكان واحد. الأمان: تجزئة كلمات السر بـ scrypt، وجلسات JWT تدوم 7 أيام وتنتهي عند تعطيل الحساب أو تغيير كلمة السر، وحفظ رمز الجلسة في تخزين آمن على الهاتف، وتحديد معدل الطلبات، وقائمة CORS مسموحة، ورؤوس أمان، وحد جسم 100 كيلوبايت، ورفض الخادم في الإنتاج للبدء بدون أسراره المطلوبة. التسجيل كمالك يتطلّب دائماً رمز دعوة. قائمة الكتب الـ26 محفوظة كنسخة ثابتة في المستودع، فيستوردها الخادم عند أول تشغيل دون إنترنت. التفاصيل الكاملة في `docs/NOTES.md` ونظام التصميم في `mobile/DESIGN.md`.

**التشغيل:** يلزم Node.js 22.13 أو أحدث وFlutter. شغّل الخادم بـ `npm install` ثم `npm start` داخل `backend`، ثم التطبيق بـ `flutter pub get` و`flutter run` داخل `mobile`. حسابات التجربة: المالك `0999000000` والقارئ `0988111222` وكلمة السر `demo1234`، وتُنشأ في التطوير والاختبار فقط ولا تُغرس في الإنتاج أبداً. لتشغيل الهاتف الحقيقي ابدأ الخادم بـ `HOST=0.0.0.0 npm start`.

**الاختبارات:** 62 اختباراً ناجحاً للخادم (مع ESLint وPrettier) و35 اختباراً ناجحاً للتطبيق (تحليل نظيف، تُشغَّل بـ `flutter analyze && flutter test`). تعمل اختبارات الخادم على قاعدة SQLite في الذاكرة ونسخة ثابتة من Open Library فلا تحتاج شبكة، وتغطّي المصادقة وأدوار المستخدمين والتحقق من المدخلات ودورة حياة الطلب والمخزون والبحث والمفضلة والتقارير والتذكيرات ورؤوس الأمان وإعدادات التشغيل؛ وتغطّي اختبارات التطبيق كل شاشة رئيسية وحالاتها الأساسية، مع تحليل النماذج وتسجيل الدخول واستعادة الجلسة وأخطاء الشبكة والخرج التلقائي عند 401 وكشف اتجاه النص ورسم المخططات.

**حدود معروفة:** يعمل التطبيق على نسخة الويب في Chrome عند عرض هاتف، مُتحقَّقاً منها مقابل الـ API الحي. على أندرويد: تُصرَّف نسختا التطوير والإصدار (APK) بنجاح، وثُبّت التطبيق وشُغّل على محاكي API 36 بمعمارية x86_64، حيث عمل تسجيل دخول القارئ والتصنيفات والمفضلة والطلبات والإشعارات وأغلفة Open Library مقابل الـ API الحي. ما زال غير مجرّب: الإشعارات المحلية (لم تُلاحظ أي نافذة إذن، ودالة `Notifications.init()` تتجاهل الأخطاء)، وأيقونة التطبيق، وشاشة البداية، وتشغيل نسخة الإصدار. أمّا iOS فلا يمكن بناؤه على هذا الجهاز (لا هيكل `ios/` ولا macOS أو Xcode)، ويلزم تشغيل `flutter create --platforms=ios .` على جهاز Mac. كذلك لا يوجد وضع داكن، ولا إشعارات دفع (يستطلع التطبيق الخادم كل 30 ثانية)، ولا إعداد HTTPS أو نشر، والتصنيفات مشتقة بقواعد من موضوعات Open Library وقد تكون تقريبية، والأسعار والمخزون مولّدان، ومعرّف تطبيق أندرويد `com.booklending.app` مؤقت وبدون مفتاح توقيع للإصدار.

</div>
