# packages

the app identifier is `com.sqmrak.yoko`. the deb identifiers are
`com.sqmrak.yoko.armv7` and `com.sqmrak.yoko`. the version in
`app/Info.plist` and both control files travels into the package names.

## deb

the archive carries `var/jb/Applications/Yoko.app`. the install scripts
check architecture and firmware before unpacking. on a rootful system
`postinst` moves the bundle to `/Applications/Yoko.app` and marks the moved
copy for removal. it refreshes the icon cache in the background. on a
rootless system the bundle stays under `/var/jb`.

arm64 has a separate deb stage with `app/entitlements-deb.plist`. check
the rights on the executable from the package you intend to use.

## ipa

the executable lives at `Payload/Yoko.app/Yoko`. the per-slice targets
package a signed bundle. for a universal build `tools/engine/installer.py`
takes the arm64 resources and armv7 plist. it compares the pak, ICU data
and any external V8 snapshot before joining the executables. different
engine data stops the build.

the universal and Filza targets use both slices. TrollStore uses arm64.
both request the browser entitlement and the app keychain group.
Filza sets `YKInterpreterBuild`. TrollStore requests `dynamic-codesigning`
and extended virtual addressing. JIT still requires a successful probe.
the installer signs after joining and reads the entitlements back for each slice.

## inspect a build

```bash
version=$(awk '/^Version:/ {print $2}' packaging/DEBIAN/control.armv7)
base="build/packages/Yoko-v$version-armv7"
dpkg-deb --info "$base.deb"
dpkg-deb --contents "$base.deb"
unzip -tq "$base.ipa"
unzip -l "$base.ipa" | grep 'Payload/Yoko.app/Yoko$'
(cd build/packages && sha256sum Yoko-v*.deb Yoko-v*.ipa)
```

on an extracted executable check `lipo -info`, `otool -L`, `otool -l`
and `ldid -e`. read each slice separately. the minimum is 5.0 on armv7
and 7.0 on arm64. check executable permissions, strings, the launch images,
ICU and the pak in the archive. see [build](build.md) for tool overrides.
