{
  description = "Refael's dotfiles";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    flake-parts.url = "github:hercules-ci/flake-parts";

    import-tree.url = "github:vic/import-tree";

    # Intentionally no nixpkgs.follows for nixvim: upstream tests against its
    # own pin and warns if you override it. The nixvim module leaves
    # programs.nixvim.nixpkgs.useGlobalPackages off so Neovim is built with
    # that same pin. Sharing this system's pkgs is what the release check
    # warns about once nixos-unstable's release moves ahead of Nixvim's pin.
    nixvim.url = "github:nix-community/nixvim";

    wrappers.url = "github:Lassulus/wrappers";
    wrappers.inputs.nixpkgs.follows = "nixpkgs";

    llm-agents.url = "github:numtide/llm-agents.nix";
    llm-agents.inputs.nixpkgs.follows = "nixpkgs";

    # Community packaging of the official amd64 Grok Bot .deb. Upstream does
    # not ship a Linux desktop app; this flake is the NixOS install path.
    grok-bot.url = "github:jordangarrison/grok-bot-flake";
    grok-bot.inputs.nixpkgs.follows = "nixpkgs";

    # Weekly prebuilt nix-index. A hand-run `nix-index` leaves
    # ~/.cache/nix-index/files stale, so command-not-found and comma
    # answer from an old nixpkgs.
    nix-index-database.url = "github:nix-community/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

    # nixpkgs code-cursor trails Cursor releases: its update bot lands a new
    # version every week or two. This flake's Actions job commits a new
    # AppImage URL and hash when Cursor publishes a build. It follows this
    # nixpkgs so the wrapper uses the same libraries as the rest of the
    # system. The package turns Cursor's built-in updater off; a newer
    # version arrives with the next flake input update.
    cursor.url = "github:omarcresp/cursor-flake";
    cursor.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ (inputs.import-tree ./modules) ];

      systems = [ "x86_64-linux" ];
    };
}
