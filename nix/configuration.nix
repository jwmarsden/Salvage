# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ config, pkgs, lib, ... }:

let
  # Tracks master to match the unstable nixos channel.
  home-manager = builtins.fetchTarball https://github.com/nix-community/home-manager/archive/master.tar.gz;

  # `pycharm-<name>` (plus a launcher entry) opens a flake project in PyCharm
  # inside its `nix develop` shell, so compiled pip wheels find libstdc++ etc.
  # Add a line to pycharmProjects for each new project.
  pycharmProject = name: title: dir: [
    (pkgs.writeShellScriptBin "pycharm-${name}" ''
      cd ${lib.escapeShellArg dir} || exit 1
      log="''${XDG_RUNTIME_DIR:-/tmp}/pycharm-${name}.log"
      echo "PyCharm (${title}) starting; log: $log"
      setsid -f nix develop --command pycharm . "$@" >"$log" 2>&1 </dev/null
    '')
    (pkgs.makeDesktopItem {
      name = "pycharm-${name}";
      desktopName = "PyCharm (${title})";
      exec = "pycharm-${name}";
      icon = "pycharm";
      startupWMClass = "jetbrains-pycharm";
      categories = [ "Development" "IDE" ];
    })
  ];
  pycharmProjects = lib.concatLists [
    (pycharmProject "amischatter" "AMISChatter" "/home/jwm/Source/AMISChatter")
  ];

  # Games live in their own menu ("Games" in Super+D, or Super+Shift+G)
  # rather than the main launcher list. Add a line here per new game:
  # desktop-file id, label, icon, package holding the .desktop file;
  # `main = true` also keeps it in the main list.
  games = [
    { id = "org.gnome.Mines"; name = "Mines"; icon = "org.gnome.Mines"; pkg = pkgs.gnome-mines; }
    { id = "org.gnome.Sudoku"; name = "Sudoku"; icon = "org.gnome.Sudoku"; pkg = pkgs.gnome-sudoku; }
    { id = "shattered-pixel-dungeon"; name = "Shattered Pixel Dungeon"; icon = "shattered-pixel-dungeon"; pkg = pkgs.shattered-pixel-dungeon; }
    { id = "unciv"; name = "Unciv"; icon = "unciv"; pkg = pkgs.unciv; }
    { id = "openttd"; name = "OpenTTD"; icon = "openttd"; pkg = pkgs.openttd; }
    { id = "steam"; name = "Steam"; icon = "steam"; pkg = pkgs.steam-unwrapped; main = true; }
  ];
  gamesMenu = pkgs.writeShellScriptBin "games-menu" ''
    ids=(${lib.concatMapStringsSep " " (g: g.id) games})
    i=$(printf '%s\0icon\x1f%s\n' \
      ${lib.concatMapStringsSep " " (g: "${lib.escapeShellArg g.name} ${lib.escapeShellArg g.icon}") games} \
      | ${pkgs.fuzzel}/bin/fuzzel --dmenu --index --prompt 'games> ') || exit 0
    exec ${pkgs.gtk3}/bin/gtk-launch "''${ids[$i]}"
  '';
