# Changelog

All notable changes to the E2E Key Manager project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Modern keyboard UI with rounded keys and professional styling
- E2E mode toggle for seamless switching between secure and normal typing
- Haptic feedback on key presses
- Auto-capitalization after sentences (in normal mode)
- Double-space to period conversion
- Improved shift key handling with visual feedback

## [0.2.0] - 2025-11-19

### Added
- Android keyboard integration (InputMethodService)
- Dual-mode keyboard: Simple (clipboard) + Input (full QWERTY)
- Contact picker dialog for encryption target selection
- Direct text encryption from keyboard
- Keyboard layout switching
- Modern keyboard UI design
- Standard keyboard features (haptic, auto-cap, etc.)

### Changed
- Keyboard now works as full daily-driver keyboard
- Enhanced user experience with E2E toggle

### Security
- Added SYSTEM_ALERT_WINDOW permission for contact picker dialogs
- Added VIBRATE permission for haptic feedback

## [0.1.0] - 2025-11-17

### Added
- Core cryptography implementation
  - X25519 ECDH key exchange
  - HKDF-SHA256 key derivation
  - XChaCha20-Poly1305 encryption
  - AES-256-GCM encryption
  - Envelope v1 format
- Identity management
  - Generate/store X25519 identity
  - Identity backup and restore
  - Public key export
- Contact management
  - Add/edit/delete contacts
  - Public key storage
  - QR code scanning for key import
  - QR code generation for key sharing
- Message encryption/decryption
  - Text encryption to contacts
  - Envelope decryption
  - Error handling and validation
- User interface
  - Material Design 3
  - Dark mode support
  - Navigation with GoRouter
  - State management with Riverpod
- Security features
  - Flutter secure storage integration
  - No cloud storage
  - Local-only data

### Security
- Implemented HKDF salt fix (use ephemeral public key bytes)
- Added input validation for all crypto operations
- Secure key storage using platform keychain/keystore

## [0.0.1] - 2025-11-15

### Added
- Initial project setup
- Flutter project structure
- Basic documentation
- Development environment configuration

---

## Release Notes

### Version 0.2.0 - Keyboard Integration
This release introduces the Android keyboard integration, making E2E Key Manager a complete secure messaging solution. The keyboard works both as an encryption tool and as a full-featured daily driver keyboard.

**Key Features:**
- Full QWERTY keyboard with modern UI
- E2E mode toggle for instant switching
- Works in any Android app
- Professional design matching modern keyboards

**What's Next:**
- iOS keyboard extension
- Advanced keyboard features (emoji, long-press alternatives)
- Performance optimizations
- Group messaging support

### Version 0.1.0 - MVP Release
First functional release with complete core cryptography and basic UI. All encryption operations working correctly with proper validation and error handling.

**Known Limitations:**
- Android only
- No keyboard integration yet
- Manual copy/paste required for encrypted messages
- No message history

---

## Migration Guide

### From 0.1.0 to 0.2.0

No breaking changes. Existing identities and contacts will continue to work.

**New Features to Enable:**
1. Go to Android Settings → System → Languages & input
2. Enable "E2E Keyboard" under On-screen keyboard
3. Grant overlay permission when prompted
4. Use keyboard in any app for encryption or normal typing
