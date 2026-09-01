{
  description = "bender — one window for all your messengers";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      eachSystem = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # The binary is pure Go: GTK4 and WebKitGTK are dlopen'd at runtime
      # via purego, so nothing is linked and dlopen needs a search path.
      runtimeLibs = pkgs: with pkgs; [ glib gtk4 webkitgtk_6_0 ];
    in
    {
      packages = eachSystem (pkgs: {
        default = self.packages.${pkgs.system}.bender;
        bender = (pkgs.buildGoModule.override { go = pkgs.go_1_27; }) {
          pname = "bender";
          version = self.shortRev or self.dirtyShortRev or "dev";
          src = self;
          vendorHash = "sha256-h9FkFi3SgF448kF2LlDD86EvhpfupEAmTqG7XWB7lNg=";
          subPackages = [ "cmd/bender" ];
          env.CGO_ENABLED = "0";
          ldflags = [
            "-s"
            "-w"
            "-X github.com/pietjan/bender/internal/version.version=${self.shortRev or self.dirtyShortRev or "dev"}"
            "-X github.com/pietjan/bender/internal/version.commit=${self.shortRev or self.dirtyShortRev or "none"}"
            "-X github.com/pietjan/bender/internal/version.date=1970-01-01T00:00:00Z"
          ];

          # wrapGAppsHook4 provides what WebKit and GTK expect from the
          # environment: GIO_EXTRA_MODULES (glib-networking, or every
          # https load fails with TLS errors), gsettings schemas, icon
          # themes, and the gdk-pixbuf loader cache (which also decodes
          # the image/bmp that clipboard pastes bridged from Windows
          # arrive as).
          nativeBuildInputs = [ pkgs.wrapGAppsHook4 ];
          buildInputs = runtimeLibs pkgs ++ [ pkgs.glib-networking ];
          preFixup = ''
            gappsWrapperArgs+=(
              --prefix LD_LIBRARY_PATH : ${pkgs.lib.makeLibraryPath (runtimeLibs pkgs)}
              --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.xdg-utils ]}
            )
          '';

          meta = {
            description = "One window for all your messengers (Rambox/Ferdium alternative)";
            homepage = "https://github.com/pietjan/bender";
            mainProgram = "bender";
            platforms = systems;
          };
        };
      });

      devShells = eachSystem (pkgs: {
        default = pkgs.mkShell {
          packages = [ pkgs.go_1_27 pkgs.glib-networking ] ++ runtimeLibs pkgs;
          # go run / make run/linux need the same dlopen search path the
          # installed wrapper provides.
          LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath (runtimeLibs pkgs);
        };
      });
    };
}
