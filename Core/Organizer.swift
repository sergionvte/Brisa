import Foundation

struct OrganizerMove: Codable, Hashable, Identifiable, Sendable {
    let from: URL
    let to: URL
    let group: String
    var id: URL { from }
    var isRenamed: Bool { to.lastPathComponent != from.lastPathComponent }
}

struct OrganizerSession: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var date = Date.now
    let folder: URL
    var moves: [OrganizerMove]
    /// Carpetas que creó Brisa: al deshacer se quitan si quedan vacías.
    var createdFolders: [URL]
}

/// Ordena una carpeta por tipo de archivo o por tecnología del proyecto. Nunca sobrescribe y se puede deshacer.
struct Organizer: Sendable {
    enum Mode: String, CaseIterable, Sendable { case files, projects }

    struct Skipped: Hashable, Sendable {
        let name: String
        let reason: String
    }
    struct Plan: Sendable {
        var moves: [OrganizerMove] = []
        var skipped: [Skipped] = []
    }
    struct Applied: Equatable, Sendable {
        /// Lo que se movió, para poder deshacerlo. Nulo si no se movió nada.
        var session: OrganizerSession?
        var failures: [String] = []
        var moved: Int { session?.moves.count ?? 0 }
    }
    struct Restored: Equatable, Sendable {
        var moved = 0
        /// Siguen ordenados, y en el historial, para reintentarlo.
        var failures: [String] = []
        /// Ya no están donde los dejó Brisa ni donde estaban antes: alguien los movió, los renombró o los borró.
        var missing: [String] = []
        /// Las carpetas donde los dejó: si solo cambiaron de nombre, siguen ahí.
        var lookIn: [String] = []
        /// Han vuelto con otro nombre porque el suyo ya estaba ocupado.
        var renamed: [Renamed] = []
        var total: Int { moved + failures.count + missing.count }
    }
    struct Renamed: Hashable, Sendable {
        let old, new: String
    }

    let home: URL
    let historyURL: URL

    // MARK: Propuesta

    func plan(_ folder: URL, mode: Mode) throws -> Plan {
        try validate(folder)
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isPackageKey]
        let children = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
            // El nombre se saca una vez: pedirlo en cada comparación era la mitad del trabajo.
            .map { (url: $0, name: $0.lastPathComponent) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        var plan = Plan()
        var taken: Set<String> = []

        for (child, name) in children {
            let values = try child.resourceValues(forKeys: keys)
            let group: String
            switch mode {
            case .files:
                guard values.isRegularFile == true, !FileKind.unfinished.contains(child.pathExtension.lowercased()) else { continue }
                group = FileKind.group(for: child.pathExtension)
            case .projects:
                guard values.isDirectory == true, values.isPackage != true, !ProjectKind.groups.contains(name) else { continue }
                if ProjectKind.isLinkedByGit(child) {
                    plan.skipped.append(.init(name: name, reason: String(localized: "Tiene copias de trabajo de Git enlazadas y moverlo las rompería.")))
                    continue
                }
                guard let kind = ProjectKind.detect(child) else {
                    plan.skipped.append(.init(name: name, reason: String(localized: "No reconozco su tecnología.")))
                    continue
                }
                // En macOS "go" y "Go" son la misma carpeta: no se meten proyectos dentro de otro.
                let clashes = children.contains { $0.name != kind && $0.name.caseInsensitiveCompare(kind) == .orderedSame }
                group = clashes ? String(localized: "Proyectos \(kind)") : kind
            }
            let target = freeURL(in: folder.appending(path: group), name: name, taken: taken)
            taken.insert(target.path.lowercased())
            plan.moves.append(OrganizerMove(from: child, to: target, group: group))
        }
        return plan
    }

