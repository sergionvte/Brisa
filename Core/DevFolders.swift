import Foundation

struct GitState: Hashable, Sendable {
    var changes = 0
    var unpushed = 0
    var hasRemote = true
    /// Lo apartado con `git stash`, que nunca se sube.
    var stashes = 0
    /// Git no ha podido mirarlo.
    var isUnknown = false
    var hasUnsavedWork: Bool { changes > 0 || unpushed > 0 || stashes > 0 || !hasRemote || isUnknown }
}

struct DevFolder: Identifiable, Hashable, Sendable {
    let url: URL
    let group: String
    let note: String
    var isShared = false
    var git: GitState?
    var blockedReason: String?
    var bytes: Int64?
    var id: URL { url }
    var isGit: Bool { group == DevFolders.gitGroup }
}

/// Busca carpetas que las herramientas de cada lenguaje vuelven a crear, y los `.git`.
/// Una carpeta solo cuenta si junto a ella (o dentro) está el archivo que lo demuestra.
struct DevFolders: Sendable {
    static let gitGroup = String(localized: "Historial de Git")

    private struct Rule {
        let group: String
        let names: [String]
        var beside: [String] = []
        var inside: String?
        let note: String
    }

    private static let gradle = ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts"]
    private static let rules = [
        Rule(group: "Python", names: [".venv", "venv", "env"], inside: "pyvenv.cfg", note: String(localized: "Se recrea con uv sync o python -m venv")),
        Rule(group: "Python", names: [".tox", ".nox"], beside: ["tox.ini", "noxfile.py", "pyproject.toml"], note: String(localized: "Se recrea al pasar los tests")),
        Rule(group: String(localized: "JavaScript y TypeScript"), names: ["node_modules"], beside: ["package.json"], note: String(localized: "Se recrea con npm install")),
        Rule(group: String(localized: "JavaScript y TypeScript"), names: [".next", ".nuxt", ".svelte-kit", ".turbo", ".parcel-cache", ".angular"],
             beside: ["package.json"], note: String(localized: "Se recrea al compilar")),
        Rule(group: "Go", names: ["vendor"], beside: ["go.mod"], inside: "modules.txt", note: String(localized: "Se recrea con go mod vendor")),
        Rule(group: "Rust", names: ["target"], beside: ["Cargo.toml"], note: String(localized: "Se recrea con cargo build")),
        Rule(group: String(localized: "Java y Kotlin"), names: ["target"], beside: ["pom.xml"], note: String(localized: "Se recrea con mvn package")),
        Rule(group: String(localized: "Java y Kotlin"), names: ["build", ".gradle"], beside: gradle, note: String(localized: "Se recrea con gradle build")),
        Rule(group: "Swift", names: [".build"], beside: ["Package.swift"], note: String(localized: "Se recrea con swift build")),
        Rule(group: "Swift", names: ["Pods"], beside: ["Podfile"], note: String(localized: "Se recrea con pod install")),
        Rule(group: String(localized: "C y C++"), names: ["build", "cmake-build-debug", "cmake-build-release"], inside: "CMakeCache.txt", note: String(localized: "Se recrea con cmake")),
        Rule(group: ".NET", names: ["bin", "obj"], beside: ["*.csproj", "*.fsproj", "*.vbproj"], note: String(localized: "Se recrea con dotnet build")),
        Rule(group: "PHP", names: ["vendor"], beside: ["composer.json"], inside: "autoload.php", note: String(localized: "Se recrea con composer install")),
        Rule(group: String(localized: "Dart y Flutter"), names: [".dart_tool", "build"], beside: ["pubspec.yaml"], note: String(localized: "Se recrea con pub get y al compilar")),
        Rule(group: "Elixir", names: ["_build", "deps"], beside: ["mix.exs"], note: String(localized: "Se recrea con mix deps.get")),
        Rule(group: "Zig", names: [".zig-cache", "zig-out"], beside: ["build.zig"], note: String(localized: "Se recrea con zig build")),
        Rule(group: "Terraform", names: [".terraform"], beside: ["*.tf"], note: String(localized: "Se recrea con terraform init")),
    ]
    /// Descargas comunes a todos los proyectos de un lenguaje.
    private static let shared: [(path: String, group: String)] = [
        ("go/pkg/mod", "Go"), (".cargo/registry", "Rust"), (".gradle/caches", String(localized: "Java y Kotlin")), (".nuget/packages", ".NET"),
        (".pub-cache", String(localized: "Dart y Flutter")), (".bun/install/cache", String(localized: "JavaScript y TypeScript")), ("Library/pnpm/store", String(localized: "JavaScript y TypeScript")),
    ]

