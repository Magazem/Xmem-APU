# Credits and third-party licences

## The layer (GPL-3.0-or-later)
Xmem-APU is a fork of [VIctory-xmem](https://github.com/lobomfz/VIctory-xmem) (base commit `cd811c1`), itself built on
[VIctory](https://github.com/Marvisak/VIctory) by Marvisak and contributors and the forks credited in its README.
Some of our patches also port upstream xmem commits made after `cd811c1`.

Parts adapted from [LARP](https://github.com/gamingwithhomie/larp) 1.2.4 (GPL-3.0-or-later): the F10 settings menu and
the F7 first-person view (`port_menu.rs`), the LARP key layout (`VICTORY_PORT_KEYS=larp`) and a few memory-layout fixes
(marked "larp" in the patch comments). LARP credits [Darner](https://github.com/tyr0nsur/Darner) (GPL-3.0-or-later).

Our changes are under the same licence: GPL-3.0-or-later, see [LICENSE](LICENSE).

## Shipped in the kit (built by us)
| Part | Licence | Source |
|---|---|---|
| `victory.exe` builds | GPL-3.0-or-later | upstream xmem `cd811c1` + `patches/xmem/` |
| RADV `libvulkan_radeon.so` (Mesa 26.3.1), `libdrm`, `drirc.d` | MIT | Mesa 26.3.1 + xmem's `patches/mesa.patch` + `patches/mesa/` |
| vkd3d-proton `d3d12.dll`, `d3d12core.dll` | LGPL-2.1 | vkd3d-proton `71cae091` + xmem's `patches/vkd3d.patch` + `patches/vkd3d/` |

## Downloaded at install, not shipped (official places, pinned versions, sha256-checked)
| Part | Licence |
|---|---|
| DirectX Shader Compiler v1.9.2609 (`dxcompiler.dll`, `dxil.dll`) | Microsoft (see the release's licence files) |
| `d3dcompiler_47.dll` (mozilla/fxc2) | Microsoft |
| DXVK 3.1.1 `dxgi.dll` | zlib |
| AMD FidelityFX SDK v2.4.0 DLLs (FSR 4 upscaler, frame generation, loader) | AMD FidelityFX SDK licence (binary redistribution, no reverse engineering) |

## Not shipped, not used
Game files, saves, shader caches made from the game, any non-public SDK, AMD's driver DLL `amdxcffx64.dll`.

Not affiliated with the game's publisher, Microsoft or AMD. All trademarks belong to their owners.
