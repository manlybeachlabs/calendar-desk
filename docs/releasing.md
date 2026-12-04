# Releasing Calendar Desk

For maintainers. A release is a version bump, a changelog entry, one build script run, a check of the result and a GitHub release with the DMG and its checksum.
Steps that publish anything, sign with a company certificate or talk to Apple are done by the owner on purpose and are marked **owner**.

**Early release.** The first public releases are marked as pre-releases on GitHub (`--prerelease`) and say "early release" in the notes. Live mode is unofficial; every release's notes repeat the disclosure (see [messaging.md](messaging.md#release-notes-020)).

## Order of work

1. Prepare (version, changelog, notes, green checks).
2. Build with `apps/macos/scripts/build-release.sh`. Signing and notarizing happen only if you pass `SIGN_IDENTITY` and `NOTARY_PROFILE` explicitly.
3. Verify (codesign, spctl, checksum, a real open of the DMG).
4. Create the pre-release and upload the DMG and the `.sha256` file.

## 1. Prepare

1. Choose the version (semantic: `0.3.0`). Write it to `VERSION` (one line, no `v`). The README, `docs/install*.md` links must name this version: `scripts/check-repo.sh` fails until they do.
2. Add a section to [CHANGELOG.md](../CHANGELOG.md) with what changed for users.
3. Prepare the release notes (the 0.2.0 text is in [messaging.md](messaging.md#release-notes-020)). They say "early release" and carry the one-line disclosure.
4. Make sure a clean checkout is green:

   ```bash
   (cd apps/macos && swift build -c release)
   apps/macos/Tests/run.sh
   scripts/check-repo.sh
   ```

5. Refresh the screenshots if the UI changed: `apps/macos/scripts/make-screenshots.sh` (demo data only), then look at every image in `docs/images/`.

## 2. Build

```bash
apps/macos/scripts/build-release.sh
```

This makes a universal binary (arm64 and x86_64), `apps/macos/dist/Calendar Desk.app`, `apps/macos/dist/CalendarDesk-<version>.dmg` with an Applications shortcut, and `apps/macos/dist/CalendarDesk-<version>.dmg.sha256`. It prints the path, size, checksum, signature kind and whether the build is notarized.

With no variables set the app is **ad-hoc signed**. That is fine for testing and for an early release, but macOS shows a warning at first open (see [install.md](install.md#first-time-you-open-it-macos-warnings)). The script never picks a signing identity by itself, and there is no default notary profile: you must name both.

### Sign and notarize (owner)

A Developer ID signature, plus Apple's notarization if you run it, removes the first-open warning. Run this on a Mac that holds your certificate and notary credentials, **in a desktop session with the login keychain unlocked** (the signing and notary steps read the keychain and may show a prompt).

One-time setup of the notary credentials on that Mac (a keychain profile; the name is yours to choose):

```bash
xcrun notarytool store-credentials "<profile-name>" --apple-id "<apple-id>" --team-id "<team-id>"
```

Then build with both variables passed explicitly:

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="<profile-name>" \
apps/macos/scripts/build-release.sh
```

- The disk image's window (the arrow, "Drag Calendar Desk to Applications" and the icon positions) is laid out through Finder with AppleScript. The first time, macOS asks whether Terminal may control Finder: allow it, or the image keeps the plain default look (the build prints a warning and goes on). The layout was checked on a clean Mac virtual machine.
- `SIGN_IDENTITY` set: signs the app (hardened runtime, `--options runtime`) and the disk image with that identity. Not set: ad-hoc.
- `NOTARY_PROFILE` set (and `SIGN_IDENTITY` set, and `NO_NOTARIZE` not `1`): submits the DMG to Apple's notary service, waits for the result, and staples the ticket to the DMG and the app. If the profile is not found, the script says so and does not notarize. Set `NO_NOTARIZE=1` to sign without notarizing.
- The checksum file is written after stapling, so it matches the final DMG.

Only say "notarized" in the release notes when the build summary says `yes` and the check below passes.

## 3. Verify

```bash
lipo -archs "apps/macos/dist/Calendar Desk.app/Contents/MacOS/CalendarDesk"       # arm64 x86_64
codesign --verify --deep --strict --verbose=2 "apps/macos/dist/Calendar Desk.app"
hdiutil verify apps/macos/dist/CalendarDesk-<version>.dmg
(cd dist && shasum -a 256 -c CalendarDesk-<version>.dmg.sha256)   # CalendarDesk-<version>.dmg: OK
```

For a Developer ID build also:

```bash
spctl -a -t exec -vv "apps/macos/dist/Calendar Desk.app"            # should say: accepted
xcrun stapler validate apps/macos/dist/CalendarDesk-<version>.dmg
```

For a notarized build `spctl` should show `source=Notarized Developer ID`. For an ad-hoc build `spctl` rejects the app; that is expected, and the notes must say the build is not notarized.

Then open the DMG once like a user: drag Calendar Desk to Applications (on a Mac or VM that is not your daily one), open it, and check that the welcome window appears.

## 4. Publish the pre-release (owner)

Do this only when you are ready for the world to see it. These commands create things on GitHub.

```bash
git tag -a v<version> -m "Calendar Desk <version>"
git push origin main --tags

gh release create v<version> \
  apps/macos/dist/CalendarDesk-<version>.dmg apps/macos/dist/CalendarDesk-<version>.dmg.sha256 \
  --repo manlybeachlabs/calendar-desk \
  --title "Calendar Desk <version> (early release)" \
  --notes-file <path-to-release-notes.md> \
  --prerelease
```

Once a release is solid, drop `--prerelease` (or run `gh release edit v<version> --prerelease=false --latest`). The README's Download button (and the first step of docs/install.md) downloads the disk image of one version directly, `releases/download/v<version>/CalendarDesk-<version>.dmg`, because GitHub's `releases/latest` address ignores pre-releases. **Those links change with each version:** update them (the Mac disk image; from 0.3.1 the Windows .msi for x64 and ARM64 and the Linux .deb, .rpm and .tar.gz for x86_64 and aarch64) in README.md and the install pages together with VERSION, and turn every "(coming in <version>)" mark of that version into its link; `scripts/check-repo.sh` (through `scripts/check-download-link.sh`, `CHECK_DOWNLOAD_ALSO=auto`) fails while a link names another version, a file of the version is not linked, or such a mark is left. The files themselves are built by the ops repo's `release/build-all.sh`.

After publishing:

1. Open the release page and download the DMG once as a user would. Open it, drag to Applications, open the app.
2. Check that `shasum -a 256` of the downloaded file matches the attached `.sha256`.
3. Post the announcement drafts from [messaging.md](messaging.md) if you want to (they are drafts; nothing posts itself).

First-time repository setup (description, topics, social preview, issue templates): [repo-settings.md](repo-settings.md).

## What the CI does

`.github/workflows/ci.yml` builds, runs `apps/macos/Tests/run.sh` and `scripts/check-repo.sh` on every push and pull request. It does not sign, notarize or publish.
