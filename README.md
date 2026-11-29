# Khaata — Shared Room Ledger & Expense Tracker

[![Flutter](https://img.shields.io/badge/Flutter-3.41.0-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.11.0-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Firebase](https://img.shields.io/badge/Firebase-Firestore%20%7C%20Auth-FFCA28?logo=firebase&logoColor=black)](https://firebase.google.com)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Web%20%7C%20Windows-blue)](https://flutter.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

A minimal, real-time shared expense tracker and personal ledger built with Flutter and Cloud Firestore. **Khaata** enables individuals, roommates, couples, and teams to track shared living expenses with received-back settlements, auto-catch bank SMS/Gmail/notification alerts, summarize personal spending across weeks/months/years/lifetime, manage petty cash, track Udhaar with statement sharing & QR collection, and split party bills.

---

## Key Features

### 1. Shared Rooms, Sidebar Navigation & Dark Mode
- **Clean Front Screen & Floating Sidebar**: Displays active groups cleanly under **Khaata** with quick access to the sidebar Drawer for **Unsettled Messages**, **Receive QR**, **Splitwise**, **Udhaar**, **Transaction Summary**, and **Archived Groups**.
- **Native Dark Mode**: Toggle Light/Dark Mode anytime using the sun/moon button right next to your editable profile in the sidebar (`ThemeService` + `AppThemeColors`), persisted locally across restarts.
- **Custom Capacity (1–10 Members)**: Create rooms with an invite code (e.g., `7K2M9P`), step-slider (`-` / `+`) member limit, rename/archive options (`⋮`), and deliberate 1-second-hold drag reordering.
- **Member Directory**: Room Info modal displays all member names, room invite code copy shortcut, and archive/delete controls.

### 2. Real-Time Expense Ledger & Received-Back Net Tracking
- **Live Sync**: Powered by Cloud Firestore `StreamBuilder` for instant updates across devices.
- **Spend, Received Back & Net**:
  - Tap any entry in a group to record multiple **Money Received Back** rows with **Received From** (person name) and **Amount (₹)** columns.
  - Once received entries exist, the row shows **Spend**, **Received**, **From** names, and **Net** (`Spend − Received`).
- **Swipe Shortcuts on Group Entries**:
  - **Swipe Left** (`Transfer`) opens the **Transfer to Summary** menu directly while keeping the entry in the group.
  - **Swipe Right** (`Delete`) prompts to delete the entry.
- **Accurate Monthly Totals & Date Grouping**: Calculates signed net totals automatically, heals empty lists back to `₹0`, and groups items newest first by calendar day:
  $$\text{List Total} = \sum(\text{Expense Net}) - \sum(\text{Withdrawal Net})$$

### 3. Transaction Summary Tab (Weekly, Monthly, Yearly & Lifetime)
- **Focused Period Switcher**: Shows **THIS WEEK** on the front card by default, with a top-right switcher pill cycling **`Week` → `Month` → `Year` → `Lifetime` → `Week`**.
- **Past Period Browsing**: Navigate previous/next weeks, months, or years using `<` / `>` arrows or tap the date range pill to pick from historical weeks, months, or years with totals.
- **19 Icon-Tagged Categories**: Label every entry under **Food & Dining**, **Groceries**, **Clothes**, **Entertainment**, **Travel & Commute**, **Fuel & Charging**, **Bills & Utilities**, **Rent & Housing**, **Health & Medical**, **Shopping**, **Tech & Gadgets**, **Education**, **Fitness & Diet**, **Subscriptions**, **Personal Care**, **Gifts & Charity**, **Pets**, **Fees & Charges**, or **Miscellaneous**, with smart auto-inference when transferring from groups.
- **Dynamic Category Filtering**: Selecting a category chip filters the list and updates the top hero total to that category's total for the chosen period.
- **Flexible Entry Management**:
  - Transfer directly from groups via the **`Also transfer to Transaction Summary`** toggle when adding/editing a group entry, the **`Transfer to Summary`** post-add prompt, tapping/swiping left on a group entry, or the **`From Groups`** browser inside the tab.
  - Add manual entries (`Expense` / `Refund`), tap any card to edit details/category/date, or **slide left** on a summary card to delete it.

### 4. Auto-Catch Mobile SMS, Gmail & Notification Backup
- **Android SMS & Notification Auto-Catch**:
  - Reads bank/UPI credit and debit SMS messages (filtering OTPs, promos, and trailing helpline clauses) plus Android notification listener backup (`Notification Backup`) and persistent background service (`KhaataBackgroundService`).
- **Gmail Bank Mail Reader**:
  - Optional read-only (`gmail.readonly`) Gmail scanner to catch bank credit and debit email alerts alongside SMS.
- **Same-Time Duplicate Guard & Cross-Channel Deduplication**:
  - Deduplicates matching transactions across SMS, Email, and Notifications by UPI/UTR reference ID or 3-minute cross-channel same-time matching (upgrading generic bank SMS alerts in place when email alerts contain richer merchant/payee names), with a toggleable **Same-Time Duplicate Guard** switch in **Unsettled Alerts**.
- **Settle Anywhere or Decline**: Assign alerts directly into any **Group** (new entry or **Received Back** on an existing entry), **Udhaar**, or **Splitwise**, or decline permanently. *(Group Cash pool remains strictly manual.)*

### 5. Cash Pool / Petty Cash (Manual Ledger)
- Accessible from a group's AppBar (`Payments` icon), tracking physical cash held:
  $$\text{Pending Cash} = \sum(\text{Deposits}) - \sum(\text{Withdrawals})$$
- Supports manual **`[ + DEPOSIT ]`** and **`[ - WITHDRAW ]`** entries with editing and swipe-to-delete.

### 6. Udhaar Book, Statement Sharing & Contact QR
- **Clean Summary Header**: Shows overall net amount **To Receive** or **To Pay** across all active contacts (auto-sorted by $|\text{Net Amount}|$ descending, with automatic archiving to **Archived Udhaar (`₹0`)** when settled).
- **Color Rules**: **Green** for money owed to you (`+`), **Red** for money you owe (`-`), and primary text for `₹0`.
- **Editable Entries**: Tap any entry inside a contact's detail page to edit its amount, type (`+`/`-`), note, or date.
- **Readable Text & Page Picture Sharing**: Tap the share button inside a contact's page to export any date range (`From` → `Till`) either as formatted **Readable Text** or as a clean **Page Picture** UI image.
- **UPI Receive QR per Contact**: Generate and share a pre-filled UPI payment QR image directly for a contact's balance.

### 7. Splitwise & UPI Receive QR Generator
- **Party Splitting**: Create parties with date & members, add/edit expenses with payer and multi-select split participants, and tap any member row to inspect their net party spend breakdown (Paid, Share, and Gets Back / Owes).
- **Transfer Shortcuts & QR**: Share a payment QR image (image-only share) or transfer individual settlements to **Udhaar**, and transfer the owner's net spend directly to any active **Group**.
- **Standalone Receive QR**: Accessible in the sidebar to configure your UPI ID/name and generate scannable QR images with optional requested amount & note.

### 8. List Completion, Restore & CSV Export
- **Done For This List**: Archive the active group list and start fresh at `₹0`, or swap/restore an archived list back to the front screen anytime.
- **CSV Export**: Export active or archived group lists to CSV with spend, received, and signed net summary.

---

## Architecture & Project Structure

```
expense_tracker/
├── lib/
│   ├── firebase_options.example.dart   # Template for Firebase credentials
│   ├── main.dart                       # App entry point, service init, light/dark themes & routing
│   ├── theme/
│   │   └── app_colors.dart             # AppThemeColors light & dark color extension
│   ├── models/                         # Strongly-typed data models
│   │   ├── cash_transaction_model.dart
│   │   ├── group_model.dart
│   │   ├── month_model.dart
│   │   ├── splitwise_model.dart
│   │   ├── transaction_model.dart      # Includes ReceivedEntry & net calculations
│   │   ├── transaction_summary_model.dart # 19 icon categories & summary entry model
│   │   ├── udhaar_model.dart
│   │   ├── unsettled_sms_model.dart    # SMS, Gmail & notification unsettled alert model
│   │   └── user_model.dart
│   ├── screens/                        # UI Screens, Sheets & Dialogs
│   │   ├── auth/                       # Phone OTP & Google sign-in
│   │   ├── cash/                       # Cash pool / pending balance tab
│   │   ├── expense/                    # Group expense list, archived lists & modals
│   │   ├── groups/                     # Front groups, sidebar drawer, archived, create & join
│   │   ├── sms/                        # Unsettled SMS/Mail inbox & Settle sheet
│   │   ├── splitwise/                  # Party expense splitting, history & transfers
│   │   ├── summary/                    # Transaction Summary tab, entry editor & From Groups sheet
│   │   ├── udhaar/                     # Active/archived Udhaar, details & text/picture sharing
│   │   └── upi/                        # UPI Receive QR generator & image sharing
│   ├── services/                       # Business logic & persistence
│   │   ├── auth_service.dart           # User auth & profile sync
│   │   ├── cash_service.dart           # Cash pool transactions
│   │   ├── email_service.dart          # Gmail API bank email scanner
│   │   ├── expense_service.dart        # Firestore expenses, received entries & lists
│   │   ├── export_service.dart         # CSV generation & file sharing
│   │   ├── group_service.dart          # Rooms, rename/archive, memberships & ordering
│   │   ├── sms_parser.dart             # Bank/UPI debit & credit parser with helpline stripping
│   │   ├── sms_service.dart            # SMS/notification bridge, dedup & unsettled queue
│   │   ├── splitwise_service.dart      # Party expenses & settlement math
│   │   ├── suggestion_service.dart     # Learned name & description autofill cache
│   │   ├── theme_service.dart          # Persisted Light/Dark Mode notifier
│   │   ├── transaction_summary_service.dart # Period rollups, category breakdown & sync
│   │   ├── udhaar_service.dart         # Udhaar contacts, transactions & readable statements
│   │   └── upi_service.dart            # UPI settings & payment URI builder
│   └── widgets/                        # Reusable UI components
│       ├── empty_state.dart
│       ├── longer_hold_drag_start_listener.dart
│       ├── monthly_total.dart
│       ├── suggestion_field_wrapper.dart
│       └── transaction_tile.dart
├── android/app/src/main/kotlin/com/satvik/expensetracker/
│   ├── MainActivity.kt                 # MethodChannel/EventChannel SMS & background bridge
│   ├── KhaataBackgroundService.kt      # Persistent dataSync foreground service
│   ├── BackgroundSmsReceiver.kt        # Live/background SMS broadcast receiver
│   ├── BackgroundSmsQueue.kt           # Native queue & transaction alert notifications
│   └── SmsBootReceiver.kt              # Auto-restart background service after reboot
├── test/
│   └── widget_test.dart                # Suite of 46 automated unit & widget tests
├── firestore.rules                     # Cloud Firestore security rules
└── pubspec.yaml                        # Dependencies and assets
```

---

## Cloud Firestore Schema

```
users/{userId}
  ├── name: string
  ├── phoneNumber: string
  ├── groupOrder: array of groupIds
  ├── udhaarOrder: array of personIds
  ├── createdAt: timestamp
  │
  ├── unsettled_sms/{entryId}
  │     ├── source: 'sms' | 'email' | 'notification'
  │     ├── sender, body, amount, type, merchantOrParty, accountHint, refId
  │     └── date, createdAt
  │
  ├── transaction_summary/{txId}
  │     ├── userId, title, amount, categoryId, type, date, note
  │     ├── sourceGroupId?, sourceGroupName?, sourceTransactionId?
  │     └── createdAt, updatedAt
  │
  ├── udhaar_persons/{personId}
  │     ├── name, total, createdAt, updatedAt
  │     └── transactions/{txId}
  │
  └── splitwise_groups/{groupId}
        ├── name, date, members, status, totalExpense, createdAt, updatedAt
        └── expenses/{expenseId}

groups/{groupId}
  ├── name, inviteCode, members, memberNames, maxMembers, archivedBy, createdAt
  │
  ├── cash/summary
  │     ├── pendingAmount: number
  │     └── updatedAt: timestamp
  │
  ├── cash_transactions/{transactionId}
  │     ├── type: 'deposit' | 'withdraw'
  │     ├── amount, description, date, createdBy, createdAt
  │
  └── months/{monthId}
        ├── name, total, status, createdAt, completedAt?
        └── transactions/{transactionId}
              ├── name, amount, receivedAmount
              ├── receivedEntries: array<{id, fromName, amount, date}>
              └── type, date, createdBy, createdAt
```

---

## Getting Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.11.0`)
- A Firebase account with a Firestore Database enabled
- *(Optional, for Gmail bank mail reading)* Enable the **Gmail API** in the Google Cloud Console project linked to your Firebase app

### Installation

1. **Clone the repository**:
   ```bash
   git clone https://github.com/your-username/expense_tracker.git
   cd expense_tracker
   ```

2. **Install Flutter packages**:
   ```bash
   flutter pub get
   ```

3. **Configure Firebase**:

   **Option A — Automated (Recommended)**:
   Install the [FlutterFire CLI](https://firebase.flutter.dev/docs/cli/) and run:
   ```bash
   flutterfire configure
   ```

   **Option B — Manual Setup**:
   - Copy the Firebase options template:
     ```bash
     cp lib/firebase_options.example.dart lib/firebase_options.dart
     ```
   - For Android, download `google-services.json` from the Firebase Console and place it at:
     ```
     android/app/google-services.json
     ```
     *(A reference template is available at `android/app/google-services.json.example`)*
   - For iOS, place `GoogleService-Info.plist` at:
     ```
     ios/Runner/GoogleService-Info.plist
     ```

4. **Deploy Firestore Security Rules**:
   ```bash
   firebase deploy --only firestore:rules
   ```

5. **Run the application**:
   ```bash
   # Run on connected device or emulator
   flutter run

   # Or run on Chrome / Windows desktop
   flutter run -d chrome
   flutter run -d windows
   ```

---

## Running Automated Tests

The project includes 46 automated unit and widget tests covering authentication, Google sign-in, room reordering/renaming/archiving, received-back net tracking, SMS/Gmail/notification parsing and same-time cross-channel deduplication, unsettled alert settlement, Udhaar auto-archiving/editing/text+image sharing, Splitwise settlements & transfers, UPI QR generation, Transaction Summary (week/month/year/lifetime rollups, 19 categories, group transfers, slide-to-delete), Dark Mode persistence, and CSV exports:

```bash
flutter test --no-pub
```

To run static analysis:
```bash
flutter analyze --no-pub
```

---

## Security & Sensitive Information

This repository is configured with a secure `.gitignore`:
- Private Firebase credentials (`google-services.json`, `GoogleService-Info.plist`, `firebase_options.dart`) are excluded from version control.
- Android signing keystores (`*.jks`, `*.keystore`, `key.properties`, `local.properties`) and environment files (`.env*`) are ignored.
- Build artifacts, IDE workspaces (`.idea/`, `.vscode/`, `*.iml`), and ephemeral files are ignored.

---

## License

This project is open-source under the [MIT License](LICENSE).