    let home: URL

    // MARK: Buscar

    func scan(_ root: URL) throws -> [DevFolder] {
        guard isInHome(root, allowsHome: true) else { throw BrisaError(String(localized: "Elige una carpeta que esté dentro de la tuya.")) }
        var found: [DevFolder] = []
        search(root, depth: 0, into: &found)
        let repositories = found.indices.filter { found[$0].isGit }
        if !Task.isCancelled {
            // A la vez: casi todo el tiempo se iba en esperar a Git proyecto por proyecto.
            found.withUnsafeMutableBufferPointer { buffer in
                nonisolated(unsafe) let folders = buffer
                DispatchQueue.concurrentPerform(iterations: repositories.count) { folders[repositories[$0]] = gitFolder(folders[repositories[$0]].url) }
            }
        }
        for (path, group) in Self.shared {
            let url = home.appending(path: path)
            guard isRealDirectory(url) else { continue }
            found.append(DevFolder(url: url, group: group, note: String(localized: "Descargas comunes a tus proyectos; se vuelven a bajar"), isShared: true))
        }
        return found
    }

    private func search(_ folder: URL, depth: Int, into found: inout [DevFolder]) {
        guard depth <= 8, !Task.isCancelled else { return }
        guard let children = Self.children(of: folder) else { return }
        for name in children.folders {
            let child = folder.appending(path: name, directoryHint: .isDirectory)
            if name == ".git" {
                if isInHome(folder, allowsHome: false) { found.append(DevFolder(url: child, group: Self.gitGroup, note: "")) }
            } else if let rule = Self.rule(for: child, siblings: children.names) {
                // Si está dentro del repositorio, alguien decidió guardarla: no es prescindible.
                if !isTracked(child) { found.append(DevFolder(url: child, group: rule.group, note: rule.note)) }
            } else if !name.hasPrefix("."), !Self.isPackage(child, name), !(depth == 0 && isHome(folder) && name == "Library") {
                search(child, depth: depth + 1, into: &found)
            }
        }
    }

    /// Lo que hay dentro y cuáles son carpetas de verdad, no enlaces. Con `readdir`: pedir los datos de cada archivo costaba varias veces más.
    private static func children(of folder: URL) -> (names: [String], folders: [String])? {
        guard let directory = opendir(folder.path(percentEncoded: false)) else { return nil }
        defer { closedir(directory) }
        var names: [String] = [], folders: [String] = []
        while let entry = readdir(directory) {
            let name = withUnsafePointer(to: &entry.pointee.d_name) { $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { String(cString: $0) } }
            guard name != ".", name != ".." else { continue }
            names.append(name)
            var isFolder = entry.pointee.d_type == DT_DIR
            if entry.pointee.d_type == DT_UNKNOWN {
                // Algunos discos de red no dicen qué es.
                var info = stat()
                isFolder = fstatat(dirfd(directory), name, &info, AT_SYMLINK_NOFOLLOW) == 0 && info.st_mode & S_IFMT == S_IFDIR
            }
            if isFolder { folders.append(name) }
        }
        return (names, folders)
    }
    /// Como una app o una biblioteca de fotos: por fuera, un solo archivo. Sin extensión no se pregunta, que es lo que más tarda.
    private static func isPackage(_ url: URL, _ name: String) -> Bool {
        name.contains(".") && (try? url.resourceValues(forKeys: [.isPackageKey]))?.isPackage == true
    }

    private static func rule(for url: URL, siblings: [String]) -> Rule? {
        let name = url.lastPathComponent
        return rules.first { rule in
            guard rule.names.contains(name) else { return false }
            let hasSibling = rule.beside.isEmpty || rule.beside.contains { marker in
                marker.hasPrefix("*") ? siblings.contains { $0.hasSuffix(marker.dropFirst()) } : siblings.contains(marker)
            }
            return hasSibling && rule.inside.map { url.appending(path: $0).existsWithoutFollowingLinks } != false
        }
    }

