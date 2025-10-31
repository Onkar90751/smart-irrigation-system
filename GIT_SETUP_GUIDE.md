# 🚀 Git Setup and Push Guide

## Quick Start - Push to GitHub

### Step 1: Create GitHub Repository
1. Go to https://github.com/new
2. Repository name: `smart-irrigation-system`
3. Description: "Cross-platform Flutter app for ESP32-based irrigation monitoring"
4. Choose Public or Private
5. **DO NOT** check "Initialize with README"
6. Click "Create repository"

### Step 2: Connect and Push

```powershell
# Add GitHub remote (replace YOUR_USERNAME)
git remote add origin https://github.com/YOUR_USERNAME/smart-irrigation-system.git

# Verify remote
git remote -v

# Rename branch to main (optional, GitHub standard)
git branch -M main

# Push to GitHub
git push -u origin main
```

If you keep the `master` branch:
```powershell
git push -u origin master
```

---

## Repository Features Added ✨

### Documentation
- ✅ **README.md** - Comprehensive project documentation with badges
- ✅ **LICENSE** - MIT License
- ✅ **CONTRIBUTING.md** - Contribution guidelines
- ✅ **CHANGELOG.md** - Version history tracking
- ✅ **WARP.md** - Development guidelines

### GitHub Templates
- ✅ **Bug Report Template** - `.github/ISSUE_TEMPLATE/bug_report.md`
- ✅ **Feature Request Template** - `.github/ISSUE_TEMPLATE/feature_request.md`
- ✅ **Pull Request Template** - `.github/pull_request_template.md`

### Configuration
- ✅ **Enhanced .gitignore** - Firebase secrets, environment variables
- ✅ **.gitattributes** - Consistent line endings across platforms

---

## Common Git Commands

### Daily Workflow
```powershell
# Check status
git status

# Stage changes
git add .

# Commit with message
git commit -m 'feat: add new feature'

# Push to remote
git push

# Pull latest changes
git pull
```

### Branching
```powershell
# Create new branch
git checkout -b feature/new-sensor

# Switch branches
git checkout main

# List branches
git branch

# Delete branch
git branch -d feature/old-feature
```

### Viewing History
```powershell
# View commit history
git log

# View compact history
git log --oneline

# View changes
git diff
```

---

## Commit Message Conventions

Use semantic commit messages:

- `feat:` - New feature
- `fix:` - Bug fix
- `docs:` - Documentation changes
- `style:` - Code style (formatting, semicolons, etc.)
- `refactor:` - Code refactoring
- `test:` - Adding tests
- `chore:` - Maintenance tasks

**Examples:**
```
feat: add temperature alert notifications
fix: resolve pump control timeout issue
docs: update ESP32 setup instructions
refactor: optimize sensor data polling
```

---

## Protecting Sensitive Data

### Already Protected (in .gitignore):
- `firebase_options.dart`
- `google-services.json`
- `GoogleService-Info.plist`
- `.env` files
- `*.key` and `*.pem` files

### Before Pushing:
1. ✅ Check no API keys in code
2. ✅ Verify Firebase config is gitignored
3. ✅ Remove any hardcoded credentials
4. ✅ Use environment variables for secrets

---

## GitHub Repository Settings (After Push)

### Recommended Settings:
1. **Add Topics**: flutter, esp32, iot, irrigation, firebase, dart
2. **Enable Issues**: For bug tracking
3. **Enable Discussions**: For community Q&A
4. **Add Description**: Short project description
5. **Add Website**: If you deploy web version

### Branch Protection (Optional):
- Require pull request reviews
- Require status checks to pass
- Require branches to be up to date

---

## Continuous Integration (Optional)

Consider adding GitHub Actions for:
- Automated testing on push
- Code quality checks
- Build verification
- Deployment automation

---

## Troubleshooting

### Authentication Issues
If using HTTPS, you may need a Personal Access Token:
1. GitHub Settings → Developer settings → Personal access tokens
2. Generate new token with `repo` scope
3. Use token as password when pushing

### Large Files
If you have large files (>100MB):
- Use Git LFS (Large File Storage)
- Or add to .gitignore

### Merge Conflicts
```powershell
# Pull latest changes
git pull

# Resolve conflicts in files
# Then stage and commit
git add .
git commit -m 'Resolve merge conflicts'
git push
```

---

## Next Steps

1. ✅ Push to GitHub
2. Add project topics and description
3. Enable GitHub Issues
4. Add collaborators (if team project)
5. Set up branch protection rules
6. Consider adding CI/CD pipeline
7. Add project to your GitHub profile

---

## Resources

- [GitHub Docs](https://docs.github.com)
- [Git Cheat Sheet](https://education.github.com/git-cheat-sheet-education.pdf)
- [Conventional Commits](https://www.conventionalcommits.org/)
- [Semantic Versioning](https://semver.org/)

---

**Happy Coding! 🎉**
