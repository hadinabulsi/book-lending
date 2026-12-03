# Design system: Book Lending

Arabic-first (RTL) app with an English toggle. Warm, calm, "library" feel: cream paper background, brown ink accents, white cards with thin borders, no heavy shadows.

Source of truth in code: `lib/core/theme.dart` (colours, theme) and `lib/core/ui.dart` (shared components). Change a value there, not in a screen.

## 1. Colours (`AppColors`)

| Token | Hex | Use |
|---|---|---|
| ink | #1C1917 | Body text, titles |
| muted | #6B645F | Secondary text, hints, captions |
| cream | #FAF6EF | Page background, app bar |
| surface | #FFFFFF | Cards, inputs, navigation bar |
| line | #E7DFD0 | Card and input borders, dividers |
| brown | #92400E | Primary: buttons, selected chips, prices, focus ring |
| brownDark | #78350F | Gradient end on image overlays, pressed floating button |
| amber | #B45309 | Warning: "one copy left", unpaid, preparing |
| teal | #0F766E | Info: sent, borrowed-books stat |
| green | #166534 | Success: available, paid, received |
| red | #B91C1C | Errors, favourite heart, notification badge |

Rules

- One primary colour (brown). Never use two saturated colours side by side in one component.
- Status colours always carry text or a dot, never colour alone (accessibility).
- Tinted backgrounds use the colour at 10% alpha (`color.withValues(alpha: .1)`).
- Text on brown is white. Contrast is above 4.5:1 for ink on cream and brown on white. `muted` is #6B645F (5.4:1 on cream); `amber` #B45309 and `green` #166534 keep status text on its 10% tint at 4.4:1 or more (amber 4.5:1); brown on its tint is 5.9:1.

## 2. Typography

Font: **Thmanyah Sans** (Regular 400, Medium 500, Bold 700). Set once as `kFontFamily` in `theme.dart`; the theme applies it everywhere, so screens never name a font.

| Style | Size / weight | Use |
|---|---|---|
| headlineSmall | 22 / 700 | Screen headline |
| titleLarge | 19 / 700 | Page titles |
| titleMedium | 15.5 / 700 | Card titles, section titles |
| titleSmall | 13.5 / 700 | Small headings |
| bodyLarge | 15 / 400, line height 1.5 | Descriptions |
| bodyMedium | 13.5 / 400 | Default text |
| bodySmall | 12 / 400, muted | Captions, dates |
| labelLarge | 14 / 700 | Buttons |

- Use only the three weights above. No faux italic (Arabic has none). No letter-spacing on Arabic text (it breaks letter joining).
- Numbers: Western digits (0-9) are used, matching the data and the phone-number format.

## 3. Spacing and shape

- Grid: 4 px base. Common steps: 4, 8, 10, 12, 16, 24.
- Screen padding: 16 horizontal. List gap: 10-12. Bottom padding on lists: 24 (so the floating cart button never covers the last item).
- Radius: cards 16, inputs 14, small thumbnails 8-12, hero image 24, buttons and chips fully rounded (999).
- Elevation: none on cards (border only). Only the floating action button and snack bars float.
- Touch targets: at least 48 px high (buttons are 50). Filter chips are 46 px tall; text buttons are at least 48 px.

## 4. Components (`lib/core/ui.dart`, `lib/core/theme.dart`)

