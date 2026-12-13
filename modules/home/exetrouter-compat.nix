exetrouter: let
  source = exetrouter + "/nix/opencode.nix";
in {
  disabledModules = [source];
  imports = [
    (args @ {
      config,
      lib,
      pkgs,
      ...
    }: let
      # ExetRouter v0.13.0's guard predates the 2.5.1 build verified for Rune.
      upstream = import source args;
      version = config.programs.opencode.package.version or "0";
      verified = builtins.match "2[.]5[.]1([+][0-9A-Za-z-]+([.][0-9A-Za-z-]+)*)?" version != null;
      extend = check:
        if lib.hasPrefix "programs.opencode.exr requires programs.opencode.package to provide OpenCode V2 2.2.x or 2.3.x " check.message
        then
          check
          // {
            assertion = check.assertion || verified;
            message = check.message + " This workstation also supports OpenCode 2.5.1.";
          }
        else check;
    in
      lib.recursiveUpdate upstream {
        config.content.assertions = map extend upstream.config.content.assertions;
      })
  ];
}
