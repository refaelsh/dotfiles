{ ... }:
{
  # The editor's nixpkgs attribute is code-cursor. Its command is `cursor`.
  # cursor-cli is the separate terminal agent. Its command is `cursor-agent`.
  flake.nixosModules.cursor =
    { pkgs, ... }:
    {
      environment.systemPackages = [
        pkgs.code-cursor
        pkgs.cursor-cli
      ];
    };
}