in
{
  imports =
    [ # Include the results of the hardware scan.
      /etc/nixos/hardware-configuration.nix
      (import "${home-manager}/nixos")
      ./macbook12-audio.nix
      ./power.nix
      ./boot-splash.nix
      ./facetimehd-macbook10.nix
    ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;

  # Use latest kernel. (Its webcam driver is patched in facetimehd-macbook10.nix.)
  boot.kernelPackages = pkgs.linuxPackages_latest;

  networking.hostName = "salvage"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking.networkmanager.enable = true;
  # DNS: Cloudflare, with Google as fallback, encrypted (DNS-over-TLS) when the
  # server supports it. "~." makes these win over the router's DHCP DNS.
  services.resolved.enable = true;
  services.resolved.settings.Resolve = {
    DNS = [
      "1.1.1.1#cloudflare-dns.com"
      "1.0.0.1#cloudflare-dns.com"
      "2606:4700:4700::1111#cloudflare-dns.com"
      "2606:4700:4700::1001#cloudflare-dns.com"
    ];
    FallbackDNS = [ "8.8.8.8#dns.google" "8.8.4.4#dns.google" ];
    Domains = [ "~." ];
    DNSOverTLS = "opportunistic";
  };
  # Tray icon (waybar) for switching Wi-Fi and adding networks; the Wi-Fi
  # password is saved in the keyring. Started with the sway session.
  programs.nm-applet.enable = true;

  programs.sway.enable = true;
  # SwayFX: sway plus rounded corners, shadows and blur (corner_radius and
  # friends in sway/config); otherwise reads the same config.
  programs.sway.package = pkgs.swayfx;
  # Screen sharing (Teams, browsers, OBS) through xdg-desktop-portal-wlr. The
  # sway module turns this on already; it's spelled out here, with slurp as
  # the picker: click the screen to share when more than one is connected.
  xdg.portal.wlr = {
    enable = true;
    settings.screencast = {
      chooser_type = "simple";
      chooser_cmd = "${pkgs.slurp}/bin/slurp -f %o -or";
    };
  };

  # Cooling/power: fanless MacBook, so throttle smartly and allow power-saver mode
  services.thermald.enable = true;
  services.power-profiles-daemon.enable = true;

  # Bluetooth; the bar's Bluetooth icon reconnects and re-pairs (waybar-bluetooth),
  # and blueman-manager pairs new devices (home-manager below).
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };
  services.blueman.enable = true;

  # mDNS: find printers/devices on the LAN and resolve *.local names;
  # this machine is reachable as salvage.local.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true; # UDP 5353
    publish = {
      enable = true;
      addresses = true;
    };
  };

  # Printing (CUPS). Network printers like the Brother MFC-L3750CDW are
  # found via Avahi and use driverless IPP Everywhere, so no drivers needed.
  services.printing.enable = true;

  # Compressed swap in RAM for this 8 GB machine; used before the disk swap.
  zramSwap = {
    enable = true;
    memoryPercent = 50;
  };

  # Docker. Not started at boot to save battery: the socket starts the
  # daemon on the first `docker` command. Includes `docker compose`.
  virtualisation.docker = {
    enable = true;
    enableOnBoot = false;
    autoPrune.enable = true; # weekly cleanup of unused images/containers
  };

  # NordVPN (official client + daemon). One-time: `nordvpn login`, then
  # `nordvpn c` / `nordvpn d`, or the waybar VPN icon / "NordVPN" app.
  services.nordvpn.enable = true;
  networking.firewall.checkReversePath = "loose"; # needed for the VPN tunnel

  # Set your time zone.
  time.timeZone = "Australia/Adelaide";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_AU.UTF-8";

  # Login screen: ReGreet (graphical greetd greeter, run in the cage kiosk
  # compositor) over the desktop wallpaper, in the same Tokyo Night GTK theme,
  # Papirus icons and IBM Plex font as the desktop. It remembers the last user
  # and session (sway). If it ever fails to start, Ctrl+Alt+F2 gives a text
  # login.
  services.displayManager.regreet = {
    enable = true;
    # The laptop panel runs at 2x in sway; cage has no scaling, so ask GTK.
    package = pkgs.symlinkJoin {
      name = "regreet-hidpi";
      inherit (pkgs.regreet) version meta;
      paths = [ pkgs.regreet ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = "wrapProgram $out/bin/regreet --set GDK_SCALE 2";
    };
    cageArgs = [ "-s" "-d" "-m" "last" ]; # greeter on the external screen when docked
    theme = { name = "Tokyonight-Dark"; package = pkgs.tokyonight-gtk-theme; };
    iconTheme = { name = "Papirus-Dark"; package = pkgs.papirus-icon-theme.override { color = "indigo"; }; };
    font = { name = "IBM Plex Sans"; size = 13; package = pkgs.ibm-plex; };
    settings = {
      # copied into the Nix store, since the greeter user can't read ~/
      background = { path = ../walls/stormlight_02.png; fit = "Cover"; };
      GTK.application_prefer_dark_theme = true;
      appearance.greeting_msg = "Welcome back to salvage";
      widget.clock = { format = "%A %e %B  ·  %H:%M"; resolution = "1s"; label_width = 320; locale = "en_AU"; };
    };
    # Tokyo Night touches over the theme: a translucent panel so the
    # wallpaper shows through, rounded corners, blue accents.
    extraCss = ''
      window { background-color: transparent; }
      /* the login panel and the clock: one translucent, rounded, blue-edged
         box (the frame's own border and the grid inside are cleared, which
         would otherwise draw a second box) */
      frame.background {
        background-color: alpha(#1a1b26, 0.78);
        border-radius: 14px;
        border: 1px solid alpha(#7aa2f7, 0.45);
      }
      frame.background > border { border: none; }
      grid { background: none; border: none; box-shadow: none; }
      entry { border-radius: 8px; }
      button.suggested-action { background: #7aa2f7; color: #1a1b26; box-shadow: none; }
      button.suggested-action:hover { background: #89a9f9; }
      button.destructive-action { background: #f7768e; color: #1a1b26; box-shadow: none; }
      label { color: #c0caf5; }
      button.suggested-action label, button.destructive-action label { color: #1a1b26; }
    '';
  };

  # Keymap (also picked up by sway's default xkb settings)
  services.xserver.xkb = {
    layout = "au";
    variant = "";
  };

  security.sudo.wheelNeedsPassword = false;

  # Keyring (Secret Service) for saved logins: gh, VS Code, Chrome, etc.
  # Unlocked automatically with your password at the greetd login.
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.greetd.enableGnomeKeyring = true;
  programs.seahorse.enable = true; # GUI to view/manage saved passwords

  # Audio
  security.rtkit.enable = true;
  hardware.alsa.enablePersistence = true; # keep Master at 100% (speakers use soft volume)
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };
  # Keep the laptop speakers (priority 1009) as the default output when
  # docked: USB outputs like the BT600 headset dongle drop below them.
  # They can still be picked by hand in pavucontrol.
  services.pipewire.wireplumber.extraConfig."52-prefer-builtin-output" = {
    "monitor.alsa.rules" = [{
      matches = [{ "node.name" = "~alsa_output.usb-.*"; }];
      actions.update-props = {
        "priority.session" = 900;
        "priority.driver" = 900;
      };
    }];
  };

  # Firmware updates
  services.fwupd.enable = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
  };

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  # nh: `nh os switch` rebuilds with live progress and a diff of what changed
  # (also `nh os boot`, `nh search <name>`). This isn't a flake, so NH_FILE
  # points it at the usual nixos-config from NIX_PATH. Its cleaner stays off:
  # nix.gc above already does that job.
  programs.nh.enable = true;
  environment.sessionVariables.NH_FILE = "<nixpkgs/nixos>";

  # Craft apps (ArtCraft Launcher AppImages) on native Wayland, sharp at the
  # display's scale 2; they default to XWayland, as winit only supports
  # dragging files into a window on X11, so that's what's given up.
  # PhotoCraft, TextureCraft and VectorCraft are on Wayland already: they
  # move to XWayland only with a pen tablet attached, where the pen needs it,
  # so their *_NATIVE_WAYLAND isn't set. MailCraft is native Wayland unless
  # its "Close to tray" option is on (closeToTray in ~/.config/mailcraft/ui.json):
  # the tray needs X11, so it then starts on XWayland, blurry at scale 2.
  # Turned off 1 Dec 2026. PdfCraft has no switch.
  environment.sessionVariables = {
    WORDCRAFT_WAYLAND = "1";
    GRIDCRAFT_WAYLAND = "1";
    DECKCRAFT_WAYLAND = "1";
    CADCRAFT_WAYLAND = "1";
    DESIGNCRAFT_WAYLAND = "1";
    FILMCRAFT_WAYLAND = "1";
    LIGHTCRAFT_WAYLAND = "1";
    SOUNDCRAFT_WAYLAND = "1";
  };

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.jwm = {
    isNormalUser = true;
    # description = "JWM";
    extraGroups = [ "networkmanager" "wheel" "docker" "nordvpn" ];
    shell = pkgs.zsh;
    # packages = with pkgs; [];
  };

  # Needed system-wide for zsh as a login shell (completions, /etc/shells).
  programs.zsh.enable = true;

  # Use the system nixpkgs (and its allowUnfree) for home-manager.
  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  # At boot the activation writes dconf settings through a throwaway D-Bus
  # session with no XDG_RUNTIME_DIR. GIO then starts gvfsd, which mounts its
  # FUSE fallback at ~/.gvfs, and that mount dies with the session ("Connection
  # refused" in Thunar). Keep GIO local during activation.
  systemd.services.home-manager-jwm.environment.GIO_USE_VFS = "local";

  home-manager.users.jwm = { pkgs, ... }: {
    # The state version is required and should stay at the version you
    # originally installed.
    home.stateVersion = "25.11";
    home.packages = with pkgs; [
      bat
      ripgrep # rg: fast recursive grep
      fd # fast, friendly find
      jq # JSON on the command line
      dbeaver-bin # database client (Community Edition)
      tiny-rdm # Redis desktop client (cata.co: localhost:6380, redis: localhost:6379)
      iredis # Redis CLI with completion and highlighting (`iredis -p 6380`)
      # Bitwarden: desktop app, plus rbw + rofi-rbw for Super+P (fuzzel
      # picker that types/copies logins into any app). One-time setup:
      # `rbw config set email <you>` then `rbw login`.
      bitwarden-desktop
      rbw
      rofi-rbw-wayland
      pinentry-gnome3 # master-password prompt for rbw
      drawio # draw.io diagram editor
      blender # 3D modelling; inspect and repair meshes for cata.co scenes
      f3d # fast 3D model viewer (`f3d model.obj`)
      fuzzel
      git-lfs
      google-chrome
      jetbrains.idea
      jetbrains.pycharm
      jetbrains.rider # .NET IDE (uses dotnet-sdk_10 from the PATH)
      jetbrains.rust-rover
      maestral # open-source Dropbox client (CLI: `maestral status`, etc.)
      maestral-gui
      # Obsidian draws only a blank window on Electron 43.8.3 (nixpkgs default
      # since 2026-10-30: "webFrame[t] is not a function"); 44 works. Drop
      # the override once nixpkgs moves on.
      (obsidian.override { electron = electron_44; })
      slack
      discord # Discord desktop app (unfree)
      teams-for-linux # unofficial Microsoft Teams desktop app (wraps the web app)
      snapshot # GNOME camera app: photos and video from the FaceTime HD webcam
      gimp # image editor
      libation # Audible library manager: downloads audiobooks as plain files
      (callPackage ./tinyjs.nix { }) # tinyjs: JS desktop apps on txiki.js + WebKitGTK (moocat is one)
      (callPackage ./moocat.nix { tinyjs = callPackage ./tinyjs.nix { }; }) # moocat, the MOO client, from GitHub (see the file)
      python3
      nodejs # Node.js LTS, with npm and npx
      dotnet-sdk_10 # .NET 10 SDK and runtime (`dotnet`); LTS, supported to Nov 2028
      # Rust: rustup manages rustc/cargo toolchains; gcc provides the linker
      rustup
      gcc
      # C/C++ builds: cmake -B build && cmake --build build. Libraries (Boost, zlib...) aren't
      # found from a global install on NixOS; a project's flake (nix develop) provides those
      cmake
      gnumake
      ninja
      gdb
      pkg-config
      vscode
      vlc # video/audio player
      qbittorrent # torrents (bound to the nordlynx VPN interface)
      podman-desktop # container GUI (uses the Docker socket)
      lazydocker # container TUI
      # Spatial / GIS
      qgis # desktop GIS
      gdal # ogr2ogr, gdalinfo, gdal_translate...
      proj # coordinate transforms (cs2cs, projinfo)
      tippecanoe # vector tiles from GeoJSON
      duckdb # SQL on files; `INSTALL spatial; LOAD spatial;`
      postgresql_17 # psql client (+ shp2pgsql via the Docker image)
      gamesMenu
      # Games: casual and strategy
      gnome-mines
      gnome-sudoku
      shattered-pixel-dungeon # roguelike
      unciv # Civilization V-style 4X
      openttd # transport tycoon
    ];
    # `npm install -g` can't write to the Nix store; put global packages in
    # ~/.npm-global and their commands on PATH.
    home.file.".npmrc".text = "prefix=/home/jwm/.npm-global\n";
    home.sessionPath = [ "$HOME/.npm-global/bin" ];
    programs.bash.enable = true;
    # Login shell: highlights commands as you type (green = valid, red = unknown)
    # and suggests from history in grey (press → to accept).
    programs.zsh = {
      enable = true;
      enableCompletion = true;
      syntaxHighlighting.enable = true;
      autosuggestion.enable = true;
      historySubstringSearch.enable = true; # ↑/↓ search history for what's typed
      # Also set here (not only system-wide) so new terminals pick it up
      # without logging out of sway first.
      envExtra = ''
        export NH_FILE="<nixpkgs/nixos>"
      '';
      history = {
        size = 50000;
        save = 50000;
        ignoreDups = true;
        share = true;
      };
      # Window title (the sway tab and foot's title): the running command
      # while it runs, e.g. "btop", and the directory at the prompt.
      initContent = ''
        _title() { printf '\e]2;%s\a' "$1"; }
        _title_preexec() { _title "''${1[1,60]}"; }
        _title_precmd() { _title "''${PWD/#$HOME/~}"; }
        autoload -Uz add-zsh-hook
        add-zsh-hook preexec _title_preexec
        add-zsh-hook precmd _title_precmd
      '';
    };
    programs.git = {
      enable = true;
      settings = {
        user.name = "J.W.Marsden";
        user.email = "j.w.marsden@gmail.com";
        # Git LFS filters, written exactly as `git lfs install` would, since it
        # cannot write to this read-only config and complains about store paths.
        filter.lfs = {
          clean = "git-lfs clean -- %f";
          smudge = "git-lfs smudge -- %f";
          process = "git-lfs filter-process";
          required = true;
        };
      };
    };
    # Slightly see-through terminal so the wallpaper shows (Super+Enter and
    # the bar's terminal button), in the Tokyo Night palette (same blues as
    # waybar and fuzzel).
    programs.foot = {
      enable = true;
      # Victor Mono's italic is a cursive script; use its plain slanted
      # (oblique) style for italic text instead.
      settings.main = {
        font-italic = "VictorMono Nerd Font Mono:style=Oblique";
        font-bold-italic = "VictorMono Nerd Font Mono:style=Bold Oblique";
        # highlighting text copies it to the clipboard (and the primary selection)
        selection-target = "both";
      };
      # Ctrl+V and right-click paste the clipboard. Ctrl+C stays as interrupt
      # (stopping the running program); highlighting already copies.
      settings.key-bindings.clipboard-paste = "Control+v Control+Shift+v XF86Paste";
      settings.mouse-bindings = {
        clipboard-paste = "BTN_RIGHT";
        select-extend = "none"; # was right-click; Ctrl+right-click still extends
      };
      settings.colors-dark = {
        alpha = 0.85;
        background = "1a1b26";
        foreground = "c0caf5";
        selection-background = "33467c";
        selection-foreground = "c0caf5";
        regular0 = "15161e"; regular1 = "f7768e"; regular2 = "9ece6a"; regular3 = "e0af68";
        regular4 = "7aa2f7"; regular5 = "bb9af7"; regular6 = "7dcfff"; regular7 = "a9b1d6";
        bright0 = "414868"; bright1 = "f7768e"; bright2 = "9ece6a"; bright3 = "e0af68";
        bright4 = "7aa2f7"; bright5 = "bb9af7"; bright6 = "7dcfff"; bright7 = "c0caf5";
      };
    };
    # Super+D launcher: blue theme matching the waybar colours (RRGGBBAA).
    programs.fuzzel = {
      enable = true;
      settings = {
        colors = {
          background = "1a1b26f0";
          text = "c0caf5ff";
          prompt = "7aa2f7ff";
          input = "c0caf5ff";
          placeholder = "565f89ff";
          match = "7dcfffff";
          selection = "3d59a1ff";
          selection-text = "ffffffff";
          selection-match = "7dcfffff";
          border = "7aa2f7ff";
        };
        border = {
          width = 2;
          radius = 8;
        };
        # Same icons as GTK apps; also finds VS Code's icon, which only
        # ships in a 1024px size that the default (hicolor) lookup misses.
        main.icon-theme = "Papirus-Dark";
      };
    };
    # Dropbox: start the Maestral tray app with sway. It runs the sync daemon
    # and, on first launch, walks through linking the account.
    systemd.user.services.maestral-gui = {
      Unit = {
        Description = "Maestral Dropbox client";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${pkgs.maestral-gui}/bin/maestral_qt";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = [ "sway-session.target" ];
    };
    # Terminal file manager (Super+Y). Typing `y` in zsh opens it and leaves the
    # shell in whatever directory you quit from.
    programs.yazi = {
      enable = true;
      enableZshIntegration = true;
      shellWrapperName = "yy"; # `yy` opens yazi and cds to where you quit it
      settings.mgr.sort_dir_first = true;
      # Tokyo Night colours, matching foot/waybar/fuzzel.
      flavors.tokyo-night = pkgs.fetchFromGitHub {
        owner = "BennyOe";
        repo = "tokyo-night.yazi";
        rev = "8e6296f14daff24151c736ebd0b9b6cd89b02b03";
        hash = "sha256-LArhRteD7OQRBguV1n13gb5jkl90sOxShkDzgEf3PA0=";
      };
      theme.flavor = { dark = "tokyo-night"; light = "tokyo-night"; };
    };
    # GitHub CLI. `gh auth login` once; it also acts as git's credential
    # helper, so pushes to github.com over HTTPS use that login.
    programs.gh = {
      enable = true;
      settings.git_protocol = "https";
    };
    # Open IFC Viewer (Open Design Alliance), an AppImage kept in ~/Applications,
    # not in the Nix store. Launcher entry, and the viewer for .ifc and .ifczip
    # files (IFC has no standard file type, so it gets one in xdg.dataFile below:
    # application/x-ifc). Runs under XWayland, as ODA's AppImages have had no Qt
    # Wayland plugin. (BIM) in the name, to find it by that in the launcher.
    xdg.desktopEntries.open-ifc-viewer = {
      name = "Open IFC Viewer (BIM)";
      comment = "View and validate IFC and IFCZIP models";
      exec = "env QT_QPA_PLATFORM=xcb appimage-run /home/jwm/Applications/OpenIFCViewer.AppImage %f";
      icon = "/home/jwm/Applications/OpenIFCViewer.png";
      categories = [ "Graphics" "Viewer" ];
      mimeType = [ "application/x-ifc" ];
    };

    # Kindle and Audible have no Linux apps; open their web reader / player
    # as Chrome app windows (no tabs or address bar), signed in with the
    # normal Chrome profile.
    xdg.desktopEntries.kindle = {
      name = "Kindle";
      comment = "Read Kindle books (Kindle Cloud Reader)";
      exec = "google-chrome-stable --app=https://read.amazon.com/";
      icon = "/home/jwm/Applications/kindle.png";
      categories = [ "Office" "Viewer" ];
    };
    xdg.desktopEntries.audible = {
      name = "Audible";
      comment = "Listen to Audible audiobooks (web player)";
      exec = "google-chrome-stable --app=https://www.audible.com.au/library/titles";
      icon = "/home/jwm/Applications/audible.png";
      categories = [ "AudioVideo" "Audio" "Player" ];
    };

    # Steam's Big Picture inside gamescope (programs.gamescope, below), full
    # screen at the display's 2304x1440, so it and its games are sharp. Quit
    # Steam first if it's already running: a second `steam` only hands over
    # to the running one, outside gamescope.
    xdg.desktopEntries.steam-gamescope = {
      name = "Steam (gamescope)";
      comment = "Steam Big Picture at full resolution in gamescope";
      exec = "gamescope -W 2304 -H 1440 -f -e -- steam -gamepadui";
      icon = "steam";
      categories = [ "Game" ];
    };

    # ArtCraft apps (AppImages the ArtCraft Launcher installs and updates in
    # ~/Applications) as handlers for their file types. Their own desktop
    # entries quote the AppImage's path in Exec, which xdg-open (xdg-mime)
    # can't resolve, so it skips them; these hidden ones run the app through
    # craft-open instead, which also follows the launcher's updates. The
    # defaults are set in ~/.config/mimeapps.list (zathura stays the PDF viewer).
    xdg.desktopEntries.craft-wordcraft = {
      name = "WordCraft";
      comment = "Writing and document design";
      exec = "craft-open wordcraft %F";
      icon = "ai.storyteller.wordcraft";
      noDisplay = true;
      mimeType = [ "application/vnd.openxmlformats-officedocument.wordprocessingml.document" "application/msword" "application/vnd.oasis.opendocument.text" "application/rtf" "text/rtf" ];
    };
    xdg.desktopEntries.craft-gridcraft = {
      name = "GridCraft";
      comment = "Spreadsheets and data";
      exec = "craft-open gridcraft %F";
      icon = "ai.storyteller.gridcraft";
      noDisplay = true;
      mimeType = [ "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" "application/vnd.ms-excel" ];
    };
    xdg.desktopEntries.craft-deckcraft = {
      name = "DeckCraft";
      comment = "Presentations and slide shows";
      exec = "craft-open deckcraft %F";
      icon = "ai.storyteller.deckcraft";
      noDisplay = true;
      mimeType = [ "application/vnd.openxmlformats-officedocument.presentationml.presentation" "application/vnd.ms-powerpoint" ];
    };
    xdg.desktopEntries.craft-pdfcraft = {
      name = "PdfCraft";
      comment = "Reading, organizing and protecting PDFs";
      exec = "craft-open pdfcraft %F";
      icon = "ai.storyteller.pdfcraft";
      noDisplay = true;
      mimeType = [ "application/pdf" ];
    };
    xdg.desktopEntries.craft-mailcraft = {
      name = "MailCraft";
      comment = "Mail, calendar and contacts";
      exec = "craft-open mailcraft %F";
      icon = "io.github.billsecond.mailcraft";
      noDisplay = true;
      mimeType = [ "x-scheme-handler/mailto" "message/rfc822" "text/calendar" "application/x-extension-ics" "x-scheme-handler/webcals" "text/vcard" ];
    };

    # Launcher (Super+D) tidy-up: entries in ~/.local/share/applications
    # override the installed ones with the same file name. Apps stay
    # installed; this only changes what fuzzel lists and what it's called.
    xdg.dataFile =
      let
        hide = id: {
          name = "applications/${id}.desktop";
          value.text = "[Desktop Entry]\nType=Application\nName=${id}\nNoDisplay=true\n";
        };
        # Hide, but keep the original entry so its file types (MimeType)
        # still work, e.g. nvim for text files.
        hideKeep = id: pkg: {
          name = "applications/${id}.desktop";
          value.source = pkgs.runCommand "${id}.desktop" { } ''
            sed -e '/^NoDisplay=/d' \
                -e '0,/^\[Desktop Entry\]/s||[Desktop Entry]\nNoDisplay=true|' \
              ${pkg}/share/applications/${id}.desktop > $out
          '';
        };
        rename = id: pkg: newName: {
          name = "applications/${id}.desktop";
          value.source = pkgs.runCommand "${id}.desktop" { } ''
            sed '0,/^Name=/s|^Name=.*|Name=${newName}|' \
              ${pkg}/share/applications/${id}.desktop > $out
          '';
        };
      in
      builtins.listToAttrs (map hide [
        "footclient" "foot-server"
        "thunar-bulk-rename" "thunar-settings" "thunar-volman-settings"
        "nm-connection-editor" "nixos-manual"
        "btop" "maestral" "blueman-adapters"
        "qt5ct" "qt6ct" # Qt theme settings (managed here)
      ] ++ [
        (hideKeep "nvim" config.programs.neovim.finalPackage)
        # Still open files/folders, just not listed (Super+Y runs yazi;
        # archives open from Thunar).
        (hideKeep "yazi" pkgs.yazi)
        (hideKeep "org.gnome.FileRoller" pkgs.file-roller)
        (rename "vlc" pkgs.vlc "VLC")
        (rename "dbeaver" pkgs.dbeaver-bin "DBeaver")
        (rename "drawio" pkgs.drawio "draw.io")
        (rename "thunar" pkgs.thunar "Files (Thunar)")
        (rename "nordvpn-gui" pkgs.nordvpn "NordVPN")
        # IFC files' type, for Open IFC Viewer (above)
        {
          name = "mime/packages/ifc.xml";
          value.text = ''
            <?xml version="1.0" encoding="UTF-8"?>
            <mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
              <mime-type type="application/x-ifc">
                <comment>IFC building model</comment>
                <!-- above model/step, which also matches *.ifc -->
                <glob pattern="*.ifc" weight="60"/>
                <glob pattern="*.IFC" weight="60"/>
                <glob pattern="*.ifczip" weight="60"/>
              </mime-type>
            </mime-info>
          '';
        }
        # One "Games" entry opens the games menu; the games themselves are
        # hidden here but still launchable from it.
        {
          name = "applications/games-menu.desktop";
          value.text = "[Desktop Entry]\nType=Application\nName=Games\nIcon=applications-games\nExec=games-menu\nCategories=Game;\n";
        }
      ] ++ map (g: hideKeep g.id g.pkg) (lib.filter (g: !(g.main or false)) games));
    # Tokyo Night for all GTK apps (Thunar, pavucontrol, file dialogs, ...),
    # with Papirus icons in matching indigo folders.
    gtk = {
      enable = true;
      theme = {
        name = "Tokyonight-Dark";
        package = pkgs.tokyonight-gtk-theme;
      };
      # GTK4 / libadwaita apps get the same theme
      gtk4.theme = {
        name = "Tokyonight-Dark";
        package = pkgs.tokyonight-gtk-theme;
      };
      iconTheme = {
        name = "Papirus-Dark";
        package = pkgs.papirus-icon-theme.override { color = "indigo"; };
      };
      # Interface font (menus, dialogs, Thunar); monospace is Victor Mono.
      font = {
        name = "IBM Plex Sans";
        size = 10;
        package = pkgs.ibm-plex;
      };
    };
    # Also tell GTK4/libadwaita apps and portals to prefer dark.
    dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

    # Qt apps (VLC, DBeaver dialogs...): Fusion style with a Tokyo
    # Night palette through qt5ct/qt6ct, Papirus icons, the same fonts as GTK.
    # Takes effect for apps started after logging in again.
    qt = {
      enable = true;
      platformTheme.name = "qtct";
    };
    xdg.configFile =
      let
        # Roles in qtct order: WindowText Button Light Midlight Dark Mid Text
        # BrightText ButtonText Base Window Shadow Highlight HighlightedText
        # Link LinkVisited AlternateBase NoRole ToolTipBase ToolTipText
        # PlaceholderText
        palette = active: disabled: lib.concatMapStringsSep ", " (c: "#ff${c}") [
          active "292e42" "3b4261" "2f3549" "16161e" "24283b" active
          "ffffff" active "16161e" "1a1b26" "000000" "7aa2f7" "1a1b26"
          "7aa2f7" "bb9af7" "1f2335" "1a1b26" "24283b" "c0caf5" disabled
        ];
        colors = pkgs.writeText "TokyoNight.conf" ''
          [ColorScheme]
          active_colors=${palette "c0caf5" "565f89"}
          inactive_colors=${palette "c0caf5" "565f89"}
          disabled_colors=${palette "565f89" "414868"}
        '';
        qtct = name: {
          "${name}/colors/TokyoNight.conf".source = colors;
          "${name}/${name}.conf".text = lib.generators.toINI { } {
            Appearance = {
              style = "Fusion";
              custom_palette = true;
              color_scheme_path = "/home/jwm/.config/${name}/colors/TokyoNight.conf";
              icon_theme = "Papirus-Dark";
              standard_dialogs = "default";
            };
            Fonts = {
              general = ''"IBM Plex Sans,10"'';
              fixed = ''"VictorMono Nerd Font Mono,10"'';
            };
          };
        };
        # Thunar right-click custom actions. Managed here, so add or change
        # them in this file (Thunar's Edit > Configure custom actions can't
        # save over it). In commands %f is the file or folder, %F all
        # selected, %d the folder it's in; %% is a literal %.
        thunarAction = { icon, name, command, patterns ? "*", dirs ? false, files ? false }: ''
          <action>
          	<icon>${icon}</icon>
          	<name>${name}</name>
          	<submenu></submenu>
          	<unique-id>salvage-${lib.toLower (lib.replaceStrings [ " " ] [ "-" ] name)}</unique-id>
          	<command>${command}</command>
          	<description></description>
          	<range></range>
          	<patterns>${patterns}</patterns>
          	${lib.optionalString dirs "<directories/>"}
          	${lib.optionalString files "<audio-files/><image-files/><other-files/><text-files/><video-files/>"}
          </action>
        '';
      in
      qtct "qt5ct" // qtct "qt6ct" // {
        "Thunar/uca.xml" = {
          force = true;
          text = ''
            <?xml version="1.0" encoding="UTF-8"?>
            <actions>
          '' + lib.concatMapStrings thunarAction [
            # also on a folder's empty background, for the folder shown
            { icon = "utilities-terminal"; name = "Open Terminal Here";
              command = "foot --working-directory=%f"; dirs = true; }
            { icon = "vscode"; name = "Open in VS Code";
              command = "code %F"; dirs = true; files = true; }
            { icon = "qgis"; name = "Open in QGIS";
              command = "qgis %f"; files = true;
              patterns = "*.qgz;*.qgs;*.gpkg;*.shp;*.geojson;*.kml;*.tif;*.tiff"; }
            { icon = "edit-copy"; name = "Copy Path";
              command = "sh -c 'printf \"%%s\\n\" \"$@\" | head -c -1 | wl-copy' sh %F";
              dirs = true; files = true; }
          ] + ''
            </actions>
          '';
        };
      };
    # Keyboard-driven PDF viewer (default for PDFs), Tokyo Night colours.
    # Copy selected text to the clipboard, and recolour pages with Ctrl+R.
    programs.zathura = {
      enable = true;
      options = {
        selection-clipboard = "clipboard";
        adjust-open = "width";
        font = "VictorMono Nerd Font Mono 10";
        default-bg = "#1a1b26";
        default-fg = "#c0caf5";
        statusbar-bg = "#24283b";
        statusbar-fg = "#c0caf5";
        inputbar-bg = "#1a1b26";
        inputbar-fg = "#c0caf5";
        notification-bg = "#1a1b26";
        notification-fg = "#c0caf5";
        notification-error-bg = "#1a1b26";
        notification-error-fg = "#f7768e";
        notification-warning-bg = "#1a1b26";
        notification-warning-fg = "#e0af68";
        highlight-color = "rgba(122,162,247,0.4)";
        highlight-active-color = "rgba(187,154,247,0.5)";
        completion-bg = "#24283b";
        completion-fg = "#c0caf5";
        completion-highlight-bg = "#3d59a1";
        completion-highlight-fg = "#ffffff";
        recolor-lightcolor = "#1a1b26";
        recolor-darkcolor = "#c0caf5";
        recolor-keephue = true;
      };
    };
    # Terminal git UI (Super+G, or `lazygit` inside a repo).
    programs.lazygit = {
      enable = true;
      settings.notARepository = "skip"; # outside a repo, show recent repos
    };

    # Per-project environments: a `.envrc` containing `use nix` (or
    # `use flake`) loads that project's shell.nix/flake on `cd`.
    # Run `direnv allow` once in each project.
    programs.direnv = {
      enable = true;
      nix-direnv.enable = true;
    };

    # Fuzzy finder: Ctrl+R searches history, Ctrl+T picks a file,
    # Alt+C cds into a directory.
    programs.fzf.enable = true;
    # `z <part of a path>` jumps to a directory you've visited before;
    # `zi` picks one with fzf.
    programs.zoxide.enable = true;

    # Image viewer (default for images in Thunar).
    programs.imv = {
      enable = true;
      settings.options.background = "1a1b26";
    };

    # Notifications, Tokyo Night colours. `makoctl dismiss -a` clears them.
    services.mako = {
      enable = true;
      settings = {
        font = "IBM Plex Sans 10";
        background-color = "#1a1b26";
        text-color = "#c0caf5";
        border-color = "#7aa2f7";
        progress-color = "over #414868";
        border-size = 2;
        border-radius = 6;
        padding = 10;
        margin = 10;
        width = 350;
        default-timeout = 8000;
        "urgency=critical" = {
          border-color = "#f7768e";
          default-timeout = 0;
        };
      };
    };

    # Lock screen (swaylock-effects: blurred screenshot, Tokyo Night ring).
    programs.swaylock = {
      enable = true;
      package = pkgs.swaylock-effects;
      settings = {
        screenshots = true;
        effect-blur = "8x4";
        effect-vignette = "0.4:0.8";
        clock = true;
        timestr = "%H:%M";
        datestr = "%A %e %B";
        font = "IBM Plex Sans";
        indicator = true;
        indicator-radius = 110;
        indicator-thickness = 8;
        fade-in = 0.2;
        ignore-empty-password = true;
        show-failed-attempts = true;
        inside-color = "1a1b26cc";
        inside-clear-color = "1a1b26cc";
        inside-ver-color = "1a1b26cc";
        inside-wrong-color = "1a1b26cc";
        ring-color = "414868";
        ring-clear-color = "e0af68";
        ring-ver-color = "7aa2f7";
        ring-wrong-color = "f7768e";
        key-hl-color = "7dcfff";
        bs-hl-color = "f7768e";
        line-color = "00000000";
        line-clear-color = "00000000";
        line-ver-color = "00000000";
        line-wrong-color = "00000000";
        separator-color = "00000000";
        text-color = "c0caf5";
        text-clear-color = "e0af68";
        text-ver-color = "7aa2f7";
        text-wrong-color = "f7768e";
      };
    };

    # Lock after 5 min idle, screen off after 10 min. Super+Escape (or
    # `loginctl lock-session`) locks straight away. The screen also locks
    # before suspend (lid close, power.nix), so it's locked on waking.
    services.swayidle =
      let
        lock = "${pkgs.swaylock-effects}/bin/swaylock -f";
      in
      {
        enable = true;
        timeouts = [
          { timeout = 300; command = lock; }
          {
            timeout = 600;
            command = "${config.programs.sway.package}/bin/swaymsg 'output * power off'";
            resumeCommand = "${config.programs.sway.package}/bin/swaymsg 'output * power on'";
          }
        ];
        events.lock = lock;
        events.before-sleep = lock;
      };

    # Clipboard history; Super+Shift+V picks an earlier entry.
    services.cliphist.enable = true;

    # Warmer screen colours from sunset to sunrise (Adelaide).
    services.wlsunset = {
      enable = true;
      latitude = -34.9;
      longitude = 138.6;
      temperature.night = 4000;
    };

    # Blueman's applet, for pairing prompts, without its tray icon: the bar's
    # own Bluetooth module (waybar-bluetooth) stands in for it. StatusIcon alone
    # isn't enough, as StatusNotifierItem and ShowConnected load it anyway and
    # it starts blueman-tray; with StatusNotifierItem off there's nothing for
    # the bar's tray to show.
    services.blueman-applet.enable = true;
    dconf.settings."org/blueman/general".plugin-list = [ "!StatusIcon" "!StatusNotifierItem" "!ShowConnected" ];
    programs.home-manager.enable = true;
    programs.java.enable = true;
    programs.oh-my-posh = {
      enable = true;
      useTheme = "robbyrussell";
    };
  };

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    # Archive manager (also Thunar's "Extract here" / "Create archive"),
    # with 7-Zip for .7z and .rar.
    file-roller
    _7zz-rar
    libnotify # notify-send
    btop
    claude-code
    codex # OpenAI Codex CLI: sign in with the ChatGPT account (`codex`)
    nano
    pavucontrol
    smartmontools # smartctl: SSD health (`sudo smartctl -a /dev/nvme0`)
    efibootmgr # list / tidy the EFI boot entries
    waybar
    wget

    # Waybar VPN indicator: prints status JSON; `waybar-vpn toggle`
    # connects/disconnects (signal 8 refreshes the icon straight away).
    (writeShellScriptBin "waybar-vpn" ''
      if [ "''${1:-}" = toggle ]; then
        if nordvpn status 2>/dev/null | grep -q 'Status: Connected'; then
          nordvpn disconnect >/dev/null 2>&1
        else
          ${pkgs.libnotify}/bin/notify-send -t 3000 NordVPN "Connecting…"
          nordvpn connect New_Zealand >/dev/null 2>&1 || ${pkgs.libnotify}/bin/notify-send NordVPN "Couldn't connect (run: nordvpn login)"
        fi
        pkill -RTMIN+8 waybar
        exit 0
      fi
      s=$(nordvpn status 2>/dev/null | tr -d '\r')
      field() { sed -n "s/.*$1: //p" <<<"$s" | head -1; }
      if grep -q 'Status: Connected' <<<"$s"; then
        tip="$(field Server)\n$(field City), $(field Country)\n$(field 'Current technology')\nClick: disconnect  Right-click: NordVPN app"
        printf '{"text":"\uf023","class":"connected","tooltip":"%s"}\n' "$tip"
      else
        printf '{"text":"\uf09c","class":"disconnected","tooltip":"NordVPN off\\nClick: connect  Right-click: NordVPN app"}\n'
      fi
    '')

    # Waybar Bluetooth indicator: prints status JSON (off / on / connected,
    # with what's connected in the tooltip). Its right-click menu
    # (waybar/bluetooth-menu.xml) runs the rest: `waybar-bluetooth connect
    # mouse|headphones|all` wakes a paired device's link (a few tries, with a
    # scan between, as a sleeping LE mouse only answers when it advertises);
    # `repair mouse` forgets and pairs it again; `pair` pairs a mouse that
    # isn't paired at all; `reset` turns the adapter off and on and reconnects.
    # Signal 9 refreshes the icon.
    (writeShellScriptBin "waybar-bluetooth" ''
      bt=${pkgs.bluez}/bin/bluetoothctl
      jq=${pkgs.jq}/bin/jq
      notify() { ${pkgs.libnotify}/bin/notify-send -t "''${3:-5000}" -h string:x-canonical-private-synchronous:bluetooth -i bluetooth "$1" "$2"; }
      refresh() { pkill -RTMIN+9 waybar; }
      name() { $bt info "$1" | sed -n 's/^\s*Name: //p'; }
      connected() { $bt info "$1" 2>/dev/null | grep -q 'Connected: yes'; }
      # Paired devices of a kind, by their icon: mouse, headphones, or all
      devices() {
        for m in $($bt devices Paired | awk '{print $2}'); do
          case "$1" in
            mouse) $bt info "$m" | grep -q 'Icon: input-mouse' && echo "$m" ;;
            headphones) $bt info "$m" | grep -q 'Icon: audio-' && echo "$m" ;;
            *) echo "$m" ;;
          esac
        done
      }
      # One device: connect, and if it doesn't answer, scan a few seconds so the
      # adapter hears it advertising, then try again
      connect() {
        local mac=$1 n
        n=$(name "$mac")
        if connected "$mac"; then notify "$n" "Already connected"; return 0; fi
        notify "$n" "Connecting… click or move it to wake it" 25000
        for try in 1 2 3; do
          $bt --timeout 8 connect "$mac" >/dev/null 2>&1
          if connected "$mac"; then notify "$n" "Connected"; refresh; return 0; fi
          $bt --timeout 5 scan on >/dev/null 2>&1
        done
        notify "$n" "Couldn't connect. If it keeps failing, right-click → Re-pair." 10000
        return 1
      }
      # An unpaired mouse heard advertising (it has an RSSI), from one D-Bus
      # query rather than a bluetoothctl call per nearby device
      new_mouse() {
        ${pkgs.systemd}/bin/busctl --system --json=short call org.bluez / org.freedesktop.DBus.ObjectManager GetManagedObjects 2>/dev/null \
          | $jq -r '.data[0] | to_entries[] | .value["org.bluez.Device1"] // empty
                    | select(.Icon.data == "input-mouse" and .Paired.data == false and .RSSI != null) | .Address.data' | head -1
      }
      # Pair, trust and connect: $1 a MAC, or empty for the first unpaired
      # mouse in pairing mode. All in ONE bluetoothctl session, and the scan is
      # stopped before pairing: on this MacBook's Broadcom adapter a pair hangs
      # while a scan runs, and a device found by another bluetoothctl process
      # is "not available" to this one.
      pair_session() {
        local want=$1 mac="" dir ok=1
        dir=$(mktemp -d); mkfifo "$dir/in"
        $bt <"$dir/in" >"$dir/out" 2>&1 &
        exec 7>"$dir/in"
        say() { echo "$1" >&7; }
        say "power on"; say "agent on"; say "default-agent"; say "scan le"
        for i in $(seq 60); do
          sleep 1
          if [ -n "$want" ]; then $bt info "$want" >/dev/null 2>&1 && { mac=$want; break; }
          else mac=$(new_mouse); [ -n "$mac" ] && break; fi
        done
        if [ -n "$mac" ]; then
          say "scan off"; sleep 1; say "pair $mac"
          for i in $(seq 30); do $bt info "$mac" 2>/dev/null | grep -q 'Paired: yes' && { ok=0; break; }; sleep 1; done
          if [ $ok = 0 ]; then
            say "trust $mac"; sleep 1; say "connect $mac"
            for i in $(seq 15); do connected "$mac" && break; sleep 1; done
          fi
        fi
        say "scan off"; say "quit"; exec 7>&-; wait
        rm -rf "$dir"
        [ $ok = 0 ] && echo "$mac"
        return $ok
      }
      case "''${1:-}" in
        connect)
          $bt power on >/dev/null 2>&1
          macs=$(devices "''${2:-all}")
          [ -z "$macs" ] && { notify Bluetooth "No paired ''${2:-} found"; exit 1; }
          for m in $macs; do connect "$m"; done
          refresh ;;
        repair)
          # forget the paired mouse and pair it again
          mac=$(devices "''${2:-mouse}" | head -1)
          [ -z "$mac" ] && { notify Bluetooth "No paired ''${2:-mouse} found: use Pair new mouse"; exit 1; }
          n=$(name "$mac")
          notify "$n" "Put it in pairing mode now (hold its button until the light blinks fast)…" 60000
          $bt remove "$mac" >/dev/null 2>&1
          if pair_session "$mac" >/dev/null && connected "$mac"; then notify "$n" "Paired and connected"
          else notify "$n" "Didn't pair: try again with it in pairing mode" 10000; fi
          refresh ;;
        pair)
          # a mouse that isn't paired at all (new, or its pairing was lost)
          notify "Pair new mouse" "Put the mouse in pairing mode now (hold its button until the light blinks fast)…" 60000
          if mac=$(pair_session ""); then notify "$(name "$mac")" "Paired and connected"
          else notify "Pair new mouse" "No mouse paired: none was heard in pairing mode, or it didn't finish. Try again." 10000; fi
          refresh ;;
        reset)
          notify Bluetooth "Restarting the adapter…"
          $bt power off >/dev/null 2>&1; sleep 2; $bt power on >/dev/null 2>&1; sleep 2
          for m in $(devices all); do
            $bt info "$m" | grep -q 'Trusted: yes' && $bt --timeout 8 connect "$m" >/dev/null 2>&1
          done
          refresh
          notify Bluetooth "Adapter restarted" ;;
        *)
          help="Click: Bluetooth manager  Right-click: reconnect, re-pair, reset"
          if ! $bt show 2>/dev/null | grep -q 'Powered: yes'; then
            $jq -cn --arg h "$help" '{text:"󰂲", class:"off", tooltip:("Bluetooth off\n" + $h)}'
            exit 0
          fi
          names=$($bt devices Connected | cut -d' ' -f3-)
          if [ -n "$names" ]; then
            $jq -cn --arg n "$names" --arg h "$help" '{text:"󰂱", class:"connected", tooltip:("Connected:\n" + $n + "\n" + $h)}'
          else
            $jq -cn --arg h "$help" '{text:"󰂯", class:"on", tooltip:("Bluetooth on, nothing connected\n" + $h)}'
          fi ;;
      esac
    '')

    # Waybar OneDrive indicator: reads the onedrive@onedrive service log and
    # prints status JSON (up to date / syncing / error / stopped).
    (writeShellScriptBin "waybar-onedrive" ''
      unit=onedrive@onedrive
      jq=${pkgs.jq}/bin/jq
      if ! systemctl --user is-active -q "$unit"; then
        $jq -cn '{text:"󰅤", class:"stopped", tooltip:"OneDrive sync is stopped\nRight-click: start it"}'
        exit 0
      fi
      journalctl --user -u "$unit" -n 80 -o json --no-pager 2>/dev/null |
      $jq -sc --argjson now "$(date +%s)" '
        def hm: localtime | strftime("%H:%M");
        map({t: ((.__REALTIME_TIMESTAMP | tonumber) / 1000000), m: (.MESSAGE | tostring)}) as $l
        | "Sync with Microsoft OneDrive is complete|No changes or items" as $donere
        | ($l | map(select(.m | test($donere))) | last) as $done
        | ($l | map(select(.m | test("ERROR|Unable to|failed"))) | last) as $err
        | ($l | last) as $latest
        | ($l | map(select(.m | test("^(Uploading|Downloading|Deleting|Moving)")))
             | reverse
             | map((if (.m | startswith("Uploading")) then "↑ "
                    elif (.m | startswith("Downloading")) then "↓ " else "✕ " end)
                   + (.m | sub(" \\.\\.\\..*$"; "") | sub(".*/"; "") | sub("^[^:]*: "; "")))
             | reduce .[] as $f ([]; if index([$f]) then . else . + [$f] end)
             | .[0:4]) as $files
        | (if $files == [] then "" else "\n\nRecent:\n" + ($files | join("\n")) end) as $recent
        | ("\nClick: live log  Right-click: restart sync") as $help
        | if $err != null and $err.t > ($done.t // 0) then
            {text: "󰧠", class: "error",
             tooltip: ("OneDrive error at " + ($err.t | hm) + ":\n" + ($err.m | .[0:120]) + $recent + $help)}
          elif $latest != null and ($latest.m | test($donere) | not) and ($now - $latest.t) < 20 then
            {text: "󰘿", class: "syncing", tooltip: ("OneDrive syncing…\n" + ($latest.m | .[0:120]) + $recent + $help)}
          else
            {text: "󰅠", class: "idle",
             tooltip: ("OneDrive up to date" + (if $done then " (checked " + ($done.t | hm) + ")" else "" end) + $recent + $help)}
          end'
    '')

    # Screenshots: `screenshot area` (drag a box) or `screenshot full`
    # save to ~/Pictures/Screenshots and copy the image to the clipboard;
    # `screenshot annotate` drags a box and opens it in Satty to mark up,
    # then copy (Ctrl+C) or save (Ctrl+S) to the same folder.
    grim
    slurp
    wl-clipboard
    satty
    # craft-open <app> [files or links...]: runs the Craft app (wordcraft,
    # gridcraft, mailcraft...) the ArtCraft Launcher installed, whatever
    # version it's at now (its path is in the launcher's installed.json).
    (writeShellScriptBin "craft-open" ''
      app="''${1:?usage: craft-open <app> [file or link...]}"
      shift
      path="$(${jq}/bin/jq -r --arg a "$app" '.apps[$a].path // empty' \
        "$HOME/.local/share/artcraft-launcher/installed.json" 2>/dev/null)"
      if [ -z "$path" ] || [ ! -x "$path" ]; then
        echo "craft-open: $app isn't installed; install it from the ArtCraft Launcher" >&2
        command -v notify-send >/dev/null && notify-send "$app isn't installed" "Install it from the ArtCraft Launcher"
        exit 1
      fi
      exec "$path" "$@"
    '')
    (writeShellScriptBin "screenshot" ''
      set -eu
      dir="$HOME/Pictures/Screenshots"
      mkdir -p "$dir"
      file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"
      case "''${1:-area}" in
        area) geom="$(slurp)" || exit 0; grim -g "$geom" "$file" ;;
        full) grim "$file" ;;
        annotate)
          geom="$(slurp)" || exit 0
          grim -g "$geom" - | exec satty --filename - \
            --output-filename "$dir/%Y-%m-%d_%H-%M-%S.png" \
            --copy-command wl-copy --early-exit ;;
        *) echo "usage: screenshot [area|full|annotate]" >&2; exit 1 ;;
      esac
      wl-copy --type image/png < "$file"
      echo "$file"
    '')

    # Power button menu (power.nix makes logind ignore a short press; sway
    # runs this instead). "Cancel" is first, so Enter or Esc on an
    # accidental press does nothing. Holding the button still forces off.
    (writeShellScriptBin "power-menu" ''
      choice=$(printf '%s\n' "Cancel" "Lock" "Suspend" "Restart" "Shut down" |
        ${pkgs.fuzzel}/bin/fuzzel --dmenu --prompt 'power> ' --lines 5 --width 20) || exit 0
      case "$choice" in
        Lock) loginctl lock-session ;;
        Suspend) systemctl suspend-then-hibernate ;;   # hibernates if the battery gets low (power.nix)
        Restart) systemctl reboot ;;
        "Shut down") systemctl poweroff ;;
      esac
    '')
  ] ++ pycharmProjects;

  # Firefox via the NixOS module: installs the wrapFirefox-wrapped build and
  # lets us set policies/prefs/extensions declaratively (programs.firefox.*).
  programs.firefox.enable = true;

  # Bitwarden browser extension, installed automatically in Firefox and
  # Chrome (programs.chromium writes Chrome's policies too).
  programs.firefox.policies.ExtensionSettings."{446900e4-71c2-419f-a6a7-df9c091e268b}" = {
    installation_mode = "normal_installed";
    install_url = "https://addons.mozilla.org/firefox/downloads/latest/bitwarden-password-manager/latest.xpi";
  };
  programs.chromium = {
    enable = true;
    extensions = [ "nngceckbapebfimnlniiiahkandclblb" ]; # Bitwarden
  };

  # OneDrive (abraunegg client): syncs ~/OneDrive in the background from login.
  # One-time setup: run `onedrive` and follow the sign-in prompt, then
  # `systemctl --user start onedrive@onedrive`.
  services.onedrive.enable = true;

  # Steam (also enables 32-bit graphics libraries for games).
  programs.steam.enable = true;

  # gamescope: Valve's Wayland compositor, for Steam and games at the
  # display's full resolution (the Steam client itself is X11 only, so it's
  # drawn at scale 1 and stretched). "Steam (gamescope)" in the launcher runs
  # Big Picture in it; a game alone gets it from its Steam launch options:
  #   gamescope -W 2304 -H 1440 -f -- %command%
  # No capSysNice: bubblewrap (Steam's sandbox) won't run a binary with
  # capabilities, which breaks gamescope in launch options.
  programs.gamescope.enable = true;

  # AppImages (e.g. Open IFC Viewer in ~/Applications): run with appimage-run,
  # or directly / by double-click (binfmt).
  programs.appimage = {
    enable = true;
    binfmt = true;
    # ODA Viewer needed libgpg-error, which appimage-run's environment doesn't have;
    # Open IFC Viewer hasn't been tried without it
    package = pkgs.appimage-run.override {
      extraPkgs = pkgs: [ pkgs.libgpg-error ];
    };
  };

  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;
  };

  programs.thunar = {
    enable = true;
    plugins = with pkgs; [
      thunar-volman
      thunar-archive-plugin
      thunar-vcs-plugin # Git/SVN actions in the right-click menu
    ];
  };
  services.gvfs.enable = true;    # mounting, trash, volman
  services.tumbler.enable = true; # thumbnails
  programs.xfconf.enable = true;  # persist Thunar settings
  programs.dconf.enable = true;   # GTK/dark-mode settings from home-manager

  fonts.packages = with pkgs; [
    #jetbrainsmono
    nerd-fonts.fira-code
    nerd-fonts.droid-sans-mono
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    noto-fonts-monochrome-emoji # one-colour emoji (the crab on the bar for RustRover)
    liberation_ttf
    open-sans # QGIS MaintenanceMap labels
    corefonts # Microsoft's core fonts: Arial, Times New Roman, Verdana, Georgia...
    # Tahoma (regular and bold): Wine's metric-compatible one, alone, as the
    # rest of wine-fonts (Courier, System, Symbol...) would shadow other fonts.
    (runCommand "tahoma-font" { } ''
      install -Dm644 -t $out/share/fonts/truetype \
        ${winePackages.fonts}/share/fonts/truetype/tahoma.ttf \
        ${winePackages.fonts}/share/fonts/truetype/tahomabd.ttf
    '')
    fira-code-symbols
    nerd-fonts.symbols-only # prompt icons for oh-my-posh
    # moocat's cat-headed speech bubble (cata.co's nav icon) as one glyph,
    # U+E000 in "MoocatIcon", for the bar. Made from fonts/moocat-icon.svg:
    # Inkscape stroke-to-path, then FontForge.
    (runCommand "moocat-icon-font" { } ''
      install -Dm644 ${../fonts/moocat-icon.otf} $out/share/fonts/opentype/moocat-icon.otf
    '')
    # Narrower monospace candidates (try: foot -f "<name>:size=11")
    nerd-fonts.iosevka        # "Iosevka Nerd Font Mono"
    nerd-fonts.jetbrains-mono # "JetBrainsMono Nerd Font Mono"
    nerd-fonts.victor-mono    # "VictorMono Nerd Font Mono"
    nerd-fonts.blex-mono      # "BlexMono Nerd Font Mono" (IBM Plex Mono)
    ibm-plex                  # IBM Plex Mono/Sans/Serif, original names
  ];
  # The terminal (foot) uses "monospace"; point it at a Nerd Font so
  # prompt glyphs render instead of boxes.
  fonts.fontconfig.defaultFonts.monospace = [
    "VictorMono Nerd Font Mono"
    "Symbols Nerd Font Mono"
  ];
  # Default proportional font for apps that ask for "sans-serif"
  # (Qt apps, web pages without their own font, etc.).
  fonts.fontconfig.defaultFonts.sansSerif = [
    "IBM Plex Sans"
    "Noto Sans"
  ];

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  # SSH server, for a terminal from another machine (`ssh jwm@salvage.local`).
  # Keys only: no passwords, no root. A machine can log in once its public key
  # (its ~/.ssh/id_ed25519.pub) is in authorizedKeys below.
  services.openssh = {
    enable = true; # port 22, opened in the firewall
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ "jwm" ];
    };
  };
  users.users.jwm.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPygS5Rt3ch5sOPDh68EjBm5bBrc4zExvMOYeEpWKNjj jwmar@sydney" # Sydney (the i9)
  ];

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.11"; # Did you read the comment?

}
