{
  config,
  pkgs,
  ...
}: {
  imports = [
    ./hardware.nix
    ./fingerprint.nix
    ./sops.nix
    ./disk.nix
  ];

  boot.loader = {
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
  };

  exeteres.tpm = {
    enable = true;
    user = "exeteres";
  };

  exeteres.pivyAgent.guid = "3C79FEBBA08048CABF41D4FF82007463";
  exeteres.sshAgentMux.pivy.enable = true;

  sops.secrets.workshop = {
    sopsFile = ./secrets/workshop.json;
    format = "binary";
    owner = "exeteres";
    mode = "0400";
  };

  home-manager.users.exeteres = {
    programs.harness.workshop = {
      enable = true;
      requestBucket = "workshop-rpc-b1g5fd72m0m9pk5h31bm";
      configFile = config.sops.secrets.workshop.path;
    };
    home.packages = [pkgs.rsync pkgs.scrcpy];
  };

  services.touchegg.enable = true;

  networking.hostName = "rebecca";
  system.stateVersion = "26.05";
}
