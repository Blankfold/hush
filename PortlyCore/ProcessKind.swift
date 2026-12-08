import Foundation

/// How careful Portly should be before stopping a process.
public enum ProcessKind: Sendable, Equatable {
    /// A typical dev server or runtime: stop without asking.
    case devServer
    /// Docker / OrbStack / VM backend: stopping it takes down all containers.
    case containerBackend
    /// Anything else: ask first.
    case other

    public static func classify(_ processName: String) -> ProcessKind {
        let name = processName.lowercased()

        if containerMarkers.contains(where: { name.contains($0) }) {
            return .containerBackend
        }
        if devNames.contains(name) || devPrefixes.contains(where: { name.hasPrefix($0) }) {
            return .devServer
        }
        return .other
    }

    /// Exact (lowercased) process names of common dev runtimes and servers.
    static let devNames: Set<String> = [
        "node", "nodejs", "bun", "deno", "npm", "npx", "pnpm", "yarn",
        "vite", "next", "next-server", "nuxt", "astro", "esbuild", "webpack", "turbo", "tsx", "ts-node",
        "python", "uvicorn", "gunicorn", "hypercorn", "flask", "django", "jupyter", "jupyter-lab", "jupyter-notebook",
        "ruby", "rails", "puma", "unicorn", "rackup", "jekyll",
        "java", "kotlin", "gradle", "mvn",
        "go", "air", "hugo",
        "php", "php-fpm", "artisan",
        "dotnet", "cargo", "trunk",
        "beam.smp", "elixir", "mix", "iex", "erl",
        "swift", "http-server", "live-server", "caddy",
    ]

    /// Prefixes for versioned binaries like `python3.12`, `ruby3.3`, `node20`.
    static let devPrefixes: [String] = ["python", "ruby", "node", "php", "java", "openjdk"]

    /// Substrings that identify container / VM backends.
    static let containerMarkers: [String] = [
        "com.docker", "docker", "vpnkit", "orbstack", "colima", "limactl", "podman", "rancher",
    ]
}
