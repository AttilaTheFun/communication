import ArgumentParser
import Foundation

/// The C library's headers and startup files a Linux variant is compiled and
/// linked against: Ubuntu 24.04's (glibc 2.39), by SHA-256, unpacked in a
/// folder rather than taken from the computer. So any Linux computer, x64 or
/// arm64, gives both variants byte for byte, whatever Ubuntu it runs: a newer
/// glibc's headers change the shim's object, and so the bundle's checksum.
enum LinuxSysroot {
    /// Ubuntu's archive as it was that day: its packages never change or go.
    static let archive = "https://snapshot.ubuntu.com/ubuntu/20261215T000000Z/"

    struct Package {
        var path: String
        var sha256: String
    }

    /// libc6-dev, libc6, linux-libc-dev, and libgcc's two: clang asks which
    /// libgcc is there to decide how arm64's atomics are compiled.
    static func packages(_ platform: Platform) -> [Package] {
        switch platform {
        case .linuxX64: [
            Package(path: "pool/main/g/glibc/libc6-dev_2.39-0ubuntu8.13_amd64.deb",
                    sha256: "130349d4f3ac508d349fcd822aa7b27516c27d21996e6fd1c448bc36741c2a49"),
            Package(path: "pool/main/g/glibc/libc6_2.39-0ubuntu8.13_amd64.deb",
                    sha256: "e6fe66bfd5bbb40043020611458689937464965f928832128bb952deb6c4e37f"),
            Package(path: "pool/main/l/linux/linux-libc-dev_6.8.0-155.155_amd64.deb",
                    sha256: "e262d0bc15e79084d4d2b4f56bb208716f2cc4d4361309d9a6ea7d6a01f00a40"),
            Package(path: "pool/main/g/gcc-13/libgcc-13-dev_13.3.0-6ubuntu2~24.04.1_amd64.deb",
                    sha256: "cd689db2691edaa10f37329307292796bb599e722e0505c79e14caaa1fe9a93a"),
            Package(path: "pool/main/g/gcc-14/libgcc-s1_14.2.0-4ubuntu2~24.04.1_amd64.deb",
                    sha256: "aa7fadbe33b78bcf99885318040601c550c208929565b179891d9a3cc2aa68cd"),
        ]
        case .linuxArm64: [
            Package(path: "pool/main/g/glibc/libc6-dev_2.39-0ubuntu8.13_arm64.deb",
                    sha256: "36fa41ee151b706365f87075c58a531d80dded104d453d1c4d1d759a2ccbf667"),
            Package(path: "pool/main/g/glibc/libc6_2.39-0ubuntu8.13_arm64.deb",
                    sha256: "c8440b6380f1a4a541cab5f7b9beac779f8d60a783aa2f93e54e217da6d6f1b8"),
            Package(path: "pool/main/l/linux/linux-libc-dev_6.8.0-155.155_arm64.deb",
                    sha256: "4fa314d1a031cdb27b3a14d437cc777bd40a3a037aac79d99196cedd7ffe0b77"),
            Package(path: "pool/main/g/gcc-13/libgcc-13-dev_13.3.0-6ubuntu2~24.04.1_arm64.deb",
                    sha256: "609a9410d9a1f25a1cb7847de92ee9f438336a0a3a82d282c3686f52ddd61526"),
            Package(path: "pool/main/g/gcc-14/libgcc-s1_14.2.0-4ubuntu2~24.04.1_arm64.deb",
                    sha256: "5b191f79ad985a9a653dbba45214619f729f9178a9bdf92f7c68db06c50d070b"),
        ]
        case .androidArm64, .androidX64: []
        }
    }

    /// The platform's sysroot under `work`, made anew from its packages (the
    /// downloads are kept, and checked every time).
    static func make(_ platform: Platform, work: URL) throws -> URL {
        let fm = FileManager.default
        let downloads = work.appendingPathComponent("packages")
        let root = work.appendingPathComponent("sysroot-\(platform.rawValue)")
        try? fm.removeItem(at: root)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try fm.createDirectory(at: downloads, withIntermediateDirectories: true)
        for package in packages(platform) {
            let file = downloads.appendingPathComponent((package.path as NSString).lastPathComponent)
            if !fm.fileExists(atPath: file.path) {
                try Shell.run("curl", ["-fsSL", "--retry", "3", "-o", file.path, archive + package.path])
            }
            let actual = try Variant.sha256(file)
            guard actual == package.sha256 else {
                try? fm.removeItem(at: file)
                throw ValidationError("\(file.lastPathComponent) is \(actual), not the pinned \(package.sha256)")
            }
            try Shell.run("dpkg-deb", ["-x", file.path, root.path])
        }
        // Ubuntu's base-files makes these links, where the packages leave them out.
        for name in ["lib", "lib64"] where !fm.fileExists(atPath: root.appendingPathComponent(name).path) {
            try fm.createSymbolicLink(atPath: root.appendingPathComponent(name).path, withDestinationPath: "usr/\(name)")
        }
        return root
    }
}

/// CWebRTC's C loopback (CWebRTC/test/loopback.c) linked over a variant, and
/// run where this computer runs its programs: Linux's of its own processor,
/// and x64's on arm64 under Rosetta. Android's is linked only.
struct Loopback: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Link the C loopback over a variant, and run it.")

    @Option(help: "The platform (\(Platform.allCases.map(\.rawValue).joined(separator: ", "))).")
    var platform: Platform

    @Option(help: "The folder the variants were built in (`variant --out`).")
    var variants: String

    @Option(help: "CWebRTC's sources (the repository's CWebRTC folder).")
    var sources: String = "CWebRTC"

    @Option(help: "The folder `variant --work` kept its downloads in.")
    var work: String = ".build/cwebrtc"

    @Option(help: "The Android NDK (its root), for an Android platform.")
    var ndk: String?

    @Flag(help: "Link it without running it, on a computer that can't.")
    var linkOnly = false

    func run() throws {
        let program = URL(fileURLWithPath: work).appendingPathComponent("loopback-\(platform.rawValue)")
        var arguments = try platform.compilerTarget(work: URL(fileURLWithPath: work), ndk: ndk)
        if platform.isAndroid, let ndk {
            let clang = try Platform.prebuilt(ndk).appendingPathComponent("lib/clang")
            guard let version = try FileManager.default.contentsOfDirectory(atPath: clang.path).sorted().first else {
                throw ValidationError("no clang in \(clang.path)")
            }
            arguments += ["-resource-dir", clang.appendingPathComponent(version).path]
        }
        arguments += [
            "-fuse-ld=lld", "-O1", "-I\(sources)/include", "\(sources)/test/loopback.c", "-o", program.path,
            "-L\(variants)/\(platform.rawValue)", "-lcwebrtc", "-lm", "-ldl",
        ]
        arguments += platform.isAndroid ? ["-llog", "-lc++_shared"] : ["-lpthread"]
        try Shell.run("clang", arguments)
        guard !platform.isAndroid, !linkOnly else {
            print("cwebrtc-bundle: \(platform.rawValue)'s loopback links (not run)")
            return
        }
        try Shell.run("timeout", ["120", program.path])
        print("cwebrtc-bundle: \(platform.rawValue)'s loopback passed")
    }
}
