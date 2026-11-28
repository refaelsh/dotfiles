{ inputs, ... }:
{
  flake.nixosModules.nixvim =
    {
      config,
      lib,
      ...
    }:
    {
      # Pull in the official nixvim base module
      imports = [ inputs.nixvim.nixosModules.nixvim ];

      programs.nixvim = {
        imports = [
          ./_auto-cmd.nix
          ./_keymaps.nix
          ./_opts.nix
          ./_plugins
          # vim-nix has to come from Nixvim's package set. The pkgs argument
          # of this host module is nixos-unstable, which is not the pin Nixvim
          # was tested against.
          (
            { pkgs, ... }:
            {
              extraPlugins = [ pkgs.vimPlugins.vim-nix ];
            }
          )
        ];

        # Nixvim's main branch is tested against the nixpkgs pin in its flake.
        # That pin's release can lag nixos-unstable. Turning this on builds
        # Neovim with this system's pkgs, which is the mismatch the release
        # check warns about, and it can break the build.
        nixpkgs.useGlobalPackages = false;

        enable = true;
        defaultEditor = true;
        vimAlias = true;
        viAlias = true;
        enableMan = true;
        colorschemes.dracula-nvim.enable = true;

        performance.byteCompileLua = {
          enable = true;
          configs = true;
          initLua = true;
          nvimRuntime = true;
          plugins = true;
        };

        globals = {
          mapleader = " ";
          maplocalleader = " ";
          have_nerd_font = true;
        };

        extraConfigLua = # lua
          ''
            -- Ensure undodir exists; Neovim will not create it automatically.
            vim.fn.mkdir(vim.o.undodir, "p")

            -- require('org-bullets').setup()
            -- require('colorizer').setup({
            --   -- mode = 'background'
            -- })
          '';
      };
    };
}
