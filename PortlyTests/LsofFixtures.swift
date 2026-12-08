/// Fixture strings of `lsof -F` output.
///
/// `realListening` is verbatim output of `lsof -nP -iTCP -sTCP:LISTEN -F pcuLn`
/// captured on macOS 27 (ControlCenter listens on 5000/7000 over IPv4 and IPv6,
/// which appear as two `*:port` file sets). The others are shaped exactly like
/// real output for cases that weren't running on the capture machine.
enum LsofFixtures {
    static let realListening = """
    p646
    cControlCenter
    u501
    Ltim
    f9
    n*:7000
    f10
    n*:7000
    f11
    n*:5000
    f12
    n*:5000
    p683
    crapportd
    u501
    Ltim
    f11
    n*:50117
    f12
    n*:50117
    p57107
    cStudioMCP
    u501
    Ltim
    f13
    n127.0.0.1:13469

    """

    /// Node dev server on IPv4 + IPv6 loopback, Postgres on both stacks, Redis IPv6-only.
    static let ipv6Mixed = """
    p4242
    cnode
    u501
    Ltim
    f23
    n127.0.0.1:5173
    f24
    n[::1]:5173
    p311
    cpostgres
    u501
    Ltim
    f7
    n127.0.0.1:5432
    f8
    n[::1]:5432
    p900
    credis-server
    u501
    Ltim
    f6
    n[::1]:6379
    p77
    cmDNSResponder
    u65
    L_mdnsresponder
    f40
    n[fe80::1%lo0]:631

    """

    /// One process listening on several ports (a Next.js dev server with HMR + inspector).
    static let multiplePortsPerPID = """
    p5001
    cnext-server (v15.1.0)
    u501
    Ltim
    f20
    n*:3000
    f21
    n127.0.0.1:9229
    f22
    n*:3001
    f23
    n[::]:3000

    """

    /// Command names with spaces (full names via `+c 0`) and lsof's `\\x` escapes.
    static let oddNames = """
    p1201
    cGoogle Chrome Helper
    u501
    Ltim
    f31
    n127.0.0.1:9222
    p1300
    cOrbStack Helper
    u501
    Ltim
    f12
    n*:8000
    p1400
    cmy\\x20weird\\x09app
    u501
    Ltim
    f5
    n*:4000

    """

    /// Root process: lsof can't resolve the login of some uids, so `L` may be missing.
    static let rootAndMissingLogin = """
    p1
    claunchd
    u0
    Lroot
    f50
    n*:22
    p2222
    csomething
    u502
    f3
    n*:2222

    """

    /// Output of `lsof -a -p <pid> -d cwd -Fn`.
    static let cwd = """
    p62965
    fcwd
    n/Users/tim/Developer/blankfold/portly

    """

    static let cwdWithSpaces = """
    p88
    fcwd
    n/Users/tim/Projects/My Cool App

    """
}
