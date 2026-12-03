# Third-party notices

## Homebrew install script (BSD 2-Clause)

The Apple tools step of the setup script (`Requirements.installScript`, shown in [docs/install.md](docs/install.md#what-the-install-script-does)) follows the
`softwareupdate` route of Homebrew's `install.sh` (<https://github.com/Homebrew/install>): a placeholder file, `softwareupdate -l` to find the
"Command Line Tools" label, `sudo softwareupdate -i <label>`, `xcode-select --switch`. The label lookup pipeline is taken from it.

BSD 2-Clause License

Copyright (c) 2009-present, Homebrew contributors
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

## firefoxpwa start-up files (MPL-2.0)

The passkey engine (`PasskeyEngine.swift`) puts two small files into its copy of Mozilla's Firefox: `_autoconfig.cfg` and `defaults/pref/autoconfig.js`.
They are firefoxpwa 2.20.1's `userchrome/runtime` files, copied unchanged (firefoxpwa, Copyright Filip Štamcar and contributors, Mozilla Public License 2.0,
<https://github.com/filips123/PWAsForFirefox>). The MPL-2.0 text is at <https://www.mozilla.org/MPL/2.0/>.

## firefoxpwa / PWAsForFirefox (MPL-2.0), inside the app

Calendar Desk carries firefoxpwa 2.20.1 (PWAsForFirefox, Copyright Filip Štamcar and contributors, Mozilla Public License 2.0,
<https://github.com/filips123/PWAsForFirefox>): the program in `Calendar Desk.app/Contents/Helpers/firefoxpwa`, its files in
`Contents/Resources/firefoxpwa`, with its `LICENSE` and a `SOURCE.txt` that says where the source is. It is built from that source by
`apps/macos/scripts/build-firefoxpwa.sh`. One file is modified: the patch `apps/macos/scripts/firefoxpwa-patches/macos-shell-loader.patch` makes it write
the starter of the Calendar app file as a shell script instead of compiling it with `swiftc`. The MPL-2.0 text is at
<https://www.mozilla.org/MPL/2.0/>.

## Mozilla Firefox (not included)

Calendar Desk does not contain or redistribute Firefox. Each person downloads it from Mozilla, and it is used under Mozilla's own terms.

## Ideas only (no code copied)

The pseudo-terminal runner (`SetupConsole.swift`) is our own code. Its handling of signals and close-on-exec follows the approach of SwiftTerm's `Pty.swift` (MIT)
and its line handling the approach of Applite's shell reader (MIT); nothing was copied.

## Sparkle (MIT, with the licences of the code inside it)

The updater framework embedded in the app (`Contents/Frameworks/Sparkle.framework`, Sparkle 2.10.1,
<https://github.com/sparkle-project/Sparkle>), used by Check for Updates… and the daily update check. Copyright (c) 2006-2013
Andy Matuschak, (c) 2009-2013 Elgato Systems GmbH, (c) 2011-2014 Kornel Lesiński, (c) 2015-2017 Mayur Pawashe, (c) 2014 C.W.
Betts, (c) 2014 Petroules Corporation, (c) 2014 Big Nerd Ranch, and the authors of the code it includes. Its complete LICENSE
file (the MIT License and the notices of the code inside Sparkle) ships unchanged in the app as
`Contents/Resources/Sparkle-LICENSE.txt`, copied from the pinned package by `apps/macos/scripts/build-release.sh`.
