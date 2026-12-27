# Rouzsean POS System

**A complete, offline-first Point of Sale system for sari-sari stores, variety stores and small
shops — rebuilt in Flutter for Android tablets and phones, Windows PCs and the web.**

Rouzsean POS started life as an Android-only Java app (`com.refresh.pos`). This project is a
ground-up rewrite in Flutter: every screen, dialog, business rule, print routine and database
table of the original has been carried over, so both apps can open the same `POS.db` file — now
with a modern interface, a PC version and a long list of features the original never had.

Everything runs **on the device**. There is no server to rent, no internet connection required and
no subscription: products, sales, utang, finances, staff and shifts live in one SQLite file on the
tablet or PC, and a second device can mirror the data over your local Wi-Fi when you want it.

### What it can do

- **Sell fast.** A searchable, category-grouped product grid with camera or USB barcode scanning,
  pack / piece pricing, quantity edits, discounts, and a checkout that accepts **Cash**, **GCash**
  or **Utang**, calculates change and prints a thermal receipt.
- **Track utang (credit).** Customer accounts with balances, payment history, partial or full
  payments that flow into the Cash Register or GCash balance, and receipts that show the running
  utang balance.
- **Fix mistakes safely.** Void or partially refund a receipt: stock goes back, money is reversed
  from the right drawer, and the receipt is stamped `VOIDED` / `REFUNDED`. Write off damaged or
  expired stock (or add found stock) without faking a sale.
- **Run shifts like a real register.** Open a shift with the cashier on duty and an opening float,
  take a live **X-reading** any time, then close with the counted cash: the app shows **Over** or
  **Short** against the expected drawer, optionally corrects the Cash Register, and files a frozen,
  printable **Z-reading** in the shift history.
- **Protect sensitive actions with PINs.** Give each staff member a Cashier or Manager role and an
  optional 4-digit PIN (stored hashed). Void / Refund and Stock Adjustment ask for a Manager or
  Owner PIN; backups, staff changes and Owner settings ask for the Owner PIN.
- **See the money.** Finance categories for expenses and income, an e-loading station, owner
  withdrawals and personal use, and a dashboard with daily / weekly / monthly sales charts, profit,
  cash on hand and GCash balance.
- **Never lose the data.** One-file backup export / restore that includes the app settings,
  automatic daily safety copies, and a safe way to move everything to a new device.
- **Use more than one device.** Optional LAN sync lets a second terminal mirror the main one over
  the shop's Wi-Fi.
- **Pick your screen.** Android with Bluetooth thermal printers and camera scanning, Windows for
  the counter PC with any installed printer and a USB scanner, or the web build in a browser.

### Quick start

```bash
flutter pub get
flutter run                        # choose an Android device, Windows or Chrome
flutter build apk --release        # Android APK: build\app\outputs\flutter-apk\app-release.apk
flutter build windows --release    # Windows PC build: build\windows\x64\runner\Release
flutter build web                  # Web bundle: build/web
```

