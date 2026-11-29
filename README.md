# Khaata — Shared Room Ledger & Expense Tracker

[![Flutter](https://img.shields.io/badge/Flutter-3.41.0-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.11.0-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Firebase](https://img.shields.io/badge/Firebase-Firestore%20%7C%20Auth-FFCA28?logo=firebase&logoColor=black)](https://firebase.google.com)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Web%20%7C%20Windows-blue)](https://flutter.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

A minimal, real-time shared expense tracker and personal ledger built with Flutter and Cloud Firestore. **Khaata** enables individuals, roommates, couples, and teams to catch bank SMS/Gmail alerts automatically, track shared living expenses with received-back settlements, manage cash pools, track Udhaar, and split party bills with zero friction.

---

## Key Features

### 1. Shared Rooms & Front-Screen Group Management (1 to 10 Members)
- **Custom Capacity**: Create rooms and choose maximum capacity (`1–10` members) with an intuitive step-slider (`-` / `+`).
- **Easy Invitation**: Each room receives a unique 6-character invite code (e.g., `7K2M9P`). Anyone with the code can join in seconds.
- **Rename & Archive Front Groups**: Rename any group or archive it from the front screen via the group options menu (`⋮`) or Room Info modal. View, rename, or restore archived groups anytime from **Archived Groups**.
- **Deliberate Room Reordering**: Rearrange rooms with an intentional 1-second hold to drag cards up or down without interfering with normal scrolling. Room order persists via `SharedPreferences` and Firestore.
- **Member Directory**: Room Info modal lists all active member names and room details.

### 2. Real-Time Expense Ledger & Received-Back Net Tracking
- **Live Sync**: Powered by Cloud Firestore `StreamBuilder` for instant live updates across all devices.
- **Spend, Received Back & Net**:
  - Tap any entry in a group to record multiple **Money Received Back** rows with **Received From** (person name) and **Amount (₹)** columns.
  - Entries with no received money show only the original amount cleanly.
  - Once at least one received entry is recorded on a transaction, the row displays **Spend**, **Received**, **From** names, and the **Net** amount (`Spend − Received`).
- **Accurate Monthly Totals**: Prominent header calculates net totals automatically and heals empty lists back to `₹0`:
  $$\text{List Total} = \sum(\text{Expense Net}) - \sum(\text{Withdrawal Net})$$
- **Date Grouping**: Transactions are organized newest first, neatly grouped by calendar day (e.g., `26 Oct`, `24 Oct`).

### 3. Auto-Catch Mobile SMS & Bank Gmail Alerts (Unsettled Queue)
- **Android SMS Auto-Read & Background Monitoring**:
  - Reads bank/UPI credit and debit SMS messages (ignoring OTPs, failed transactions, and promotional messages) via native Android `MethodChannel`, `EventChannel`, and `BroadcastReceiver`.
  - Includes an **Always Run in Background** foreground `dataSync` service (`KhaataBackgroundService`), boot receiver (`SmsBootReceiver`), queued alert notifications (`BackgroundSmsReceiver`), and an unrestricted battery prompt so alerts are caught even when the app is minimized or closed.
- **Gmail Bank Mail Reader**:
  - Optionally connect Gmail (read-only `gmail.readonly` OAuth scope) to scan bank credit and debit emails alongside SMS.
- **Cross-Channel Deduplication (SMS + Mail)**:
  - Matches UPI/UTR reference IDs and 30-day transaction signatures (type, amount, timestamp window, account digits, merchant/party) across unsettled and already-handled entries so the same transaction arriving via both SMS and Gmail is never added twice.
- **Settle Anywhere or Decline**:
  - Unsettled alerts appear in the **Unsettled Alerts** screen (and front-screen banner/badge).
  - **Decline** an entry to dismiss it permanently, or tap **Add to App** to enter it directly into:
    - Any **Group** (as a new Expense/Withdrawal entry, or as **Received Back** on an existing group entry)
    - **Udhaar Book** (existing or newly created person)
    - **Group Cash** (Deposit/Withdraw)
    - **Splitwise** (active party expense)

### 4. Smart Autofill Suggestions Throughout the App
- Automatically learns **transaction descriptions/notes** and **person/payer names** from previous entries across Groups, Cash, Udhaar, and Splitwise (`SuggestionService` persisted in `SharedPreferences`).
- Displays live, tappable suggestion chips directly beneath focused name and description fields across all creation, edit, received-back, and settlement forms.

### 5. Cash Pool / Petty Cash (Pending Amount)
- Dedicated **Cash** tracker accessible directly from the room's AppBar.
- Large **PENDING AMOUNT** balance showing current net physical cash held:
  $$\text{Pending Cash} = \sum(\text{Deposits}) - \sum(\text{Withdrawals})$$
- Quick operations: **`[ + DEPOSIT ]`** and **`[ - WITHDRAW ]`** with live balance updates.

### 6. Udhaar Tab (Personal Credit & Debit Ledger with Auto-Archive)
- Accessible via the **Udhaar** icon on the front screen AppBar.
- **Auto-Sorted Active List**: Sorted automatically by $|\text{Net Amount}|$ descending so largest balances stay on top.
- **Automatic Zero-Balance Archiving**: Contacts whose balance is `₹0` (settled or newly added with zero balance) automatically move into **Archived Udhaar (₹0)**. Recording any `+` or `-` entry on an archived contact automatically restores them to the active Udhaar list.
- **Interactive Quick-Signs & Color Coding**:
  - **Green** for positive balances (money owed to you)
  - **Red** for negative balances (money you owe)
  - **Black** for zero (`₹0`)
- **Transaction History**: Tap any person's name to view their full transaction ledger with dates, descriptions, and delete options.

### 7. Splitwise Tab (Party & Event Expense Splitting)
- Accessible via the **Splitwise** icon (`Icons.call_split_rounded`) beside the Udhaar icon on the front screen.
- **Party Group Creation**: Create groups for events, parties, or trips with a custom date and member list.
- **Quick Expense Split**: `+ Add Expense` with Amount, Description, Paid By, and multi-select Involved Members.
- **Automated Net Settlements**: Displays **Green** (`Gets back ₹X`), **Red** (`Owes ₹X`), and **Black** (`Settled (₹0)`) balances, plus a History archive for completed parties.

### 8. List Completion, Restore & CSV Export
- **Done For This List**: Archive the active group expense list and roll over to a fresh list at `₹0`.
- **Two-Way Swap/Restore**: Restore any archived expense list back to the active front screen with one tap (automatically archiving the current front list first).
- **CSV Export**: Export any active or archived expense list to CSV with spend, received, and signed net summary.

### 9. Seamless Authentication & Privacy
- **Google Sign-In & Phone OTP**: Fast login with Google or SMS verification code.
- **No-Flicker Session Restoration**: Remembers logged-in users and opens straight to the front screen.
- **Clean Profile Customization**: Tap your name on the front screen to edit your display name while keeping phone numbers and email addresses private.

---

## Architecture & Project Structure

```
expense_tracker/
├── lib/
│   ├── firebase_options.example.dart   # Template for Firebase credentials
│   ├── main.dart                       # App entry point, service init, theme & routing
│   ├── models/                         # Strongly-typed data models
│   │   ├── cash_transaction_model.dart
│   │   ├── group_model.dart
│   │   ├── month_model.dart
│   │   ├── splitwise_model.dart
│   │   ├── transaction_model.dart      # Includes ReceivedEntry & net calculations
│   │   ├── udhaar_model.dart
│   │   ├── unsettled_sms_model.dart    # SMS & Gmail unsettled alert model
│   │   └── user_model.dart
│   ├── screens/                        # UI Screens, Sheets & Dialogs
│   │   ├── auth/                       # Phone OTP & Google sign-in
│   │   ├── cash/                       # Cash pool / pending balance tab
│   │   ├── expense/                    # Group expense list, archived lists & modals
│   │   ├── groups/                     # Front groups, archived groups, create & join
│   │   ├── sms/                        # Unsettled SMS/Mail inbox & Settle sheet
│   │   ├── splitwise/                  # Party expense splitting & history
│   │   └── udhaar/                     # Active & archived (₹0) Udhaar contacts
│   ├── services/                       # Business logic & persistence
│   │   ├── auth_service.dart           # User auth & profile sync
│   │   ├── cash_service.dart           # Cash pool transactions
│   │   ├── email_service.dart          # Gmail API bank email scanner
│   │   ├── expense_service.dart        # Firestore expenses, received entries & lists
│   │   ├── export_service.dart         # CSV generation & file sharing
│   │   ├── group_service.dart          # Rooms, rename/archive, memberships & ordering
│   │   ├── sms_parser.dart             # Bank/UPI debit & credit alert parser
│   │   ├── sms_service.dart            # SMS platform bridge, deduplication & unsettled queue
│   │   ├── splitwise_service.dart      # Party expenses & settlement math
│   │   ├── suggestion_service.dart     # Learned name & description autofill cache
│   │   └── udhaar_service.dart         # Udhaar contacts & transactions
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
│   └── widget_test.dart                # Suite of 33 automated unit & widget tests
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
  │     ├── source: 'sms' | 'email'
  │     ├── sender: string
  │     ├── body: string
  │     ├── amount: number
  │     ├── type: 'debit' | 'credit'
  │     ├── merchantOrParty: string
  │     ├── accountHint: string
  │     ├── refId: string
  │     ├── date: timestamp
  │     └── createdAt: timestamp
  │
  ├── udhaar_persons/{personId}
  │     ├── name, total, createdAt, updatedAt
  │     └── transactions/{txId}
  │
  └── splitwise_groups/{groupId}
        ├── name, date, members, status, totalExpense, createdAt, updatedAt
        └── expenses/{expenseId}

groups/{groupId}
  ├── name: string
  ├── inviteCode: string
  ├── members: array of userIds
  ├── memberNames: map<userId, name>
  ├── maxMembers: number (1 to 10)
  ├── archivedBy: array of userIds
  ├── createdAt: timestamp
  │
  ├── cash/summary
  │     ├── pendingAmount: number
  │     └── updatedAt: timestamp
  │
  ├── cash_transactions/{transactionId}
  │     ├── type: 'deposit' | 'withdraw'
  │     ├── amount: number
  │     ├── description: string
  │     ├── date: timestamp
  │     ├── createdBy: userId
  │     └── createdAt: timestamp
  │
  └── months/{monthId}
        ├── name: string
        ├── total: number
        ├── status: 'active' | 'done'
        ├── createdAt: timestamp
        ├── completedAt: timestamp?
        │
        └── transactions/{transactionId}
              ├── name: string
              ├── amount: number
              ├── receivedAmount: number
              ├── receivedEntries: array<{id, fromName, amount, date}>
              ├── type: 'expense' | 'withdrawal'
              ├── date: timestamp
              ├── createdBy: userId
              └── createdAt: timestamp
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

The project includes 33 automated unit and widget tests covering authentication, Google sign-in, room reordering/renaming/archiving, received-back net tracking, SMS/Gmail parsing and deduplication, unsettled alert settlement, Udhaar auto-archiving, Splitwise settlements, autofill suggestions, and CSV exports:

```bash
flutter test
```

To run static analysis:
```bash
flutter analyze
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
