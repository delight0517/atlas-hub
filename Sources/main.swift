import SwiftUI
import AppKit

let kAppVersion = "1.1.0"
let kGitHubRepo = "delight0517-art/atlas-hub"

struct RuleItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let title: String
    let content: String
}

struct PromptItem: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let category: String
    let path: String
    let content: String
}

struct SkillItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let path: String
    let source: String
}

struct PluginItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let path: String
}

struct BackupItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let path: String
    let date: Date
    let sizeString: String
}

class AtlasStore: ObservableObject {
    @Published var rules: [RuleItem] = []
    @Published var prompts: [PromptItem] = []
    @Published var skills: [SkillItem] = []
    @Published var plugins: [PluginItem] = []
    @Published var backups: [BackupItem] = []
    @Published var updateStatus: String = "Current: v\(kAppVersion)"
    @Published var backupStatus: String = ""

    let geminiDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini")
    let backupDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Backups/atlas-hub")

    init() {
        reload()
    }

    func reload() {
        loadRules()
        loadSkills()
        loadPlugins()
        loadPrompts()
        loadBackups()
    }

    private func loadRules() {
        let path = geminiDir.appendingPathComponent("GEMINI.md")
        guard let text = try? String(contentsOf: path, encoding: .utf8) else {
            rules = []
            return
        }
        var parsed: [RuleItem] = []
        let pattern = #"<!--\s*([a-zA-Z0-9_-]+)(?:\s+v[0-9.]+)?\s*-->([\s\S]*?)<!--\s*/\1\s*-->"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
            for m in matches {
                let tag = nsText.substring(with: m.range(at: 1))
                let body = nsText.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
                let firstHeading = body.components(separatedBy: .newlines)
                    .first(where: { $0.hasPrefix("## ") })?
                    .replacingOccurrences(of: "## ", with: "") ?? tag
                parsed.append(RuleItem(name: tag, title: firstHeading, content: body))
            }
        }
        rules = parsed
    }

    private func loadSkills() {
        var items: [SkillItem] = []
        let dirs: [(URL, String)] = [
            (geminiDir.appendingPathComponent("config/skills"), "User"),
            (geminiDir.appendingPathComponent("antigravity/builtin/skills"), "Builtin")
        ]
        for (dir, source) in dirs {
            if let contents = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                for url in contents where url.hasDirectoryPath {
                    let skillMd = url.appendingPathComponent("SKILL.md")
                    if FileManager.default.fileExists(atPath: skillMd.path) {
                        items.append(SkillItem(name: url.lastPathComponent, path: skillMd.path, source: source))
                    }
                }
            }
        }
        skills = items.sorted { $0.name < $1.name }
    }

    private func loadPlugins() {
        let dir = geminiDir.appendingPathComponent("config/plugins")
        guard let contents = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            plugins = []
            return
        }
        plugins = contents
            .filter { $0.hasDirectoryPath }
            .map { PluginItem(name: $0.lastPathComponent, path: $0.path) }
            .sorted { $0.name < $1.name }
    }

    private func loadPrompts() {
        var items: [PromptItem] = []
        let geminiMd = geminiDir.appendingPathComponent("GEMINI.md")
        if let text = try? String(contentsOf: geminiMd, encoding: .utf8) {
            items.append(PromptItem(title: "Global GEMINI.md", category: "Global Rules", path: geminiMd.path, content: text))
        }

        for plugin in plugins {
            let agentsMd = URL(fileURLWithPath: plugin.path).appendingPathComponent("rules/AGENTS.md")
            if let text = try? String(contentsOf: agentsMd, encoding: .utf8) {
                items.append(PromptItem(title: "\(plugin.name) (AGENTS.md)", category: "Plugin Prompt", path: agentsMd.path, content: text))
            }
        }

        for skill in skills {
            if let text = try? String(contentsOfFile: skill.path, encoding: .utf8) {
                items.append(PromptItem(title: skill.name, category: "\(skill.source) Skill", path: skill.path, content: text))
            }
        }
        prompts = items
    }

    func loadBackups() {
        try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: backupDir, includingPropertiesForKeys: [.creationDateKey, .fileSizeKey]) else {
            backups = []
            return
        }
        backups = files.filter { $0.pathExtension == "gz" }.compactMap { url in
            let vals = try? url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey])
            let date = vals?.creationDate ?? Date()
            let size = ByteCountFormatter.string(fromByteCount: Int64(vals?.fileSize ?? 0), countStyle: .file)
            return BackupItem(name: url.lastPathComponent, path: url.path, date: date, sizeString: size)
        }.sorted { $0.date > $1.date }
    }

    func createBackup() {
        try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let outFile = backupDir.appendingPathComponent("gemini-backup-\(df.string(from: Date())).tar.gz")

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        task.currentDirectoryURL = geminiDir
        task.arguments = ["-czf", outFile.path, "GEMINI.md", "config"]
        do {
            try task.run()
            task.waitUntilExit()
            if task.terminationStatus == 0 {
                backupStatus = "Backup saved: \(outFile.lastPathComponent)"
                loadBackups()
            } else {
                backupStatus = "Backup failed (exit \(task.terminationStatus))"
            }
        } catch {
            backupStatus = "Backup error: \(error.localizedDescription)"
        }
    }

    func checkForUpdates() {
        updateStatus = "Checking..."
        guard let url = URL(string: "https://api.github.com/repos/\(kGitHubRepo)/releases/latest") else { return }
        URLSession.shared.dataTask(with: url) { data, _, error in
            DispatchQueue.main.async {
                if let error = error {
                    self.updateStatus = "Check failed: \(error.localizedDescription)"
                    return
                }
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let tag = json["tag_name"] as? String else {
                    self.updateStatus = "No releases yet (v\(kAppVersion))"
                    return
                }
                let cleanTag = tag.replacingOccurrences(of: "v", with: "")
                if cleanTag != kAppVersion {
                    self.updateStatus = "Update available: \(tag)"
                } else {
                    self.updateStatus = "Up to date (v\(kAppVersion))"
                }
            }
        }.resume()
    }

    func openInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func openGeminiMd() {
        let path = geminiDir.appendingPathComponent("GEMINI.md")
        NSWorkspace.shared.open(path)
    }

    func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

