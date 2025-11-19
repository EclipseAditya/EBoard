# Contributing to E2E Key Manager

Thank you for considering contributing to E2E Key Manager! This document provides guidelines and instructions for contributing.

## 🌟 Ways to Contribute

- 🐛 Report bugs
- 💡 Suggest new features
- 📝 Improve documentation
- 🔧 Submit bug fixes
- ✨ Implement new features
- 🧪 Write tests
- 🔍 Review pull requests

## 🚀 Getting Started

### 1. Fork and Clone

```bash
# Fork the repository on GitHub
# Then clone your fork
git clone https://github.com/YOUR_USERNAME/E2E.git
cd E2E
```

### 2. Set Up Development Environment

```bash
cd key_manager
flutter pub get
flutter analyze
flutter test
```

### 3. Create a Branch

```bash
git checkout -b feature/your-feature-name
# or
git checkout -b bugfix/issue-number-description
```

## 📋 Development Guidelines

### Code Style

- Follow [Effective Dart](https://dart.dev/guides/language/effective-dart) guidelines
- Use meaningful variable and function names
- Add comments for complex logic
- Keep functions small and focused (< 50 lines ideally)

### Formatting

```bash
# Format all Dart files
dart format .

# Analyze code for issues
flutter analyze

# Fix common issues
dart fix --apply
```

### Testing

- Write tests for new features
- Ensure all tests pass before submitting PR
- Aim for >80% code coverage for new code

```bash
# Run all tests
flutter test

# Run with coverage
flutter test --coverage

# Run specific test
flutter test test/path/to/test_file.dart
```

### Commit Messages

Follow conventional commit format:

```
type(scope): subject

body (optional)

footer (optional)
```

**Types:**
- `feat`: New feature
- `fix`: Bug fix
- `docs`: Documentation changes
- `style`: Code style changes (formatting, etc.)
- `refactor`: Code refactoring
- `test`: Adding or updating tests
- `chore`: Maintenance tasks

**Examples:**
```
feat(keyboard): add emoji picker support

Implemented emoji panel with categories and search.
Closes #123

fix(crypto): correct HKDF salt usage

Previously using wrong salt value, now uses ephemeral public key.
Fixes #456

docs(readme): update installation instructions
```

### Pull Request Process

1. **Update Documentation**: Ensure README, docs, and code comments are updated
2. **Run Tests**: All tests must pass
3. **Code Review**: Address review feedback promptly
4. **Squash Commits**: Clean up commit history if needed
5. **Rebase**: Keep your branch up to date with main

```bash
# Keep your branch updated
git fetch upstream
git rebase upstream/main

# Push to your fork
git push origin feature/your-feature-name
```

## 🐛 Bug Reports

When reporting bugs, include:

- **Description**: Clear description of the issue
- **Steps to Reproduce**: Numbered steps to reproduce the bug
- **Expected Behavior**: What should happen
- **Actual Behavior**: What actually happens
- **Environment**: 
  - Device (model, Android version)
  - App version
  - Flutter version
- **Logs**: Relevant error messages or logs
- **Screenshots**: If applicable

Use this template:

```markdown
**Bug Description**
[Clear description]

**Steps to Reproduce**
1. Open app
2. Navigate to...
3. Tap on...
4. Observe error

**Expected Behavior**
[What should happen]

**Actual Behavior**
[What actually happens]

**Environment**
- Device: Samsung Galaxy S21, Android 13
- App version: 1.0.0
- Flutter version: 3.16.0

**Logs**
```
[paste logs here]
```

**Screenshots**
[attach screenshots]
```

## 💡 Feature Requests

When suggesting features:

- **Use Case**: Explain why this feature is needed
- **Proposed Solution**: Describe how it should work
- **Alternatives**: Consider other approaches
- **Additional Context**: Any other relevant information

## 🔒 Security Issues

**DO NOT** open public issues for security vulnerabilities.

Instead:
1. Email security details to [your-security-email]
2. Include "SECURITY" in the subject line
3. Provide detailed description and reproduction steps
4. Allow reasonable time for fix before disclosure

## 📝 Documentation

Documentation improvements are always welcome:

- Fix typos or unclear explanations
- Add examples
- Improve API documentation
- Update outdated information
- Translate documentation

## 🧪 Testing Guidelines

### Unit Tests

- Test individual functions/methods
- Mock dependencies
- Use descriptive test names

```dart
test('encryptText should return valid envelope with correct structure', () {
  // Arrange
  final service = EnvelopeService();
  final plaintext = 'test message';
  
  // Act
  final result = service.encryptText(plaintext, recipientKey);
  
  // Assert
  expect(result.isSuccess, true);
  expect(result.value, isNotNull);
});
```

### Integration Tests

- Test feature workflows
- Test component interactions
- Use realistic scenarios

### Widget Tests

- Test UI components
- Test user interactions
- Verify rendering

## 🏗️ Architecture Guidelines

### Folder Structure

```
lib/
├── core/               # Core functionality
│   ├── crypto/        # Cryptography
│   ├── models/        # Data models
│   ├── services/      # Business logic
│   └── utils/         # Utilities
├── features/          # Feature modules
│   └── feature_name/
│       ├── models/
│       ├── providers/
│       ├── screens/
│       └── widgets/
└── shared/            # Shared across features
```

### Design Patterns

- Use Riverpod for state management
- Follow SOLID principles
- Prefer composition over inheritance
- Use dependency injection

### Error Handling

- Use Result type for operations that can fail
- Provide meaningful error messages
- Log errors appropriately
- Handle edge cases

## 🎯 Priority Areas

We especially welcome contributions in these areas:

1. **Security**: Cryptography reviews, security hardening
2. **Performance**: Optimization, profiling
3. **Accessibility**: A11y improvements
4. **Testing**: Increase test coverage
5. **Documentation**: Improve docs and examples
6. **Internationalization**: Translations

## ❓ Questions?

- Open a [Discussion](https://github.com/yourusername/E2E/discussions)
- Check existing issues and PRs
- Read the documentation in `/Docs`

## 🙏 Thank You!

Your contributions make this project better for everyone. We appreciate your time and effort!
