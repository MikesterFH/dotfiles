{ pkgs, ... }:

{
  nixpkgs.hostPlatform = "aarch64-darwin";

  system.primaryUser = "michi";
  system.stateVersion = 7;

  # Official installer on macOS 15+ uses GID 350 for nixbld.
  ids.gids.nixbld = 350;

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    trusted-users = [ "@admin" ];
    # Let the linux-builder VM fetch from cache.nixos.org itself.
    builders-use-substitutes = true;
  };

  # --- aarch64-linux builder (saunaController only) -------------------------
  # The VM is NOT run as a launchd service here. It is started on demand from
  # the saunaController repo (`nix run .#linux-builder` in system/os, or the
  # provisioning TUI, which also stops it again). This only registers it, so
  # aarch64-linux builds go to 127.0.0.1:31022 when the VM is up; Darwin
  # builds never touch it.
  nix.distributedBuilds = true;
  nix.buildMachines = [{
    hostName = "127.0.0.1:31022";
    sshUser = "builder";
    protocol = "ssh-ng";
    sshKey = "/etc/nix/builder_ed25519";
    system = "aarch64-linux";
    maxJobs = 4;
    speedFactor = 1;
    supportedFeatures = [ "big-parallel" ];
  }];

  # Fixed host key of nixpkgs' darwin.linux-builder
  # (nixos/modules/profiles/keys/ssh_host_ed25519_key.pub).
  programs.ssh.knownHosts.linux-builder = {
    hostNames = [ "[127.0.0.1]:31022" ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJBWcxb/Blaqt1auOtE+F8QUWrUotiC5qBJ+UuEWdVCb";
  };

  # Sauna Pi (taken over from the old hand-written /etc/ssh/ssh_known_hosts).
  programs.ssh.knownHosts.raspi = {
    hostNames = [ "raspi" ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJNV8ddEDhWawS3cQHF8Pe7MYHh/C/hHAxIbrapbCRLO";
  };

  # --- Store maintenance ----------------------------------------------------
  nix.gc = {
    automatic = true;
    interval = { Weekday = 0; Hour = 3; Minute = 15; };
    options = "--delete-older-than 14d";
  };
  nix.optimise.automatic = true;

  # --- macOS ----------------------------------------------------------------
  security.pam.services.sudo_local.touchIdAuth = true;

  programs.zsh.enable = true;
}
