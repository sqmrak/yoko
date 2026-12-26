# updates

`yk_update.mm` reads the latest release from
`https://api.github.com/repos/sqmrak/yoko/releases/latest`. the request
omits credentials, rejects redirects and bypasses the cache. the loader
allows 15 seconds and at most 512 KiB.

## deciding what to show

a successful reply needs HTTP 200, a JSON object, both draft and prerelease
set to false and a usable tag. `yk_release_newer` compares the tag with
`CFBundleShortVersionString`. each side can have a leading `v` and one to
four unsigned numeric components. missing components count as zero.
a suffix after `-` or `+` does not change the comparison.

| installed | tag | result |
| --- | --- | --- |
| `1.0.0-stable` | `v1.0` | equal |
| `1.0.9` | `v1.0.10` | newer |
| `1.0` | `v1..1` | invalid |

an automatic check stays quiet on errors, while another controller is
presented or while an anonymous tab is selected. a manual check can show
a failure or the current version. the card opens the release page in a
tab. the user chooses the package and installs it separately.

## changing the version

keep the plist and the two deb control files together. run `meow test`
for the version check and `tests/test_release.c`. a package filename alone
cannot change the installed version the next check reads.
