Calendar Desk @VERSION@ for Linux (@ARCH@)

For Linux systems without a .deb or .rpm of Calendar Desk (Arch, Manjaro, EndeavourOS, Gentoo, Void and others with glibc).
Needs GTK 4 (4.10 or later), libadwaita (1.4 or later) and ICU from your package manager, for example on Arch:
    sudo pacman -S gtk4 libadwaita icu

Install for you (no root):          ./install.sh
Install for everyone:               sudo ./install.sh --system
Remove (for you):                   ~/.local/lib/calendar-desk/uninstall.sh
Remove (for everyone):              sudo /usr/local/lib/calendar-desk/uninstall.sh

The Calendar window needs Firefox PWA (firefoxpwa). On Arch: sudo pacman -S firefoxpwa.
Elsewhere: https://pwasforfirefox.filips.si/installation/requirements/
More: https://github.com/manlybeachlabs/calendar-desk/blob/main/docs/install-linux.md
