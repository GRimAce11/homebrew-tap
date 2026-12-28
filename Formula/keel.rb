class Keel < Formula
  desc "Understand iOS and Android codebases from the terminal"
  homepage "https://github.com/GRimAce11/Keel"
  version "1.10.1"
  license "MIT"
  head "https://github.com/GRimAce11/Keel.git", branch: "main"

  bottle do
    root_url "https://github.com/GRimAce11/homebrew-tap/releases/download/bottle-1.10.1"
    sha256 cellar: :any_skip_relocation, arm64_tahoe:   "7f9e6fb5e8bec587dbe7a41e673b7397c12cca7e018da602cfe39d4b6ca04a33"
    sha256 cellar: :any_skip_relocation, arm64_sequoia: "1ae2f9c35a3664317959fcf7cb1ba10f24fef921ef483e83efde20efd6c8e015"
  end

  # macOS builds from source (or pours a bottle); Linux installs the release
  # binary, which reads Android projects only. On a new release, all three
  # digests change (the source tarball here and the two in on_linux),
  # and so does `version`.
  on_macos do
    url "https://github.com/GRimAce11/Keel/archive/refs/tags/v1.10.1.tar.gz"
    sha256 "88475a12af5219db4107ec99cfcaaa66ae8e6ff52c8a0946634c906826290677"

    # Swift 6.0 tools, which ship with Xcode 16.0. This said Xcode 16.3 and
    # :ventura for several releases, which promised an install that could not
    # work — 16.3 cannot be installed before macOS 15, so a Sonoma user got a
    # compile error rather than a binary. v1.2.1 lowered the tools version, and
    # this is the first formula that can honestly reach back to Sonoma.
    #
    # Keel runs on Ventura; it is the build that cannot happen there.
    depends_on xcode: ["16.0", :build]
    depends_on macos: :sonoma
  end

  on_linux do
    # The release attaches a statically linked binary per architecture
    # (glibc 2.35+), built and smoke-tested by Keel's release workflow.
    on_intel do
      url "https://github.com/GRimAce11/Keel/releases/download/v1.10.1/keel-linux-x86_64.tar.gz"
      sha256 "886940abfe95cf981107937873c74ebca563878724aa617d904858f680752cd5"
    end
    on_arm do
      url "https://github.com/GRimAce11/Keel/releases/download/v1.10.1/keel-linux-aarch64.tar.gz"
      sha256 "b2e2d86a52a09af1a8f86d33fead1f95df3680c3db54383025f32a80e04442cb"
    end
  end

  def install
    if OS.linux?
      # The tarball holds the binary and its resource folder side by side; an
      # exec script keeps them together, for the reason given below.
      libexec.install "keel", "Keel_KeelKit.resources"
      bin.write_exec_script libexec/"keel"
      return
    end

    # --disable-sandbox: SwiftPM resolves swift-argument-parser and swift-syntax
    # over the network, which Homebrew's build sandbox blocks.
    system "swift", "build", "--disable-sandbox", "-c", "release"

    # Keel's templates ship inside a SwiftPM resource bundle, and Bundle.module
    # looks for it beside the executable. Installing the binary alone leaves
    # `keel new` dying at run time on a bundle that was never copied.
    #
    # They go in libexec together, reached through an exec script rather than a
    # symlink: Bundle.main resolves to the directory of the path that was
    # invoked, so a symlink in bin sends Keel looking for the bundle in bin,
    # where it is not. An exec script runs the real path instead.
    libexec.install ".build/release/keel"
    libexec.install ".build/release/Keel_KeelKit.bundle"
    bin.write_exec_script libexec/"keel"
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/keel --version")

    if OS.linux?
      # Linux reads Android: prove it reads one, not only that it starts.
      (testpath/"shop/settings.gradle.kts").write "rootProject.name = \"Shop\"\ninclude(\":app\")\n"
      (testpath/"shop/app/build.gradle.kts").write "plugins { id(\"com.android.application\") }\n"
      (testpath/"shop/app/src/main/java/com/acme/shop/CartViewModel.kt").write <<~KOTLIN
        package com.acme.shop
        class CartViewModel(val repository: CartRepository) : ViewModel()
        interface CartRepository
      KOTLIN
      assert_match "CartViewModel", shell_output("#{bin}/keel where CartViewModel --path #{testpath}/shop")
      return
    end

    # Generation is what is worth proving: a binary that runs but writes a
    # broken project would sail past a version check.
    system bin/"keel", "new", "BrewProbe", "--yes", "--minimal"
    assert_predicate testpath/"BrewProbe/BrewProbe.xcodeproj/project.pbxproj", :exist?

    # And that it can read back what it wrote.
    assert_match "BrewProbe", shell_output("#{bin}/keel inspect BrewProbe")
  end
end
