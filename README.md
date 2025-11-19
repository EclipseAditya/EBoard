# E2E Key Manager

A Flutter-based end-to-end encrypted messaging key manager with an integrated Android keyboard for seamless secure communication.

## 🔐 Features

### Core Cryptography
- **X25519 ECDH** key exchange for identity management
- **Envelope v1 encryption** with XChaCha20-Poly1305 and AES-GCM support
- **HKDF-SHA256** key derivation
- Secure contact management with public key storage
- QR code sharing for easy key exchange
- Backup/restore functionality

### Android Keyboard Integration
- **Dual-mode keyboard**: E2E encryption mode + Normal typing mode
- **Modern UI**: Rounded keys, haptic feedback, professional dark theme
- **Clipboard operations**: Quick encrypt/decrypt from clipboard
- **Direct encryption**: Type and encrypt messages in-place
- **Normal keyboard features**: Auto-capitalization, double-space period
- **Seamless integration**: Works in any Android app

## 📱 Screenshots

[Add screenshots here]

## 🏗️ Architecture

```
key_manager/
├── lib/
│   ├── core/
│   │   ├── crypto/          # Cryptography implementations
│   │   ├── models/          # Data models
│   │   ├── services/        # Business logic
│   │   └── platform/        # Platform channels
│   ├── features/
│   │   ├── identity/        # Identity management
│   │   ├── contacts/        # Contact management
│   │   └── messages/        # Message encryption/decryption
│   └── shared/              # Shared widgets & utilities
├── android/
│   └── app/src/main/kotlin/
│       └── E2EKeyboardService.kt  # IME keyboard implementation
└── test/                    # Unit & integration tests
```

## 🚀 Getting Started

### Prerequisites
- Flutter 3.x or higher
- Android SDK (API level 21+)
- Dart 3.x
- Android device or emulator for testing

### Installation

1. **Clone the repository**
```bash
git clone https://github.com/yourusername/E2E.git
cd E2E/key_manager
```

2. **Install dependencies**
```bash
flutter pub get
```

3. **Run the app**
```bash
flutter run
```

4. **Build APK**
```bash
flutter build apk --release
```

### Keyboard Setup

1. Install the app on your Android device
2. Go to **Settings → System → Languages & input → On-screen keyboard**
3. Enable **E2E Keyboard**
4. Grant overlay permission when prompted
5. Switch to E2E Keyboard in any app

## 🧪 Testing

### Run all tests
```bash
flutter test
```

### Run specific test file
```bash
flutter test test/core/crypto/envelope_service_test.dart
```

### Run with coverage
```bash
flutter test --coverage
```

## 🔧 Development

### Project Structure
- See [Docs/KeyManagerArchitecture.md](./Docs/KeyManagerArchitecture.md) for detailed architecture
- See [Docs/KeyboardIntegration.md](./Docs/KeyboardIntegration.md) for keyboard implementation details
- See [Docs/CryptoSpec.md](./Docs/CryptoSpec.md) for cryptography specifications

### Code Style
- Follow [Effective Dart](https://dart.dev/guides/language/effective-dart) guidelines
- Use `flutter analyze` before committing
- Format code with `dart format .`

### Git Workflow
1. Create feature branch from `main`
2. Make changes with descriptive commits
3. Run tests and ensure they pass
4. Submit pull request for review

## 📋 Roadmap

### Completed ✅
- [x] Core crypto implementation (X25519, HKDF, XChaCha20-Poly1305, AES-GCM)
- [x] Identity & contact management
- [x] Message encryption/decryption
- [x] QR code key exchange
- [x] Backup/restore
- [x] Android keyboard Phase 1 (clipboard operations)
- [x] Keyboard Phase 2 (full QWERTY + E2E toggle)
- [x] Modern keyboard UI

### In Progress 🚧
- [ ] Advanced keyboard features (long-press alternatives, emoji support)
- [ ] Performance optimization
- [ ] Security hardening

### Planned 📅
- [ ] iOS keyboard extension
- [ ] Group messaging support
- [ ] Message history
- [ ] Desktop applications (Windows, macOS, Linux)
- [ ] Web version

## 🔒 Security

- All private keys stored in platform secure storage (Keychain/Keystore)
- No telemetry or analytics
- No cloud storage - all data local
- Open source for transparency and auditing

**Important**: This is cryptographic software. While we follow best practices, it has not undergone professional security audit. Use at your own risk for non-critical communications.

## 🤝 Contributing

Contributions are welcome! Please:

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

See [CONTRIBUTING.md](./CONTRIBUTING.md) for detailed guidelines.

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](./LICENSE) file for details.

## 🙏 Acknowledgments

- Flutter team for the amazing framework
- cryptography.dart for crypto primitives
- Community contributors

## 📞 Contact

- GitHub Issues: [Report bugs or request features](https://github.com/yourusername/E2E/issues)
- Discussions: [Join the conversation](https://github.com/yourusername/E2E/discussions)

## ⚠️ Disclaimer

This software is provided "as is" without warranty of any kind. The authors are not responsible for any data loss, security breaches, or other issues that may arise from using this software.