enum SidebarTab: String, CaseIterable, Identifiable {
    case rules = "Rules"
    case prompts = "Prompts"
    case skills = "Skills"
    case plugins = "Plugins"
    case backup = "Backup"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .rules: return "list.bullet.rectangle"
        case .prompts: return "text.quote"
        case .skills: return "sparkles"
        case .plugins: return "puzzlepiece.extension"
        case .backup: return "externaldrive.badge.timemachine"
        }
    }
}

struct ContentView: View {
    @StateObject private var store = AtlasStore()
    @State private var selectedTab: SidebarTab = .rules
    @State private var selectedRule: RuleItem?
    @State private var selectedPrompt: PromptItem?
    @State private var searchText = ""

    var filteredRules: [RuleItem] {
        if searchText.isEmpty { return store.rules }
        return store.rules.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            $0.content.localizedCaseInsensitiveContains(searchText)
        }
    }

    var filteredPrompts: [PromptItem] {
        if searchText.isEmpty { return store.prompts }
        return store.prompts.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.category.localizedCaseInsensitiveContains(searchText) ||
            $0.content.localizedCaseInsensitiveContains(searchText)
        }
    }

    var filteredSkills: [SkillItem] {
        if searchText.isEmpty { return store.skills }
        return store.skills.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    var filteredPlugins: [PluginItem] {
        if searchText.isEmpty { return store.plugins }
        return store.plugins.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        NavigationSplitView {
            VStack {
                List(SidebarTab.allCases, selection: $selectedTab) { tab in
                    Label {
                        HStack {
                            Text(tab.rawValue)
                            Spacer()
                            Text(countFor(tab))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: tab.icon)
                    }
                    .tag(tab)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.updateStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Button("Check Updates") {
                        store.checkForUpdates()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(10)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                HStack {
                    Text(selectedTab.rawValue)
                        .font(.title2.bold())
                    Spacer()
                    TextField("Search...", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                    Button {
                        store.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("Reload")
                    Button("Open GEMINI.md") {
                        store.openGeminiMd()
                    }
                }
                .padding()

                Divider()

                switch selectedTab {
                case .rules:
                    HSplitView {
                        List(filteredRules, selection: $selectedRule) { rule in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.title).font(.headline)
                                Text(rule.name).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                            .tag(rule)
                        }
                        .frame(minWidth: 220)

                        if let rule = selectedRule ?? filteredRules.first {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Text(rule.title).font(.title3.bold())
                                        Spacer()
                                        Button("Copy") { store.copyToClipboard(rule.content) }
                                    }
                                    Text("ID: \(rule.name)").font(.caption).foregroundStyle(.secondary)
                                    Divider()
                                    Text(rule.content)
                                        .font(.system(.body, design: .monospaced))
                                        .textSelection(.enabled)
                                }
                                .padding()
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        } else {
                            Text("No rules found").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }

                case .prompts:
                    HSplitView {
                        List(filteredPrompts, selection: $selectedPrompt) { prompt in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(prompt.title).font(.headline)
                                Text(prompt.category).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                            .tag(prompt)
                        }
                        .frame(minWidth: 230)

                        if let prompt = selectedPrompt ?? filteredPrompts.first {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Text(prompt.title).font(.title3.bold())
                                        Spacer()
                                        Button("Copy") { store.copyToClipboard(prompt.content) }
                                        Button("Reveal") { store.openInFinder(prompt.path) }
                                    }
                                    Text(prompt.path).font(.caption).foregroundStyle(.secondary)
                                    Divider()
                                    Text(prompt.content)
                                        .font(.system(.body, design: .monospaced))
                                        .textSelection(.enabled)
                                }
                                .padding()
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        } else {
                            Text("No prompts found").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }

                case .skills:
                    List(filteredSkills) { skill in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(skill.name).font(.headline)
                                Text(skill.source).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Reveal") { store.openInFinder(skill.path) }
                        }
                        .padding(.vertical, 2)
                    }

                case .plugins:
                    List(filteredPlugins) { plugin in
                        HStack {
                            Text(plugin.name).font(.headline)
                            Spacer()
                            Button("Reveal") { store.openInFinder(plugin.path) }
                        }
                        .padding(.vertical, 2)
                    }

                case .backup:
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Button("Backup AI Settings Now") {
                                store.createBackup()
                            }
                            .buttonStyle(.borderedProminent)
                            if !store.backupStatus.isEmpty {
                                Text(store.backupStatus)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding([.horizontal, .top])

                        List(store.backups) { backup in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(backup.name).font(.headline)
                                    Text(backup.sizeString).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Reveal") { store.openInFinder(backup.path) }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
        }
        .frame(minWidth: 820, minHeight: 540)
    }

    private func countFor(_ tab: SidebarTab) -> String {
        switch tab {
        case .rules: return "\(store.rules.count)"
        case .prompts: return "\(store.prompts.count)"
        case .skills: return "\(store.skills.count)"
        case .plugins: return "\(store.plugins.count)"
        case .backup: return "\(store.backups.count)"
        }
    }
}

@main
struct AtlasHubApp: App {
    var body: some Scene {
        WindowGroup("Atlas Hub") {
            ContentView()
        }
    }
}
