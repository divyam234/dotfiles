{ homelab }:
assert homelab.services.pipewire.enable;
assert homelab.services.pipewire.pulse.enable;
assert homelab.services.pipewire.alsa.enable;
assert homelab.security.rtkit.enable;
assert builtins.elem "audio" homelab.users.users.bhunter.extraGroups;
assert homelab.users.users.bhunter.linger;
true
