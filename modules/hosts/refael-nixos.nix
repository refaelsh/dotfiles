{ lib, inputs, ... }:
{
  # ── Automatic dendritic aggregator (no manual imports ever again) ──
  flake.nixosModules.nixos =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = lib.attrValues (removeAttrs inputs.self.nixosModules [ "nixos" ]);
    };

  # ── The actual NixOS host ──
  flake.nixosConfigurations.myNixos = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    specialArgs = { inherit inputs; };

    modules = [
      # One line = all your features (brave, ghostty, starship, git, etc.) are pulled in automatically
      inputs.self.nixosModules.nixos

      # KBDD overlay
      ({ ... }:
      let
        # This overlay applies only to Nixvim's package set. The host
        # nixpkgs ships a fixed cmake-format recipe. Nixvim builds Neovim
        # from its own nixpkgs pin while
        # programs.nixvim.nixpkgs.useGlobalPackages is false. That pin's
        # cmake-language-server install checks need cmake-format from the
        # same pin, which still has the broken recipe.
        cmakeFormatOverlay =
          _final: prev:
          let
            lib = prev.lib;
            # cmake-language-server takes this top-level package. It is not
            # an attribute of python3Packages, so the override belongs here
            # rather than in pythonPackagesExtensions.
            cmakeFormatExpr = builtins.readFile (prev.path + "/pkgs/by-name/cm/cmake-format/package.nix");
            # The PyPI wheel installs distribution metadata named cmakelang.
            # The derivation pname is cmake-format, so the metadata check
            # cannot find cmake-format and the build fails. Build the GitHub
            # source instead, keep the first setup() call, and rename that
            # distribution to cmake-format. The import name stays cmakelang.
            # Do this only while Nixvim's nixpkgs pin still fetches the
            # cmakelang wheel. Evaluation stops once that pin no longer
            # fetches the wheel, so this overlay is deleted with the fix.
            cmakeFormatFetchesCmakelangWheel =
              lib.hasInfix "fetchPypi" cmakeFormatExpr
              && lib.hasInfix ''pname = "cmakelang"'' cmakeFormatExpr;
          in
          {
            cmake-format = lib.throwIf (!cmakeFormatFetchesCmakelangWheel) ''
              Nixvim's nixpkgs pin no longer fetches a cmakelang wheel for cmake-format.
              Delete the cmake-format overlay in modules/hosts/refael-nixos.nix.
            '' (prev.python3Packages.buildPythonApplication {
              pname = "cmake-format";
              version = "0.6.13";
              pyproject = true;

              src = prev.fetchFromGitHub {
                owner = "cheshirekow";
                repo = "cmake_format";
                tag = "v0.6.13";
                hash = "sha256-bJMO+ijy1kUzGrmrUbkETsUpMU5rYE9KOksRqMt7CYs=";
              };

              # The repository setup.py calls setup() once per published
              # distribution. A PEP 517 build accepts one call. The first
              # call installs the module and the console scripts.
              postPatch = ''
                awk '/^setup\(/ { count++; if (count == 2) exit } { print }' setup.py > setup.py.tmp
                mv setup.py.tmp setup.py
                substituteInPlace setup.py \
                  --replace-fail \
                    'name="cmakelang"' \
                    'name="cmake-format"'
              '';

              build-system = [ prev.python3Packages.setuptools ];

              dependencies = with prev.python3Packages; [
                jinja2
                pyyaml
                six
              ];

              pythonImportsCheck = [ "cmakelang" ];

              nativeInstallCheckInputs = [ prev.versionCheckHook ];
              doInstallCheck = true;

              meta = prev.cmake-format.meta;
            });
          };
      in
      {
        nixpkgs.overlays = [
          (
            final: prev:
            let
              lib = prev.lib;

              # Read the nixpkgs expressions directly. Looking these facts up
              # on python3Packages from this overlay loops: that set is built
              # from pythonPackagesExtensions.
              pyExpr = name: builtins.readFile (prev.path + "/pkgs/development/python-modules/${name}/default.nix");
              srText = pyExpr "speechrecognition";
              # speechrecognition's OpenAI tests mock httpx via respx. openai
              # links httpx2, so the mock misses, the test tries a real DNS
              # lookup, and the sandbox fails it with APIConnectionError.
              # markitdown's install checks depend on that package, and the
              # markitdown command on PATH does not ship the extra. Skip the
              # checks only while that mismatch remains. Evaluation stops
              # once the tests are disabled, respx mocks httpx2, or openai
              # stops using httpx2, so this skip is deleted with the fix.
              openaiWhisperTestsDisabled = lib.any (name: lib.hasInfix name srText) [
                "test_transcribe_with_openai_whisper"
                "test_transcribe_with_specified_language"
                "test_transcribe_with_specified_prompt"
              ];
              speechrecognitionTestsFixed =
                openaiWhisperTestsDisabled
                || lib.hasInfix "httpx2" (pyExpr "respx")
                || !(lib.hasInfix "httpx2" (pyExpr "openai"));
            in
            {
              kbdd = prev.kbdd.overrideAttrs (old: {
                src = prev.fetchFromGitHub {
                  owner = "qnikst";
                  repo = "kbdd";
                  rev = "b87e44afd5859157245eee22b11827605bfa09b9";
                  hash = "sha256-cbMcB6jgssfMUjemBOiE06zJK2TbzOWt1Rvt41V33Mo=";
                };
              });

              pythonPackagesExtensions = lib.throwIf speechrecognitionTestsFixed ''
                nixpkgs no longer needs the markitdown check skip. The
                speechrecognition OpenAI tests are disabled, respx mocks
                httpx2, or openai no longer uses httpx2. Delete the
                markitdown override in modules/hosts/refael-nixos.nix.
              '' (
                prev.pythonPackagesExtensions
                ++ [
                  (
                    pyFinal: pyPrev: {
                      markitdown = pyPrev.markitdown.overridePythonAttrs (_old: {
                        doCheck = false;
                      });
                    }
                  )
                ]
              );
            }
          )
        ];

        programs.nixvim.nixpkgs.overlays = [ cmakeFormatOverlay ];
      })
    ];
  };
}
