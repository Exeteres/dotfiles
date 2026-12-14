{
  config,
  lib,
  pkgs,
  ...
}: {
  imports = [
    ./minimal.nix
    ./other/boot.nix
    ./other/i18n.nix
    ./other/sound.nix
    ./other/timezone.nix
    ./other/vpn.nix
    ./other/smartcard.nix
  ];

  services.flatpak.enable = true;
  hardware.keyboard.qmk.enable = true;

  virtualisation.docker = {
    enable = true;
    daemon.settings = {
      mtu = 1280;
      registry-mirrors = ["https://mirror.gcr.io"];
    };
  };

  virtualisation.podman.enable = true;

  networking = {
    firewall.allowedTCPPorts = [8080 6768];
    nameservers = ["127.0.0.1"];
    resolvconf.extraConfig = "resolv_conf_local_only=YES";
    networkmanager.dns = "none";
  };

  services.dnsproxy = {
    enable = true;
    flags = [
      "--listen=127.0.0.1"
      "--upstream-mode=parallel"
      # DoH stamps include the IP and TLS hostname to avoid bootstrap DNS.
      # Mullvad: https://dns.mullvad.net/dns-query (194.242.2.2)
      "--upstream=sdns://AgAAAAAAAAAACzE5NC4yNDIuMi4yAA9kbnMubXVsbHZhZC5uZXQKL2Rucy1xdWVyeQ"
      # Quad9 unfiltered: https://dns10.quad9.net/dns-query (9.9.9.10)
      "--upstream=sdns://AgAAAAAAAAAACDkuOS45LjEwAA9kbnMxMC5xdWFkOS5uZXQKL2Rucy1xdWVyeQ"
      "--timeout=4s"
      "--pending-requests-enabled"
      "--cache"
      "--cache-size=16777216"
      # Refresh expired entries in the background across network changes.
      "--cache-optimistic"
      "--optimistic-max-age=1h"
      "--optimistic-answer-ttl=10s"
    ];
  };
  systemd.services.dnsproxy = {
    after = lib.mkForce ["network.target"];
    before = ["nss-lookup.target"];
    wantedBy = ["nss-lookup.target"];
    serviceConfig.RestartSec = lib.mkForce 1;
  };

  boot.kernelPackages = pkgs.linuxPackages_zen;

  boot.loader = {
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
    efi.efiSysMountPoint = "/boot";
  };

  boot.supportedFilesystems = ["ntfs"];

  home-manager.useGlobalPkgs = true;

  services.earlyoom.enable = true;

  environment.persistence = lib.mkIf config.exeteres.disk.enable {
    "/persistent".directories = [
      "/var/lib/docker"
      "/var/lib/containers"
      "/var/lib/flatpak"
      "/var/lib/wg-feed"
    ];
  };
}
