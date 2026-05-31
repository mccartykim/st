{ pkgs ? import <nixpkgs> { }
, stPackage ? pkgs.callPackage ../../default.nix { }
}:

# VM-based terminal render test for st-snazzy.
#
# Adapts the pattern from nixpkgs `nixos/tests/terminal-emulators.nix` but
# targets our actual package (rather than vanilla `pkgs.st`), so it catches
# regressions in our config.def.h generator, schema defaults, or build wiring
# — not just upstream st.
#
# What it does:
#   1. Boot a graphical NixOS VM with our package installed.
#   2. Run a command via the terminal (`report-success` writes a sentinel
#      file); assert it ran. Catches build / launch / shell-exec regressions.
#   3. Run a long-lived command that prints a 256-color ANSI pink background
#      (#FF0087, palette slot 198); screendump the VM and inspect the
#      pixel histogram with imagemagick `convert -define
#      histogram:unique-colors=true`. Asserts our color rendering pipeline
#      paints the requested ANSI color to actual pixels.
#
# Why these two: between them they exercise the whole stack
# (PTY → shell → escape parsing → cell rendering → X11 paint), so any
# regression that breaks visible output (broken patch, schema bug, missing
# dep, terminfo problem) shows up here. This is what `passthru.tests`
# should be running on every version bump.
#
# Out of scope for v1 (future work, see PR follow-ups):
#   - Keystroke injection for clipcopy/clippaste / externalpipe URL handler
#   - Font coverage / mojibake tests (CJK + Nerd Font PUA glyphs sampled
#     against U+FFFD tofu signature)

let
  inherit (pkgs) lib;
  makeTest = (import (pkgs.path + "/nixos/lib/testing-python.nix") {
    inherit (pkgs) system;
    inherit pkgs;
  }).makeTest;

  # 256-color ANSI palette slot 198 → #FF0087 in xterm's default palette.
  # We use background colour because foreground anti-aliasing washes hex
  # exactness; background fills a cell with the exact RGB.
  pinkValue = "#FF0087";
in
makeTest {
  name = "st-snazzy-terminal-render";

  meta = with lib.maintainers; {
    maintainers = [ ];
  };

  nodes.machine = { ... }: {
    imports = [
      (pkgs.path + "/nixos/tests/common/x11.nix")
      (pkgs.path + "/nixos/tests/common/user-account.nix")
    ];

    test-support.displayManager.auto.user = "alice";

    environment.systemPackages = [
      stPackage
      (pkgs.writeShellScriptBin "report-success" ''
        echo 1 > /tmp/term-ran-successfully
        pkill st
      '')
      (pkgs.writeShellScriptBin "display-colour" ''
        # 256-color background pink, repeated. Background avoids
        # anti-aliasing washing the value.
        while :; do
          echo -ne "\e[48;5;198m                   "
          sleep 0.5
        done
      '')
      (pkgs.writeShellScriptBin "run-in-this-term" ''
        sudo -u alice run-in-this-term-wrapped "$1"
      '')
      (pkgs.writeShellScriptBin "run-in-this-term-wrapped" ''
        command="$(which "$1")"
        SHELL="$command" st
      '')
    ];
  };

  enableOCR = true;

  testScript = ''
    import tempfile
    import subprocess

    def histogram_contains(colour):
        with tempfile.NamedTemporaryFile() as tmpin:
            machine.send_monitor_command("screendump {}".format(tmpin.name))
            cmd = (
                'convert {} -define histogram:unique-colors=true '
                '-format "%c" histogram:info:'
            ).format(tmpin.name)
            ret = subprocess.run(cmd, shell=True, capture_output=True)
            if ret.returncode != 0:
                raise Exception(
                    "image analysis failed with exit code {}".format(ret.returncode)
                )
            return colour in ret.stdout.decode("utf-8")

    with subtest("wait for x"):
        start_all()
        machine.wait_for_x()

    with subtest("st runs a command end-to-end"):
        # Synchronous; non-zero exit fails the test.
        machine.execute("run-in-this-term report-success")
        machine.wait_for_file("/tmp/term-ran-successfully")

    with subtest("no pink on screen before we open the terminal"):
        assert (
            not histogram_contains("${pinkValue}")
        ), "Pink was present on the screen before launching the terminal!"

    with subtest("st renders an ANSI 256-colour cell correctly"):
        machine.execute("run-in-this-term display-colour >&2 &")
        machine.wait_until_succeeds(
            "test -e /proc/$(pgrep -x st)/status",
            timeout=20,
        )
        # Give st time to paint at least one frame.
        import time
        time.sleep(3)
        assert (
            histogram_contains("${pinkValue}")
        ), "Expected ANSI palette slot 198 (${pinkValue}) on screen but found none."

    machine.shutdown()
  '';
}
