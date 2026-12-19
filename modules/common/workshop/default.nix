{
  config,
  pkgs,
  ...
}: let
  python = pkgs.python3.withPackages (ps: [ps.cryptography]);
  workshop = pkgs.writeShellApplication {
    name = "workshop";
    runtimeInputs = [pkgs.openssh pkgs.rsync pkgs.yandex-cloud];
    text = ''
      export WORKSHOP_CONFIG=${config.sops.secrets.workshop.path}
      exec ${python}/bin/python ${./workshop.py} "$@"
    '';
  };
in {
  home-manager.users.exeteres = {
    home.packages = [workshop pkgs.yandex-cloud pkgs.rsync pkgs.scrcpy];
    programs.harness.settings.instructions = [(toString ./guidance.md)];
  };
}
