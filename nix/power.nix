# Suspend (s2idle) on this MacBook10,1. It used to freeze on resume and need
# a hard power-off; tested working on 2026-10-24 (kernel 7.3) with the two
# fixes below. The camera driver is unloaded and reloaded around sleep by
# hardware.facetimehd (facetimehd-macbook10.nix).
#
# Hibernation (2026-12-08): s2idle drains the battery, and on 2026-12-07 it
# ran flat overnight while suspended, an unclean power-off. So sleep on
# battery is suspend-then-hibernate: systemd wakes every SuspendEstimationSec
# to check the battery and hibernates to the swap partition (8.8 GB, RAM is
# 7.7 GB) when it gets low. Hibernation is a full power-off and a cold boot
# to resume, so the S3 speaker and NVMe D3cold issues below don't apply.
{ pkgs, ... }:

{
  # The swap partition (hardware-configuration.nix's swapDevices) holds the
  # hibernation image; zram is in RAM and can't.
  boot.resumeDevice = "/dev/disk/by-uuid/99e7c3a6-7606-4327-aac9-3a356dc9842e";

  systemd.sleep.settings.Sleep = {
    AllowSuspend = "yes";
    AllowHibernation = "yes";
    AllowHybridSleep = "no";
    AllowSuspendThenHibernate = "yes";
    # No HibernateDelaySec: suspend-then-hibernate then hibernates on low
    # battery (systemd's estimate of when it reaches 5%), not after a fixed
    # time. Check every 30 minutes while asleep.
    SuspendEstimationSec = "30min";
    # On the charger there's no need to wake and hibernate.
    HibernateOnACPower = "no";
  };

  # Sleep with s2idle, not deep S3: after S3 the speakers stay silent (the
  # amps seem to be set up only by the firmware at power-on, which S3 resume
  # skips; rebinding the HDA driver doesn't bring them back).
  boot.kernelParams = [ "mem_sleep_default=s2idle" ];

  # The Apple NVMe controller (106b:2003) doesn't come back from D3cold, which
  # hung resume; keep it in D3hot.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x106b", ATTR{device}=="0x2003", ATTR{d3cold_allowed}="0"
  '';

  # The USB controller (XHC1) can wake the machine straight back up; leave the
  # lid, keyboard and trackpad as wake sources. /proc/acpi/wakeup toggles, so
  # only write it while XHC1 is enabled.
  systemd.services.disable-xhc1-wakeup = {
    description = "Stop the USB controller waking the machine from sleep";
    wantedBy = [ "multi-user.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      if ${pkgs.gnugrep}/bin/grep -q '^XHC1.*enabled' /proc/acpi/wakeup; then
        echo XHC1 > /proc/acpi/wakeup
      fi
    '';
  };

  # Low battery while awake: hibernate rather than run flat. A dead battery
  # once left the firmware showing the flashing folder on the next power-on
  # (2026-10-29). Was PowerOff before hibernation was set up (2026-12-08).
  services.upower = {
    enable = true;
    percentageLow = 10;
    percentageCritical = 5;
    percentageAction = 3;
    criticalPowerAction = "Hibernate";
  };

  # A middle power mode: in the "balanced" profile the CPU is capped at
  # 2.2 GHz, so it doesn't jump to its 3.2 GHz turbo and the fanless case to
  # 100°C; "performance" and "power-saver" keep the full range.
  # power-profiles-daemon has only the three profiles and no hooks, so this
  # follows its ActiveProfile changes and sets scaling_max_freq.
  systemd.services.cpu-cap-balanced = {
    description = "Cap the CPU at 2.2 GHz in the balanced power profile";
    wantedBy = [ "multi-user.target" ];
    after = [ "power-profiles-daemon.service" ];
    path = [ pkgs.power-profiles-daemon pkgs.dbus pkgs.coreutils ];
    script = ''
      apply() {
        if [ "$(powerprofilesctl get)" = balanced ]; then
          max=2200000
        else
          max=$(cat /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq)
        fi
        for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_max_freq; do
          echo "$max" > "$f"
        done
      }
      apply
      dbus-monitor --system "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged'" |
        while read -r line; do
          case "$line" in *ActiveProfile*) apply ;; esac
        done
    '';
    serviceConfig.Restart = "always";
  };

  services.logind.settings.Login = {
    # Lid closed: suspend (on battery, hibernating when the battery gets
    # low), or plain suspend on the charger; stay on when docked.
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "suspend";
    HandleLidSwitchDocked = "ignore";

    # A short press of the power button is easy to hit by accident: ignore
    # it here and let sway ask first (power-menu). Holding it still forces
    # the machine off (firmware).
    HandlePowerKey = "ignore";
    HandleSuspendKey = "suspend-then-hibernate";
    HandleHibernateKey = "ignore";
  };
}
