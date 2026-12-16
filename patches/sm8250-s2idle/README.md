# SM8250 s2idle power-collapse patch set

Mainline on SM8250 has only `s2idle` (the firmware does not advertise PSCI
`SYSTEM_SUSPEND`). Suspend means all CPUs enter `cluster-sleep-0`
(`0x4100c244`) and the RPMh sleep set is written, but the SoC cannot reach XO
shutdown or DDR self-refresh while drivers keep prepare/interconnect/LPASS
votes in the sleep set. The stock Xiaomi 4.19 kernel does not have these bugs:
`kona-pm.dtsi` uses `qcom,lpm-levels` (cluster `llcc-off`, psci-mode `0xC24`,
`qcom,notify-rpm`), `CONFIG_QCOM_SMP2P_SLEEPSTATE=y`, and Wi-Fi stays alive
via `CONFIG_CNSS2`/`CONFIG_PCI_MSM` handing the PCIe link to the ADSP. Mainline
has none of that, so the votes below leak.

These patches were taken from `shuuri-labs/pocknix-os` (PRs #161, #181, #210
and `kernel/sm8250/patches/30-sm8250/`) and verified against the exact
postmarketOS fork tarball `linux-sm8250-7.2.0_git20261010` (sha512 matches the
pmaports APKBUILD): all apply cleanly, the kernel builds with the elish CSOT
config with 0 errors (3 pre-existing warnings), and the dtbs build; the set
was rebased to the Arch 7.3.7 kernel, built, booted and tested on the tablet.

| Patch | Blocker removed |
|---|---|
| `1006-tty-serial-qcom-geni-mask-non-console-irq-on-suspend.patch` | non-console GENI UART IRQ (uart6/BT) stays masked across suspend |
| `1097-clk-qcom-camcc-sm8250-keep-the-gdsc-clock-on-without-a-framework-vote.patch` | `cam_cc_gdsc_clk` as `CLK_IS_CRITICAL` kept `bi_tcxo` (XO) prepared forever |
| `1098-drm-msm-dsi-phy-release-the-ahb-clock-prepare-in-runtime-suspend.patch` | DSI PHY `pm_clk` kept `disp_cc_mdss_ahb_clk` prepared, holding XO |
| `1099-soc-qcom-smp2p-reset-inbound-state-only-on-restart.patch` | smp2p reported every inbound bit as new on each notification |
| `1118-arm64-dts-qcom-sm8250-cpu-ddr-votes-active-only.patch` | CPU→DDR interconnect votes (tag 0 = ALWAYS) stayed in the sleep set, blocking DDR self-refresh |
| `1135-cpufreq-qcom-cpufreq-hw-set-suspend-frequency.patch` | clusters stay at their last OPP across suspend; drop to the lowest one |
| `1145-ASoC-qcom-qdsp6-q6afe-fix-clk-vote-response-type-mismatch.patch` | q6afe lost the returned `client_handle`, so every LPASS unvote failed |
| `1146-ASoC-qcom-qdsp6-q6afe-handle-LPASS-core-HW-devote-response.patch` | q6afe unvote now waits for the APR response (no leaked LPASS core votes) |
| `1147-usb-dwc3-qcom-legacy-skip-resume-when-already-runtime-suspended.patch` | system resume re-enabled clocks and the 2.5 GB/s USB DDR vote on an already suspended glue |
| `1016-scsi-ufs-ufs-qcom-enable-only-lane-clocks-in-lane-clock-apis.patch` | `ufs_qcom_enable_lane_clks()` bulk-enabled all 8 UFS host clocks; every suspend/resume leaked 7 `clk_prepare` refs, keeping `bi_tcxo` (XO) prepared forever |
| `1107-ASoC-codecs-lpass-macro-force-runtime-suspend-across-system-sleep.patch` | LPASS macros only had runtime PM ops; their pm_clk votes kept the ADSP out of island through s2idle (AUDIO CXPC violator blocks CX collapse) |
| `1108-soundwire-qcom-force-runtime-suspend-across-system-sleep.patch` | SoundWire controller stayed runtime-active with an open peripheral; force runtime suspend in system sleep for clock-stop buses |
| `1149-PCI-qcom-mask-and-clear-unused-PARF-interrupts-on-SM8250.patch` | stale `PARF_INT_LINK_UP`/`LTR` bits blocked DDR/CXSD/AOSD collapse after Wi-Fi/PCIe teardown |
| `1150-pinctrl-qcom-sm8250-lpass-lpi-force-runtime-suspend-across-sleep.patch` | LPASS LPI pinctrl runtime-active through s2idle kept LPASS clock votes |
| `1200-pwrseq-qcom-wcn-qca6390-assert-bt-enable-for-wlan.patch` | QCA6390 on elish needs `BT_EN` asserted before PCIe link training; without it pci-pwrctrl's WLAN power-on leaves the link down (or powers it off on failure) and Bluetooth init times out |
| `1201-arm64-dts-qcom-elish-add-qca6390-bluetooth-bd-address.patch` | QCA6390 returns a zero/default BD address; without `local-bd-address` the controller stays `HCI_UNCONFIGURED`, BlueZ never exposes `hci0` |

Not included on purpose:
- `1148` (QCE runtime PM): `CONFIG_CRYPTO_DEV_QCE` is not set in the elish
  config, so the driver never probes;
- `1140-1144` (LPASS RX/TX/VA/WSA macros): those nodes are `disabled` in
  `sm8250.dtsi` and elish does not enable them (speakers run on CS35L41 over
  q6afe TDM);
- `1151/1152` (Retroid gamepad LED/MCU PM): unrelated hardware.

To use them in a kernel build, drop them into the patch directory that your
build applies on top of the sm8250 tree. Status on elish (Arch 7.3.7 kernel,
built and booted on the tablet): 1006, 1016, 1097, 1098, 1099, 1135, 1145,
1146, 1147 and 1150 apply; 1149 is already in 7.3.7's `pcie-qcom.c`. 1118 is
carried in the boot DTB (CPU→DDR tags = `QCOM_ICC_TAG_ACTIVE_ONLY` = 3). One
more userspace hook is required for XO collapse: masking USB wakeup across
suspend makes dwc3 take `core_exit()` and release the SNPS HS PHY's `ref`
RPMH XO clock (see `scripts/sleep-usb-wakeup.sh`).
