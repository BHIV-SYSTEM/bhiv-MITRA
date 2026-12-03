# MITRA - Flutter Mobile Application

Cross-platform mobile application for **MITRA (Personal AI Companion & Co-Worker)** built with Flutter, connecting directly to the live MITRA FastAPI backend (`https://mitra.blackholeinfiverse.com`).

---

## 📱 Features

1. **AI Companion Chat**:
   - Seamless conversational interface connected to `/api/companion/chat`.
   - Streaming or REST completions with user context and conversation history.

2. **Autonomous Tool Action Confirmations**:
   - Interactive Approval Cards rendered directly inside the chat when MITRA initiates an action (e.g. sending a WhatsApp message or Email).
   - "Send Now" and "Cancel" buttons that invoke `/api/communication/actions/{id}/confirm`.

3. **Voice Interaction**:
   - Voice Input (Speech-to-Text) powered by `speech_to_text`.
   - Audio Responses (Text-to-Speech) powered by `flutter_tts` with Indian English accent configuration.

4. **Secure Token Storage**:
   - Persistent JWT and user session storage using `flutter_secure_storage`.
   - Guest Mode and standard Email/Password authentication.

5. **Cyberpunk Dark UI**:
   - Hand-crafted theme matching MITRA Web UI tokens (`#0B0F19`, `#131B2E`, `#6366F1`, `#06B6D4`).

---

## 📁 Project Architecture

```
flutter_mitra/
├── pubspec.yaml                # App dependencies and assets
├── README.md                   # This documentation
└── lib/
    ├── main.dart               # App entry point, MultiProvider setup, Dark Theme
    ├── core/
    │   ├── constants.dart      # Live Backend URLs, API Endpoints, UI Colors
    │   ├── auth_storage.dart   # Secure token storage via FlutterSecureStorage
    │   └── api_client.dart     # HTTP client with Bearer auth injection & timeouts
    ├── models/
    │   ├── chat_message.dart   # Chat message and PendingAction data models
    │   └── user_session.dart   # Authenticated user session model
    ├── services/
    │   ├── auth_service.dart   # Login and Guest session API calls
    │   ├── companion_service.dart # Chat and Action confirmation API calls
    │   └── voice_service.dart  # Speech-to-Text & Text-to-Speech handler
    ├── state/
    │   ├── auth_provider.dart  # Session state management (ChangeNotifier)
    │   └── chat_provider.dart  # Messages & loading state management
    └── ui/
        ├── screens/
        │   ├── home_companion_screen.dart # Main chat interface
        │   └── login_screen.dart          # Login / Guest screen
        └── widgets/
            ├── action_confirmation_card.dart # Approval card for WhatsApp/Email
            ├── chat_bubble.dart             # Message bubble with TTS listen button
            └── chat_input_bar.dart          # Input bar with mic button and send button
```

---

## 🚀 How to Run

### Prerequisites
- Install Flutter SDK: [https://docs.flutter.dev/get-started/install](https://docs.flutter.dev/get-started/install)
- Android Studio (for Android build) or Xcode (for iOS build).

### Step 1: Install Dependencies
Open terminal inside `flutter_mitra/`:
```bash
cd flutter_mitra
flutter pub get
```

### Step 2: Configure Permissions
- **Android** (`android/app/src/main/AndroidManifest.xml`):
  ```xml
  <uses-permission android:name="android.permission.INTERNET"/>
  <uses-permission android:name="android.permission.RECORD_AUDIO"/>
  <uses-permission android:name="android.permission.BLUETOOTH"/>
  ```
- **iOS** (`ios/Runner/Info.plist`):
  ```xml
  <key>NSMicrophoneUsageDescription</key>
  <string>Mitra needs microphone access for voice conversations.</string>
  <key>NSSpeechRecognitionUsageDescription</key>
  <string>Mitra needs speech recognition to transcribe your voice.</string>
  ```

### Step 3: Run the App
Connect your phone or emulator and run:
```bash
flutter run
```
