# agents.m — Project Memory and Instructions

Purpose: Central, persistent instructions and references for agents working on the Key Manager app (Key Manager MVP complete, next: Keyboard IME integration Option 1).

## Scope
- Key Manager (Android, Flutter) MVP COMPLETED on 2025-11-16.
- Next phase: In-app Android InputMethodService (secure keyboard) sharing storage & crypto via MethodChannel bridge.

## Authoritative References
- PRD: Docs/PRD.md
- Implementation Plan: Docs/ImplementationPlan.md
- Crypto Spec: Docs/CryptoSpec.md

## Ground Rules
- Never log plaintext or secret key material.
- Crypto ops require unlocked state (future: lock screen integration; biometric gate optional).
- Envelope v1 frozen; increase `ver` only on breaking format changes (add backward-compatible fields otherwise).
- `package:cryptography` for identity/ECDH/HKDF/XChaCha/AES-GCM; keyboard native side may start with AES-GCM only.
- HKDF salt MUST be ephemeral public key bytes (fix applied 2025-11-16).

## Threat Model (MVP)
- In-scope attacker: can access clipboard, files, observe app UI; cannot break Keystore or device authentication; cannot modify signed app binary.
- Out-of-scope: rooted device compromise, kernel-level keyloggers, overlay attacks.

## Non-Goals (MVP)
- Background clipboard monitoring
- Multi-device sync / cloud auto-backups
- Advanced ratchets / groups
- Multi-identity switching (deferred)

## Workflow Expectations
- Break tasks into small, reviewable PRs.
- Update this file when making algorithm or storage decisions.
- Keep PRD and Plan in sync with implemented behavior.

## Fingerprints & Contacts
- Fingerprint: BASE32(SHA-256(pubkey_bytes)) grouped every 4 chars.
- Contact JSON (QR): { name, pub }; fingerprint computed on import.

## Backups
- Export/import: PBKDF2-HMAC-SHA256 (iter=200000) + AES-GCM; JSON metadata includes kdf, iter, salt, nonce.
- Plaintext: { identity: {pub, priv, fp, createdAt}, contacts: [...] }.

## Prompting Best Practices (for AI agents)
- Context is key: always include links to PRD, Plan, and CryptoSpec.
- Improve context iteratively with examples and test vectors.
- Prefer incremental, verifiable changes; keep a visible checklist.

## Changelog (high-level decisions)
- 2025-11-16: MVP complete (Identity, Encrypt/Decrypt, Contacts + QR, Backup/Restore, Validation, Tests, Docs). HKDF salt corrected to ephemeral public key. Added recipient plaintext/envelope validation codes.
- 2025-11-16: Decision: Keyboard integration path = in-app Android IME Service (Option 1).
- 2025-11-17: Keyboard Phase 1 COMPLETE - InputMethodService with MethodChannel bridge working. Encrypt/Decrypt from clipboard operational with contact selection dialog. Added SYSTEM_ALERT_WINDOW permission for overlay dialogs.
- 2025-11-19: Keyboard Phase 2 COMPLETE - Full QWERTY keyboard with modern UI, E2E mode toggle, haptic feedback, auto-capitalization, dual-mode operation (secure + normal typing). Ready for GitHub push and collaborative development.

## Keyboard IME Status (Phase 2 Complete - 2025-11-19)
✓ Phase 1: Basic clipboard operations with contact selection
✓ Phase 2: Full QWERTY keyboard with modern UI and E2E toggle

### Implementation Summary
- **Dual-mode keyboard**: Simple mode (clipboard ops) + Input mode (full QWERTY typing)
- **Modern UI**: Rounded keys, elevation, professional dark theme, 46dp key height
- **E2E Mode Toggle**: Switch in compose area - ON for encryption buffer, OFF for normal typing
- **Standard keyboard features**: Haptic feedback, auto-capitalization, double-space period
- **Layout files**: keyboard_layout.xml (simple) + keyboard_input_layout.xml (full QWERTY)
- **Resource drawables**: key_background.xml, key_special_background.xml, compose_background.xml
- **Color scheme**: Modern iOS/Material-inspired dark theme with semantic colors

### Technical Details
- **E2EKeyboardService.kt**: 
  - Dual view management (simpleView, inputView)
  - Text buffer with shift/backspace handling
  - Normal mode: Direct text insertion via currentInputConnection
  - E2E mode: Buffer composition with Send Encrypted action
  - Haptic feedback using Vibrator service (10ms pulses)
  - Auto-capitalization after sentences in normal mode
- **Permissions**: SYSTEM_ALERT_WINDOW (dialogs) + VIBRATE (haptic)
- **Key handling**: 36 letter keys + 10 number keys + 6 special keys (space, enter, comma, period, shift, backspace)

### UI Components
- **Compose area**: 80dp ScrollView with toggle switch, preview TextView, Send Encrypted/Clear buttons
- **Keyboard rows**: 
  1. Numbers (0-9)
  2. QWERTY (q-p)
  3. ASDFGH (a-l with offset)
  4. Shift + ZXCVBNM + Backspace
  5. 123 + punctuation + space + enter
- **Navigation**: Quick Mode (simple) + Switch Keyboard buttons

## Keyboard IME — Next Steps (Phase 3)
1. **Advanced features**: Long-press for alternate characters, emoji picker, symbol keyboard
2. **Performance**: Profile MethodChannel latency, optimize rendering
3. **Security**: FLAG_SECURE for keyboard window, secure buffer clearing
4. **UX polish**: Key preview popups, sound effects, customizable themes
5. **Accessibility**: TalkBack support, larger key option
6. **Testing**: Automated UI tests, edge case coverage

## Test Coverage Summary
- Encryption round-trip (XChaCha or AES-GCM fallback)
- Forced AES-GCM path
- Recipient key validation (empty, non-base64url, wrong length)
- Backup export/import restores identity + contacts

## Error Codes Implemented
- E-RECIPIENT-EMPTY / E-RECIPIENT-NOT-BASE64URL / E-RECIPIENT-LEN-N
- E-PLAINTEXT-EMPTY
- E-VER-UNSUPPORTED / E-ALG-UNSUPPORTED / E-ENVELOPE-EMPTY

## Outstanding Enhancements (Post-MVP)
- Screenshot/task switcher redaction (FLAG_SECURE) integration
- Biometric/PIN lock gating operations
- Tamper tests (tag failure surfaces E-AUTH-FAIL once implemented)
- More graceful envelope malformed error (E-FMT-INVALID)