Requires Flutter 3.47+ (Dart 3.13). See [Running](#running) for install steps, the
[Windows notes](#pc-version-windows) for the PC build, and
[Platform support](#platform-support) for what each platform can do.

### In this README

[Features](#features) · [Running](#running) · [PC version](#pc-version-windows) ·
[Platform support](#platform-support) · [Data compatibility](#data-compatibility) ·
[Project structure](#project-structure) · [UI design system](#ui-design-system) ·
[Tests](#tests) · [Differences from the Android app](#bug-fixes-and-intentional-differences-from-the-android-app) ·
[Backup and device transfer](#backup-restore-and-safe-device-transfer) ·
[Shift and X / Z readings](#shift-x--z-reading-rules) · [PIN roles](#pin-roles) ·
[Utang rules](#utang-ledger-rules) · [Void and refund rules](#void--refund-rules) ·
[Stock adjustment rules](#stock-adjustment-rules)

## Features

| Module | What it does |
| --- | --- |
| **Store Overview** | Live clock, Daily / weekly / monthly sales chart (`fl_chart`, drag to inspect a transaction), revenue (split into Cash / GCash / Utang), expenses, profit, inventory value, cash on hand, GCash balance, staff on duty; tap Cash / GCash to edit the balance. The whole dashboard scrolls as one page and adapts to narrow and wide screens. |
| **Sale** | Searchable category-grouped product grid with barcode scan, pack / piece pricing, cart quantity badges, long-press (or edit button) to change quantity & price, Clear Cart with confirmation, add-product shortcut. On a PC the search box stays focused so a USB barcode scanner just types a code and presses Enter: an exact barcode match (or the only product shown) is added to the cart and the box is cleared for the next scan. **F2** jumps to the search box, **F4** opens Checkout. |
| **Checkout** | Order summary, discount (clamped at ₱0, saved with the sale), seller picker (Owner + staff who worked today), CASH / GCASH / UTANG tiles, amount received + change, confirmation dialog with double-charge guard, receipt preview + ESC/POS printing. UTANG opens the customer picker, shows the customer's current and new utang balance, and charges the sale to that customer's ledger. |
| **Void & Refund** | New in this Flutter port. Every completed receipt offers a **VOID / REFUND** action: pick item quantities to refund (stepper per line, "Select all", optional reason) or void the whole remaining sale. Stock goes back, the money is reversed from the Cash Register / GCash balance (or the customer's utang), revenue and cost for the day drop, and the receipt is stamped `*** VOIDED ***` / `REFUNDED`. Voids and refunds can be layered (refund one item, then void the rest). |
| **Stock Adjustment** | New in this Flutter port. Write off stock (damaged, expired, lost, correction, other) or add stock back (found stock, correction, other) without a sale — from a product's options sheet or Product Detail → ⋮ → Adjust Stock. Write-offs are valued at the product's average purchase cost, count as an inventory expense on the dashboard and in a `STOCK WRITE-OFFS` section of the Expense Report; stock added back is neither income nor expense. Pack products can be adjusted by pack or by piece. A history button next to "Add New Product" opens the Stock Adjustments page with totals and every recorded adjustment. |
| **Utang Ledger** | Customer credit accounts (new in this Flutter port). Total outstanding card, search by name or phone, add / edit / delete customers, per-customer balance card and history (utang charges from checkout, payments and reversed charges), record a payment to the Cash Register or GCash balance with over-payment validation, "Pay full" shortcut and notes. Receipts for utang sales show `UTANG`, `CUSTOMER` and `UTANG BALANCE` instead of change. |
| **Receipt (Report)** | Sales history by day / week (Sunday–Saturday) / month / year, search by ID, product, seller or amount, totals, reprint receipt with correct change. Voided and refunded sales stay listed with `VOID`, `REFUNDED` or `PARTIAL REFUND` badges and net totals. |
| **Shift & Z-Reading** | New in this Flutter port. Open a shift with the cashier on duty and the opening float; the app-bar pill shows **NO SHIFT** / **SHIFT OPEN**. Any time during the shift, **X-READING** shows live totals without closing: sales by payment method (Cash / GCash / Utang), voids & refunds, cash-drawer reconciliation (opening float, cash sales, refunds, utang payments, loading sales, cash expenses, other income, adjustments, expected cash) and GCash movement. **CLOSE SHIFT** asks for the counted cash, shows Over / Short against the expected drawer (optionally setting the Cash Register to the counted amount) and saves a frozen **Z-READING** in the history list. Readings can be printed (Bluetooth on Android, PDF roll 58 / 80 mm elsewhere). |
| **Finance** | Expense / income categories, custom categories, month-to-date total card, entry dialog with date, account and notes; balances update automatically. |
| **Staff** | Date navigator, on-duty / daily payroll summary cards, roster with working checkbox for the selected date, per-day hours override, prorated salary. Each staff member also has a **POS role** (Cashier or Manager) and an optional **4-digit PIN** (stored hashed); the roster shows `CASHIER` / `MANAGER` and `PIN SET` chips. |
| **Rouzsean Use** | Owner consumption: take products at average cost, personal e-loading, money withdrawal. |
| **Loading Station** | E-loading providers (Globe, Smart, custom) with no-stock / low-balance badges, promo management, restock (logs an expense), sell load with cash/GCash. |
| **Settings** | Printers (Bluetooth SPP on Android; system print dialog + 58 / 80 mm paper size on PC and web), collapsible General / Receipt / Multi-Device Sync / PIN & Roles / Database & Sync sections, low-stock threshold, date format, light/dark theme, receipt header, sync role, Owner PIN (set / change / remove), safe one-file backup / restore (export includes the app settings; restore validates the file and keeps a safety copy of the current data; export/import is disabled with a notice on the web build). |
| **Support** | Terms of Use, Privacy Policy and app info. |

Plus: staff attendance prompt at startup, low-stock alert (products below threshold and loading
providers below ₱100), multi-device LAN sync (TCP 8080), daily sales totals, and light/dark themes.

## Running

```bash
flutter pub get
flutter run                 # pick a connected device (Android, Chrome, Windows, ...)
flutter build apk --release # installable Android APK in build\app\outputs\flutter-apk\app-release.apk
flutter build apk --debug   # debug Android APK (larger, for development)
flutter build windows --release   # PC release build in build\windows\x64\runner\Release
flutter build web           # Web bundle in build/web
```

Requires Flutter 3.47+ (Dart 3.13). The release APK is signed with the debug keystore, which is
fine for installing directly on the store's tablets (copy the APK to the device and open it, or use
`adb install`); publishing to the Play Store would need a private signing key.

**Installing on Android:** copy `app-release.apk` (from `build\app\outputs\flutter-apk\` after the
release build) to the phone or tablet and tap it — allow "Install unknown apps" for the file
manager or browser when Android asks. Existing data on the device is kept when updating over an
older build of the same app.

## PC version (Windows)

The Windows build is a full POS terminal: products, sales, utang, finance, staff, loading station,
sync and backups all work the same as on the tablet.

- **Run it:** build once with `flutter build windows --release`, then copy the whole
  `build\windows\x64\runner\Release` folder anywhere on the PC and start `rouzsean_pos.exe`.
  (The folder holds the exe, the Flutter DLLs, `sqlite3.dll`, `printing_plugin.dll` and
  `pdfium_printing.dll`; the `data` subfolder must stay next to the exe.)
- **Data location:** `%APPDATA%\com.rouzsean\rouzsean_pos\POS.db`. The daily safety copies are in
  `%APPDATA%\com.rouzsean\rouzsean_pos\backups\`. The same POS.db (or a backup file) can be moved
  between the tablet and the PC with **Settings → Database & Sync**.
- **Receipt printing:** receipts are rendered as a PDF sized to a 58 mm or 80 mm paper roll and sent
  to the Windows print dialog, so any installed printer (thermal receipt printer, laser printer,
  "Microsoft Print to PDF" / "Save as PDF") can print them. Choose the roll size in
  **Settings → Printers → Receipt paper size**; **Print Test Page** sends a small test slip.
  On the website version the browser's print dialog is used the same way.
- **USB barcode scanners:** plug in a keyboard-wedge USB scanner. On the Sale page the search box
  is focused automatically (and kept focused after each scan), so scanning a code and pressing
  Enter adds the matching product to the cart and clears the box for the next item. **F2** focuses
  the search box, **F4** opens Checkout when the cart has items.
- **Bluetooth printing and camera scanning** are Android-only; the Printers page explains the
  system print option instead. LAN multi-device sync works on the PC as MAIN or SECONDARY terminal.
- The `printing` plugin normally downloads the PDF engine (pdfium) while CMake configures; that
  step breaks when the project path contains a space (like "Rouzsean Project"). A copy of pdfium is
  bundled in `windows/pdfium` and `windows/CMakeLists.txt` points the plugin at it, so the build
  works offline and from any folder. Pass `-DPRINTING_PDFIUM_DIR=<path>` to use another copy.

## Platform support

| Capability | Android | Windows / Linux / macOS | Web |
| --- | --- | --- | --- |
| SQLite database | `sqflite` | `sqflite_common_ffi` | `sqflite_common_ffi_web` (SQLite WASM + IndexedDB) |
| Bluetooth receipt printer | Yes (`flutter_blue_classic`) | – | – |
| System print dialog (PDF roll 58 / 80 mm) | – | Yes (`printing` + `pdf`) | Yes (browser print) |
| Barcode input | Camera (`mobile_scanner`) or manual entry | USB keyboard-wedge scanner: Enter-to-add, F2 / F4 shortcuts | Camera in supporting browsers, otherwise manual entry |
| LAN multi-device sync | Yes | Yes | – |
| Backup export / restore | Yes | Yes | – |
| Product photos | Saved in app support folder | Saved in app support folder | Picked preview only (not persisted) |

**Web hosting:** `build/web` must be served over HTTP(S) with `sqlite3.wasm` and `sqflite_sw.js`
next to `index.html` (already copied by `flutter build web`). For the shared-worker multi-tab
database, serve with `Cross-Origin-Opener-Policy: same-origin` and
`Cross-Origin-Embedder-Policy: require-corp`; without them the app falls back to a basic worker.

## Data compatibility

The SQLite schema (version 30 = the original v26 tables plus the `customer` and
`customer_ledger` tables for the Utang ledger, the `sale_return` and `sale_return_item` tables for
voids and refunds, the `stock_adjustment` table for write-offs and stock-in corrections, the
`shift` table for X / Z readings, three extra `sale` columns: `discount`, `paid_total` and
`voided`, and two `staff` columns: `pos_role` and `pin_hash`), default
finance categories (`Batelec`, `Water Utility`,
`Online Shopping`, `Inventory`, `OWNER_USE`, `Other Income`), default loading providers
(`Globe`, `Smart`) and capital keys (`store_cash`, `gcash_balance`) are identical to the original.
"Now" is always Philippine time (UTC+8) regardless of device time zone, matching
`DateTimeStrategy` in the original. A `POS.db` exported from the Android app can be loaded with
**Settings → Database & Sync → Import/Restore Data**; opening a v26, v27, v28 or v29 database
upgrades it in place by adding the utang / return / stock adjustment / shift tables and the new
sale and staff columns, leaving all existing data untouched (older sales fall back to their
`total` as the amount charged; existing staff default to `CASHIER` with no PIN).

**Settings → Database & Sync → Export/Backup Data** now writes a single `POS_Backup_<date>.zip`
that holds `POS.db` plus a small `settings.json` (theme, low-stock threshold, receipt address /
phone / hide-phone, date format). Import/Restore Data accepts this zip and also a plain `POS.db`
from the original app or an older export. See "Backup, restore and safe device transfer" below.

## Project structure

```
lib/
  main.dart, app.dart          bootstrap, providers, themes
  core/                        prefs, formatting, Philippine date/time strategy, AppState
  data/                        SQLite database + schema, sync controller/transport, DAOs
  domain/                      business logic: inventory (products, stock, adjustments), sale, finance, staff, loading, capital, utang, shift (readings), security (PIN roles); backup bundle, validator, auto-backup files
  services/                    ESC/POS byte sequences, Bluetooth printer, receipt PDF (58 / 80 mm), reading PDF (X / Z reports), product image storage
  ui/
    main_shell.dart            action bar (+ shift status pill) + navigation drawer + 12 pages
    home/ sale/ utang/ inventory/ finance/ staff/ owner/ loading/ settings/ support/ shift/ security/
    widgets/                   common widgets, dialogs, product image, PosPageState mixin, ActivePageScope
```

Files ending in `_io.dart` / `_web.dart` (or `_stub.dart`) are selected at compile time with
conditional exports (printer, sync transport, database bootstrap, backup validator, backup files,
product image storage).

## UI design system

The interface was rebuilt on a shared design system instead of per-screen hard-coded styles:

- `lib/ui/theme.dart` — `AppColors`, `AppGradients`, and `AppSurface.of(context)` which exposes
  light/dark tokens (background, card, field, border, text, muted, shadow, `inputDecoration()`,
  `cardDecoration()`, `tint()`).
- `lib/ui/widgets/common.dart` — `PosButton` (gradient, icon, disabled state), `PosAppBar`,
  `PosBackBar`, `SoftCard`, `IconBadge`, `PillChip`, `PosSegmented`, `ReportSectionLabel`,
  `ReportColumnHeader`, `showToast`.
- `lib/ui/widgets/dialogs.dart` — shared confirm / message / text-input dialogs; the text-input
  dialog is a `StatefulWidget` that owns and disposes its `TextEditingController` with the route.

Every screen (dashboard, sale, checkout, receipt, void / refund, utang ledger and customer detail,
inventory, stock adjustment, finance, staff, loading station, Rouzsean Use, settings, printers,
support, reports, splash) uses
these components, with stacked
responsive layouts for narrow phones (327 px wide and up) and a single scrolling column on
short screens. Dialogs with text fields own their controllers in a `State`, so closing a dialog
while it is animating out no longer throws `A TextEditingController was used after being disposed`.

## Tests

```bash
flutter analyze
flutter test
```

82 tests cover the sale register (totals, pack/piece pricing, stock deduction, reports), finance
balances and categories, staff salary/attendance, loading station flows, owner use and restock
expenses, date/number formatting, utang balances / payments / capital crediting / deletion rules,
the v26 → v27, v27 → v28, v28 → v29 and v29 → v30 database upgrades, void / refund rules (cash,
GCash and utang reversals, stock restore, partial refunds until fully refunded, discounted
refunds, per-piece refunds, the utang over-reversal guard, revenue and cost-of-goods reduction),
stock adjustment rules (write-offs lower stock at the weighted-average lot cost without moving
cash or creating finance entries, over-removal and invalid quantities are rejected, stock-in
raises stock without touching expenses, pack-by-piece adjustments, date filtering and history
ordering), and the safe-transfer pieces: backup bundle packing and parsing (zip with settings,
plain `POS.db` still accepted), backup validation (real database accepted; text, empty,
garbage-header, foreign SQLite and newer-version files rejected), the safety copy written before a
restore, daily auto-backup (one copy per day, pruned to 7) and safety-copy pruning, transferable
settings (device-only prefs such as printer and sync are never exported or overwritten, malformed
values are ignored), and receipt PDF generation for 58 mm and 80 mm rolls (discount, utang, voided
and refunded receipts, test page). Shift and PIN coverage: opening a shift (one open shift at a
time, float and register / GCash snapshots), X-reading totals across every money source (cash,
GCash and utang sales, voids / refunds by account, utang payments, loading sales, cash and GCash
expenses, manual register edits as "other adjustments", expected cash and GCash net change),
closing a shift (frozen Z-reading, variance, register update on/off, history, rejected double
close and invalid counted amounts), reading JSON round-trip and X / Z reading PDFs for 58 and
80 mm, PIN validation / hashing (never stored in plain text), staff role and PIN persistence, the
role matrix for every protected action, the "no PINs means nothing is locked" rule, and the v29 →
v30 upgrade (shift table, staff PIN columns, existing staff default to Cashier). Widget tests boot
the full shell on a temporary database, add a product to the cart, and walk the checkout → receipt
flow. Regression tests also cover the balance-edit dialog cancel/save path (disposed text
controller crash), sale search / clear cart / edit-item dialog, the PC Sale page (Enter adds an
exact barcode match and clears the box, Enter adds the only visible match, ambiguous or unknown
text adds nothing, desktop auto-focus and release when the tab changes, F2 focuses search, F4
opens Checkout), the Printers page system print options with remembered paper size, the backup
notes on the Settings page, the Shift page flow (open a shift → cash sale → X-reading stays open →
close with counted cash → short variance → Z-reading → history), closing a shift with a staff PIN
prompt, stock adjustment and void / refund asking for a Manager PIN (cashier PIN rejected, wrong
PIN rejected), and the Owner PIN flow in Settings (set with confirmation, gates staff changes and
PIN removal). The remaining regression tests cover the Sunday–Saturday weekly report range with
clamped reprint change, negative-discount clamping, capital-key upserts, the discount rows and
change on a discounted receipt, the full utang checkout → customer picker → confirmation →
receipt flow, the Utang ledger pages (list, detail, add-customer validation, over-payment
rejection and payment recording), refunding selected items from the receipt, voiding a sale and
seeing the VOID badge in the report, the blocked utang reversal warning, the stock adjustment
dialog (product options → write-off with confirmation, note and refreshed stock; blocked
over-removal; stock-in by piece without confirmation; history page), the Expense Report write-off
section with its note dialog, and the dashboard counting write-offs as expenses and subtracting
them from profit.

## Bug fixes and intentional differences from the Android app

These are small bug fixes or platform adaptations; everything else follows the original logic.

- **Disposed text controllers**: the edit-balance, text-input and sale "Edit Item" dialogs used to
  dispose their `TextEditingController` immediately after `showDialog` returned, which crashed with
  a red screen (`TextEditingController was used after being disposed`) while the dialog was still
  animating out — most visibly after Cancel/Save in the GCash/Cash balance dialog. Each dialog is
  now a stateful widget that disposes its controller only when the route is fully removed.
- **Capital keys are upserted** (`INSERT OR REPLACE`) so balances are recreated if the `capital` row
  is missing instead of silently staying at ₱0.
- **Report weekly range** now covers Sunday–Saturday (the original ended on the wrong day), and
  daily boundaries match the dashboard.
- **Reprinting a receipt** passes the sale's actual total as "amount paid" and clamps change at
  ₱0, so reprints no longer show a negative change; the printed payment method comes from the sale.
- **Negative discounts** are clamped to ₱0 and the CHARGE button is locked while a sale is being
  saved, preventing double charges from double taps.
- **Discounts are saved with the sale**: the original only subtracted the discount from the money
  collected — the sale row kept the pre-discount subtotal, so a reprinted receipt showed the
  undiscounted total and calculated the change from it. The `sale` row now stores `discount` and
  `paid_total`; receipts show `SUBTOTAL`, `DISCOUNT` and `TOTAL` (what was charged), change and
  refunds are based on the amount actually charged, and reports count the discounted total.
- **Input validation** in the product, category, staff, hours, finance, loading, restock and
  discount dialogs (empty names, NaN / negative amounts, pack pieces < 1, purchase details needing
  both quantity and cost).
- **Low-stock alert** counts fractional stock (pieces) correctly; the thresholds are clamped at 0.
- **Backup export/import** shows a notice on the web build instead of failing. On Android and
  Windows the exported zip includes the transferable settings and the restore validates the file
  first; see the next section.
- **Income / expense report dividers** use theme colors (they were hard-coded near-black and
  invisible in light mode).
- **Staff page** attendance checkbox now actually toggles the selected day's work log, and the
  on-duty / payroll cards reflect it.
- **Editing worked hours** replaces the day's work log (`StaffController.setWorkHours`) instead of
  the original 4-argument `toggleWork` call that could add a second log.
- **Owner money withdrawal** deducts the Cash Register / GCash balance once. The original deducted
  it in the page and again inside `FinanceController.addTransaction`.
- **Store Overview "Staff on duty"** is filled from the work logs of the current day.
- **Sync restart** really stops and restarts the transport when the role or server IP changes.
- **Sale page badge** counts all cart lines of a product (whole packs and pieces) instead of
  overwriting with the last line.
- **Product Detail → Stock tab** shows each lot's real `date_added` formatted with the chosen date
  format (the original formatted the current time).
- **Theme toggle** applies instantly across the app instead of recreating the activity.
- **Chart** is rendered with `fl_chart` (gold line, area fill, drag-to-inspect) in place of
  achartengine; the navigation uses an `IndexedStack` instead of a `ViewPager`.
- **Dark mode readability**: a few table texts in the income/expense reports and the checkout
  grand total use lighter colors on dark backgrounds.
- **Platform limits** listed in the table above (Bluetooth printing and camera scanning on Android
  only, no sync/backup on web, manual barcode entry where no camera scanner plugin exists).
- `res/raw/products.csv` from the original was unused by the app and is not included.

## Backup, restore and safe device transfer

Everything the store owns lives in one SQLite file (`POS.db`): products, stock lots, every sale and
line item, voids / refunds, stock adjustments, utang customers and ledger, loading, finance, staff,
payroll and capital (cash register, GCash balance).

**Moving to a new device (tablet → tablet, tablet → PC, PC → tablet):**

1. On the old device open **Settings → Database & Sync → Export/Backup Data**. Save the
   `POS_Backup_<date>.zip` it creates to Downloads / Google Drive / a USB drive.
2. Copy that file to the new device (or open the PC app and read it from the same folder).
3. On the new device install / start the app, open **Settings → Database & Sync → Import/Restore
   Data** and pick the zip. Confirm the warning.
4. The backup is checked, the new device's current data is copied aside as a safety copy, the
   backup is restored, the transferred settings are applied, and the app reloads with all products,
   stock, transactions and money intact.

**What the backup zip contains:** `POS.db` (the database) and `settings.json` with the transferable
preferences — theme, low-stock threshold, receipt address, receipt phone, hide-phone and date
format. Device-only settings are deliberately not exported or overwritten: the saved Bluetooth
printer, sync role / server IP, staff prompt date and printer paper size.

**Safe restore:**

- The file is validated before anything is touched: it must be a POS backup zip or a plain SQLite
  `POS.db`, contain the Rouzsean POS tables, come from the same or an older schema version (a
  backup from a newer app version is refused with a message to update the app) and pass SQLite's
  `PRAGMA quick_check`. Non-backup, damaged or newer-version files show an explanation and leave
  the current data untouched.
- Before a restore overwrites anything, the current database is copied to `backups/` next to the
  data file as `POS_before_restore_<date>_<time>.db` (the newest 5 are kept). To roll back, copy the
  desired safety copy into place (or restore it as a plain `.db` backup from the import dialog).
- **Daily auto-backup:** each day the app first opens, it quietly writes
  `backups/auto/POS_auto_<date>.db` next to the data file and keeps the newest 7 days. One copy is
  written per day; it never blocks startup and a failure is ignored.

## Shift, X / Z reading rules

Shifts and readings are an addition that is not in the original Android app. Open **Shift &
Z-Reading** from the navigation drawer (under SYSTEM) or tap the **NO SHIFT / SHIFT OPEN** pill in
the app bar.

- **Open Shift** records the cashier on duty (Owner or any staff member), the opening float
  (prefilled with the current Cash Register balance, editable), and the Cash Register and GCash
  balances at that moment. Only one shift can be open at a time.
- **X-Reading** is a live report while the shift is open: it never resets or closes anything.
  **Closing the shift** produces the **Z-Reading**, which is frozen (saved as JSON inside the shift
  row) and listed under Z-Reading History; later sales or balance changes never alter a saved
  Z-reading. History cards show the net sales and a `BALANCED` / `OVER` / `SHORT` chip.
- A reading contains four sections:
  - **SALES** — number of transactions, gross sales (amounts actually charged), discounts, net
    sales (gross minus voids / refunds of any payment method), and the Cash / GCash / Utang split.
  - **VOIDS & REFUNDS** — records in the shift (with the void count) and the amounts reversed from
    Cash, GCash and Utang.
  - **CASH DRAWER** — opening float, cash sales, cash refunds, utang payments received in cash,
    e-loading sold for cash, cash expenses from Finance (restock, bills, owner withdrawals...),
    other cash income, **other adjustments** (see below), then **expected cash**.
  - **GCASH** — GCash sales, refunds, utang payments, loading sales, expenses, income, other
    adjustments, the net change and the GCash balance.
- **Expected cash** = opening float + the change of the Cash Register balance during the shift
  (`store_cash` now minus `store_cash` at open). The itemized cash lines explain that change;
  **Other adjustments** is the remainder that has no recorded source (for example a manual edit of
  the Cash Register on the dashboard, or an expense dated earlier the same day, since Finance
  entries carry a date but no time). The itemized lines plus Other adjustments always add up to
  the expected cash.
- **Counted cash** is entered when closing. The variance is `counted − expected`: **Over**, **Short**
  or **Balanced**. With "Set Cash Register to counted cash" ticked (default), a non-zero variance
  sets the Cash Register to the counted amount so the books match the drawer; untick it to keep the
  register as is. Notes are optional and stored with the Z-reading.
- **Printing**: `PRINT READING` sends the X / Z report to the saved Bluetooth printer on Android or
  opens the system print dialog with a PDF roll (58 / 80 mm, chosen in Settings → Printers)
  elsewhere. Amounts print as `PHP 0.00` like receipts.
- Shifts use the device clock (Philippine time) and the `shift` table; they travel with the
  database in backups and LAN sync.

## PIN roles

PIN protection is optional and progressive: **a gate only asks for a PIN when a configured PIN can
unlock that action**, so a store with no PINs keeps working exactly as before.

| Action | PIN that unlocks it |
| --- | --- |
| Void / Refund | Manager or Owner PIN |
| Stock Adjustment (write-off / stock-in) | Manager or Owner PIN |
| Close Shift (Z-reading) | Any staff PIN or the Owner PIN |
| Restore Backup | Owner PIN |
| Add / edit / delete staff, set or remove staff PINs | Owner PIN |
| Change / remove the Owner PIN | Owner PIN |

- **Owner PIN**: set, change or remove it in **Settings → PIN & Roles**. The first Owner PIN can
  be set without a prompt; changing or removing it asks for the current Owner PIN. It lives in the
  device preferences (only its salted SHA-256 hash is stored) and is **not** part of backups or
  settings transfer, so after restoring a backup on a new device, set the Owner PIN again.
- **Staff PINs and roles**: in the Staff page, **Add New Staff** / **Edit** choose a POS role
  (`Cashier` or `Manager`) and an optional 4-digit PIN; editing a staff member with a PIN can keep,
  replace or remove it. PINs are stored as salted SHA-256 hashes, never as plain text, and a
  cashier PIN cannot unlock manager actions. The roster shows `CASHIER` / `MANAGER` and `PIN SET`
  chips.
- A wrong PIN shows "Incorrect PIN" and clears the box; Cancel leaves the protected action undone.
- With no Owner PIN set, staff management and backup restore stay open; with no Manager or Owner
  PIN (owner or a Manager staff member), Void / Refund and Stock Adjustment stay open; with no
  PINs at all, closing a shift needs no PIN and the cashier on duty is recorded as "closed by".

## Utang ledger rules

The utang (credit) ledger is an addition that is not in the original Android app:

- An **UTANG sale** counts toward revenue at sale time (shown separately as "Utang" in the Store
  Overview legend) and does **not** change the Cash Register or GCash balance. Stock is deducted
  and the sale is saved and printed like any other sale.
- A **payment** adds to the Cash Register or GCash balance chosen in the payment dialog; it is a
  collection of money already counted as revenue, not new income. Payments cannot be zero, negative
  or larger than the customer's outstanding balance.
- Each customer's balance is the sum of charges minus payments and reversals. Customers with ledger
  history cannot be deleted (to keep the ledger auditable); customers without history can.
- Receipts for utang sales print `UTANG: PHP <amount>`, `Customer: <name>` and
  `Utang Balance: PHP <balance after this charge>` instead of PAID / CHANGE.
- Voiding or refunding an utang sale adds a **RETURN** entry ("Charge reversed") to the customer's
  history and lowers the balance; no cash moves. It is blocked while the customer owes less than
  the amount to reverse (for example after they have already paid part of it).

## Void & refund rules

Void and refund are additions that are not in the original Android app. Open a completed receipt
(right after checkout or from Receipt history) and use the **VOID / REFUND** button in its header.

- **Refund** returns selected quantities of one or more lines. **Void** cancels whatever is left of
  the whole sale. Both put the returned items back into stock.
- The money reverses to where it came from: the Cash Register for CASH sales, the GCash Balance for
  GCASH sales, or the customer's utang for UTANG sales (no cash movement).
- Revenue and cost of goods are reduced on the day the void or refund is recorded (a void or refund
  of an earlier sale lowers today's revenue and the matching account in the Store Overview legend).
  Voided sales are skipped by the dashboard chart but stay in Receipt history, badged `VOID` with a
  ₱0 net total.
- Refunds can be partial and repeated until every unit is returned; each line shows how many units
  are left and how many were already returned. After a partial refund, voiding reverses only the
  remainder. Refund amounts share any discount proportionally to line value, and returning every
  remaining unit gives back exactly what was still paid.
- The reprint keeps the original `TOTAL`, payment and `CHANGE` rows, adds a red `REFUNDED` row and
  a `*** VOIDED ***` stamp for voided sales; the ESC/POS printout gets `Refunded:` / `*** VOIDED ***`
  lines too.
- Packages sold by the piece are refunded per piece and restore the matching fraction of a pack to
  stock.

## Stock adjustment rules

Stock adjustments are an addition that is not in the original Android app. Open a product in
Inventory (or Product Detail → ⋮ → Adjust Stock) and choose **Stock Adjustment**.

- **WRITE-OFF** removes stock for Damaged, Expired, Lost / Missing, Correction or Other. It asks for
  confirmation, shows the value being written off and cannot remove more than is on hand. Each
  adjustment stores the product, quantity, unit cost, total cost, reason, optional note and time.
- **STOCK IN** adds stock back for Found stock, Correction or Other. It needs no confirmation and is
  neither income nor expense (it raises the stock value only).
- Both are valued at the product's **weighted-average purchase cost** across all of its stock lots
  (`Σ lot cost × lot quantity ÷ Σ lot quantity`), the same basis used by Rouzsean Use; a product
  with no purchase cost on record is valued at ₱0.
- Stock adjustments **never change the Cash Register or GCash balance** and do not create a Finance
  transaction, so they cannot be double counted.
- Write-offs count in the Store Overview **TOTAL EXPENSES** for the period and are subtracted from
  **Profits**; they lower the inventory value through the stock they remove. The Expense Report has
  a **STOCK WRITE-OFFS** section (product and reason, quantity, date, value, note via the info
  icon) and its total includes them. Stock added back appears only on the Stock Adjustments history
  page (written-off and stock-added totals plus every record), opened from the history button next
  to "Add New Product" in Inventory.
- Pack products sold by the piece can be adjusted **by pack or by piece**; pieces are stored as
  `1 / piecesPerPack` of a pack, matching how piece sales are kept in stock.