    private func validate(_ folder: URL) throws {
        let path = folder.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        let base = home.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        guard path.count > base.count, path.starts(with: base) else {
            throw BrisaError(String(localized: "Elige una carpeta que esté dentro de la tuya."))
        }
        let inside = Array(path.dropFirst(base.count))
        let isICloud = inside.starts(with: ["Library", "Mobile Documents", "com~apple~CloudDocs"])
        guard !inside[0].hasPrefix("."), inside[0] != "Library" || isICloud else {
            throw BrisaError(String(localized: "Esa carpeta la usan macOS y tus apps: desordenarla podría estropearlas."))
        }
        // También si el proyecto empieza más arriba, sin llegar a la carpeta personal.
        var place = folder
        for _ in inside {
            guard !place.appending(path: ".git").existsWithoutFollowingLinks else {
                throw BrisaError(String(localized: "Esa carpeta es un proyecto de Git: mover sus archivos lo rompería."))
            }
            place.deleteLastPathComponent()
        }
        // En Descargas o en el Escritorio un `package.json` suelto no hace un proyecto.
        guard inside.count == 1 || !ProjectKind.marks.contains(where: { folder.appending(path: $0).existsWithoutFollowingLinks }) else {
            throw BrisaError(String(localized: "Esa carpeta parece un proyecto: mover sus archivos lo rompería."))
        }
    }

    /// Simulacro de un movimiento: `nil` si saldría bien.
    func problem(with move: OrganizerMove) -> String? {
        if !move.from.existsWithoutFollowingLinks { return String(localized: "Ya no está en su sitio.") }
        // URL nueva: la que viene de la propuesta recuerda lo que leyó entonces.
        if (try? URL(filePath: move.from.path).resourceValues(forKeys: [.isUserImmutableKey]))?.isUserImmutable == true { return String(localized: "Está bloqueado en Finder.") }
        if move.to.existsWithoutFollowingLinks { return String(localized: "Ya hay otro con ese nombre.") }
        return FileManager.default.isDeletableFile(atPath: move.from.path(percentEncoded: false)) ? nil : String(localized: "No tienes permiso para moverlo.")
    }

    // MARK: Aplicar y deshacer

    func apply(_ moves: [OrganizerMove], in folder: URL) throws -> Applied {
        try validate(folder)
        let fm = FileManager.default
        let targets = Set(moves.map { $0.to.deletingLastPathComponent() })
        var session = OrganizerSession(folder: folder, moves: moves, createdFolders: targets.filter { !$0.existsWithoutFollowingLinks })
        // Se guarda antes de mover: si algo se corta a medias, también se puede deshacer.
        let previous = history()
        try save(previous + [session])

        var failures: [String] = []
        session.moves = moves.filter { move in
            do {
                try fm.createDirectory(at: move.to.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.moveItem(at: move.from, to: move.to)
                return true
            } catch {
                failures.append(move.from.lastPathComponent)
                return false
            }
        }
        // Si no se movió nada, tampoco se dejan carpetas vacías.
        if session.moves.isEmpty { removeIfEmpty(session.createdFolders) }
        // Lo guardado al empezar ya permite deshacer: un fallo aquí no significa que no se haya ordenado.
        try? save(session.moves.isEmpty ? previous : previous + [session])
        return Applied(session: session.moves.isEmpty ? nil : session, failures: failures)
    }

    func undo(_ session: OrganizerSession) throws -> Restored {
        let fm = FileManager.default
        var pending = session, restored = Restored(), left: [(group: String, folder: URL)] = []
        pending.moves = session.moves.filter { move in
            guard move.to.existsWithoutFollowingLinks else {
                // Si se cortó a medias, puede que nunca llegara a moverse.
                if !move.from.existsWithoutFollowingLinks {
                    restored.missing.append(move.from.lastPathComponent)
                    left.append((move.group, move.to.deletingLastPathComponent()))
                }
                return false
            }
            let origin = freeURL(in: move.from.deletingLastPathComponent(), name: move.from.lastPathComponent, taken: [])
            guard (try? fm.moveItem(at: move.to, to: origin)) != nil else { return true }
            restored.moved += 1
            if origin.lastPathComponent != move.from.lastPathComponent { restored.renamed.append(.init(old: move.from.lastPathComponent, new: origin.lastPathComponent)) }
            return false
        }
        removeIfEmpty(session.createdFolders)
        // Si la carpeta ya no está es que no quedaba nada en ella.
        for (group, folder) in left where !restored.lookIn.contains(group) && folder.existsWithoutFollowingLinks { restored.lookIn.append(group) }
        try save(history().compactMap { $0.id != session.id ? $0 : pending.moves.isEmpty ? nil : pending })
        restored.failures = pending.moves.map(\.to.lastPathComponent)
        return restored
    }

    /// rmdir solo borra carpetas vacías. Finder deja su `.DS_Store` al abrirlas: sin nada más, también lo están.
    private func removeIfEmpty(_ folders: [URL]) {
        for folder in folders {
            if (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) == [".DS_Store"] { unlink(folder.appending(path: ".DS_Store").path(percentEncoded: false)) }
            rmdir(folder.path(percentEncoded: false))
        }
    }

    /// Uno dañado se aparta: con él se pierde «Deshacer», pero no lo que decía.
    func history() -> [OrganizerSession] { SavedFile(historyURL).read([OrganizerSession].self) ?? [] }

    private func save(_ sessions: [OrganizerSession]) throws { try SavedFile(historyURL).write(Array(sessions.suffix(20))) }

    private func freeURL(in folder: URL, name: String, taken: Set<String>) -> URL {
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var candidate = folder.appending(path: name), number = 2
        while candidate.existsWithoutFollowingLinks || taken.contains(candidate.path.lowercased()) {
            candidate = folder.appending(path: ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)")
            number += 1
        }
        return candidate
    }
}

enum FileKind {
    static let unfinished: Set<String> = ["crdownload", "download", "part", "partial", "icloud"]

