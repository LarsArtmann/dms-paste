{
  description = "dms-paste: PasteBot-style paste workflow for Dux Shell (Quickshell; formerly DankMaterialShell) — clipboard-history parity, modal patches, and the ':s' snippets launcher plugin";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    treefmt-nix.url = "github:numtide/treefmt-nix";
  };

  outputs =
    {
      nixpkgs,
      treefmt-nix,
      self,
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems =
        function: nixpkgs.lib.genAttrs systems (system: function nixpkgs.legacyPackages.${system});
      treefmtEval = forAllSystems (
        pkgs:
        treefmt-nix.lib.evalModule pkgs (_: {
          programs = {
            nixfmt.enable = true;
            statix.enable = true;
          };
          projectRootFile = "flake.nix";
        })
      );

      patchDms = import ./patch.nix;

      # Eval the home-manager module in isolation. The shell's option tree is
      # stubbed as a freeform attrset: the module only ASSIGNS into
      # programs.dank-material-shell.* (the real options are declared by
      # shell's own HM module in the consumer), so the stub is exactly the
      # contract surface this repo owns.
      evalModule =
        extraModules:
        nixpkgs.lib.evalModules {
          modules = [
            {
              options.programs.dank-material-shell = nixpkgs.lib.mkOption {
                type = nixpkgs.lib.types.anything;
                default = { };
              };
            }
            self.homeModules.dms-paste
          ]
          ++ extraModules;
        };

      # Fake Dux Shell packages carrying the upstream-shaped QML the patcher
      # targets. Both upstream packaging layouts are covered, and building
      # patchDms over each exercises every perl/sed/grep guard against
      # realistic text:
      #   - installed: QML under $out/share/quickshell/dms (Dux Shell's own
      #     flake package, patched in postInstall);
      #   - embedded: quickshell/ beside a core/ source root (nixpkgs
      #     dux-shell, which bakes quickshell/ into the binary via
      #     `make sync-shell`, so patch.nix patches it in preBuild).
      #
      # Non-nix formatting gate (markdown/json/yaml/dockerfile). dprint
      # resolves plugins from URLs at runtime, which the build sandbox
      # forbids — so the check swaps every plugin URL for a fetchurl'd
      # store path in a generated config. Bumping a plugin version in
      # dprint.json without adding its hash here fails eval loudly (the
      # attr lookup names the missing URL).
      dprintCheck =
        pkgs:
        let
          config = builtins.fromJSON (builtins.readFile ./dprint.json);
          pluginHashes = {
            "https://plugins.dprint.dev/json-0.23.0.wasm" =
              "sha256-Ph8bfBQn32vYmBoRqqLEZv3o0RFend5MZSEwRYU5RDw=";
            "https://plugins.dprint.dev/g-plane/pretty_yaml-v0.6.0.wasm" =
              "sha256-QKL92nBAMX6xsjUg86AHaaVXHu2wScTKkXXBue66Aa4=";
            "https://plugins.dprint.dev/markdown-0.22.1.wasm" =
              "sha256-SQb7sDiXdzKq4OIW5LC5V+JyL415KCZgzLNtJ90FHxc=";
            "https://plugins.dprint.dev/dockerfile-0.4.1.wasm" =
              "sha256-3JU2sddEiX0TrT0GIfVR+PNiFD+fbQb/B4Hg4El8t5Q=";
          };
          plugins = map (
            url:
            "${pkgs.fetchurl {
              inherit url;
              hash = pluginHashes.${url};
            }}"
          ) config.plugins;
          offlineConfig = pkgs.writeText "dprint.json" (builtins.toJSON (config // { inherit plugins; }));
        in
        pkgs.runCommand "dms-paste-dprint-check" { nativeBuildInputs = [ pkgs.dprint ]; } ''
          cp -r ${self} src
          chmod -R u+w src
          cp ${offlineConfig} src/dprint.json
          export DPRINT_CACHE_DIR="$(mktemp -d)"
          cd src
          # Normalize the generated (compact) config so only real repo
          # files are judged by the check below.
          dprint fmt dprint.json
          dprint check
          touch "$out"
        '';

      fakeInstalledDms =
        pkgs:
        pkgs.stdenv.mkDerivation {
          name = "dms-paste-fixture-installed";
          dontUnpack = true;
          installPhase = ''
            runHook preInstall
            clipDir="$out/share/quickshell/dms/Modals/Clipboard"
            mkdir -p "$clipDir"
            cp ${./tests/fixtures/ClipboardEntry.qml} "$clipDir/ClipboardEntry.qml"
            runHook postInstall
          '';
        };

      fakeEmbeddedDms =
        pkgs:
        pkgs.stdenv.mkDerivation {
          name = "dms-paste-fixture-embedded";
          # Mirrors the nixpkgs dux-shell source root: build happens in
          # core/, the QML source tree is its sibling quickshell/.
          unpackPhase = ''
            mkdir -p source/core source/quickshell/Modals/Clipboard
            # The 2.2 shape, so each layout exercises one upstream expression.
            cp ${./tests/fixtures/ClipboardEntry-2.2.qml} source/quickshell/Modals/Clipboard/ClipboardEntry.qml
            cd source/core
          '';
          # The real package runs `make sync-shell` here; the fixture's job is
          # only to run patchDms' preBuild hook, which must patch the sibling
          # quickshell tree before that sync would bake it into the binary.
          buildPhase = ''
            runHook preBuild
            runHook postBuild
          '';
          installPhase = ''
            # patchDms' preBuild leg must have patched the sibling quickshell
            # tree before the real package's `make sync-shell` would run.
            grep -q 'visible: entryType !== "text"' ../quickshell/Modals/Clipboard/ClipboardEntry.qml
            grep -q 'maximumLineCount: 2' ../quickshell/Modals/Clipboard/ClipboardEntry.qml
            touch "$out"
          '';
        };
    in
    {
      # Composable package patcher: paste-modal density/cleanliness changes
      # for the Dux Shell package (see patch.nix). Chain your own
      # overrideAttrs on top of the result for unrelated patches.
      lib.patchDms = patchDms;

      homeModules = {
        dms-paste = import ./module.nix { pluginSrc = "${self}/plugins/snippets"; };
        default = self.homeModules.dms-paste;
      };

      formatter = forAllSystems (
        pkgs: treefmtEval.${pkgs.stdenv.hostPlatform.system}.config.build.wrapper
      );

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          # Same dprint the `dprint` check builds with, so `nix develop`
          # gives contributors the pinned non-nix formatter (treefmt stays
          # available as `nix fmt` straight from the flake). nodejs runs
          # the plugin-logic harness; qtdeclarative provides qmllint for
          # the QML syntax preflight (tests/qml-preflight.sh).
          packages = [
            pkgs.dprint
            pkgs.nodejs
            pkgs.qt6.qtdeclarative
          ];
        };
      });

      checks = forAllSystems (
        pkgs:
        let
          sys = pkgs.stdenv.hostPlatform.system;
          enabled = evalModule [ { programs.dms-paste.enable = true; } ];
          disabled = evalModule [ { programs.dms-paste.enable = false; } ];
          overridden = evalModule [
            {
              programs.dms-paste.enable = true;
              programs.dank-material-shell.settings.clipboardEnterToPaste = false;
            }
          ];
          dms = enabled.config.programs.dank-material-shell;
        in
        {
          formatting = treefmtEval.${sys}.config.build.check self;

          module-contract =
            pkgs.runCommand "dms-paste-module-contract"
              {
                pluginRegistered = toString (dms.plugins ? "paste-snippets");
                srcCarriesPluginJson = toString (
                  builtins.pathExists (dms.plugins.paste-snippets.src + "/plugin.json")
                );
                snippetsDirWired = toString (
                  dms.plugins.paste-snippets.settings.snippetsDir == "~/.local/share/snippets"
                );
                maxHistoryWired = toString (dms.clipboardSettings.maxHistory or null == 100000);
                clipboardSizeWired = toString (dms.settings.clipboardSize or null == "large");
                enterToPasteWired = toString (dms.settings.clipboardEnterToPaste or false);
                clickToPasteWired = toString (dms.settings.clipboardClickToPaste or false);
                visibleActionsWired = toString (dms.settings.clipboardVisibleEntryActions or [ ] == [ "pin" ]);
                noOpWhenDisabled = toString (!(disabled.config.programs.dank-material-shell ? plugins));
                overrideWins = toString (
                  overridden.config.programs.dank-material-shell.settings.clipboardEnterToPaste == false
                );
              }
              ''
                [ "$pluginRegistered" = "1" ] || { echo "FAIL: plugin not registered when enabled"; exit 1; }
                [ "$srcCarriesPluginJson" = "1" ] || { echo "FAIL: plugin src does not point at the plugin directory"; exit 1; }
                [ "$snippetsDirWired" = "1" ] || { echo "FAIL: snippetsDir not wired into plugin settings"; exit 1; }
                [ "$maxHistoryWired" = "1" ] || { echo "FAIL: clipboardSettings.maxHistory missing"; exit 1; }
                [ "$clipboardSizeWired" = "1" ] || { echo "FAIL: settings.clipboardSize missing"; exit 1; }
                [ "$enterToPasteWired" = "1" ] || { echo "FAIL: clipboardEnterToPaste missing"; exit 1; }
                [ "$clickToPasteWired" = "1" ] || { echo "FAIL: clipboardClickToPaste missing"; exit 1; }
                [ "$visibleActionsWired" = "1" ] || { echo "FAIL: clipboardVisibleEntryActions missing"; exit 1; }
                [ "$noOpWhenDisabled" = "1" ] || { echo "FAIL: module leaks assignments when disabled"; exit 1; }
                [ "$overrideWins" = "1" ] || { echo "FAIL: consumer override does not beat the mkDefault baseline"; exit 1; }
                touch "$out"
              '';

          # Real builds of patchDms over both fixture layouts: the grep guards
          # inside patch-clipboard.sh fail these builds if the patcher or its
          # anchors regress. Drift self-test legs then prove the guards bite:
          # a doctored anchor must make the patcher fail, not no-op.
          patch-contract =
            pkgs.runCommand "dms-paste-patch-contract"
              {
                nativeBuildInputs = [
                  pkgs.perl
                  pkgs.gnused
                  pkgs.gnugrep
                ];
                installed = patchDms pkgs (fakeInstalledDms pkgs);
                embedded = patchDms pkgs (fakeEmbeddedDms pkgs);
              }
              ''
                grep -q 'visible: entryType !== "text"' "$installed/share/quickshell/dms/Modals/Clipboard/ClipboardEntry.qml"
                grep -q 'maximumLineCount: 2' "$installed/share/quickshell/dms/Modals/Clipboard/ClipboardEntry.qml"
                # The embedded leg asserted its own tree in installPhase; the
                # derivation would not evaluate here if it had not built.

                # One golden leg per upstream shape (2.1.2, 2.2-beta).
                ${nixpkgs.lib.concatMapStrings
                  (shape: ''
                    worked="$(mktemp -d)"
                    mkdir -p "$worked/Clipboard"
                    cp ${./tests/fixtures + "/${shape}.qml"} "$worked/Clipboard/ClipboardEntry.qml"
                    sh ${./patch-clipboard.sh} "$worked/Clipboard"
                    grep -q 'visible: entryType !== "text"' "$worked/Clipboard/ClipboardEntry.qml"
                    grep -q 'maximumLineCount: 2' "$worked/Clipboard/ClipboardEntry.qml"
                    # Idempotent: a second run must not duplicate the visible line.
                    sh ${./patch-clipboard.sh} "$worked/Clipboard"
                    [ "$(grep -c 'visible: entryType !== "text"' "$worked/Clipboard/ClipboardEntry.qml")" = "1" ]
                    # Golden file: the output must equal the committed expected
                    # result byte for byte. The greps above only prove a string is
                    # present; this proves WHERE it landed. (The first anchor
                    # revision inserted `visible:` inside the JS binding block —
                    # every grep still passed, only a diff catches that.)
                    diff -u ${./tests/fixtures + "/${shape}.patched.qml"} "$worked/Clipboard/ClipboardEntry.qml"
                  '')
                  [
                    "ClipboardEntry"
                    "ClipboardEntry-2.2"
                  ]
                }

                # Golden self-test: move the inserted line above the binding's
                # close brace (the "inside the JS block" shape: it parses but
                # does nothing) — the diff MUST reject it.
                wrong="$(mktemp -d)"
                cp ${./tests/fixtures/ClipboardEntry.patched.qml} "$wrong/ClipboardEntry.qml"
                chmod u+w "$wrong/ClipboardEntry.qml"
                perl -0pi -e 's/(\n                \}\n)(                visible: entryType !== "text"\n)/$2$1/' "$wrong/ClipboardEntry.qml"
                if diff -u ${./tests/fixtures/ClipboardEntry.patched.qml} "$wrong/ClipboardEntry.qml" >/dev/null 2>&1; then
                  echo "FAIL: golden diff accepted the wrong-position insertion (self-test leg broken?)"
                  exit 1
                fi

                # Drift leg 1: caption anchor renamed upstream.
                drift="$(mktemp -d)"
                mkdir -p "$drift/caption"
                cp ${./tests/fixtures/ClipboardEntry.qml} "$drift/caption/ClipboardEntry.qml"
                chmod u+w "$drift/caption/ClipboardEntry.qml"
                sed -i 's/switch (entryType)/switch (entryKind)/' "$drift/caption/ClipboardEntry.qml"
                if sh ${./patch-clipboard.sh} "$drift/caption" >/dev/null 2>&1; then
                  echo "FAIL: patcher accepted a renamed caption anchor (drift guard broken?)"
                  exit 1
                fi

                # Drift leg 2: preview anchor rewritten upstream.
                mkdir -p "$drift/preview"
                cp ${./tests/fixtures/ClipboardEntry.qml} "$drift/preview/ClipboardEntry.qml"
                chmod u+w "$drift/preview/ClipboardEntry.qml"
                sed -i 's/maximumLineCount: entryType === "long_text".*/maximumLineCount: 7/' "$drift/preview/ClipboardEntry.qml"
                if sh ${./patch-clipboard.sh} "$drift/preview" >/dev/null 2>&1; then
                  echo "FAIL: patcher accepted a rewritten preview anchor (drift guard broken?)"
                  exit 1
                fi

                # Drift leg 3: the 2.2 preview expression rewritten again.
                mkdir -p "$drift/preview22"
                cp ${./tests/fixtures/ClipboardEntry-2.2.qml} "$drift/preview22/ClipboardEntry.qml"
                chmod u+w "$drift/preview22/ClipboardEntry.qml"
                sed -i 's/Theme.densityLevel > -2/Theme.densityLevel > -1/' "$drift/preview22/ClipboardEntry.qml"
                if sh ${./patch-clipboard.sh} "$drift/preview22" >/dev/null 2>&1; then
                  echo "FAIL: patcher accepted a rewritten 2.2 preview anchor (drift guard broken?)"
                  exit 1
                fi

                # Mixed leg: the 2.1.2 caption shape with the 2.2 preview line
                # (a partial upstream rollout) must still patch cleanly.
                mixed="$(mktemp -d)/Clipboard"
                mkdir -p "$mixed"
                cp ${./tests/fixtures/ClipboardEntry-2.2.patched.qml} "$mixed/ClipboardEntry.qml"
                chmod u+w "$mixed/ClipboardEntry.qml"
                if sh ${./patch-clipboard.sh} "$mixed" >/dev/null 2>&1; then
                  echo "note: already-patched 2.2 tree accepted (idempotence)"
                else
                  echo "FAIL: patcher rejected an already-patched 2.2 tree"
                  exit 1
                fi

                # Missing-file leg: an empty directory is not a patch target.
                mkdir -p "$drift/empty"
                if sh ${./patch-clipboard.sh} "$drift/empty" >/dev/null 2>&1; then
                  echo "FAIL: patcher accepted a directory without ClipboardEntry.qml"
                  exit 1
                fi
                touch "$out"
              '';

          # dprint check over the repo (see dprintCheck above).
          dprint = dprintCheck pkgs;

          # The FEATURES.md summary counts are re-derived from the table;
          # the derivation also proves the gate bites by running it against
          # a doctored copy that must fail.
          features-counts = pkgs.runCommand "dms-paste-features-counts" { } ''
            bash ${./tests/features-counts.sh} ${self}/FEATURES.md
            doctored="$(mktemp -d)/FEATURES.md"
            # Off-by-one the declared total so the doctoring never depends
            # on the literal counts text staying in sync with this check.
            awk '/^Counts \(/ && !done {
              if (match($0, /: [0-9]+/))
                $0 = substr($0, 1, RSTART + 1) (substr($0, RSTART + 2, RLENGTH - 2) + 1) substr($0, RSTART + RLENGTH)
              done = 1
            } { print }' ${self}/FEATURES.md > "$doctored"
            if bash ${./tests/features-counts.sh} "$doctored" >/dev/null 2>&1; then
              echo "FAIL: counts gate accepted a doctored summary (self-test leg broken?)"
              exit 1
            fi
            # Sentence leg: swap a row to BROKEN and keep the numeric counts
            # consistent — the numeric gate passes, so only the now-false
            # "no BROKEN" sentence claim can (and must) fail the gate.
            lied="$(mktemp -d)/FEATURES.md"
            awk '
              !rowdone && /\| PARTIALLY_FUNCTIONAL / { sub(/\| PARTIALLY_FUNCTIONAL /, "| BROKEN "); rowdone = 1 }
              /^Counts \(/ { sub(/1 PARTIALLY_FUNCTIONAL/, "1 BROKEN") }
              { print }
            ' ${self}/FEATURES.md > "$lied"
            if bash ${./tests/features-counts.sh} "$lied" >/dev/null 2>&1; then
              echo "FAIL: counts gate accepted a stale no-BROKEN sentence claim (sentence leg broken?)"
              exit 1
            fi
            touch "$out"
          '';

          # Node harness over the plugin's pure logic (the exact
          # SnippetsLogic.js the QML launcher imports): scoring tiers,
          # slugify, the framed scan round-trip incl. TOO_LARGE, recency.
          plugin-logic = pkgs.runCommand "dms-paste-plugin-logic" { nativeBuildInputs = [ pkgs.nodejs ]; } ''
            node ${./tests/plugin-logic/run-tests.mjs} ${./plugins/snippets/SnippetsLogic.js}
            touch "$out"
          '';

          # Manifest + launcher-API contract, the two surfaces qmllint cannot
          # see: plugin.json against the vendored upstream schema, and the QML
          # the shell actually calls (Item root, signal itemsChanged, the
          # three functions, scheme-prefixed item icons, plus the house rules
          # no-wtype / trash-not-rm / chmod 600). Doctored copies prove each
          # leg bites.
          plugin-contract =
            pkgs.runCommand "dms-paste-plugin-contract"
              {
                nativeBuildInputs = [
                  (pkgs.python3.withPackages (ps: [ ps.jsonschema ]))
                  pkgs.nodejs
                ];
              }
              ''
                schema=${./tests/fixtures/plugin-schema-2.1.2.json}
                # The one deliberate deviation: this plugin's published id is
                # hyphenated while the schema asks for camelCase. Renaming it
                # touches consumer config, the settings key and the state file
                # name, so it is a migration decision (TODO_LIST), not a fix.
                python3 ${./tests/plugin-manifest-check.py} "$schema" ${./plugins/snippets/plugin.json} \
                  --id-pattern '^[a-z][a-z0-9-]*$'
                node ${./tests/plugin-contract.mjs} ${./plugins/snippets}

                doctored="$(mktemp -d)"
                chmod -R u+w "$doctored"

                # Leg 1: a manifest without the v2-required `capabilities`.
                cp -r ${./plugins/snippets} "$doctored/leg1"
                chmod -R u+w "$doctored/leg1"
                python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d.pop("capabilities", None); json.dump(d, open(p,"w"))' "$doctored/leg1/plugin.json"
                if python3 ${./tests/plugin-manifest-check.py} "$schema" "$doctored/leg1/plugin.json" >/dev/null 2>&1; then
                  echo "FAIL: schema gate accepted a manifest without capabilities"
                  exit 1
                fi

                # Leg 2: QtObject root (the v1 shape that has no children).
                cp -r ${./plugins/snippets} "$doctored/leg2"
                chmod -R u+w "$doctored/leg2"
                sed -i 's/^Item {$/QtObject {/' "$doctored/leg2/SnippetsLauncher.qml"
                if node ${./tests/plugin-contract.mjs} "$doctored/leg2" >/dev/null 2>&1; then
                  echo "FAIL: surface gate accepted a QtObject root"
                  exit 1
                fi

                # Leg 3: a bare icon name (draws nothing in v2).
                cp -r ${./plugins/snippets} "$doctored/leg3"
                chmod -R u+w "$doctored/leg3"
                sed -i 's/icon: "material:save"/icon: "save"/' "$doctored/leg3/SnippetsLauncher.qml"
                if node ${./tests/plugin-contract.mjs} "$doctored/leg3" >/dev/null 2>&1; then
                  echo "FAIL: surface gate accepted a scheme-less item icon"
                  exit 1
                fi

                # Leg 4: dropped itemsChanged signal (stale results forever).
                cp -r ${./plugins/snippets} "$doctored/leg4"
                chmod -R u+w "$doctored/leg4"
                sed -i '/^    signal itemsChanged()$/d' "$doctored/leg4/SnippetsLauncher.qml"
                if node ${./tests/plugin-contract.mjs} "$doctored/leg4" >/dev/null 2>&1; then
                  echo "FAIL: surface gate accepted a component without itemsChanged"
                  exit 1
                fi
                touch "$out"
              '';

          # qmllint parse gate over every plugin .qml (syntax errors fail
          # the build; type resolution is disabled — see the script header).
          qml-preflight =
            pkgs.runCommand "dms-paste-qml-preflight"
              {
                nativeBuildInputs = [
                  pkgs.qt6.qtdeclarative
                  pkgs.perl
                  pkgs.gnused
                  pkgs.gnugrep
                ];
              }
              ''
                bash ${./tests/qml-preflight.sh} ${./plugins/snippets}
                # Upstream-shaped fixtures parse-check under the same gate.
                bash ${./tests/qml-preflight.sh} ${./tests/fixtures}
                # The patched fixture must still parse: the patch legs edit
                # QML bindings, so a malformed insertion fails here.
                ${nixpkgs.lib.concatMapStrings
                  (shape: ''
                    patched="$(mktemp -d)"
                    cp ${./tests/fixtures + "/${shape}.qml"} "$patched/ClipboardEntry.qml"
                    sh ${./patch-clipboard.sh} "$patched"
                    bash ${./tests/qml-preflight.sh} "$patched"
                  '')
                  [
                    "ClipboardEntry"
                    "ClipboardEntry-2.2"
                  ]
                }
                # Self-test: a parse-broken file must fail the same script.
                broken="$(mktemp -d)"
                printf 'Item {\n  broken here\n' > "$broken/Broken.qml"
                if bash ${./tests/qml-preflight.sh} "$broken" >/dev/null 2>&1; then
                  echo "FAIL: qml preflight accepted a parse-broken file (self-test leg broken?)"
                  exit 1
                fi
                touch "$out"
              '';

          # FEATURES.md Evidence anchors resolve: every path:line citation
          # (incl. :line continuations and a-b ranges) must cite an existing
          # file and a non-blank line, backticked symbol claims must occur
          # within ±5 lines of the cite, and every feature row must carry at
          # least one line anchor. Two doctored copies prove the legs bite.
          anchors = pkgs.runCommand "dms-paste-anchors" { } ''
            bash ${./tests/anchors.sh} ${self}/FEATURES.md ${self}
            bad_line="$(mktemp -d)/FEATURES.md"
            sed 's/SnippetsLogic\.js:31/SnippetsLogic.js:9988/' ${self}/FEATURES.md > "$bad_line"
            if bash ${./tests/anchors.sh} "$bad_line" ${self} >/dev/null 2>&1; then
              echo "FAIL: anchors gate accepted a bogus line number (self-test leg broken?)"
              exit 1
            fi
            bad_sym="$(mktemp -d)/FEATURES.md"
            sed 's/getPasteArgs/getPasteArgz/g' ${self}/FEATURES.md > "$bad_sym"
            if bash ${./tests/anchors.sh} "$bad_sym" ${self} >/dev/null 2>&1; then
              echo "FAIL: anchors gate accepted a bogus symbol claim (self-test leg broken?)"
              exit 1
            fi
            touch "$out"
          '';
        }
      );
    };
}
