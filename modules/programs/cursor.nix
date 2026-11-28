{ ... }:
{
  # The nixpkgs attribute is code-cursor. The installed command is `cursor`.
  flake.nixosModules.cursor =
    { pkgs, ... }:
    {
      environment.systemPackages = [
        pkgs.code-cursor
      ];
    };
}