    private static let extensions: [String: String] = [
        String(localized: "Imágenes"): "jpg jpeg png gif bmp svg webp tiff tif heic heif raw cr2 nef ico avif",
        String(localized: "Videos"): "mp4 mov avi mkv wmv flv webm m4v 3gp mpeg mpg",
        String(localized: "Audio"): "mp3 wav flac aac ogg wma m4a opus aiff mid midi",
        String(localized: "Documentos"): "pdf doc docx xls xlsx ppt pptx odt ods odp txt rtf md csv epub pages numbers key tex",
        String(localized: "Código"): "py js jsx ts tsx html css scss json xml yaml yml sh bash zsh sql rb go rs c cpp h java kt swift php lua r ipynb toml ini cfg",
        String(localized: "Datos"): "parquet db sqlite sqlite3",
        String(localized: "Comprimidos"): "zip tar gz bz2 xz 7z rar tgz",
        String(localized: "Ejecutables"): "exe msi dmg pkg deb rpm apk iso bin",
        String(localized: "Fuentes"): "ttf otf woff woff2 eot",
        String(localized: "Torrents"): "torrent",
    ]
    private static let groups = Dictionary(uniqueKeysWithValues: extensions.flatMap { group, list in
        list.split(separator: " ").map { (String($0), group) }
    })

    static func group(for pathExtension: String) -> String { groups[pathExtension.lowercased()] ?? String(localized: "Otros") }
}

/// Las reglas de `organize.py --dev`, más Swift.
enum ProjectKind {
    private struct Rule {
        let group: String
        var required: String?
        var hints: [String] = []
        var signals: [String] = []
        var isFrontend = false
    }

