# Atlas Hub

Lightweight native macOS app (SwiftUI) to inspect, search, and back up your AI agent customizations, rules, skills, plugins, and embedded prompts (`~/.gemini`).

## Features
- **Rules**: View and copy global rules from `~/.gemini/GEMINI.md` (including `auto-new-chat-handoff`).
- **Prompts**: Inspect all global, plugin (`AGENTS.md`), and skill (`SKILL.md`) prompts in one place.
- **Skills & Plugins**: Browse user/builtin skills and plugins, and reveal them in Finder.
- **AI Settings Backup**: One-click `.tar.gz` backup of `~/.gemini/GEMINI.md` and `~/.gemini/config` to `~/Backups/atlas-hub/`.
- **Auto-Update Check**: Check GitHub Releases directly from the sidebar.

## Install / Update
```bash
curl -fsSL https://raw.githubusercontent.com/delight0517-art/atlas-hub/main/install.sh | bash
```

## Uninstall
```bash
curl -fsSL https://raw.githubusercontent.com/delight0517-art/atlas-hub/main/uninstall.sh | bash
```

## License
MIT
