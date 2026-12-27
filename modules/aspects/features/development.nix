{ den, ... }:
{
  den.aspects.development = {
    includes = with den.aspects; [
      gpg
      stylix
      zellij
      neovim
      modern-unix
      fastfetch
      devtools
      container-tools
      database-tools
      network-tools
      rclone
      bun
      ai
    ];
  };
}