    // MARK: Git

    private func gitFolder(_ url: URL) -> DevFolder {
        let project = url.deletingLastPathComponent()
        func lines(_ arguments: [String]) -> Int? { git(project, arguments)?.split(separator: UInt8(ascii: "\n")).count }
        // También lo que no está en ninguna rama: la HEAD suelta y las etiquetas. Sin ningún commit, HEAD no existe.
        let head = git(project, ["rev-parse", "--verify", "-q", "HEAD"]) == nil ? [] : ["HEAD"]
        let state = if let changes = lines(["status", "--porcelain"]), let stashes = lines(["stash", "list"]), let remotes = lines(["remote"]),
                       let unpushed = lines(["log"] + head + ["--branches", "--tags", "--not", "--remotes", "--format=%h"]) {
            GitState(changes: changes, unpushed: unpushed, hasRemote: remotes > 0, stashes: stashes)
        } else { GitState(isUnknown: true) }
        return DevFolder(url: url, group: Self.gitGroup, note: String(localized: "Guarda los commits; no se puede recrear"), git: state,
                         blockedReason: hasWorktrees(url) ? String(localized: "Hay copias de trabajo que dependen de él.") : nil)
    }

    private func hasWorktrees(_ git: URL) -> Bool { !CleanupScanner.children(of: git.appending(path: "worktrees")).isEmpty }

    /// En un repositorio, si Git no contesta se da por guardada.
    private func isTracked(_ url: URL) -> Bool {
        var place = url.deletingLastPathComponent().standardizedFileURL
        while !place.appending(path: ".git").existsWithoutFollowingLinks {
            guard place.pathComponents.count > 1 else { return false }
            place.deleteLastPathComponent()
        }
        return git(url.deletingLastPathComponent(), ["ls-files", "--", url.lastPathComponent])?.isEmpty != true
    }

    /// Nulo si Git no ha podido.
    private func git(_ folder: URL, _ arguments: [String]) -> Data? {
        // fsmonitor podría ejecutar programas configurados en el repositorio.
        let options = ["--no-optional-locks", "-c", "core.fsmonitor=false", "-C", folder.path(percentEncoded: false)]
        guard let result = try? Shell.run("/usr/bin/git", options + arguments), result.status == 0 else { return nil }
        return result.output
    }

    // MARK: Quitar

    /// Se vuelve a comprobar todo justo antes de mover: el proyecto pudo cambiar tras la búsqueda.
    func canRemove(_ url: URL) -> Bool {
        guard isRealDirectory(url) else { return false }
        if Self.shared.contains(where: { components(home.appending(path: $0.path)) == components(url) }) { return true }
        let project = url.deletingLastPathComponent()
        guard isInHome(project, allowsHome: url.lastPathComponent != ".git") else { return false }
        if url.lastPathComponent == ".git" { return !hasWorktrees(url) }
        let siblings = (try? FileManager.default.contentsOfDirectory(atPath: project.path(percentEncoded: false))) ?? []
        return Self.rule(for: url, siblings: siblings) != nil
    }

    func remove(_ folders: [DevFolder], trash: (URL) throws -> Void = FileOperations.live.trash) -> CleanupReport {
        var report = CleanupReport()
        for folder in folders {
            do {
                guard canRemove(folder.url) else { throw BrisaError(String(localized: "Ha cambiado desde la búsqueda.")) }
                try trash(folder.url)
                report.trashedBytes += folder.bytes ?? 0
            } catch {
                let name = folder.url.deletingLastPathComponent().lastPathComponent + "/" + folder.url.lastPathComponent
                report.failures.append(.init(name: name, message: error.localizedDescription))
            }
        }
        return report
    }

    private func components(_ url: URL) -> [String] { url.resolvingSymlinksInPath().standardizedFileURL.pathComponents }
    private func isHome(_ url: URL) -> Bool { components(url) == components(home) }

    private func isInHome(_ url: URL, allowsHome: Bool) -> Bool {
        let path = components(url), base = components(home)
        guard path.starts(with: base) else { return false }
        return path.count == base.count ? allowsHome : path[base.count] != "Library"
    }

    private func isRealDirectory(_ url: URL) -> Bool {
        let type = (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)))?[.type] as? FileAttributeType
        return type == .typeDirectory
    }
}
