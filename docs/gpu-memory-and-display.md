# GPU memory, Metal fixes and the external display (2026-12-11)

## Unified memory

**2026-12-27, relish-gpu 396 (not tested yet):** done in the driver, not the kernel. See relish-gpu's `darwin_bo.c`, `um_bo_new`. What follows is the first
attempt, with the driver before relish-gpu.

What we have: `sweet_gpu.c` builds real GPU page tables (`redwood_gpu_map`, `sweet_gpu_map_at` map 4 KiB pages one by one),
and `BoMap` in SweetAccelerator.cpp already maps any IOMemoryDescriptor segment by segment (imports are the client's own
XNU pages). So the GPU does not need contiguous or carved memory: unified memory is a kernel allocation change, not an
SMMU rewrite.

Step 1 (done, default off, not built or tested yet): `BoAlloc` falls back to XNU pages when the pool has no run long enough.
- Boot option "GPU memory from system RAM (test)" (`sweetgpuum=2`; `sweetgpuum=1` = only when the pool is full), or `sudo sysctl -w kern.sweet_gpu_um=1` at run time
- `sysctl kern.sweet_gpu_um_bytes`: XNU memory held by GPU buffers right now
- Pages: IOBufferMemoryDescriptor (wired), zeroed, cleaned + invalidated to PoC, then mapped write-combined for the client
  and non-cacheable for the GPU, like pool memory. Per-process caps (`sweetgpucap`, `kern.sweet_gpu_cap_mb`) still apply
- Pool memory is still used first; rings, firmware, scanout and the M2 scaler stay on the pool

Test: boot with the option, open the App Store and other heavy apps, then
`sysctl kern.sweet_gpu_um_bytes kern.sweet_gpu_cap_mb` and look for corruption (stale tiles = a cache problem).

Steps 2 and 3 as one test (written 2026-12-11, untested): `build.sh -gpuum` gives the pool's high range to XNU
(mkadt `--gpuum`: 10 GiB XNU window 0x1_00000000-0x3_80000000 on 12 GB, pool 967 MiB low only on hotdogg) and sets
`/sweet-gpu unified-memory = 2` in the device tree, the same as `sweetgpuum=2` (client buffers from XNU pages first, pool as the fallback). `kern.sweet_gpu_um_stats` counts
XNU-page buffers, pool buffers, failed XNU allocations and refusals; `kern.sweet_gpu_pool` shows the pool.
relish9 result: 10 GiB for macOS worked; with buffers from XNU pages the wallpaper was gone and there was corruption.
Cause: an IOBufferMemoryDescriptor's cache mode is set when it is made, so the client's mapping was cacheable. relish10
made the buffer write-combined: 6 allocations failed and the boot stopped at the logo. relish11: the pages come from a
cacheable IOBufferMemoryDescriptor kept by the kernel (zeroed, cleaned to PoC, never touched again) and the buffer is a
physical-ranges descriptor over them, mapped exactly like pool memory. `kern.sweet_gpu_um_wc=0` = relish9 behaviour.
relish11: 677 of 1148 of those kernel buffers failed, and IOSurface creation (the same kind of kernel buffer) then failed
in WindowServer (WSIOSurfaceDebugTallyAndAbort): the kernel's shared-data VA range is the likely limit. relish12: the pages
belong to the client task (pageable there, wired by prepare(), no kernel VA, counted in the app's footprint), cleaned
to PoC by physical address; failure reasons in `kern.sweet_gpu_um_stats` and the kernel log.

Parked 2026-12-11 (back to the 8 GiB layout, no -gpuum): relish12 ran everything from XNU pages with no failures and no
crash, but the wallpaper was black (grey and flickering after a WallpaperAgent restart in mode 1) and GPU drawing in
general had problems: treat XNU-page buffers as not working yet, not only the wallpaper. Next: relish13 sends
`rq->contiguous` buffers to the pool and counts them (in the source, not built).

Later: step 2: prefer XNU pages for every client buffer (pool only for the kernel's own uses); add a global ceiling
(`kern.sweet_gpu_um_max_mb`) and count GPU memory in the process footprint (jetsam).
Step 3: shrink the pool in mkadt (`pool-ranges`) and give that RAM to XNU (hw.memsize toward 12 GB on hotdogg).

## Metal: the WindowServer abort in nmb_texture_new

The driver side already fails gracefully: `nmb_texture_new` runs in `guard()` (catch_unwind, panic=unwind), and the
frontend returns nil with a "texture ... refused" log line. The abort is WindowServer's own reaction to a nil texture
(it does not expect allocation to fail). So the fix is not running out: the pool filling up (App Store artwork) is the
likely cause, and the unified memory fallback is the fix to test. Next time it happens, grab the log line just before:
`log show --last 5m --predicate 'process == "WindowServer"' | grep -i "refused\|OutOfMemory"`; "no run of free pool
chunks" in the kernel log confirms the pool.

Also possible: the texture index table (`ownership::reserve(IndexClass::Texture)`) running out; the refused line names it.

## Metal: only a cursor after WindowServer dies (stale IOMFB user client)

Plan: in SweetFramebuffer's user client, on clientDied/clientClose, drop the swap chain and layer state that client owned
and reset the "GUI has swapped" flag, so the next WindowServer gets a clean framebuffer. Needs a test where WindowServer is
killed on purpose (`sudo killall -9 WindowServer`) with kernel logging on.

## Metal: vsync stall ("vsyncs sent 0")

Plan: a watchdog in the vsync source: if a client is registered and no vsync was delivered for 500 ms while the panel is on,
log and re-arm the interrupt/timer. Needs the log from a stuck boot.

## External display: auto dock and the monitor's modes

- `relish-dockd` (LaunchDaemon) docks 2 s after a monitor is seen on USB-C DP alt mode and undocks 5 s after it is gone
  (3 tries per plug-in). Log: `/var/local/dp/dockd.log`; settings: `/var/local/dp/dockd.conf`
- `dpaux` now writes the monitor's modes from its EDID to `/var/local/dp/modes.txt` (and the raw EDID to `edid.bin`),
  each marked: `now` (the mode in use), `link-ok` (fits the link), `wide` (needs the second mixer), `too-fast`
- Install: `sh relish-userland/macos/dock/install-dockd.sh guacmac` (builds dpaux, copies, loads the daemon; re-runnable)

Only 1920x1080 at 60 Hz is driven today. To offer the other modes:
1. Kernel: SweetFramebuffer's external size from a sysctl/user client call instead of FBDP_W/H; reallocate the DP scanout
2. dpaux: `pick_mode` takes any timing from modes.txt; program the pixel clock above 150 MHz (DP PLL rates)
3. Widths over 2560: the second layer mixer (dual-pipe split)
4. macOS: publish the list as the display's modes so System Settings > Displays shows them; dockd passes the choice to dpaux
