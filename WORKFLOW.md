# Development Workflow

This document outlines the development workflow for the E2E Key Manager project.

## 📋 Table of Contents

1. [Git Workflow](#git-workflow)
2. [Branch Strategy](#branch-strategy)
3. [Commit Guidelines](#commit-guidelines)
4. [Pull Request Process](#pull-request-process)
5. [Code Review Guidelines](#code-review-guidelines)
6. [Testing Strategy](#testing-strategy)
7. [Release Process](#release-process)
8. [Issue Management](#issue-management)

## Git Workflow

### Initial Setup

```bash
# Clone the repository
git clone https://github.com/yourusername/E2E.git
cd E2E

# Configure git
git config user.name "Your Name"
git config user.email "your.email@example.com"

# Set up upstream (if forked)
git remote add upstream https://github.com/original-owner/E2E.git
```

## Branch Strategy

### Main Branches

- **`main`**: Production-ready code. All releases are tagged from main.
- **`develop`**: Integration branch for features. Merge features here first.

### Supporting Branches

- **`feature/*`**: New features (e.g., `feature/emoji-picker`)
- **`bugfix/*`**: Bug fixes (e.g., `bugfix/encryption-failure`)
- **`hotfix/*`**: Critical production fixes (e.g., `hotfix/security-patch`)
- **`release/*`**: Release preparation (e.g., `release/v1.0.0`)

### Branch Creation

```bash
# Feature branch from develop
git checkout develop
git pull upstream develop
git checkout -b feature/your-feature-name

# Bugfix branch from develop
git checkout develop
git pull upstream develop
git checkout -b bugfix/issue-123-description

# Hotfix branch from main
git checkout main
git pull upstream main
git checkout -b hotfix/critical-security-fix
```

## Commit Guidelines

### Commit Message Format

```
<type>(<scope>): <subject>

<body>

<footer>
```

### Types

- `feat`: New feature
- `fix`: Bug fix
- `docs`: Documentation only
- `style`: Code style (formatting, missing semicolons, etc.)
- `refactor`: Code refactoring
- `perf`: Performance improvement
- `test`: Adding or updating tests
- `chore`: Build process or auxiliary tool changes
- `ci`: CI/CD configuration changes
- `revert`: Reverting previous commit

### Scope

- `core`: Core functionality
- `crypto`: Cryptography
- `keyboard`: Keyboard implementation
- `ui`: User interface
- `contacts`: Contact management
- `identity`: Identity management
- `messages`: Message handling
- `storage`: Data storage
- `build`: Build system
- `deps`: Dependencies

### Examples

```bash
# Feature
git commit -m "feat(keyboard): add emoji picker support

Implemented emoji panel with categories and search functionality.
Includes recent emojis and skin tone variants.

Closes #123"

# Bug fix
git commit -m "fix(crypto): correct HKDF salt derivation

Previously used wrong salt value. Now correctly uses ephemeral
public key bytes as per specification.

Fixes #456"

# Documentation
git commit -m "docs(readme): update installation instructions

Added troubleshooting section and system requirements."

# Breaking change
git commit -m "feat(crypto): upgrade to envelope v2 format

BREAKING CHANGE: Envelope format changed from v1 to v2.
Migration tool provided for existing data.

Closes #789"
```

### Best Practices

- Write clear, concise commit messages
- Use imperative mood ("add feature" not "added feature")
- Limit subject line to 50 characters
- Wrap body at 72 characters
- Separate subject from body with blank line
- Reference issues and PRs in footer
- Make atomic commits (one logical change per commit)

## Pull Request Process

### Before Creating PR

```bash
# Update your branch
git checkout develop
git pull upstream develop
git checkout your-feature-branch
git rebase develop

# Run tests
flutter test

# Check code quality
flutter analyze
dart format --set-exit-if-changed .

# Build and test
flutter build apk --debug
```

### Creating PR

1. **Push your branch**
   ```bash
   git push origin your-feature-branch
   ```

2. **Create PR on GitHub**
   - Use clear, descriptive title
   - Fill out PR template completely
   - Link related issues
   - Add screenshots/videos if UI changes
   - Mark as draft if work in progress

3. **PR Checklist**
   - [ ] Code follows style guidelines
   - [ ] Self-reviewed the code
   - [ ] Commented complex code sections
   - [ ] Updated documentation
   - [ ] No new warnings
   - [ ] Added tests for new features
   - [ ] All tests pass
   - [ ] Updated CHANGELOG.md

### PR Title Format

```
<type>(<scope>): <description> (#issue-number)
```

Examples:
- `feat(keyboard): add long-press key alternatives (#123)`
- `fix(crypto): resolve memory leak in encryption service (#456)`
- `docs(contributing): improve contribution guidelines (#789)`

## Code Review Guidelines

### For Reviewers

**What to Look For:**

1. **Correctness**: Does the code do what it's supposed to?
2. **Security**: Any potential vulnerabilities?
3. **Performance**: Any unnecessary computations?
4. **Maintainability**: Is code readable and well-structured?
5. **Tests**: Adequate test coverage?
6. **Documentation**: Comments and docs updated?

**Review Checklist:**

- [ ] Code logic is correct
- [ ] No security vulnerabilities
- [ ] Performance is acceptable
- [ ] Tests are comprehensive
- [ ] Code is readable and maintainable
- [ ] Documentation is updated
- [ ] No hardcoded secrets or credentials
- [ ] Error handling is proper
- [ ] Edge cases are considered

**Providing Feedback:**

- Be respectful and constructive
- Explain the "why" behind suggestions
- Distinguish between must-fix and nice-to-have
- Praise good code and solutions
- Use GitHub's suggestion feature for small changes

**Review Labels:**

- 🚨 **Must Fix**: Critical issues
- 💡 **Suggestion**: Optional improvements
- ❓ **Question**: Need clarification
- ✅ **Approved**: LGTM (Looks Good To Me)
- 🎨 **Style**: Code style improvements
- 📝 **Documentation**: Docs need update

### For Authors

**Responding to Reviews:**

- Don't take feedback personally
- Ask questions if unclear
- Make requested changes or explain why not
- Mark conversations as resolved when addressed
- Request re-review after making changes

**Updating PR:**

```bash
# Make changes based on review
git add .
git commit -m "refactor: address review feedback"

# If asked to squash commits
git rebase -i HEAD~3  # Interactive rebase last 3 commits
# Mark commits as 'squash' or 'fixup'

# Force push (only on your branch!)
git push origin your-feature-branch --force-with-lease
```

## Testing Strategy

### Test Pyramid

```
        /\
       /  \      E2E Tests (few)
      /----\     
     /      \    Integration Tests (some)
    /--------\   
   /          \  Unit Tests (many)
  /____________\ 
```

### Running Tests

```bash
# All tests
flutter test

# Specific test file
flutter test test/core/crypto/envelope_service_test.dart

# With coverage
flutter test --coverage

# Integration tests
flutter test integration_test/

# Watch mode (continuous testing)
flutter test --watch
```

### Writing Tests

**Unit Tests:**
```dart
// test/core/crypto/envelope_service_test.dart
test('encryptText returns valid envelope', () {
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

**Widget Tests:**
```dart
testWidgets('displays contact list', (tester) async {
  await tester.pumpWidget(MyApp());
  await tester.pumpAndSettle();
  
  expect(find.text('Contacts'), findsOneWidget);
});
```

### Test Coverage Goals

- **Overall**: >80%
- **Core crypto**: >95%
- **Business logic**: >85%
- **UI**: >70%

## Release Process

### Version Numbers

Follow [Semantic Versioning](https://semver.org/):
- **MAJOR**: Breaking changes
- **MINOR**: New features (backward compatible)
- **PATCH**: Bug fixes (backward compatible)

### Release Workflow

1. **Create Release Branch**
   ```bash
   git checkout develop
   git pull upstream develop
   git checkout -b release/v1.0.0
   ```

2. **Update Version**
   - Update `pubspec.yaml` version
   - Update `CHANGELOG.md`
   - Update documentation if needed

3. **Test Release Build**
   ```bash
   flutter test
   flutter build apk --release
   # Manual testing on devices
   ```

4. **Create PR to Main**
   ```bash
   git add .
   git commit -m "chore(release): prepare v1.0.0"
   git push origin release/v1.0.0
   # Create PR: release/v1.0.0 → main
   ```

5. **Merge and Tag**
   ```bash
   git checkout main
   git pull upstream main
   git tag -a v1.0.0 -m "Release v1.0.0"
   git push upstream main --tags
   ```

6. **Merge Back to Develop**
   ```bash
   git checkout develop
   git merge main
   git push upstream develop
   ```

7. **Create GitHub Release**
   - Go to GitHub Releases
   - Create new release from tag
   - Add release notes from CHANGELOG
   - Upload APK artifact

### Hotfix Process

```bash
# Create hotfix from main
git checkout main
git pull upstream main
git checkout -b hotfix/critical-fix

# Make fix and test
# ... fix code ...
flutter test
flutter build apk --release

# Commit and merge to main
git commit -am "fix(crypto): patch critical security issue"
git checkout main
git merge hotfix/critical-fix
git tag -a v1.0.1 -m "Hotfix v1.0.1"
git push upstream main --tags

# Merge to develop
git checkout develop
git merge main
git push upstream develop

# Delete hotfix branch
git branch -d hotfix/critical-fix
```

## Issue Management

### Issue Labels

**Type:**
- `bug`: Something isn't working
- `enhancement`: New feature or request
- `documentation`: Documentation improvements
- `question`: Further information requested
- `duplicate`: Issue already exists
- `invalid`: Not a valid issue

**Priority:**
- `critical`: Security or data loss
- `high`: Major functionality broken
- `medium`: Important but not blocking
- `low`: Nice to have

**Status:**
- `needs-triage`: Needs review
- `in-progress`: Being worked on
- `blocked`: Cannot proceed
- `ready`: Ready for implementation

**Component:**
- `crypto`: Cryptography
- `keyboard`: Keyboard
- `ui`: User interface
- `performance`: Performance issues
- `security`: Security concerns

### Issue Templates

Use provided templates:
- Bug report
- Feature request
- Security vulnerability (private)

### Milestones

- Group issues by version
- Track progress toward releases
- Close milestone when released

## Daily Workflow

### Morning Routine

```bash
# Update your local repo
git checkout develop
git pull upstream develop

# Check assigned issues
# Plan daily work

# Create/update feature branch
git checkout -b feature/my-work
```

### During Development

```bash
# Make changes
# Test frequently
flutter test test/specific_test.dart

# Commit regularly
git add .
git commit -m "feat(scope): implement feature part 1"

# Push to backup
git push origin feature/my-work
```

### End of Day

```bash
# Ensure tests pass
flutter test

# Commit remaining work
git add .
git commit -m "wip: progress on feature X"

# Push to origin
git push origin feature/my-work
```

### Ready for Review

```bash
# Clean up commits if needed
git rebase -i develop

# Final tests
flutter test
flutter analyze
flutter build apk --debug

# Push and create PR
git push origin feature/my-work
# Create PR on GitHub
```

## Troubleshooting

### Merge Conflicts

```bash
# Update your branch
git checkout develop
git pull upstream develop
git checkout your-feature-branch
git rebase develop

# Resolve conflicts in editor
# After fixing each file:
git add resolved-file.dart

# Continue rebase
git rebase --continue

# Force push
git push origin your-feature-branch --force-with-lease
```

### Reset to Clean State

```bash
# Discard all local changes
git reset --hard upstream/develop

# Clean untracked files
git clean -fd
```

### Undo Last Commit

```bash
# Keep changes in working directory
git reset --soft HEAD~1

# Discard changes completely
git reset --hard HEAD~1
```

## Resources

- [Flutter Documentation](https://flutter.dev/docs)
- [Effective Dart](https://dart.dev/guides/language/effective-dart)
- [Git Documentation](https://git-scm.com/doc)
- [Semantic Versioning](https://semver.org/)
- [Conventional Commits](https://www.conventionalcommits.org/)

---

**Questions?** Open a discussion or ask in issues with `question` label.
