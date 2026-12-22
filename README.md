# Redmi AX6000 ImmortalWrt builder

Builds [hanwckf/immortalwrt-mt798x](https://github.com/hanwckf/immortalwrt-mt798x)
(ImmortalWrt 21.02 with MediaTek's proprietary `mt_wifi` driver) for one Redmi AX6000
running hanwckf's bl-mt798x U-Boot, with the router's own package set baked in.

It exists because of [SAEnguine](https://subjective.work/blog/saenguine/en.html): the
`mt_wifi` driver lets anyone in range join a WPA2 or WPA3 network without the password,
and its key generators are predictable. Upstream fixed the worst of it in
[07a9d29](https://github.com/hanwckf/immortalwrt-mt798x/commit/07a9d298f2bba66b1e274bf4b8b1949d920ad8d1);
the build refuses any upstream commit older than that.

Run it from the Actions tab (`Build firmware` → `Run workflow`). A daily schedule also
builds whenever upstream has a commit that has no release here yet. Each build is
published as a GitHub release and as a workflow artifact.

Every run, including the daily ones that skip the build, rewrites the line below and
commits it. That commit is what keeps GitHub from disabling the daily schedule after 60
days without activity.

<!-- last-run -->
Last run: build skipped, upstream ec1e64bfe4f24198553f53689239d03f9d701ec0, [run #13](https://github.com/seiry/ax6000-immortalwrt-builder/actions/runs/50955528333) (schedule) at 2026-12-22 02:36 UTC
<!-- /last-run -->

## Which profile

The build targets `xiaomi_redmi-router-ax6000`, the U-Boot layout: one 110 MiB `ubi`
partition at `0x600000`. That is what the router runs (`/proc/mtd` shows `ubi` at
`0x6e00000` bytes). The `-stock` profile keeps Xiaomi's layout, `ubi` at `0x2400000`, and
is not built here. `fw_printenv` still prints Xiaomi's `bootcmd=bootxq` because
`/etc/fw_env.config` reads the old `Nvram` partition, which hanwckf's U-Boot ignores.

## What the build checks

| Gate | Where |
| --- | --- |
| Upstream contains 07a9d29 | `Fetch upstream source` |
| Only the AX6000 device is selected, driver 7.6.7.3, `kmod-mt_wifi`, `mtwifi-cfg`, WARP and HNAT survive `make defconfig` | `scripts/make-config.sh` |
| The sysupgrade image carries `sysupgrade-xiaomi_redmi-router-ax6000/`, so no `-F` is needed | `scripts/verify-image.sh` |
| Every package in `config/packages.txt` is in the image's opkg status | `scripts/verify-image.sh` |
| `mt_wifi.ko` in the image calls `get_random_bytes` and has the EAPOL KeyAck check, both from upstream's `022-fix-saenguine.patch` | `scripts/verify-image.sh` |

Run against the router's current image (r0-ba55419), `verify-image.sh` passes the board
check and fails the package check (`bash` was installed later with opkg) and both
`mt_wifi.ko` checks.

## Toolchain cache

Host tools and the cross toolchain take about half of a full build (26 of 52 minutes on
the first run). They are cached as `staging_dir/host` and `staging_dir/toolchain-*` under a
key made of the git trees of upstream's `tools/`, `toolchain/` and `include/`, the mediatek
target Makefile, the toolchain options in `.config` and the runner image. Only an exact key
is restored. On a hit, the build drops the tools and toolchain prerequisites from the
top-level `Makefile` so they are not rebuilt, and fails if upstream's `Makefile` no longer
matches that edit. On a miss, the toolchain is built and saved before the packages, so a
later failure does not lose it.

Caches made on a branch are only visible to that branch and to nothing else; `main`
builds its own on its first run. GitHub evicts a cache after 7 days without use, so a quiet
week means one slow build.

Set `release` to false in `Run workflow` to test a change without publishing a release.

## Layout

| Path | What it is |
| --- | --- |
| `config/packages.txt` | Packages the router runs today; each becomes `CONFIG_PACKAGE_<name>=y` and is checked in the image. |
| `scripts/make-config.sh` | Builds `.config` from upstream's `defconfig/mt7986-ax6000.config`. |
| `scripts/verify-image.sh` | The image gates above. |

To regenerate the package list from the router:

```sh
ssh root@192.168.9.2 'opkg list-installed' | cut -d' ' -f1 | sort
```

## Flashing

Download `*-xiaomi_redmi-router-ax6000-squashfs-sysupgrade.bin` from the release, check
it against `sha256sums`, and copy it over:

```sh
scp -O immortalwrt-mediatek-mt7986-xiaomi_redmi-router-ax6000-squashfs-sysupgrade.bin root@192.168.9.2:/tmp/
```

On the router:

```sh
sysupgrade --create-backup /tmp/backup-$(date +%F).tar.gz   # copy this off the box
sysupgrade -T /tmp/immortalwrt-*-sysupgrade.bin
sysupgrade /tmp/immortalwrt-*-sysupgrade.bin
```

The dry run must pass without `-F`. Settings are kept. If the router does not come back,
hold RESET while powering on for 15 s to reach hanwckf's failsafe web UI at
`192.168.31.1` (set the PC to `192.168.31.100`) and upload the same sysupgrade or the
factory image.

## Verifying a download

Releases are immutable: once published, a release's tag and files can no longer be changed or
deleted ([immutable releases](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases),
on for releases published from 2026-12-17). Every file a run publishes is also signed with this
workflow's identity through
[artifact attestations](https://docs.github.com/en/actions/concepts/security/artifact-attestations)
(Sigstore, public transparency log), so a download can be traced to the run that built it:

```sh
gh attestation verify <file> -R seiry/ax6000-immortalwrt-builder          # built by this repo's workflow
gh release verify <tag> -R seiry/ax6000-immortalwrt-builder               # the release is immutable and attested
gh release verify-asset <tag> <file> -R seiry/ax6000-immortalwrt-builder  # the file belongs to that release
```
