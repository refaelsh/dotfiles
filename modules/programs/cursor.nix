{ ... }:
{
  # Cursor editor from the cursor flake input. The command is `cursor`.
  flake.nixosModules.cursor =
    { pkgs, inputs, ... }:
    {
      environment.systemPackages = [
        # Import the expression ourselves and pass extract in place of
        # extractType2. cursor-flake still calls that deprecated alias, which
        # is the same function as appimageTools.extract and warns on every
        # eval. The AppImage URL and hash stay in the flake's sources.json,
        # and the relative import keeps working because the file is loaded
        # from the flake source. Do not use the flake's packages output: that
        # evaluates the alias.
        (pkgs.callPackage (inputs.cursor + "/default.nix") {
          appimageTools = pkgs.appimageTools // {
            extractType2 = pkgs.appimageTools.extract;
          };
        })
      ];
    };
}