| Component | What it is |
|---|---|
| Card | White, 16 radius, 1 px `line` border, no shadow |
| Book card | Large cover (96 px wide, soft shadow) with title, author and category on top, price and availability on one row at the bottom; the whole card is one button with a spoken label (title, author, stock) |
| Filled button | Brown, pill, 50 px tall, white bold label; disabled = grey |
| Outlined button | Brown border and text, pill |
| Input | White fill, 14 radius, `line` border, brown 1.4 px border on focus, leading icon |
| `tintedIcon` | Icon in a rounded square with 10% tinted background; used on cards and section titles |
| `sectionTitle` | Tinted icon + title row |
| `bookCover` | Book cover: Open Library image when the book has one, otherwise a category picture; 3:4 ratio |
| `qtyPill` | Availability pill: coloured dot + label (green 2+, amber 1, red 0) |
| `tagChip` | Category tag, cream background |
| `statusChip` | Order status chip: preparing (amber), sent (teal), received (green), returned (brown), cancelled (muted), rejected (red) |
| `infoRow` | Icon, muted label, value; used in detail and order cards |
| `statCard` | Big number with icon and label (reports) |
| `BarChart` / `DonutChart` | Reports charts drawn with `CustomPainter` (`lib/core/charts.dart`): a bar chart for categories (top five plus "Other") and a donut for order status. No chart package |
| `chartLegend` | Chart legend row: colour dot, label, value and share |
| `emptyState` | Illustration, bold line, optional muted hint (`lib/core/helpers.dart`) |
| Details header | Contained cover on a soft backdrop |
| Login header | Logo, title and subtitle on the cream page above a bordered card; no photo header |
| Sort and filter sheet | Bottom sheet with title, price and availability sort options and an "available only" switch; a dot on the books toolbar button marks a non-default sort or filter |
| Dialog | 24 radius, title, icon, clear Cancel and red Delete buttons |
| Navigation bar | White, 68 px, pill indicator in brown, icon + label |
| Snack bar | Floating, 12 radius, dark ink with white text; used for success and error messages |

## 5. RTL and mixed-direction text

- Direction comes from the language toggle (`store.ar`); the whole app is wrapped in one `Directionality`.
- Use directional values only: `EdgeInsetsDirectional`, `AlignmentDirectional`, `start`/`end`. Never `left`/`right`.
- Icons that imply direction (back arrow, chevrons) flip automatically; do not hard-code them.
- Text alignment: use `start`, which follows the language.
- Layout order is mirrored: image on the right in Arabic, on the left in English.
- Every user-visible string has an Arabic and an English version through `store.t(ar, en)`. Arabic is the default.
- Text that comes from data (book titles, authors, categories, descriptions) uses `dataText` (`lib/core/bidi.dart`). It sets the paragraph direction from the text itself, so an English title keeps its punctuation and word order inside the Arabic UI, while `start`/`end` alignment still follows the UI direction and the edges line up with the screen. Pass `paragraph: true` for descriptions.
- Mixed text is otherwise left to the Unicode bidi algorithm; do not insert manual marks.

## 6. States

- Loading: centred `CircularProgressIndicator` with a label (`loadingState`); buttons that save are disabled while the request runs.
- Empty: `emptyState` with a helpful hint (no orders, no favourites, no notifications, no data in period).
- Error: `errorState` (cloud icon, message and retry button) for server problems and no connection; a snack bar with a translated message (`store.errText`) for transient errors. Reports show an error state if they cannot load.
- Shared look in `core/helpers.dart`: `loadingState`, `emptyState` and `errorState`, used for reports, user management, empty cart, orders, notifications and search.
- Stock: 0 = red "unavailable" and the add-to-cart button is disabled; 1 = amber "one copy left"; 2+ = green.
- Selected: brown fill with white text (chips), brown pill (navigation).
- Pressed/focus: Material ripple; inputs show the brown focus border.
- Offline images: if a cover fails to load, the category picture is shown instead.

## 7. App identity

- Name: "Book Lending" (Arabic "إعارة الكتب" through `values-ar/strings.xml`).
- Icon: open book with a bookmark on brown, cream pages. Generated with a small Python script from flat shapes (no font, no third-party artwork). Files: `android/app/src/main/res/mipmap-*` (legacy), `drawable-*/ic_launcher_foreground.png` and `mipmap-anydpi-v26/ic_launcher.xml` (adaptive), `web/icons`.
- Splash: cream background with the icon tile in the centre, `drawable/launch_background.xml`; Android 12+ uses `values-v31/styles.xml`.

## 8. Notes

- The system has no dark mode, no motion or animation pass, and no device check at large accessibility font scales.
- The launcher icon and splash screen have not been run on a device.
