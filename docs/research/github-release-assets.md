# GitHub release assets: research

What a GitHub release of Pomodoro uploads, given no paid Apple Developer account. Gathered 2026-12-02.

Tags: **[unverified]** means no primary source confirmed it. **[test]** means you must confirm it on a Mac or a runner.

## TL;DR

- **Ship one zip, a checksums file and an attestation.** The zip holds the signed `Pomodoro.app`, `pomodorod`, `pomo`, the launchd plists and the install scripts, laid out like `build/`. A pkg or dmg adds nothing without a Developer ID, and neither can run the wizard's permission steps.
- **Gatekeeper will block the download once, whatever the format.** Only Developer ID plus notarization passes cleanly ([Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)). Since macOS Sequoia, Control-click Open no longer overrides it. Users go to System Settings → Privacy & Security → Open Anyway ([Apple](https://developer.apple.com/news/?id=saqachfa), [Apple Support](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac)).
- **Sign every release with one dedicated self-signed certificate, kept in CI secrets.** The Device Control grant follows the designated requirement (DR) ([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)). A self-signed build's DR pins the leaf certificate hash, so the grant survives upgrades only while the same certificate signs. Ad-hoc signing ties the DR to one build, so every update drops the grant.
- **Provenance comes from GitHub, not the signature.** Anyone can make a certificate called "Pomodoro Local Signing". Publish `SHA256SUMS`, add an `actions/attest` build provenance attestation, and turn on immutable releases so `gh attestation verify` and `gh release verify-asset` work ([GitHub](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/use-artifact-attestations), [GitHub](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases)).
- **Skip Homebrew for now.** Official homebrew/cask disables casks that fail Gatekeeper from September 2026 ([Homebrew 5.0.0](https://brew.sh/2025/11/12/homebrew-5.0.0/), [6.0.0](https://brew.sh/2026/06/11/homebrew-6.0.0/)). A personal tap works but needs `brew trust`, and a cask or formula cannot run the root install and the TCC wizard any better than the zip.

## 1. Archive format: zip vs dmg vs pkg

What has to happen at install, from [`scripts/install.sh`](../../scripts/install.sh) and [`scripts/install-wizard.sh`](../../scripts/install-wizard.sh):

- Root copies the daemon to `/Library/PrivilegedHelperTools`, `pomo` to `/usr/local/bin` and the app to `/Applications`, all owned by root.
- Root writes two launchd plists and runs `launchctl bootstrap` for the system daemon and the user's GUI agent.
- It refuses during a break.
- As the user, the wizard checks the Device Control grant by launching the app, opens System Settings and waits. Then it asks the user to run Check lock and allow Calendar.

| Format | Fits this app? | Without a Developer ID |
|---|---|---|
| **zip** (`ditto -c -k --keepParent`) | Yes. Unzip, then run the same `install-wizard.sh`. It keeps the one install path the repo already tests. | Gatekeeper treats the app as from an unidentified developer. Apple's own notarization flow uses `ditto` zips, which keep code signatures intact ([Apple](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)). |
| **dmg** | No gain. Drag-to-Applications cannot install a root daemon or launchd jobs, so the user still runs a script from the image. | Same Gatekeeper prompt. You can notarize a dmg, but that needs Developer ID ([Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)). |
| **pkg** (`pkgbuild` / `productbuild`) | Partly. A `postinstall` script runs as root and can do `install.sh`'s work. It cannot run the interactive TCC and Check lock steps, so the wizard stays a separate step. | Gatekeeper checks "installer packages" for a Developer ID certificate ([Apple](https://developer.apple.com/developer-id/)). Signing pkgs takes a Developer ID **Installer** certificate, a different type from Developer ID Application ([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements), the OID note). Only the Account Holder of a paid program team can make one ([Apple](https://developer.apple.com/developer-id/)). An unsigned or self-signed pkg gets the same unidentified-developer block **[unverified]**. Homebrew's official casks reject pkgs that need certificate checks turned off ([Acceptable Casks](https://docs.brew.sh/Acceptable-Casks)). |

**Verdict:** zip. A pkg is worth revisiting only with a paid account, and even then the wizard stays.

## 2. Gatekeeper and quarantine without notarization

### Rules

- Gatekeeper checks software "obtained from outside the App Store" and asks the user before it first opens downloaded software. By default it expects software "signed by a registered developer and notarized by Apple" ([Platform Security](https://support.apple.com/guide/security/gatekeeper-and-runtime-protection-sec5599b66df/web)).
- Notarization requires a Developer ID certificate. Ad-hoc, Apple Development and local certificates are not accepted ([Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)). So no signing choice open to this repo passes Gatekeeper silently.
- macOS Sequoia: "users will no longer be able to Control-click to override [Gatekeeper] when opening software that is not signed correctly or notarized. They'll need to visit System Settings > Privacy & Security" ([Apple Developer news](https://developer.apple.com/news/?id=saqachfa)).
- The override today: System Settings → Privacy & Security → Security → **Open Anyway**, then the login password. "This button is available for about an hour after you try to open the app" ([Apple Support](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac)). The app is then "saved as an exception to your security settings" ([Apple Support](https://support.apple.com/en-us/102445)).
- Gatekeeper runs on files that carry the quarantine attribute. Homebrew states it "applies macOS quarantine attributes to Cask downloads so Gatekeeper performs these checks" ([Homebrew](https://docs.brew.sh/Homebrew-Security-and-Supply-Chain)). Apple has an app-level opt-in key, `LSFileQuarantineEnabled`, for apps that quarantine the files they create ([Apple](https://developer.apple.com/documentation/bundleresources/information-property-list/lsfilequarantineenabled)).

### What a downloader goes through

1. They download the zip in Safari or Chrome. The browser sets `com.apple.quarantine` on it, and Archive Utility carries it onto the extracted files **[unverified]**.
2. `install.sh` copies with `ditto` and `install`, which keep extended attributes, so `/Applications/Pomodoro.app` stays quarantined **[test]**.
3. launchd starts the app, or the wizard runs `open -a`. Gatekeeper blocks it with "Apple could not verify…". The user opens Privacy & Security, clicks Open Anyway and types the password. The quarantined `pomodorod` and `pomo` binaries may each need the same approval **[test]**.
4. Downloads made with `curl` or `gh release download` do not get the quarantine attribute, so none of this happens **[unverified]**: neither tool is a quarantine-aware app.

### `xattr -d com.apple.quarantine`

- `xattr -dr com.apple.quarantine <path>` removes the attribute, so Gatekeeper never assesses the file. Homebrew deprecated its own `--no-quarantine` flag because it "does not wish to easily provide circumvention to macOS security features" ([Homebrew 5.0.0](https://brew.sh/2025/11/12/homebrew-5.0.0/)).
- For this repo, stripping quarantine is acceptable only **after** the installer checks the zip against `SHA256SUMS` or the attestation. Do it inside `install.sh`, which already runs as root, so the user never meets the Open Anyway dialog for a release build. Say so plainly in the README.

## 3. TCC grants and the designated requirement

### How macOS recognises "the same app"

- TCC records the app's DR when the user grants a privacy permission. Later, "each time your app tries to access [it], macOS checks that this version of the app satisfies the original DR" ([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)).
- "Unsigned code has no DR. Ad hoc signed code … has a DR but it's tied to that specific version of the code. In both cases macOS cannot reliably track the identity of the code" ([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)). This is the "tap is off" failure the README's Signing identity section describes.
- `codesign` writes a default DR from the signing identity ([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)). For the local self-signed certificate it pins the leaf certificate hash. Here is the current `build/` output:

  ```text
  $ codesign -d -r- build/Pomodoro.app
  designated => identifier "local.pomodoro.app" and certificate leaf = H"f4fc63c4…"
  ```

- An Apple Development (Personal Team) DR pins the certificate's Common Name, `"Apple Development: …"`, under Apple's anchor ([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)). That name is the maintainer's, so it suits only the maintainer's own Macs.

### What follows for prebuilt releases

| Case | Result |
|---|---|
| A user installs release A, grants access, then upgrades to release B, signed with the **same** certificate | B satisfies A's DR, so the grant carries over. |
| A user installs a release, then runs `just install` with **their own** certificate | The new leaf hash fails the stored DR, so the tap is off. The wizard's "remove with −, add with +" step fixes it. |
| The release certificate is **replaced** (lost key, expiry, rotation) | Every user must re-grant on the next upgrade. Keep an offline backup of the `.p12`. |
| **Ad-hoc** release builds (`codesign -s -`) | Every release drops the grant. Do not ship them. |
| Free Personal Team identity in CI | Ties the DR to the maintainer's Apple ID name and needs that Apple ID's certificate in CI. A self-signed certificate is simpler and reveals nothing **[unverified]**: Apple Development certificates are meant for development devices. |

Workable plan: create one new self-signed certificate only for releases, for example `Pomodoro Release Signing`, with a long validity. Keep it apart from "Pomodoro Local Signing" so a leaked CI secret cannot impersonate the maintainer's local builds. Publish its leaf SHA-1 in the README so users can compare `codesign -d -r-` output.

- **[test]** Does the kernel or TCC reject a self-signed leaf whose certificate has expired? No Apple doc covers this. The Justfile signs with `--timestamp=none`, so there is no secure timestamp to fall back on.
- **[test]** On this Mac, `security find-identity -v -p codesigning` lists 0 *valid* identities. A self-signed root is not trusted by default. Check that `codesign --sign "<name>"` still finds the identity on a fresh runner, or add trust with `security add-trusted-cert`.

## 4. Checksums and provenance

| Tool | What it proves | How |
|---|---|---|
| **`SHA256SUMS`** asset | The download matches what was uploaded. It proves nothing about who built it. | `shasum -a 256 Pomodoro-*.zip > SHA256SUMS`. Users run `shasum -a 256 -c SHA256SUMS`. GitHub also exposes a `digest` (`sha256:…`) on every release asset in the REST API (seen on `gh api repos/cli/cli/releases/latest`). |
| **Artifact attestation** (`actions/attest@v4`) | The file came from this repo's workflow at a given commit, signed through Sigstore. | Free on public repos on every plan ([attest-build-provenance README](https://github.com/actions/attest-build-provenance)). `actions/attest-build-provenance` v4 is now "simply a wrapper on top of `actions/attest`", and it points new setups to `actions/attest` ([README](https://github.com/actions/attest-build-provenance)). It needs `id-token: write`, `attestations: write` and `artifact-metadata: write`. It takes `subject-path` (globs allowed) or `subject-checksums` (a `shasum`-format file) ([actions/attest](https://github.com/actions/attest)). |
| **Verify an attestation** | — | `gh attestation verify Pomodoro-v0.2.0-macos-arm64.zip --repo Fullchee/pomodoro`. Add `--signer-workflow Fullchee/pomodoro/.github/workflows/release.yml` to pin the workflow ([gh manual](https://cli.github.com/manual/gh_attestation_verify)). |
| **Immutable releases** | Assets and the tag "cannot be changed after publication". GitHub adds a release attestation automatically ([GitHub](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases)). | `gh release verify v0.2.0`, `gh release verify-asset v0.2.0 ./Pomodoro-….zip`. It cannot verify the auto-generated source archives ([GitHub](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/verifying-the-integrity-of-a-release)). |

Source archives are generated on demand ([GitHub](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases)), so none of the above covers v0.1.1's assets. Provenance starts with the first release built in CI.

## 5. Homebrew

### Official homebrew/cask: not eligible

- Casks "must pass Homebrew's Gatekeeper checks" and "must not require System Integrity Protection or Gatekeeper to be disabled or bypassed" ([Acceptable Casks](https://docs.brew.sh/Acceptable-Casks)).
- "Casks without codesigning are deprecated." Homebrew will "disable all Homebrew/homebrew-cask casks that fail Gatekeeper checks in September 2026" ([5.0.0](https://brew.sh/2025/11/12/homebrew-5.0.0/)). 6.0.0 repeats that they "remain on track to be disabled in September 2026" ([6.0.0](https://brew.sh/2026/06/11/homebrew-6.0.0/)). A self-signed, unnotarized Pomodoro fails Gatekeeper.
- `--no-quarantine` and `--quarantine` were deprecated in 5.0.0 ([5.0.0](https://brew.sh/2025/11/12/homebrew-5.0.0/)). Their removal in 6.0.0 is **[unverified]**: the 6.0.0 post does not mention them.

### Personal tap `Fullchee/homebrew-tap`

- Name the repo with the `homebrew-` prefix. Put casks in `Casks/` and formulae in `Formula/`. Users run `brew install Fullchee/tap/<name>` ([Homebrew](https://docs.brew.sh/How-to-Create-and-Maintain-a-Tap)).
- Since 6.0.0, non-official taps "require explicit trust" (`brew trust`), and Homebrew "stops auto-tapping untrusted taps" ([6.0.0](https://brew.sh/2026/06/11/homebrew-6.0.0/), [Homebrew](https://docs.brew.sh/Homebrew-Security-and-Supply-Chain)).
- **Cask** pointing at the release zip: brew still quarantines the download, so users meet the same Open Anyway step. `installer script:` "should never be used for interactive installations" ([Cask Cookbook](https://docs.brew.sh/Cask-Cookbook)), so it cannot run the wizard. A cask needs `installer manual:` or a caveat telling the user to run the wizard. That is the zip flow with extra steps.
- **Formula that builds from source**: no quarantine, because brew builds locally. Homebrew has Swift build helpers ([Formula Cookbook](https://docs.brew.sh/Formula-Cookbook)). But the build still needs the user's own signing certificate, which is the hard part of `just install` today. A formula also cannot install into `/Applications` or `/Library/LaunchDaemons` without root, `service` blocks only hint at `sudo` (`require_root` "does not enforce it"), and new `post_install` methods are rejected ([Formula Cookbook](https://docs.brew.sh/Formula-Cookbook)). It would only fetch the source and `just`, then tell the user to run the wizard.

**Verdict:** a tap adds a dependency and a trust step without removing any manual step. Revisit it if the project gets a Developer ID.

## 6. Automating on GitHub Actions

### Trigger and runner

- Trigger on `push: tags: ['v*']`. The existing CI already runs on `macos-26` with the newest Xcode selected, so the release job can copy that setup.
- Build with the existing recipe: `just build` (`swift build -c release`, then copy and `codesign`). Building in CI keeps the attestation honest, because the attested zip is the one the workflow built. Ship `arm64` only to start. A universal build (`swift build --arch arm64 --arch x86_64`) is possible **[test]**.

### Importing the release certificate

GitHub's documented flow for macOS signing ([GitHub](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications)). Pomodoro has no provisioning profile, so drop that step:

```sh
echo -n "$BUILD_CERTIFICATE_BASE64" | base64 --decode -o "$RUNNER_TEMP/cert.p12"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$RUNNER_TEMP/signing.keychain-db"
security set-keychain-settings -lut 21600 "$RUNNER_TEMP/signing.keychain-db"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$RUNNER_TEMP/signing.keychain-db"
security import "$RUNNER_TEMP/cert.p12" -P "$P12_PASSWORD" -A -t cert -f pkcs12 -k "$RUNNER_TEMP/signing.keychain-db"
security set-key-partition-list -S apple-tool:,apple: -k "$KEYCHAIN_PASSWORD" "$RUNNER_TEMP/signing.keychain-db"
security list-keychain -d user -s "$RUNNER_TEMP/signing.keychain-db"
```

- Secrets: `BUILD_CERTIFICATE_BASE64`, `P12_PASSWORD`, `KEYCHAIN_PASSWORD`. Hosted runners are destroyed after each job, so no cleanup step is needed ([GitHub](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications)).
- The Justfile hard-codes the identity name per `signing` value. Add a third value (`release` → `Pomodoro Release Signing`) or let `sign_identity` be overridden.

### Uploading

| Tool | Notes |
|---|---|
| `gh release upload <tag> <files>... [--clobber]` | Preinstalled on runners. `--clobber` deletes old assets before uploading, so a failed upload can leave none ([gh manual](https://cli.github.com/manual/gh_release_upload)). With immutable releases, upload to a draft, then publish. |
| `softprops/action-gh-release@v3` | Runs on macOS runners. Takes a `files` glob list, needs `contents: write`, and gates with `if: github.ref_type == 'tag'` ([README](https://github.com/softprops/action-gh-release)). One more third-party action to pin. |

Prefer `gh`: there is nothing extra to pin or trust.

### Sketch

```yaml
on:
  push:
    tags: ['v*']
jobs:
  release:
    runs-on: macos-26
    permissions:
      contents: write        # create the release and upload assets
      id-token: write        # Sigstore certificate for the attestation
      attestations: write
      artifact-metadata: write
    steps:
      - uses: actions/checkout@v5
      # select Xcode as in ci.yml, install just, import the certificate (above)
      - run: just signing=release build
      - run: scripts/package-release.sh "$GITHUB_REF_NAME"   # ditto zip + SHA256SUMS
      - uses: actions/attest@v4
        with:
          subject-checksums: dist/SHA256SUMS
      - run: gh release create "$GITHUB_REF_NAME" --draft --verify-tag dist/*
      - run: gh release edit "$GITHUB_REF_NAME" --draft=false
        env: { GH_TOKEN: ${{ github.token }} }
```

`scripts/package-release.sh` and the `release` signing value do not exist yet. They are the only new code.

## Not confirmed

- Whether Archive Utility always carries quarantine onto extracted files, and whether `curl` and `gh release download` never set it. Apple documents only the `LSFileQuarantineEnabled` opt-in.
- Whether a quarantined, self-signed `pomodorod` started by launchd as root triggers a Gatekeeper prompt, and how that prompt shows up for a daemon.
- Gatekeeper's message for a self-signed or unsigned **pkg** on macOS 27.
- Whether an expired self-signed leaf certificate stops a `--timestamp=none` signature from validating, or breaks TCC's DR check.
- Whether Homebrew 6.0.0 removed `--no-quarantine` outright. Only 5.0.0's deprecation is confirmed.

## Recommendation

Ranked options, recommended first.

1. **Prebuilt zip, CI-signed with a dedicated self-signed certificate, plus `SHA256SUMS` and an attestation.** *Recommended.*
   - **Assets:** `Pomodoro-vX.Y.Z-macos-arm64.zip` (`Pomodoro.app`, `pomodorod`, `pomo`, `launchd/`, `scripts/install.sh`, `scripts/install-wizard.sh`, `scripts/uninstall.sh`) and `SHA256SUMS`. The source archives stay as they are.
   - **Why:** users skip Xcode, `just` and making a certificate, and the TCC grant survives upgrades. The install path is the one already tested.
   - **User steps:** `gh release download` → `gh attestation verify` → unzip → `./scripts/install-wizard.sh`.
2. **Source only, with a better README (status quo).** No secrets in CI and nothing to sign. Every user needs Xcode and their own certificate. Good enough while the maintainer is the only user.
3. **Personal Homebrew tap.** A cask for the zip or a formula for the source. Adds `brew trust` and still needs the wizard. Worth it only with more users.
4. **pkg (self-signed or unsigned).** Runs the root steps in Installer, but gets the same Gatekeeper block, cannot run the TCC wizard and needs a Developer ID Installer certificate to be clean. Do not.

Adoption order for option 1:

1. **Turn on immutable releases** in the repo settings. It is free and stops later tampering with assets ([GitHub](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases)).
2. **Create `Pomodoro Release Signing`**, export it as `.p12` with a backup, and add the three secrets. Add the `release` signing value to the Justfile.
3. **Add `scripts/package-release.sh`** (a `ditto -c -k --keepParent` zip plus `SHA256SUMS`) and a tag-triggered `release.yml`, as sketched in §6.
4. **Add `actions/attest@v4`** with `subject-checksums: dist/SHA256SUMS`.
5. **Teach `install.sh` to install from an unpacked release.** Check `SHA256SUMS`, then clear `com.apple.quarantine` on the copied files. Document the `gh attestation verify` step and the release certificate's leaf hash in the README.
6. **Test on a clean Mac** (or a second user account): the **[test]** items in §2 and §3, then upgrade between two releases and confirm the grant survives.