    private static let rules = [
        Rule(group: "Django", required: "manage.py", hints: ["manage.py", "requirements.txt", "settings.py", "wsgi.py", "asgi.py", "Pipfile", "pyproject.toml"], signals: ["django"]),
        Rule(group: "FastAPI", hints: ["main.py", "app/main.py", "src/main.py"], signals: ["fastapi"]),
        Rule(group: "Python", hints: ["requirements.txt", "pyproject.toml", "setup.py", "setup.cfg", "Pipfile", "poetry.lock"],
             signals: ["flask", "sqlalchemy", "celery", "alembic", "typer", "pydantic", "httpx", "requests"]),
        Rule(group: "Next.js", required: "package.json", hints: ["next.config.js", "next.config.ts", "next.config.mjs", "next-env.d.ts"],
             signals: ["\"next\""], isFrontend: true),
        Rule(group: "React", required: "package.json", hints: ["src/App.jsx", "src/App.tsx", "src/index.jsx", "src/index.tsx", "public/index.html"],
             signals: ["\"react\""], isFrontend: true),
        Rule(group: "Vue", required: "package.json", hints: ["vue.config.js", "nuxt.config.js", "nuxt.config.ts", "src/App.vue"],
             signals: ["\"vue\"", "\"nuxt\""], isFrontend: true),
        Rule(group: "Node", required: "package.json", hints: ["server.js", "server.ts", "index.js", "app.js", "app.ts", "index.ts"],
             signals: ["\"express\"", "\"koa\"", "\"fastify\"", "\"@nestjs/", "\"socket.io\""], isFrontend: true),
        Rule(group: "Rust", required: "Cargo.toml", hints: ["Cargo.toml"]),
        Rule(group: "Go", required: "go.mod", hints: ["go.mod"]),
        Rule(group: "PHP", required: "composer.json", hints: ["composer.json"]),
        Rule(group: "Java", hints: ["pom.xml", "build.gradle", "build.gradle.kts"]),
        Rule(group: "Flutter", required: "pubspec.yaml", hints: ["pubspec.yaml"]),
        Rule(group: "C-Cpp", hints: ["CMakeLists.txt", "main.c", "main.cpp"]),
    ]
    private static let fullstack = "Fullstack", swift = "Swift", net = ".NET"
    /// Con uno de estos, la carpeta es un proyecto y sus archivos no se mueven.
    static let marks = ["package.json", "Package.swift", "Cargo.toml", "go.mod", "pyproject.toml", "composer.json", "pom.xml", "build.gradle", "build.gradle.kts", "pubspec.yaml", "CMakeLists.txt"]
    /// También los nombres del otro idioma: el Mac pudo cambiar de idioma después de organizar.
    static let groups = Set((rules.map(\.group) + [fullstack, swift, net]).flatMap { [$0, "Proyectos \($0)", "\($0) Projects"] })

    static func detect(_ project: URL) -> String? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: project.path(percentEncoded: false))) ?? []
        if names.contains(where: { $0.hasSuffix(".xcodeproj") || $0.hasSuffix(".xcworkspace") || $0 == "Package.swift" }) { return swift }
        if names.contains(where: { $0.hasSuffix(".sln") || $0.hasSuffix(".csproj") || $0.hasSuffix(".fsproj") }) { return net }

        func exists(_ path: String) -> Bool { project.appending(path: path).existsWithoutFollowingLinks }
        let dependencies = ["requirements.txt", "pyproject.toml", "Pipfile", "package.json"]
            .compactMap { try? String(contentsOf: project.appending(path: $0), encoding: .utf8).lowercased() }.joined()

        let matches = rules.compactMap { rule -> (rule: Rule, score: Int)? in
            if let required = rule.required, !exists(required) { return nil }
            // FastAPI necesita su dependencia: un main.py suelto no basta.
            if rule.group == "FastAPI", !dependencies.contains("fastapi") { return nil }
            let score = rule.hints.filter(exists).count * 2 + rule.signals.filter(dependencies.contains).count * 3
            return score > 0 ? (rule, score) : nil
        }
        if matches.contains(where: \.rule.isFrontend), matches.contains(where: { !$0.rule.isFrontend }) { return fullstack }
        // A igual puntuación gana la regla más específica, que va antes.
        guard let best = matches.map(\.score).max() else { return exists("package.json") ? "Node" : nil }
        return matches.first { $0.score == best }?.rule.group
    }

    static func isLinkedByGit(_ project: URL) -> Bool {
        let git = project.appending(path: ".git")
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: git.path(percentEncoded: false), isDirectory: &isDirectory) else { return false }
        guard isDirectory.boolValue else { return true }
        return !CleanupScanner.children(of: git.appending(path: "worktrees")).isEmpty
    }
}
